extends "res://tests/spectral_leash_test.gd"
## Stage D5-A — AudioManager's voices: priority admission, the global and per-sound caps,
## spacing, determinism, and the real game under load (100 enemies, 30 cats, offerings,
## the boss rising) keeping its important sounds.
##
## The admission checks drive AudioManager's clock by hand (clock_override_ms), so they
## are exact; the load checks run on the real clock and real events.

const A := preload("res://scripts/core/audio_manager.gd")

func _ready() -> void:
	print("=== AUDIO PRIORITY / VOICE LIMITS (D5-A) ===")
	_rules()
	_admission()
	_determinism()
	await _under_load()
	AudioManager.clock_override_ms = -1
	AudioManager.voice_ms_override = -1
	await _end()
	print("checks: %d    failures: %d\nRESULT: %s" % [checks, failures, "ALL PASS" if failures == 0 else "FAILURES PRESENT"])
	TestExit.quit(get_tree(), 0 if failures == 0 else 1)

func _reset(at_ms: int = 10000, hold_ms: int = -1) -> void:
	AudioManager.stop_all()
	AudioManager.reset_stats()
	AudioManager.clock_override_ms = at_ms
	AudioManager.voice_ms_override = hold_ms

func _rules() -> void:
	var missing: Array[String] = []
	for event in AudioManager._bank:
		if not A.RULES.has(event): missing.append(event)
	check("every sound in the bank has a priority rule", missing.is_empty(), str(missing))
	var stray: Array[String] = []
	for event in A.RULES:
		if not AudioManager._bank.has(event): stray.append(event)
	check("no rule for a sound that does not exist", stray.is_empty(), str(stray))
	check("boss summon and victory are CRITICAL; the auto attack is LOW",
		A.RULES["boss_summon"][0] == A.Priority.CRITICAL and A.RULES["victory"][0] == A.Priority.CRITICAL
		and A.RULES["player_attack"][0] == A.Priority.LOW)
	_reset()
	var broken: Array[String] = []
	for event in AudioManager._bank:
		_reset()
		if not AudioManager.play(event): broken.append(event)
	check("every existing sound still plays on an idle pool", broken.is_empty(), str(broken))
	_reset()
	check("an unknown sound is refused quietly", not AudioManager.play("no_such_sound"))
	check("the pool is the configured size", AudioManager._players.size() == AudioManager.MAX_VOICES)

func _admission() -> void:
	# Per-sound cap and spacing.
	_reset()
	var took := 0
	for i in 10:
		if AudioManager.play("player_attack"): took += 1
	check("ten auto-attack swings in one instant: one sounds (spacing)", took == 1)
	_reset(10000, 5000)
	for i in 10:
		AudioManager.clock_override_ms += 100
		AudioManager.play("player_attack")
	check("…spaced out and held long, never more than its cap of 2 at once", AudioManager.instances("player_attack") == 2)
	# Fill the pool with MEDIUM; every voice held 5 s so nothing ends on its own.
	_reset(10000, 5000)
	var mediums := ["player_hit", "player_hit", "boss_hit", "boss_hit", "boss_swipe", "leash_windup", "catch_reach", "decoy_fade"]
	for e in mediums:
		AudioManager.clock_override_ms += 100
		AudioManager.play(e)
	check("the pool fills to its cap", AudioManager.active_voices() == AudioManager.MAX_VOICES)
	AudioManager.clock_override_ms += 1
	check("full of MEDIUM: a LOW sound is dropped, nothing is cut",
		not AudioManager.play("leash_refuse") and AudioManager.stolen == 0)
	check("full of MEDIUM: a CRITICAL sound takes the oldest MEDIUM voice",
		AudioManager.play("boss_summon") and AudioManager.stolen == 1 and AudioManager.instances("boss_summon") == 1)
	check("…the stolen one was the oldest (the first player_hit)", AudioManager.instances("player_hit") == 1)
	# Hammer it with everything below CRITICAL: the summon survives.
	for i in 40:
		AudioManager.clock_override_ms += 20
		for e in ["player_attack", "player_hit", "boss_hit", "cat_meow", "ritual_accept", "catch_miss"]:
			AudioManager.play(e)
	check("a storm of lower sounds never cuts the boss summon", AudioManager.instances("boss_summon") == 1)
	check("the pool never exceeds its cap", AudioManager.active_voices() <= AudioManager.MAX_VOICES
		and AudioManager.find_children("*", "AudioStreamPlayer", true, false).size() == AudioManager.MAX_VOICES)
	# HIGH beats MEDIUM and LOW; equal priority takes the oldest of its own.
	_reset(10000, 5000)
	for e in ["player_hit", "player_attack", "boss_hit", "player_attack", "leash_refuse", "player_hit", "catch_miss", "boss_hit"]:
		AudioManager.clock_override_ms += 100
		AudioManager.play(e)
	var full := AudioManager.active_voices() == AudioManager.MAX_VOICES
	AudioManager.clock_override_ms += 1
	check("HIGH (a catch) takes the oldest LOW voice, not an older MEDIUM one", full and AudioManager.play("cat_meow")
		and AudioManager.instances("cat_meow") == 1 and AudioManager.instances("player_attack") == 1
		and AudioManager.instances("player_hit") == 2)
	# A sound past its end frees its voice by itself.
	_reset(10000, -1)
	AudioManager.play("boss_summon")
	AudioManager.clock_override_ms += 2000
	check("a finished sound frees its voice", AudioManager.active_voices() == 0)
	_reset()
	AudioManager.set_enabled(false)
	check("disabled: nothing plays", not AudioManager.play("boss_summon"))
	AudioManager.set_enabled(true)

