extends "res://tests/spectral_leash_test.gd"
## D3 uses the same quiet shipped-scene fixtures as D2. No cloned gameplay implementation.
const NEW_IDS := [BlessingRegistry.SPECTRAL_REACH, BlessingRegistry.SOUL_RESERVOIR, BlessingRegistry.PHANTOM_CURRENT]
## Captured from accepted e149cc4: every original definition's immutable fields.
const ORIGINAL_SIGNATURES := {"consecrated_ground": 1571198103, "ghost_whisperer": 927740731,
	"heavy_devotion": 2939107623, "purring_snare": 2305648386, "salt_circle": 3901827208,
	"scent_of_the_offered": 328434097, "the_pit_remembers": 930897793, "warding_bell": 2046207339}
const FIRST_OFFERS := {77: ["ghost_whisperer", "purring_snare", "scent_of_the_offered"],
	515: ["consecrated_ground", "salt_circle", "purring_snare"],
	2026: ["consecrated_ground", "heavy_devotion", "ghost_whisperer"]}

class CountedConfig extends SpectralLeashConfig:
	var refreshes := 0
	func refresh_upgrades(blessings: BlessingManager) -> void:
		refreshes += 1
		super.refresh_upgrades(blessings)

func _ready() -> void:
	print("=== SPECTRAL LEASH UPGRADES ===")
	Events.offering_made.connect(func(o: Dictionary) -> void: made.append(o))
	_registry_and_gating()
	await _reach_levels()
	await _reservoir_levels()
	await _current_levels()
	await _queue_and_refusal()
	await _hud_and_restart()
	await _end()
	_upgrade_determinism()
	print("checks: %d    failures: %d\nRESULT: %s" % [checks, failures, "ALL PASS" if failures == 0 else "FAILURES PRESENT"])
	TestExit.quit(get_tree(), 0 if failures == 0 else 1)

func _ids(definitions: Array) -> Array:
	return definitions.map(func(d: BlessingDefinition) -> String: return String(d.id))

func _take(id: StringName) -> bool:
	return RunState.blessings.take(BlessingRegistry.get_blessing(id))

func _registry_and_gating() -> void:
	var ids := _ids(BlessingRegistry.all())
	var unique := {}
	for id in ids: unique[id] = true
	check("12 unique definitions, sorted by ID, including Patient Pilgrim", ids.has(BlessingRegistry.PATIENT_PILGRIM) and ids.size() == 12 and unique.size() == 12 and ids == (func() -> Array:
		var sorted := ids.duplicate()
		sorted.sort()
		return sorted).call())
	check("original pool has exactly eight", BlessingRegistry.original().size() == 8)
	for d: BlessingDefinition in BlessingRegistry.original():
		var signature := JSON.stringify([String(d.id), d.title, d.flavor, d.tags, d.max_level, d.level_text, d.weight, String(d.effect_id)]).hash()
		check("D2 definition unchanged: %s" % d.id, ORIGINAL_SIGNATURES.get(String(d.id), -1) == signature and not d.requires_leash)
	for id in NEW_IDS:
		var d := BlessingRegistry.get_blessing(id)
		check("two-level weighted Leash card: %s" % id, d.requires_leash and d.max_level == 2 and d.weight == 1.0 and d.level_text.size() == 3 and d.tags == [BlessingDefinition.Tag.LEASH])
	RunState.begin_run(RunState.Mode.RUN, 77)
	var rng := RunState.rng(RunState.STREAM_BLESSINGS)
	var rng_before := rng.state
	for i in 10: RunState.blessings.eligible()
	check("eligibility consumes no RNG", rng.state == rng_before)
	check("first options match accepted D2", _ids(RunState.blessings.offers()) == FIRST_OFFERS[77])
	for id in NEW_IDS: check("direct take locked: %s" % id, not _take(id))
	RunState.leash.unlocked = true # adversarial fixture: unlock flag alone is insufficient
	check("even forced unlock cannot put Leash in first choice", RunState.blessings.eligible().size() == 8 and not _take(NEW_IDS[0]))
	RunState.leash.unlocked = false
	_take(BlessingRegistry.SCENT_OF_THE_OFFERED)
	check("first choice alone cannot bypass unlock", not _take(NEW_IDS[0]))
	RunState.begin_run(RunState.Mode.SLICE, 77)
	RunState.leash.unlocked = true
	_take(BlessingRegistry.SCENT_OF_THE_OFFERED)
	for id in NEW_IDS: check("SLICE direct take denied: %s" % id, not _take(id))
	check("SLICE goal/thresholds unchanged", RunState.ritual_target() == 30 and RunState.ledger.thresholds.is_empty())

