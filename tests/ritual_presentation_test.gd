extends "res://tests/spectral_leash_test.gd"
## Stage D5-B — the ritual's presentation: what an accepted offering shows and what a
## refused one does not, species accents from species data, the eased energy bands, the
## Blessing, Harmony and summon moments, the effect pool's priorities and cleanup, and the
## Blessing cue actually sounding in a crowded mix. Nothing here decides gameplay; the
## checks hold the presentation to the events the gameplay code raises.

func _ready() -> void:
	print("=== RITUAL PRESENTATION (D5-B) ===")
	Events.offering_made.connect(func(o: Dictionary) -> void: made.append(o))
	await _offerings()
	await _bands()
	await _blessing()
	await _harmony()
	await _summon()
	await _pool_and_cleanup()
	await _end()
	print("checks: %d    failures: %d\nRESULT: %s" % [checks, failures, "ALL PASS" if failures == 0 else "FAILURES PRESENT"])
	TestExit.quit(get_tree(), 0 if failures == 0 else 1)

func _rp() -> RitualPresentation:
	return main.pit.presentation

func _offer_cat(id: StringName, manual: bool = true) -> bool:
	var c := _cat(id, main.pit.global_position + Vector3(0, 0.4, 0))
	return main.pit._swallow(c, &"manual_throw" if manual else &"spectral_leash")

func _offerings() -> void:
	await _start()
	var rp := _rp()
	check("the pit carries one RitualPresentation", rp != null and main.pit.find_children("*", "RitualPresentation", true, false).size() == 1)
	var energy_before: int = main.pit.energy
	check("an accepted offering shows its effect", _offer_cat(CatRegistry.NORMAL) and int(rp.started.get(&"offering", 0)) == 1)
	check("…and the energy is the pit's own, unchanged by the look", main.pit.energy - energy_before == made[-1]["energy"])
	# Refused: the pit not accepting, and the same cat twice.
	main.pit.set_accepting(false)
	check("a refused offering shows nothing", not _offer_cat(CatRegistry.GOLDEN) and int(rp.started.get(&"offering", 0)) == 1)
	main.pit.set_accepting(true)
	var twice := _cat(CatRegistry.FAT, main.pit.global_position)
	var first: bool = main.pit._swallow(twice)
	var second: bool = main.pit._swallow(twice) if is_instance_valid(twice) else false
	check("the same cat offered again (already consumed): one effect", first and not second and int(rp.started.get(&"offering", 0)) == 2)
	# The pit's own scan takes only thrown cats: one standing in the pit, running its real
	# physics, is not an offering, and nothing shows.
	var standing := _cat(CatRegistry.BLACK, main.pit.global_position + Vector3(0.5, 0, 0))
	standing.set_physics_process(true)
	await _ticks(10)
	check("a cat in the pit but not thrown: not accepted, nothing shown",
		int(rp.started.get(&"offering", 0)) == 2 and is_instance_valid(standing) and not standing.has_scored())
	# Species: colour and breadth from the species' look, weight from the energy it gave.
	var weights := {}
	for id in [CatRegistry.NORMAL, CatRegistry.FAT, CatRegistry.BLACK, CatRegistry.GHOST, CatRegistry.GOLDEN]:
		await _start()
		rp = _rp()
		_offer_cat(id)
		var p := rp.last_params(&"offering")
		var look: Dictionary = CatRegistry.get_species(id).look
		weights[id] = p.get("weight", -1.0)
		var want: Color = look.get("glow", Palette.RITUAL_CHARGED)
		if want.get_luminance() < 0.35: want = want.lerp(Color.WHITE, 0.3)   # lifted to show on dark ground
		check("%s: colour from its look" % id, p.get("colour") == want)
		if id == CatRegistry.FAT:
			check("Fat: a broader ring, from its look's scale", is_equal_approx(float(p["breadth"]), (look["scale"] as Vector3).x)
				and float(p["ring_to"]) > main.pit.pit_radius * (1.5 + 1.5 * float(p["weight"])))
	check("weight rises with the energy given",
		weights[CatRegistry.NORMAL] < weights[CatRegistry.FAT] and weights[CatRegistry.FAT] < weights[CatRegistry.BLACK]
		and weights[CatRegistry.BLACK] < weights[CatRegistry.GHOST] and weights[CatRegistry.GHOST] < weights[CatRegistry.GOLDEN], str(weights))
	var rp2 := _rp()
	var motes_normal := int(round(8.0 + 16.0 * float(weights[CatRegistry.NORMAL])))
	var motes_golden := int(round(8.0 + 16.0 * float(weights[CatRegistry.GOLDEN])))
	check("Golden reads larger, restrained: under twice the motes of a Normal for 8x the energy",
		motes_golden > motes_normal and motes_golden < 2 * motes_normal, "%d vs %d" % [motes_golden, motes_normal])
	check("Golden counts as a high-value offering (priority 2), Normal does not",
		rp2.active_effects().has([&"offering", 2]))

