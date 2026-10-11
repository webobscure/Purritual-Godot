extends Node3D
## Game time (Stage D0), on the shipped scene. The game's clocks count game time: the delta
## of physics ticks, which a pause stops and a hit-stop scales (Engine.time_scale), and which
## the frame rate does not touch. Every measure is taken twice — frames uncapped, then capped
## at 15 a second so each drawn frame carries four physics ticks.
##
## Where no hit-stop runs, a clock lasts the same number of ticks either way. Where one
## does, it lasts the same game time: Godot reads Engine.time_scale once per drawn frame, so
## at four ticks a frame a slow-down starts and ends on a frame's edge and covers other ticks
## (an engine limit, measured here rather than hidden). Before Stage D0 the intro, i-frames,
## the level's beats, the hit-stop and the level-up's pause all counted frame time.

const MAIN := preload("res://scenes/world/ritual_clearing.tscn")
const TICK_MS := 1000.0 / 60.0

## Game time as the game sees it: the sum of physics deltas, which stops with the pause.
class GameClock extends Node:
	var ms: float = 0.0
	func _physics_process(delta: float) -> void:
		ms += delta * 1000.0

var _clock: GameClock
var _at: Dictionary = {}          # state -> game ms when entered

var checks: int = 0
var failures: int = 0
var _states: Array[String] = []

func check(name: String, condition: bool, detail: String = "") -> void:
	checks += 1
	if not condition:
		failures += 1
	print("  [%s] %s%s" % ["PASS" if condition else "FAIL", name, ("   " + detail) if detail != "" else ""])

func _ready() -> void:
	print("=== GAME TIME ===")
	_clock = GameClock.new()
	add_child(_clock)
	Events.level_state_changed.connect(func(st: String) -> void:
		_states.append(st)
		_at[st] = _clock.ms)
	var uncapped: Dictionary = await _measure(0)
	var capped: Dictionary = await _measure(15)
	Engine.max_fps = 0
	print("  frames uncapped: %s" % str(uncapped))
	print("  15 frames/s:     %s" % str(capped))
	var near := func(ms: float, want: float) -> bool: return absf(ms - want) <= TICK_MS + 0.01
	# Ticks, where no hit-stop runs.
	var expect_intro := ceili(Balance.INTRO_MS / TICK_MS - 0.001)
	check("the intro lasts its 1.4 s in ticks, whatever the frame rate", uncapped["intro"] == capped["intro"]
		and absi(uncapped["intro"] - expect_intro) <= 1, "%d / %d ticks (1.4 s = %d)" % [uncapped["intro"], capped["intro"], expect_intro])
	check("INTRO -> HUNT once per run", uncapped["hunt_entries"] == 1 and capped["hunt_entries"] == 1)
	check("a pause in the intro stops its clock: as long in game time, longer by the pause, HUNT once",
		uncapped["intro_paused_game"] == uncapped["intro"] and capped["intro_paused_game"] == capped["intro"]
		and uncapped["intro_paused_total"] == uncapped["intro"] + 50 and capped["intro_paused_total"] == capped["intro"] + 50
		and uncapped["intro_paused_hunts"] == 1 and capped["intro_paused_hunts"] == 1,
		"%d game ticks, %d in all" % [uncapped["intro_paused_game"], uncapped["intro_paused_total"]])
	var expect_iframes := ceili(Balance.PLAYER_IFRAMES_MS / TICK_MS - 0.001)
	check("i-frames last their 750 ms in ticks, whatever the frame rate; a second hit inside them is refused",
		uncapped["iframes"] == capped["iframes"] and absi(uncapped["iframes"] - expect_iframes) <= 1 and uncapped["blocked"] and capped["blocked"],
		"%d / %d ticks (750 ms = %d)" % [uncapped["iframes"], capped["iframes"], expect_iframes])
	check("after them, a hit lands again", uncapped["lands_after"] and capped["lands_after"])
	check("a pause does not spend i-frames", uncapped["iframes_paused"] == uncapped["iframes"] and capped["iframes_paused"] == capped["iframes"],
		"%d game ticks with a 60-tick pause in the middle" % uncapped["iframes_paused"])
	check("a hit-stop of 100 ms holds for the same ticks at any frame rate, and lets go", uncapped["hitstop"] == capped["hitstop"]
		and uncapped["hitstop"] == ceili(100.0 / TICK_MS - 0.001) and uncapped["hitstop_over"] and capped["hitstop_over"],
		"%d / %d ticks" % [uncapped["hitstop"], capped["hitstop"]])
	check("a hit-stop runs out during a pause, as before: the pause never inherits the slow-down",
		uncapped["hitstop_in_pause"] and capped["hitstop_in_pause"])
	check("a level-up in a fight pauses the game on the same tick at any frame rate", uncapped["levelup"] == capped["levelup"]
		and uncapped["levelup"] >= 0 and uncapped["levelup"] <= 1, "%d / %d ticks after the XP" % [uncapped["levelup"], capped["levelup"]])
	# Game time, where a hit-stop runs.
	check("the player's i-frames, with the hit-stop of the hit itself, last 750 ms of game time at any frame rate",
		near.call(uncapped["player_iframes_ms"], Balance.PLAYER_IFRAMES_MS) and near.call(capped["player_iframes_ms"], Balance.PLAYER_IFRAMES_MS),
		"%.1f / %.1f ms in %d / %d ticks" % [uncapped["player_iframes_ms"], capped["player_iframes_ms"], uncapped["player_iframes_ticks"], capped["player_iframes_ticks"]])
	check("DEFEAT in the middle of an attack: once, and the run stops", uncapped["defeat"] and capped["defeat"])
	check("the ritual's beats keep their game time: 1.6 s hold, 4.2 s summon, then the fight once",
		near.call(uncapped["hold_ms"], Balance.RITUAL_COMPLETE_HOLD_MS) and near.call(capped["hold_ms"], Balance.RITUAL_COMPLETE_HOLD_MS)
		and near.call(uncapped["summon_ms"], Balance.BOSS_SUMMON_MS) and near.call(capped["summon_ms"], Balance.BOSS_SUMMON_MS)
		and uncapped["fights"] == 1 and capped["fights"] == 1,
		"hold %.0f / %.0f ms (%d / %d ticks), summon %.0f / %.0f ms (%d / %d ticks)" % [uncapped["hold_ms"], capped["hold_ms"],
		uncapped["hold"], capped["hold"], uncapped["summon_ms"], capped["summon_ms"], uncapped["summon"], capped["summon"]])
	check("three restarts in a row, each from a paused, slowed run: each starts unpaused at full speed, HUNT once, a 1.4 s intro",
		uncapped["restarts_ok"] and capped["restarts_ok"], "%s / %s ms" % [str(uncapped["restart_intros"]), str(capped["restart_intros"])])
	print("\n=================================")
	print("checks: %d    failures: %d" % [checks, failures])
	print("RESULT: %s" % ("ALL PASS" if failures == 0 else "FAILURES PRESENT"))
	print("=================================")
	TestExit.quit(get_tree(), 0 if failures == 0 else 1)