func _reach_levels() -> void:
	await _start()
	_unlock()
	main.player.global_position = Vector3(0, 0, 28)
	var obstacles := World._grid.duplicate(true)
	World._grid.clear() # controlled range geometry; LOS obstruction tested separately
	var expected := {CatRegistry.NORMAL: [6.0, 9.0, 12.0], CatRegistry.BLACK: [6.0, 9.0, 12.0],
		CatRegistry.FAT: [3.0, 4.5, 6.0], CatRegistry.GHOST: [4.0, 6.0, 8.0]}
	for level in 3:
		if level > 0: check("take Reach %d" % level, _take(BlessingRegistry.SPECTRAL_REACH))
		_stock()
		for id in expected:
			var range_m: float = expected[id][level]
			check("%s range level %d" % [id, level], is_equal_approx(RunState.leash.config.target_range(id), range_m))
			var c := _cat(id, main.player.global_position + Vector3.FORWARD * (range_m - 0.01))
			check("%s inside range %d" % [id, level], main.leash.target_reason(c) == "")
			c.global_position = main.player.global_position + Vector3.FORWARD * range_m
			check("%s exact boundary %d" % [id, level], main.leash.target_reason(c) == "")
			c.global_position = main.player.global_position + Vector3.FORWARD * (range_m + 0.01)
			check("%s outside range %d" % [id, level], main.leash.target_reason(c) == "Out of range")
			c.queue_free()
		await _ticks(2)
	check("Reach III denied", not _take(BlessingRegistry.SPECTRAL_REACH))
	var distant := _cat(CatRegistry.NORMAL, main.player.global_position + Vector3.RIGHT * 11.5)
	check("keyboard search reaches beyond old broad radius", main.leash.select_target(Vector2.INF, Vector3.RIGHT) == distant)
	var camera := get_viewport().get_camera_3d()
	check("mouse search reaches upgraded range", main.leash.select_target(camera.unproject_position(distant.global_position + Vector3.UP * 0.3)) == distant)
	World.add_obstacle(main.player.global_position.lerp(distant.global_position, 0.5), 0.4)
	check("Reach and SCENT still require LOS", main.leash.target_reason(distant) == "Line is blocked")
	World._grid.clear()
	var ghost := _cat(CatRegistry.GHOST, main.player.global_position + Vector3.FORWARD * 7.5)
	ghost.abilities[0]._set_ethereal(true)
	check("Reach II still rejects ethereal Ghost", main.leash.target_reason(ghost) == "Ghost is ethereal")
	ghost.abilities[0]._set_ethereal(false)
	check("Reach II allows solid tired Ghost in new range", main.leash.target_reason(ghost) == "")
	ghost.state = ghost.State.IDLE
	check("Reach never catches an untired cat", main.leash.target_reason(ghost) == "Cat not tired")
	var golden := _cat(CatRegistry.GOLDEN, main.player.global_position + Vector3.FORWARD)
	check("Golden forbidden at Reach II", main.leash.target_reason(golden) == "Golden must be carried")
	check("Reach leaves costs/windup/cooldown unchanged", RunState.leash.config.cost(CatRegistry.GHOST) == 2 and RunState.leash.config.cost(CatRegistry.FAT) == 2 and RunState.leash.config.windup_seconds == 0.35 and RunState.leash.config.cooldown_seconds == 6.0)
	World._grid = obstacles

func _reservoir_levels() -> void:
	await _start()
	_unlock()
	_offer()
	_offer()
	for i in 3: _offer() # offers at the old cap cannot bank progress
	check("old cap has no hidden refill", RunState.leash.charges == 2 and RunState.leash.recharge_progress == 0)
	RunState.leash.cooldown = 4.0
	check("Reservoir I raises cap without refill", _take(BlessingRegistry.SOUL_RESERVOIR) and RunState.leash.config.maximum_charges == 3 and RunState.leash.charges == 2 and RunState.leash.cooldown == 4.0 and RunState.leash.recharge_progress == 0)
	var o := _offer()
	check("new space takes one fresh manual for half progress", RunState.leash.charges == 2 and RunState.leash.recharge_progress == 1)
	check("Reservoir II preserves half progress and inventory", _take(BlessingRegistry.SOUL_RESERVOIR) and RunState.leash.config.maximum_charges == 4 and RunState.leash.charges == 2 and RunState.leash.recharge_progress == 1 and RunState.leash.cooldown == 4.0)
	Events.offering_made.emit(o)
	check("duplicate event cannot refill new capacity", RunState.leash.charges == 2 and RunState.leash.recharge_progress == 1)
	_offer()
	check("second manual grants exactly one", RunState.leash.charges == 3 and RunState.leash.recharge_progress == 0)
	_offer(CatRegistry.NORMAL, false)
	check("spectral result still cannot refill", RunState.leash.charges == 3 and RunState.leash.recharge_progress == 0)
	_offer()
	_offer()
	check("two more manuals fill fourth slot", RunState.leash.charges == 4 and RunState.leash.recharge_progress == 0)
	for i in 3: _offer()
	check("new cap still has no hidden bank", RunState.leash.charges == 4 and RunState.leash.recharge_progress == 0)
	check("Reservoir III denied", not _take(BlessingRegistry.SOUL_RESERVOIR))
	RunState.leash.refresh_upgrades(RunState.blessings)
	check("refresh does not move resources", RunState.leash.charges == 4 and RunState.leash.cooldown == 4.0 and RunState.leash.recharge_progress == 0 and RunState.leash.config.recharge_requirement == 2 and RunState.leash.config.initial_charges == 1)

