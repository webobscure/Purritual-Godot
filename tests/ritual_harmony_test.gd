extends "res://tests/spectral_leash_test.gd"
## Harmony state through the sole Ledger authority; decoy through the real RUN scene.
var _fixture_serial := 10000

func _ready() -> void:
	# Accelerated zero-delay activations are not an audio workload: WAV playback requests
	# can outpace the mixer (TECH_DEBT #4). Real-window GUI checks keep audio enabled.
	AudioManager.set_enabled(false)
	Events.offering_made.connect(func(o: Dictionary) -> void: made.append(o))
	_state_contracts()
	await _placement_and_input()
	await _enemy_contracts()
	await _projectile_isolation()
	await _offering_contracts()
	await _lifecycle_contracts()
	await _real_modals_and_cleanup()
	await _cleanup_and_rng()
	await _end()
	print("checks: %d    failures: %d\nRESULT: %s" % [checks, failures, "ALL PASS" if failures == 0 else "FAILURES PRESENT"])
	TestExit.quit(get_tree(), 0 if failures == 0 else 1)

func _record(l: RitualLedger, species: StringName, manual: bool = true, after: int = 30) -> Dictionary:
	_fixture_serial += 1
	var o := {"id": _fixture_serial, "species": species, "manual": manual, "after": after, "effect": &"", "run": RunState.run_number}
	l.record(o)
	return o

func _fresh() -> RitualLedger:
	RunState.begin_run(RunState.Mode.RUN, 515)
	RunState.ledger.harmony.in_hunt = true # isolated Ledger fixture; real scene gets the HUNT event
	var l := RunState.ledger
	for i in 3: _record(l, CatRegistry.NORMAL)
	RunState.blessings.take(BlessingRegistry.get_blessing(BlessingRegistry.SCENT_OF_THE_OFFERED))
	return l