func _ticks(n: int) -> void:
	for i in n:
		await get_tree().physics_frame

## A RUN to HUNT; returns [main, physics ticks the intro took, ticks of it paused].
func _start(pause_at: int = -1, pause_for: int = 0) -> Array:
	RunState.requested_mode = RunState.Mode.RUN
	RunState.requested_seed = 404
	_states.clear()
	_at.clear()
	await get_tree().physics_frame     # always built inside a tick, so every run counts alike
	var main := MAIN.instantiate()
	add_child(main)
	var t := 0
	var paused_ticks := 0
	while main.flow.state_name() != "HUNT":
		if t == pause_at:
			Pause.request(&"test")
		if pause_at >= 0 and t == pause_at + pause_for:
			Pause.release(&"test")
		await get_tree().physics_frame
		t += 1
		if Pause.holds(&"test"):
			paused_ticks += 1
	return [main, t, paused_ticks]

## The way R does it (debug_overlay.restart): unpaused and at full speed first.
func _end(main: Node) -> void:
	Pause.clear_all()
	HitStop.reset()
	# The god is added to the current scene (this test, here), not to the level: it goes too.
	if main.flow.boss != null and is_instance_valid(main.flow.boss):
		main.flow.boss.queue_free()
	main.queue_free()
	# Gone for real before the next run: at four ticks a frame, two ticks can pass inside the
	# frame that has not freed it yet, and the old run's last blows would land in the new one.
	while is_instance_valid(main):
		await get_tree().physics_frame
	await _ticks(2)

func _quiet(main: Node) -> CharacterBody3D:
	main.waves.active = false
	main.spawner.set_enabled(false)
	main.enemy_spawner.clear()
	var p: CharacterBody3D = main.player
	p.control_enabled = false
	return p

## On a Health of its own (no hit-stop comes with it): ticks until a hit lands again.
func _iframes(h: Health, pause_after: int = -1, pause_for: int = 0) -> Array:
	h.hp = h.max_hp
	h._invuln_left = 0.0
	h.apply_damage(1, null)
	var blocked := not h.apply_damage(1, null)
	var t := 0
	var game := 0
	while h.is_invulnerable() and t < 600:
		if t == pause_after:
			Pause.request(&"test")
		if pause_after >= 0 and t == pause_after + pause_for:
			Pause.release(&"test")
		await get_tree().physics_frame
		t += 1
		if not get_tree().paused:
			game += 1
	var lands := h.apply_damage(1, null)
	h.hp = h.max_hp
	h._invuln_left = 0.0
	return [game, blocked, lands]