func _speed_checks(level: int) -> void:
	for id in [CatRegistry.NORMAL, CatRegistry.BLACK, CatRegistry.GHOST, CatRegistry.FAT]:
		var expected: float = [8.0, 10.8, 13.6][level] if id == CatRegistry.FAT else [12.0, 16.2, 20.4][level]
		check("%s flight speed level %d" % [id, level], is_equal_approx(RunState.leash.config.flight_speed(id), expected))

func _current_levels() -> void:
	await _start()
	_unlock()
	_speed_checks(0)
	# For this seed, the south 38 m station is inside generated scenery.
	# Its northern counterpart retains the exact 38 m flight measurement.
	var start := Vector3.FORWARD * 38.0
	var c := _cat(CatRegistry.NORMAL, start)
	check("launch before Current", await _launch(c))
	var duration: float = main.leash.flights[0]["duration"]
	check("base flight duration", is_equal_approx(duration, 0.25 + 38.0 / 12.0))
	check("Current I succeeds during flight", _take(BlessingRegistry.PHANTOM_CURRENT))
	_speed_checks(1)
	check("active base flight duration unchanged", main.leash.flights[0]["duration"] == duration)
	main.leash.cancel_all()
	c = _cat(CatRegistry.NORMAL, start)
	check("new flight uses Current I", await _launch(c))
	duration = main.leash.flights[0]["duration"]
	check("Current I duration", is_equal_approx(duration, 0.25 + 38.0 / 16.2))
	check("Current II succeeds during flight", _take(BlessingRegistry.PHANTOM_CURRENT))
	_speed_checks(2)
	check("active Current I flight unchanged", main.leash.flights[0]["duration"] == duration)
	for i in 10: RunState.leash.refresh_upgrades(RunState.blessings)
	check("repeated refresh remains +70 percent from base", is_equal_approx(RunState.leash.config.flight_speed(CatRegistry.NORMAL), 20.4))
	check("Current III denied", not _take(BlessingRegistry.PHANTOM_CURRENT))
	main.leash.cancel_all()
	c = _cat(CatRegistry.FAT, start)
	check("Fat new flight uses Current II", await _launch(c))
	check("Fat Current II duration", is_equal_approx(main.leash.flights[0]["duration"], 0.25 + 38.0 / 13.6))
	await _arrive()
	check("upgraded flight still makes one pit offering", made[-1]["species"] == CatRegistry.FAT and made[-1]["source"] == &"spectral_leash" and made[-1]["manual"] == false)

func _queue_and_refusal() -> void:
	await _start()
	while main.pit.energy < 52: _offer()
	check("two real grants can wait before any choice", RunState.ledger.ready == 2 and RunState.blessings.order.is_empty() and not RunState.leash.unlocked)
	main.blessing_screen.process_mode = Node.PROCESS_MODE_ALWAYS
	main.modals.process_mode = Node.PROCESS_MODE_ALWAYS
	for i in 30:
		if main.blessing_screen.is_open(): break
		await _ticks(1)
	var screen: BlessingScreen = main.blessing_screen
	check("queued first screen is old pool only", screen.is_open() and screen.offers.size() == 3 and screen.offers.all(func(d: BlessingDefinition) -> bool: return not d.requires_leash))
	screen.choose(0)
	for i in 90:
		await _ticks(1)
		if screen.is_open() and not screen._closing and RunState.ledger.ready == 0: break
	check("next queued choice sees unlocked Leash without unpausing", screen.is_open() and not screen._closing and get_tree().paused and RunState.leash.unlocked and RunState.blessings.eligible().any(func(d: BlessingDefinition) -> bool: return d.requires_leash))
	var shown := _ids(screen.offers)
	var stale: BlessingDefinition = screen.offers[0]
	while RunState.blessings.is_eligible(stale): RunState.blessings.take(stale)
	var picked := []
	var on_pick := func(id: StringName) -> void: picked.append(id)
	screen.chosen.connect(on_pick)
	var rng_before := RunState.rng(RunState.STREAM_BLESSINGS).state
	screen.choose(0)
	check("refused take leaves same screen/cards/pause", screen.is_open() and not screen._closing and _ids(screen.offers) == shown and get_tree().paused and Pause.holds(&"ritual_blessing") and picked.is_empty())
	check("refusal draws no RNG", RunState.rng(RunState.STREAM_BLESSINGS).state == rng_before)
	screen.chosen.disconnect(on_pick)
	screen.close_now()