func _state_contracts() -> void:
	RunState.begin_run(RunState.Mode.SLICE, 515)
	for i in 3: _record(RunState.ledger, CatRegistry.NORMAL, true, 9)
	RunState.blessings.take(BlessingRegistry.get_blessing(BlessingRegistry.SCENT_OF_THE_OFFERED))
	check("SLICE has no Harmony unlock", not RunState.ledger.harmony.unlocked)
	RunState.begin_run(RunState.Mode.RUN, 515)
	var l := RunState.ledger
	for i in 3: _record(l, CatRegistry.NORMAL)
	RunState.blessings.take(BlessingRegistry.get_blessing(BlessingRegistry.SCENT_OF_THE_OFFERED))
	check("outside HUNT no unlock or accumulation", not l.harmony.unlocked and l.harmony.snapshot()["window"].is_empty())
	RunState.begin_run(RunState.Mode.RUN, 515)
	RunState.ledger.harmony.in_hunt = true
	l = RunState.ledger
	for i in 3: _record(l, [CatRegistry.NORMAL, CatRegistry.FAT, CatRegistry.BLACK][i])
	check("three manual without a blessing: no history", not l.harmony.unlocked and l.harmony.snapshot()["window"].is_empty())
	RunState.blessings.take(BlessingRegistry.get_blessing(BlessingRegistry.SCENT_OF_THE_OFFERED))
	check("both conditions unlock with zero charge/no backfill", l.harmony.unlocked and not l.harmony.ready and l.harmony.snapshot()["window"].is_empty())
	RunState.begin_run(RunState.Mode.RUN, 515)
	l = RunState.ledger
	l.harmony.in_hunt = true
	_record(l, CatRegistry.NORMAL)
	RunState.blessings.take(BlessingRegistry.get_blessing(BlessingRegistry.SCENT_OF_THE_OFFERED))
	check("blessing with one manual remains locked", not l.harmony.unlocked)
	_record(l, CatRegistry.FAT)
	check("two manual remains locked", not l.harmony.unlocked)
	_record(l, CatRegistry.BLACK)
	check("third unlock receipt is not backfilled", l.harmony.unlocked and l.harmony.snapshot()["window"].is_empty())
	for manuals in 3:
		l = _fresh()
		for i in 3: _record(l, [CatRegistry.NORMAL, CatRegistry.FAT, CatRegistry.GHOST][i], i < manuals)
		check("three species with %d manual" % manuals, l.harmony.ready == (manuals >= 2))
	l = _fresh()
	_record(l, CatRegistry.NORMAL)
	_record(l, CatRegistry.NORMAL)
	check("Normal Normal is one species, two slots", l.harmony.unique_species() == 1 and l.harmony.snapshot()["window"].size() == 2)
	_record(l, CatRegistry.BLACK)
	check("Normal Black is two species", l.harmony.unique_species() == 2 and not l.harmony.ready)
	_record(l, CatRegistry.NORMAL)
	check("four-slot window allows repeats", l.harmony.snapshot()["window"].size() == 4)
	_record(l, CatRegistry.FAT, false)
	check("fifth slot with three species/two manual readies", l.harmony.ready and l.harmony.snapshot()["window"].size() == 5)
	var frozen: Dictionary = l.harmony.snapshot()
	for i in 8: _record(l, CatRegistry.GOLDEN)
	check("ready freezes memory and has no hidden charge", l.harmony.snapshot() == frozen and l.harmony.earned == 1)
	var detached: Dictionary = l.harmony.snapshot()
	detached["window"].clear()
	check("HUD snapshot cannot mutate state", l.harmony.snapshot()["window"].size() == 5)
	check("spend once clears memory", l.harmony.spend() and l.harmony.snapshot()["window"].is_empty())
	check("second spend refused", not l.harmony.spend() and l.harmony.spent == 1)
	_record(l, CatRegistry.NORMAL)
	check("new cycle starts at one", not l.harmony.ready and l.harmony.snapshot()["window"].size() == 1)
	l = _fresh()
	for i in 6: _record(l, CatRegistry.NORMAL if i == 0 else CatRegistry.BLACK)
	check("oldest evicted at five; repeat never clears whole history", l.harmony.snapshot()["window"].size() == 5 and l.harmony.unique_species() == 1)
	l = _fresh()
	for id in [CatRegistry.NORMAL, CatRegistry.GOLDEN, CatRegistry.GHOST]: _record(l, id)
	check("Golden/Ghost each weight one; three slots suffice", l.harmony.ready and l.harmony.unique_species() == 3)
	l = _fresh()
	var receipt := _record(l, CatRegistry.NORMAL)
	var snap: Dictionary = l.harmony.snapshot()
	check("duplicate Ledger receipt has zero contribution", l.record(receipt)["duplicate"] and snap == l.harmony.snapshot())
	_record(l, CatRegistry.FAT)
	_record(l, CatRegistry.GHOST, true, 155)
	check("final accepted receipt closes before any ready charge", l.closed and l.harmony.closed and not l.harmony.ready and l.harmony.earned == 0 and l.offerings == 6)
	l = _fresh()
	_record(l, CatRegistry.NORMAL)
	l.cancel("DEFEAT")
	check("cancel clears memory and ready", l.harmony.closed and l.harmony.snapshot()["window"].is_empty())
	RunState.begin_run(RunState.Mode.RUN, 515)
	check("Restart creates empty locked state", not RunState.ledger.harmony.unlocked and RunState.ledger.harmony.earned == 0)

func _quiet() -> void:
	main.player.auto_attack = false
	main.player.set_physics_process(false)
	main.player.global_position = Vector3(0, 0, 3)
	main.player.control_enabled = true
	HitStop.reset()

func _charge_fixture() -> void:
	# Fixture receipts go through Ledger, never through public offering events.
	for id in [CatRegistry.NORMAL, CatRegistry.FAT, CatRegistry.BLACK]: _record(RunState.ledger, id, true, main.pit.energy)

func _shadow(at: Vector3, id: StringName = EnemyRegistry.SHADOW_CREATURE) -> Enemy:
	var e: Enemy = main.enemy_spawner.spawn(EnemyRegistry.get_enemy(id), at)
	e.state = Enemy.State.CHASE
	e._cooldown = 0.0
	e.set_physics_process(false)
	e._find_player()
	return e