func _measure(fps: int) -> Dictionary:
	Engine.max_fps = fps
	var out := {}
	# The intro.
	var stops := [0]
	var on_stop := func(_ms: float) -> void: stops[0] += 1
	Events.hit_stop.connect(on_stop)
	Events.hit_stop_minor.connect(on_stop)
	var s := await _start()
	out["intro"] = s[1]
	out["intro_ms"] = snappedf(float(_at.get("HUNT", 0.0)) - float(_at.get("INTRO", 0.0)), 0.1)
	out["hunt_entries"] = _states.count("HUNT")
	Events.hit_stop.disconnect(on_stop)
	Events.hit_stop_minor.disconnect(on_stop)
	out["stops_in_intro"] = stops[0]
	await _end(s[0])
	s = await _start(20, 50)
	out["intro_paused_total"] = s[1]
	out["intro_paused_game"] = s[1] - s[2]
	out["intro_paused_hunts"] = _states.count("HUNT")
	await _end(s[0])
	# I-frames, on a Health of their own.
	var h := Health.new()
	h.max_hp = 10
	h.invulnerable_ms = Balance.PLAYER_IFRAMES_MS
	add_child(h)
	var r := await _iframes(h)
	out["iframes"] = r[0]
	out["blocked"] = r[1]
	out["lands_after"] = r[2]
	r = await _iframes(h, 20, 60)
	out["iframes_paused"] = r[0]
	h.queue_free()
	# The hit-stop's own clock: the ticks it holds the slow-down.
	s = await _start()
	var main: Node = s[0]
	var p := _quiet(main)
	HitStop.request(100.0)
	var slowed := 0
	while Engine.time_scale < 1.0 and slowed < 600:
		await get_tree().physics_frame
		slowed += 1
	out["hitstop"] = slowed
	out["hitstop_over"] = is_equal_approx(Engine.time_scale, 1.0)
	HitStop.request(100.0)
	Pause.request(&"test")
	await _ticks(20)
	Pause.release(&"test")
	out["hitstop_in_pause"] = is_equal_approx(Engine.time_scale, 1.0)
	# The player's i-frames: a real hit, its hit-stop and all, in game time.
	await _ticks(10)
	var ph: Health = p.health
	ph.hp = ph.max_hp
	ph._invuln_left = 0.0
	ph.apply_damage(1, null)
	var from := _clock.ms
	var t := 0
	while ph.is_invulnerable() and t < 900:
		await get_tree().physics_frame
		t += 1
	out["player_iframes_ms"] = _clock.ms - from
	out["player_iframes_ticks"] = t
	ph.hp = ph.max_hp
	# A level-up in the middle of a fight.
	main.enemy_spawner.spawn_group(EnemyRegistry.get_enemy(EnemyRegistry.SHADOW_CREATURE), 6)
	ph.grant_invulnerability(1e9)
	await _ticks(60)
	RunState.experience.add_xp(RunState.experience.to_next())
	var lt := 0
	while not get_tree().paused and lt < 120:
		await get_tree().physics_frame
		lt += 1
	out["levelup"] = lt - 1 if get_tree().paused else -1
	if main.level_up.is_open():
		main.level_up.choose(0)
	await _ticks(2)
	# DEFEAT while an enemy is winding up.
	ph._invuln_left = 0.0
	var winding := false
	t = 0
	while not winding and t < 600:
		await get_tree().physics_frame
		t += 1
		for e in main.enemy_spawner.alive():
			if e.state == e.State.WINDUP:
				winding = true
	ph.hp = 1
	ph._invuln_left = 0.0           # a blow from the pack may have just landed
	ph.apply_damage(5, null)
	await _ticks(30)
	out["defeat"] = winding and _states.count("DEFEAT") == 1 and main.flow.state_name() == "DEFEAT" and not p.control_enabled
	await _end(main)
	# The ritual's beats, in game time.
	s = await _start()
	main = s[0]
	_quiet(main)
	main.player.health.grant_invulnerability(1e9)
	main.pit.add_energy(main.pit.target_energy)
	t = 0
	while main.flow.state_name() != "BOSS_SUMMON" and t < 3000:
		await get_tree().physics_frame
		t += 1
	out["hold"] = t
	t = 0
	while main.flow.state_name() != "BOSS_FIGHT" and t < 3000:
		await get_tree().physics_frame
		t += 1
	out["summon"] = t
	out["hold_ms"] = float(_at.get("BOSS_SUMMON", 0.0)) - float(_at.get("RITUAL_COMPLETE", 0.0))
	out["summon_ms"] = float(_at.get("BOSS_FIGHT", 0.0)) - float(_at.get("BOSS_SUMMON", 0.0))
	await _ticks(30)
	out["fights"] = _states.count("BOSS_FIGHT")
	await _end(main)
	# Restarts: each from a run left paused and slowed, the way R finds it.
	var intros := []
	var ok := true
	for k in 3:
		s = await _start()
		Pause.request(&"left over")
		HitStop.request(500.0)
		main = s[0]
		await _end(main)
		var again := await _start()
		var intro_ms: float = float(_at.get("HUNT", 0.0)) - float(_at.get("INTRO", 0.0))
		ok = ok and not get_tree().paused and is_equal_approx(Engine.time_scale, 1.0) and _states.count("HUNT") == 1
		ok = ok and absf(intro_ms - Balance.INTRO_MS) <= TICK_MS + 0.01
		intros.append(snappedf(intro_ms, 0.1))
		await _end(again[0])
	out["restarts_ok"] = ok
	out["restart_intros"] = intros
	return out