func _bands() -> void:
	await _start()
	var rp := _rp()
	var pit: Node3D = main.pit
	await get_tree().process_frame
	check("empty: dormant band, faint inner sigil only", rp.band() == 0 and not rp.is_outer_sigil_shown())
	# A jump from empty to 90 % (a burst of offerings) eases rather than snaps.
	pit.energy = int(pit.target_energy * 0.9)
	rp._process(1.0 / 60.0)
	check("a sudden 90 %: the shown fraction eases", rp.shown_fraction() < 0.05)
	var seen := []
	for i in 120:
		rp._process(1.0 / 60.0)
		if not seen.has(rp.band()): seen.append(rp.band())
	check("…passing each band in order to the three-quarter band", seen == [0, 1, 2, 3], str(seen))
	check("from half: the outer sigil shows", rp.is_outer_sigil_shown())
	pit.energy = 0
	for i in 120: rp._process(1.0 / 60.0)
	check("…and eases back down when the energy is lower", rp.band() == 0)

func _blessing() -> void:
	await _start()
	var rp := _rp()
	# Crowd the mix first: every voice taken by combat sounds.
	AudioManager.stop_all()
	for e in ["player_hit", "player_hit", "boss_hit", "boss_hit", "boss_swipe", "leash_windup", "player_attack", "decoy_fade"]:
		AudioManager.play(e)
	get_tree().paused = true
	RunState.blessings.take(BlessingRegistry.get_blessing(BlessingRegistry.SCENT_OF_THE_OFFERED))
	await get_tree().process_frame
	check("a Blessing taken while its screen pauses the game waits", int(rp.started.get(&"blessing", 0)) == 0)
	get_tree().paused = false
	await get_tree().process_frame
	await get_tree().process_frame
	check("…and shows once play resumes", int(rp.started.get(&"blessing", 0)) == 1)
	var p := rp.last_params(&"blessing")
	check("the Blessing reads unlike an offering: violet, two rings, a taller pillar",
		p.get("colour") == Palette.MAGIC_VIOLET and int(p.get("rings", 1)) == 2 and float(p.get("pillar", 0.0)) > 6.0)
	check("its cue took a voice in the full pool", AudioManager.playing_events().has("blessing_cue"))
	var player: AudioStreamPlayer = null
	for n in AudioManager.get_children():
		if n is AudioStreamPlayer and (n as AudioStreamPlayer).playing and (n as AudioStreamPlayer).stream == AudioManager._bank["blessing_cue"]:
			player = n
	var pos0 := player.get_playback_position() if player != null else -1.0
	for i in 20: await get_tree().physics_frame
	check("…and is really being mixed: its playback moves on", player != null and player.get_playback_position() > pos0,
		"%.3f -> %.3f s" % [pos0, player.get_playback_position() if player != null else -1.0])

func _harmony() -> void:
	await _start()
	var rp := _rp()
	_unlock()
	await get_tree().process_frame
	var before := int(rp.started.get(&"harmony", 0))
	_offer_cat(CatRegistry.NORMAL)
	_offer_cat(CatRegistry.GOLDEN, false)
	await get_tree().process_frame
	check("Harmony not yet charged: nothing", int(rp.started.get(&"harmony", 0)) == before and not RunState.ledger.harmony.ready)
	_offer_cat(CatRegistry.FAT)
	await get_tree().process_frame
	check("Harmony charges: its milestone shows once", RunState.ledger.harmony.ready and int(rp.started.get(&"harmony", 0)) == before + 1)
	for i in 5: await get_tree().process_frame
	check("…and not again while it stays charged", int(rp.started.get(&"harmony", 0)) == before + 1)
	var p := rp.last_params(&"harmony")
	check("Harmony's colour is the Decoy's bone, not the Blessing's violet",
		p.get("colour") == SpectralDecoy.BONE and p.get("colour") != Palette.MAGIC_VIOLET)