func _mouse(at: Vector3) -> Vector2:
	return get_viewport().get_camera_3d().unproject_position(at)

func _placement_and_input() -> void:
	await _start(RunState.Mode.SLICE)
	check("SLICE creates no Harmony controller", main.harmony == null)
	await _start()
	_unlock()
	_quiet()
	_charge_fixture()
	await _ticks(3)
	var h: RitualHarmonyController = main.harmony
	var desired := Vector3(3, 0, 0)
	check("mouse ground projection", h.ground_point(_mouse(desired)).distance_to(desired) < 0.02)
	check("valid free placement", h.valid_ground(desired))
	check("pit and outside placement rejected", not h.valid_ground(Vector3.ZERO) and not h.valid_ground(Vector3(7, 0, 0)))
	check("keyboard direction makes valid ground", h.valid_ground(h.find_placement(h.desired_point(Vector2.INF, Vector3.FORWARD))))
	var grid := World._grid.duplicate(true)
	var count: int = World._count
	World.add_obstacle(desired, 0.6)
	var fallback := h.find_placement(desired)
	check("bounded fallback finds nearest sampled ring", fallback != Vector3.INF and fallback.distance_to(desired) <= Balance.DECOY_FALLBACK_RADIUS_M and h.valid_ground(fallback))
	World.add_obstacle(Vector3.ZERO, 9.0)
	check("blocked placement free refusal", not h.try_activate(_mouse(desired)) and h.state.ready and h.state.spent == 0)
	World._grid = grid
	World._count = count
	main.player.global_position = Vector3(0, 0, 5)
	check("player outside 4m refused without cost", not h.try_activate() and h.state.ready)
	main.player.global_position = Vector3(0, 0, 3)
	Input.action_press("spectral_decoy")
	await _ticks(2)
	Input.action_release("spectral_decoy")
	check("F creates decoy without enemies and spends once", h.decoy.is_active() and h.targets.is_empty() and h.state.spent == 1 and not h.state.ready)
	check("no hidden history after creation", h.state.snapshot()["window"].is_empty())
	_charge_fixture()
	check("second active decoy refused; new ready charge retained", not h.try_activate() and h.state.ready)
	var late := _shadow(h.decoy.global_position + Vector3.RIGHT * 2)
	h._search_targets()
	check("enemy can react after creation", h.targets == [late] and late.decoy_target() == h.decoy)
	h.decoy.tick(3.0)
	check("expiry hides and releases references", not h.decoy.is_active() and h.targets.is_empty() and late.decoy_target() == null)
	check("mouse placement creates at projected point", h.try_activate(_mouse(desired)) and h.decoy.global_position.distance_to(desired) < 0.02)
	h.clear()
	await _end()