func _determinism() -> void:
	var runs := []
	for run in 2:
		_reset(50000)
		var rng := RandomNumberGenerator.new()
		rng.seed = 77
		var events := A.RULES.keys()
		var log: Array = []
		for i in 400:
			AudioManager.clock_override_ms += rng.randi_range(0, 40)
			var e: String = events[rng.randi_range(0, events.size() - 1)]
			log.append([e, AudioManager.play(e)])
		log.append(AudioManager.playing_events())
		log.append([AudioManager.admitted, AudioManager.dropped, AudioManager.stolen])
		runs.append(log)
	check("the same requests at the same times decide the same way", runs[0] == runs[1],
		"admitted/dropped/stolen %s" % str(runs[0][-1]))

## The real game, real clock: 100 enemies, 30 cats, two weapons, sacrifices, the boss.
func _under_load() -> void:
	AudioManager.clock_override_ms = -1
	AudioManager.voice_ms_override = -1
	AudioManager.stop_all()
	await _start()
	main.player.global_position = Vector3(0, 0, 3)
	main.player.auto_attack = true
	# Hit for real (so every hit sounds), but with health to spare for the whole fight.
	main.player.health._invuln_left = 0.0
	main.player.health.max_hp = 100000
	main.player.health.hp = 100000
	var foes: Array = main.enemy_spawner.spawn_group(EnemyRegistry.get_enemy(EnemyRegistry.SHADOW_CREATURE), 100)
	for e in foes:
		e.health.grant_invulnerability(1e12)
	RunState.upgrades.take(UpgradeRegistry.get_upgrade(UpgradeRegistry.SPIRIT_BOLT))
	RunState.upgrades.take(UpgradeRegistry.get_upgrade(UpgradeRegistry.ORBITING_SIGIL))
	for i in 30:
		var c := _cat([CatRegistry.NORMAL, CatRegistry.FAT, CatRegistry.BLACK][i % 3], Vector3(cos(i) * 6, 0, 8 + sin(i) * 4))
		c.set_physics_process(true)
		c.state = c.State.IDLE
	var nodes0 := -1
	var mem0 := 0.0
	AudioManager.reset_stats()
	var over_cap := 0
	var burst_max := 0
	var sac_heard := 0
	var sac_tried := 0
	for second in 6:
		for f in 60:
			await get_tree().physics_frame
			if AudioManager.active_voices() > AudioManager.MAX_VOICES: over_cap += 1
		# A Blessing mid-fight. Its cue (Stage D5-B, CRITICAL) may take a combat voice; the
		# offerings after it must still be heard.
		if second == 3:
			RunState.blessings.take(BlessingRegistry.get_blessing(BlessingRegistry.SCENT_OF_THE_OFFERED))
		if second == 1:
			nodes0 = get_tree().get_node_count()
			mem0 = Performance.get_monitor(Performance.MEMORY_STATIC)
		# An offering mid-fight: its sounds must get through the combat noise.
		var c := _cat(CatRegistry.NORMAL, main.pit.global_position)
		sac_tried += 1
		var accepted := AudioManager.admitted
		var previous_start: int = AudioManager._last_start.get("ritual_accept", -1)
		var offered: bool = main.pit._swallow(c, &"manual_throw")
		var started: int = AudioManager._last_start.get("ritual_accept", -1)
		# The offering emits synchronously. Inspect its new real WAV voice now,
		# rather than after a render frame: under a loaded headless runner that
		# frame may arrive >1 s later, past the 450 ms sound's natural expiry.
		var heard := false
		for k in AudioManager._voices.size():
			var voice: Dictionary = AudioManager._voices[k]
			if voice.get("event", "") == "ritual_accept" and int(voice.get("start", -1)) == started:
				var player: AudioStreamPlayer = AudioManager._players[k]
				if player.playing and player.bus == &"Ritual Effects" and player.stream == AudioManager._bank["ritual_accept"]:
					heard = true
					break
		if offered and AudioManager.admitted > accepted and started != previous_start and heard: sac_heard += 1
		await get_tree().process_frame
		# Then thirty cats all meowing at once (a whole crowd startled).
		for k in 30: AudioManager.play("cat_meow")
		burst_max = maxi(burst_max, AudioManager.instances("cat_meow"))
	check("the fight's own sounds play (the auto attack, hits)", AudioManager.admitted > 20,
		"admitted %d dropped %d stolen %d" % [AudioManager.admitted, AudioManager.dropped, AudioManager.stolen])
	check("thirty cats meowing at once: at most its cap of 3 sound, the rest dropped",
		burst_max <= 3 and AudioManager.dropped >= 6 * 27, "max %d at once, dropped %d" % [burst_max, AudioManager.dropped])
	check("never more voices than the cap", over_cap == 0)
	check("every offering during the fight is heard", sac_heard == sac_tried, "%d of %d" % [sac_heard, sac_tried])
	check("a Blessing taken mid-fight applies; its offerings after it are still heard",
		BlessingRules.level(BlessingRegistry.SCENT_OF_THE_OFFERED) >= 1 and sac_heard == sac_tried)
	# Capture this CRITICAL voice in the actual event (AudioManager is already
	# connected), not after a potentially very late first rendered frame.
	var summon: Dictionary = {}
	var observe_summon := func() -> void:
		var started: int = AudioManager._last_start.get("boss_summon", -1)
		for k in AudioManager._voices.size():
			var voice: Dictionary = AudioManager._voices[k]
			if voice.get("event", "") != "boss_summon" or int(voice.get("start", -1)) != started: continue
			var player: AudioStreamPlayer = AudioManager._players[k]
			if not player.playing or player.bus != &"Ritual Environment" or player.stream != AudioManager._bank["boss_summon"]: continue
			summon.merge({"slot":k, "start":started, "end":int(voice["end"])})
			# At least one real competing burst while the new critical voice is
			# definitely live, even on a runner whose next frame takes seconds.
			for e in ["player_attack", "player_hit", "boss_hit", "cat_meow"]: AudioManager.play(e)
			summon["uncut"] = AudioManager._voices[k].get("event", "") == "boss_summon" and int(AudioManager._voices[k].get("start", -1)) == started
			break
	Events.boss_summon_started.connect(observe_summon, CONNECT_ONE_SHOT)
	main.flow.debug_force_summon()
	for f in 600:
		await get_tree().physics_frame
		# The fight goes on around the cinematic: keep the noise up while it rises.
		for e in ["player_attack", "player_hit", "boss_hit", "cat_meow"]: AudioManager.play(e)
		if main.flow.state_name() == "BOSS_SUMMON": break
	if Events.boss_summon_started.is_connected(observe_summon): Events.boss_summon_started.disconnect(observe_summon)
	check("the boss summon is heard over 100 enemies", not summon.is_empty())
	var cut := not bool(summon.get("uncut", false))
	var stolen_before := AudioManager.stolen
	var began: int = summon.get("start", AudioManager._now())
	var ends: int = summon.get("end", began)
	var sound_slot: int = summon.get("slot", -1)
	# Watch the original voice's first 1.5 s of real (pause-adjusted) time.
	# A slow frame crossing its natural 1.8 s end is expiry, not pre-emption.
	while sound_slot >= 0 and AudioManager._now() - began < 1500:
		await get_tree().physics_frame
		if AudioManager._now() >= ends: break
		for e in ["player_attack", "player_hit", "cat_meow"]: AudioManager.play(e)
		if AudioManager._now() < ends and (AudioManager._voices[sound_slot].get("event", "") != "boss_summon" or int(AudioManager._voices[sound_slot].get("start", -1)) != began): cut = true
	check("…and runs on, uncut, while the fighting goes on", not cut, "lower sounds that took a voice meanwhile: %d" % (AudioManager.stolen - stolen_before))
	check("no audio players accumulate", AudioManager.get_child_count() == AudioManager.MAX_VOICES)
	await _ticks(60)
	var grow := get_tree().get_node_count() - nodes0
	var mem := (Performance.get_monitor(Performance.MEMORY_STATIC) - mem0) / 1048576.0
	check("memory does not grow over the fight", mem < 8.0, "%.2f MB (enemies cleared by the summon: nodes %+d)" % [mem, grow])