func _summon() -> void:
	await _start()
	var rp := _rp()
	var pit: Node3D = main.pit
	pit.energy = pit.target_energy - 4
	await get_tree().process_frame
	check("short of the target: no completion shown", int(rp.started.get(&"complete", 0)) == 0 and rp.band() < 4)
	_offer_cat(CatRegistry.GOLDEN)
	await get_tree().process_frame
	check("the final offering: completion shown, sigils aligned", int(rp.started.get(&"complete", 0)) == 1 and rp.band() == 4)
	check("…the boss not yet summoned by the look", int(rp.started.get(&"summon", 0)) == 0 and main.flow.state_name() == "RITUAL_COMPLETE")
	for i in 900:
		await get_tree().physics_frame
		if main.flow.state_name() == "BOSS_SUMMON": break
	await get_tree().process_frame
	check("the summon itself: the collapse shown", int(rp.started.get(&"summon", 0)) == 1)
	check("…at the top priority", rp.active_effects().has([&"summon", RitualPresentation.RITUAL_PRIORITY]))

func _pool_and_cleanup() -> void:
	await _start()
	var rp := _rp()
	var pit: Node3D = main.pit
	await _ticks(2)
	var nodes := get_tree().get_node_count()
	var res := Resources.stats()
	var lights := get_tree().root.find_children("*", "OmniLight3D", true, false).size()
	# A Blessing, then a flood of offerings: the Blessing keeps its slot.
	RunState.blessings.take(BlessingRegistry.get_blessing(BlessingRegistry.SCENT_OF_THE_OFFERED))
	await get_tree().process_frame
	await get_tree().process_frame
	var max_busy := 0
	var accepted := 0
	for i in 60:
		# Kept well short of completion (species bonuses add to the base energy).
		if pit.energy > pit.target_energy / 2: pit.energy = 10
		if _offer_cat([CatRegistry.NORMAL, CatRegistry.GOLDEN, CatRegistry.FAT][i % 3]): accepted += 1
		max_busy = maxi(max_busy, rp.active_effects().size())
		if i < 3:
			check("offering %d during the Blessing leaves it showing" % (i + 1), rp.active_effects().has([&"blessing", RitualPresentation.BLESSING_PRIORITY]))
		await get_tree().process_frame
	check("never more than three effects at once", max_busy <= RitualPresentation.SLOTS)
	check("sixty accepted offerings, each shown or dropped",
		accepted == 60 and int(rp.started.get(&"offering", 0)) + rp.dropped == 60,
		"accepted %d, shown %d, dropped %d" % [accepted, int(rp.started.get(&"offering", 0)), rp.dropped])
	await _ticks(90)
	check("all effects end on their own", rp.active_effects().is_empty())
	check("no nodes, lights or shared resources added by sixty offerings",
		get_tree().get_node_count() == nodes and Resources.stats() == res
		and get_tree().root.find_children("*", "OmniLight3D", true, false).size() == lights,
		"nodes %+d" % (get_tree().get_node_count() - nodes))
	# The pool's own rules: an effect of lower priority than every busy slot is dropped; one of
	# equal or higher priority takes the lowest, oldest slot.
	await _start()
	rp = _rp()
	for i in RitualPresentation.SLOTS:
		rp._on_complete()
	var dropped := rp.dropped
	_offer_cat(CatRegistry.GOLDEN)
	check("three top-priority moments showing: an offering is dropped, not shown over them",
		rp.dropped == dropped + 1 and not rp.active_effects().has([&"offering", 2]))
	await _ticks(90)
	_offer_cat(CatRegistry.NORMAL)
	_offer_cat(CatRegistry.NORMAL)
	_offer_cat(CatRegistry.NORMAL)
	_offer_cat(CatRegistry.GOLDEN)
	var kinds := rp.active_effects()
	check("a high-value offering takes the oldest ordinary one's slot",
		kinds.count([&"offering", 1]) == 2 and kinds.count([&"offering", 2]) == 1, str(kinds))