func _enemy_contracts() -> void:
	await _start()
	_unlock()
	_quiet()
	_charge_fixture()
	main.player.global_position = Vector3(-3, 0, 0)
	var h: RitualHarmonyController = main.harmony
	var a := _shadow(Vector3(3, 0, 1))
	var b := _shadow(Vector3(3, 0, -1))
	var far := _shadow(Vector3(0, 0, -4))
	var excluded: Array[Enemy] = []
	for id in [EnemyRegistry.TINY_DEMON, EnemyRegistry.FAST_SHADOW, EnemyRegistry.SKELETON_CULTIST]:
		excluded.append(_shadow(Vector3(3, 0, 0), id))
	check("three candidates pick two nearest with serial tie", h.try_activate(_mouse(Vector3(3, 0, 0))) and h.targets == [a, b] and far.decoy_target() == null)
	check("other enemy kinds untouched", excluded.all(func(e: Enemy) -> bool: return e.decoy_target() == null and not e.may_target_decoy()))
	# Exercise real pursuit while keeping the victim far away, then freeze for precise strike.
	a._cooldown = 10000.0
	a.set_physics_process(true)
	var before := a.global_position
	await _ticks(8)
	a.set_physics_process(false)
	check("movement pursues decoy", a.global_position.distance_to(h.decoy.global_position) < before.distance_to(h.decoy.global_position))
	a.global_position = h.decoy.global_position + Vector3.RIGHT * 0.6
	a._begin(&"melee", h.decoy.global_position - a.global_position)
	a.set_engaged(false)
	h._search_targets()
	check("breather preserves committed decoy attack and its slot", a._strike_decoy == h.decoy and h.targets.has(a) and h.targets.size() <= 2)
	var hp: int = main.player.health.hp
	a._release()
	a.set_engaged(true)
	check("first real melee hit destroys decoy, no player damage", a.last_strike == "decoy_hit" and not h.decoy.is_active() and main.player.health.hp == hp and h.decoy_hits == 1)
	check("all assigned refs cleared on first hit", a.decoy_target() == null and b.decoy_target() == null and h.targets.is_empty())
	_charge_fixture()
	b.global_position = main.player.global_position + Vector3.RIGHT * 0.6
	b._begin(&"melee", main.player.global_position - b.global_position)
	check("new decoy excludes existing player windup", h.try_activate(_mouse(Vector3(3, 0, 0))) and b.decoy_target() == null and not b._strike_at_decoy)
	main.player.health._invuln_left = 0.0
	b._release()
	check("existing attack still hits player", b.last_strike == "hit" and main.player.health.hp == hp - b.definition.damage)
	h.clear()
	_charge_fixture()
	a.state = Enemy.State.CHASE
	a.global_position = Vector3(3, 0, 0.6)
	h.try_activate(_mouse(Vector3(3, 0, 0)))
	a._begin(&"melee", h.decoy.global_position - a.global_position)
	h.decoy.finish()
	a._release()
	check("disappeared committed decoy never redirects hit to player", a.last_strike == "no_target" and main.player.health.hp == hp - b.definition.damage)
	await _end()

func _offering_contracts() -> void:
	await _start()
	_unlock()
	_quiet()
	var h := RunState.ledger.harmony
	var first := _offer(CatRegistry.NORMAL)
	var snapshot: Dictionary = h.snapshot()
	Events.offering_made.emit(first)
	Events.cat_sacrificed.emit(null, 3)
	check("public duplicate events cannot accumulate Harmony", h.snapshot() == snapshot)
	var duplicate_cat := _cat()
	duplicate_cat.serial = first["id"]
	var energy: int = main.pit.energy
	check("duplicate serial rejected before energy/Harmony", not main.pit._swallow(duplicate_cat) and main.pit.energy == energy and h.snapshot() == snapshot)
	main.pit._echo(&"fortune_favours")
	check("echo gives no extra Harmony or energy", h.snapshot() == snapshot and main.pit.energy == energy)
	var rejected := _cat(CatRegistry.GHOST)
	main.pit.set_accepting(false)
	check("failed pit gives no contribution", not main.pit._swallow(rejected) and h.snapshot() == snapshot)
	main.pit.set_accepting(true)
	_stock()
	var ghost := _cat(CatRegistry.GHOST, main.player.global_position + Vector3.RIGHT)
	for ability in ghost.abilities:
		if ability.has_method("is_ethereal"): ability._set_ethereal(true)
	Input.action_press("spectral_leash")
	check("ethereal Ghost cannot be captured/bound or counted", not ghost.capture() and not main.leash.begin_binding(ghost) and h.snapshot() == snapshot)
	Input.action_release("spectral_leash")
	ghost.queue_free()
	_offer(CatRegistry.FAT)
	var cancelled := _cat(CatRegistry.NORMAL, Vector3(0, 0, 12))
	check("cancel test launches a real flight", await _launch(cancelled))
	var before_cancel: Dictionary = h.snapshot()
	main.leash.cancel_all()
	check("cancelled Leash adds no Harmony", h.snapshot() == before_cancel and not cancelled.has_scored())
	var c := _cat(CatRegistry.BLACK, Vector3(0, 0, 12))
	_stock()
	check("real Leash launches", await _launch(c))
	check("flight not counted before acceptance", h.unique_species() == 2 and not h.ready)
	await _arrive()
	check("accepted Leash is third species but not manual", h.ready and h.manual_count() == 2 and made[-1]["manual"] == false)
	main.harmony.clear()
	await _start()
	_unlock()
	_quiet()
	_offer(CatRegistry.NORMAL)
	_offer(CatRegistry.FAT)
	var a := _cat(CatRegistry.BLACK)
	var b := _cat(CatRegistry.NORMAL)
	var offered: int = RunState.ledger.offerings
	main.pit._swallow(a)
	main.pit._swallow(b)
	check("same-tick ordering freezes on first ready receipt", RunState.ledger.offerings == offered + 2 and RunState.ledger.harmony.ready and RunState.ledger.harmony.snapshot()["window"].size() == 3 and made[-2]["id"] == a.serial)
	main.pit.add_energy(155 - 3 - main.pit.energy)
	_offer()
	check("155 closes charge and window after complete offering", main.pit.energy == 155 and RunState.ledger.closed and RunState.ledger.harmony.closed and not RunState.ledger.harmony.ready and main.flow.state_name() == "RITUAL_COMPLETE")
	check("post-completion activation refused", not main.harmony.try_activate())
	await _end()