func _hud_and_restart() -> void:
	await _start()
	_unlock()
	var counted := CountedConfig.new()
	RunState.leash.config = counted
	var observed := []
	var on_taken := func(id: StringName, level: int) -> void:
		if id == BlessingRegistry.SOUL_RESERVOIR: observed.append([level, RunState.leash.config.maximum_charges])
	Events.blessing_taken.connect(on_taken)
	RunState.leash.charges = 2
	_take(BlessingRegistry.SOUL_RESERVOIR)
	Events.blessing_taken.disconnect(on_taken)
	check("global event sees already-updated capacity", observed == [[1, 3]] and counted.refreshes == 1)
	await _ticks(30)
	var hud: SpectralLeashHud = main.get_node("HUD/SpectralLeashHUD")
	check("HUD automatically shows 2/3", hud.label.text.contains("2/3"))
	check("physics/HUD do not recalculate configuration", counted.refreshes == 1)
	_take(BlessingRegistry.SPECTRAL_REACH)
	_take(BlessingRegistry.PHANTOM_CURRENT)
	check("four rune slots show old plus three Leash cards", main.get_node("HUD").ritual_runes() == [BlessingRegistry.SCENT_OF_THE_OFFERED, BlessingRegistry.SOUL_RESERVOIR, BlessingRegistry.SPECTRAL_REACH, BlessingRegistry.PHANTOM_CURRENT])
	check("new card text is concrete for both levels", BlessingRegistry.get_blessing(BlessingRegistry.SPECTRAL_REACH).text_for(0).contains("Fat: 3 -> 4.5") and BlessingRegistry.get_blessing(BlessingRegistry.SPECTRAL_REACH).text_for(1).contains("Ghost: 6 -> 8"))
	var baseline_connections := Events.blessing_taken.get_connections().size()
	var samples := []
	for i in 6:
		await _start()
		check("Restart %d: clean levels/config/inventory" % i, RunState.blessings.owned().is_empty() and not RunState.leash.unlocked and RunState.leash.charges == 0 and RunState.leash.config.maximum_charges == 2 and RunState.leash.config.target_range(CatRegistry.GHOST) == 4.0 and RunState.leash.config.flight_speed(CatRegistry.FAT) == 8.0)
		_unlock()
		for id in NEW_IDS:
			_take(id)
			_take(id)
		samples.append(Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0)
	check("Restart does not accumulate listeners", Events.blessing_taken.get_connections().size() == baseline_connections)
	check("Restart static memory remains bounded after warmup", samples[-1] - samples[1] < 2.0, str(samples))
	print("D3_RESTART_MEMORY " + JSON.stringify(samples))

func _upgrade_determinism() -> void:
	for seed_value in FIRST_OFFERS:
		var traces := []
		for repeat in 2:
			RunState.begin_run(RunState.Mode.RUN, seed_value)
			var first := _ids(RunState.blessings.offers())
			check("first D2 snapshot seed %d repeat %d" % [seed_value, repeat], first == FIRST_OFFERS[seed_value])
			var xp := RunState.upgrades.offers().map(func(d: UpgradeDefinition) -> StringName: return d.id)
			var trace := [first]
			_take(StringName(first[0]))
			RunState.ledger.deliveries = 3
			RunState.leash.refresh_unlock()
			for i in 3:
				var offers := RunState.blessings.offers()
				check("three distinct eligible cards seed %d draw %d" % [seed_value, i], offers.size() == 3 and _ids(offers)[0] != _ids(offers)[1] and _ids(offers)[1] != _ids(offers)[2] and _ids(offers)[0] != _ids(offers)[2] and offers.all(RunState.blessings.is_eligible))
				trace.append(_ids(offers))
				RunState.blessings.take(offers[0])
			traces.append(trace)
			RunState.begin_run(RunState.Mode.RUN, seed_value)
			check("XP RNG unaffected by expanded draws", xp == RunState.upgrades.offers().map(func(d: UpgradeDefinition) -> StringName: return d.id))
		check("same seed/choices repeat expanded offers", traces[0] == traces[1])