func _lifecycle_contracts() -> void:
	await _start()
	_unlock()
	_quiet()
	_charge_fixture()
	var h: RitualHarmonyController = main.harmony
	check("lifecycle decoy created", h.try_activate())
	var left: float = h.decoy.left
	for reason in [&"test_pause", &"level_up", &"ritual_blessing"]:
		Pause.request(reason)
		for i in 10: await get_tree().process_frame
		check("pause freezes decoy: %s" % reason, is_equal_approx(left, h.decoy.left))
		Input.action_press("spectral_decoy")
		Pause.release(reason)
		await _ticks(1)
		left = h.decoy.left
	_charge_fixture()
	h.decoy.finish()
	await _ticks(3)
	check("F held during modal never fires after close", h.state.ready and not h.decoy.is_active())
	Input.action_release("spectral_decoy")
	await _ticks(2)
	Input.action_press("spectral_decoy")
	await _ticks(2)
	Input.action_release("spectral_decoy")
	check("fresh F fires after release", h.decoy.is_active())
	left = h.decoy.left
	HitStop.request(200.0)
	for i in 8: await get_tree().process_frame
	check("scaled game time does not expire decoy immediately", h.decoy.is_active() and left - h.decoy.left < 0.5)
	HitStop.reset()
	main.player.health._invuln_left = 0.0
	main.player.health.apply_damage(999, self)
	check("death/DEFEAT clears state, effect and refs", main.flow.state_name() == "DEFEAT" and h.state.closed and not h.decoy.is_active() and h.targets.is_empty())
	await _start()
	check("new scene/Restart resets inventory and input", not main.harmony.state.unlocked and not main.harmony.state.ready and main.harmony.state.spent == 0 and not Input.is_action_pressed("spectral_decoy"))
	await _end()

func _cleanup_and_rng() -> void:
	await _start()
	_unlock()
	_quiet()
	var h: RitualHarmonyController = main.harmony
	_charge_fixture()
	h.try_activate()
	h.clear()
	await _ticks(2)
	var nodes := get_tree().get_node_count()
	var resources := Resources.stats()
	var rngs := {}
	for stream in [RunState.STREAM_CATS_SPAWN, RunState.STREAM_BLESSINGS, RunState.STREAM_UPGRADES]: rngs[stream] = RunState.rng(stream).state
	for i in 100:
		_charge_fixture()
		var active := h.try_activate()
		if not active: failures += 1
		h.decoy.tick(0.1)
		h.clear()
	check("100 activations retain no targets/nodes/materials", h.targets.is_empty() and not h.decoy.is_active() and get_tree().get_node_count() == nodes and Resources.stats() == resources)
	check("VFX and placement consume no gameplay RNG", rngs.keys().all(func(stream: StringName) -> bool: return RunState.rng(stream).state == rngs[stream]))
	await _end()

func _real_modals_and_cleanup() -> void:
	await _start()
	_unlock()
	_quiet()
	_charge_fixture()
	var h: RitualHarmonyController = main.harmony
	h.try_activate()
	main.level_up.process_mode = Node.PROCESS_MODE_ALWAYS
	RunState.experience.add_xp(RunState.experience.to_next())
	check("actual Level Up opens", main.level_up.open())
	var left: float = h.decoy.left
	for i in 12: await get_tree().process_frame
	check("actual Level Up freezes time and refuses activation", is_equal_approx(left, h.decoy.left) and not h.try_activate())
	main.level_up.choose(0)
	main.blessing_screen.process_mode = Node.PROCESS_MODE_ALWAYS
	check("actual Blessing modal opens (including direct handoff)", main.blessing_screen.is_open() or main.blessing_screen.open())
	left = h.decoy.left
	for i in 12: await get_tree().process_frame
	check("actual Blessing freezes decoy", is_equal_approx(left, h.decoy.left))
	main.blessing_screen.choose(0)
	h.clear()
	_charge_fixture()
	h.try_activate()
	main.flow.debug_force_summon()
	check("RITUAL_COMPLETE clears active decoy", not h.decoy.is_active() and h.state.closed)
	main.flow._enter(main.flow.State.BOSS_SUMMON)
	check("BOSS_SUMMON remains closed", main.flow.boss != null and not h.try_activate())
	check("boss is outside decoy target population", not get_tree().get_nodes_in_group("enemies").has(main.flow.boss) and h.targets.is_empty())
	await _start()
	_unlock()
	_quiet()
	_charge_fixture()
	h = main.harmony
	h.try_activate(_mouse(Vector3(3, 0, 0)))
	var e := _shadow(Vector3(3, 0, 1))
	h._search_targets()
	e.remove_from_group("enemies")
	e.reparent(self) # surviving actor proves scene deletion clears its actual target reference
	var deleted_state: RitualHarmony = h.state
	main.queue_free()
	await _ticks(2)
	main = null
	check("scene deletion clears surviving enemy target", e.decoy_target() == null and e._decoy == null and e._strike_decoy == null)
	check("scene deletion also closes derived state", deleted_state.closed and not deleted_state.ready and deleted_state.snapshot()["window"].is_empty())
	e.queue_free()
	await _ticks(2)
	var trace: Array = []
	var scene_counts: Array = []
	for repeat in 5:
		await _start()
		_unlock()
		_quiet()
		_charge_fixture()
		h = main.harmony
		var first := _shadow(Vector3(3, 0, 1))
		var second := _shadow(Vector3(3, 0, -1))
		h.try_activate(_mouse(Vector3(3, 0, 0)))
		var result := [h.decoy.global_position, h.targets.map(func(x: Enemy) -> int: return x.serial), h.state.spent]
		if repeat == 0: trace = result
		check("same seed/actions replay placement/targets #%d" % repeat, result == trace)
		check("two actors retained at most #%d" % repeat, h.targets == [first, second])
		scene_counts.append(get_tree().get_node_count())
		await _end()
	check("five Restarts have stable live node counts", scene_counts.all(func(n: int) -> bool: return n == scene_counts[0]))

func _projectile_isolation() -> void:
	await _start()
	_unlock()
	_quiet()
	_charge_fixture()
	main.player.global_position = Vector3(-3, 0, 0)
	main.player.health._invuln_left = 0.0
	var h: RitualHarmonyController = main.harmony
	check("projectile isolation decoy created", h.try_activate(_mouse(Vector3(3, 0, 0))))
	var field := EnemyProjectiles.of(get_tree())
	var hp: int = main.player.health.hp
	field.fire(Vector3(5, 0, 0), Vector3.LEFT, 12.0, 3.0, 0.2, 1, self)
	await _ticks(20)
	check("shot passes through decoy without destroying it", field.count() == 1 and h.decoy.is_active())
	await _ticks(40)
	check("shot still reaches/damages player normally", field.hits == 1 and main.player.health.hp == hp - 1 and h.decoy.is_active())
	await _end()
