extends Node3D
## D2 contracts on the shipped scene. Fixtures establish prerequisites; launches, flight,
## scoring and cancellation use production code. Concurrent flights are harness-only.
const MAIN := preload("res://scenes/world/ritual_clearing.tscn")
const CAT := preload("res://scenes/entities/cat.tscn")
var main: Node
var checks := 0
var failures := 0
var made: Array[Dictionary] = []

func check(title: String, condition: bool, detail: String = "") -> void:
	checks += 1
	if not condition: failures += 1
	print("  [%s] %s %s" % ["PASS" if condition else "FAIL", title, detail])

func _ready() -> void:
	print("=== SPECTRAL LEASH ===")
	Events.offering_made.connect(func(o: Dictionary) -> void: made.append(o))
	await _unlock_charges()
	await _targets()
	await _windup_and_races()
	await _global_flights()
	await _ritual_and_blessings()
	await _pause_lifecycle()
	await _determinism_and_stress()
	await _end()
	print("checks: %d    failures: %d\nRESULT: %s" % [checks, failures, "ALL PASS" if failures == 0 else "FAILURES PRESENT"])
	TestExit.quit(get_tree(), 0 if failures == 0 else 1)

func _ticks(n: int) -> void:
	for i in n: await get_tree().physics_frame

func _start(mode: RunState.Mode = RunState.Mode.RUN) -> void:
	await _end()
	RunState.requested_mode = mode
	RunState.requested_seed = 515
	main = MAIN.instantiate()
	add_child(main)
	while main.flow.state_name() != "HUNT": await get_tree().physics_frame
	main.waves.active = false
	main.spawner.set_enabled(false)
	main.enemy_spawner.clear()
	main.modals.process_mode = Node.PROCESS_MODE_DISABLED
	main.level_up.process_mode = Node.PROCESS_MODE_DISABLED
	main.blessing_screen.process_mode = Node.PROCESS_MODE_DISABLED
	main.player.health.grant_invulnerability(1e12)
	for c in get_tree().get_nodes_in_group("cats"): c.queue_free()
	await _ticks(2)
	made.clear()

func _end() -> void:
	Input.action_release("spectral_leash")
	for a in ["move_left", "move_right", "move_up", "move_down"]: Input.action_release(a)
	Pause.clear_all()
	HitStop.reset()
	if main != null and is_instance_valid(main):
		if main.leash != null: main.leash.cancel_all()
		if main.flow.boss != null and is_instance_valid(main.flow.boss): main.flow.boss.queue_free()
		for c in get_tree().get_nodes_in_group("cats"): c.queue_free()
		main.enemy_spawner.clear()
		main.queue_free()
		while is_instance_valid(main): await get_tree().physics_frame
	main = null
	await _ticks(2)

func _cat(id: StringName = CatRegistry.NORMAL, at: Vector3 = Vector3(0, 0, 10)) -> Node3D:
	var c: Node3D = CAT.instantiate()
	c.definition = CatRegistry.get_species(id)
	main.add_child(c)
	c.global_position = at
	c.state = c.State.TIRED
	c._tired_ms = 100000.0
	c.set_physics_process(false)
	return c

func _offer(id: StringName = CatRegistry.NORMAL, manual: bool = true) -> Dictionary:
	var c := _cat(id, main.pit.global_position)
	main.pit._swallow(c, &"manual_throw" if manual else &"spectral_leash")
	return made[-1]

func _unlock() -> void:
	_offer(CatRegistry.GHOST)
	_offer(CatRegistry.FAT)
	_offer()
	RunState.blessings.take(BlessingRegistry.get_blessing(BlessingRegistry.SCENT_OF_THE_OFFERED))
	HitStop.reset()

func _stock() -> void:
	if not RunState.leash.unlocked: _unlock()
	RunState.leash.charges = 2
	RunState.leash.cooldown = 0.0
	main.player.control_enabled = true
	main.player._catch_windup = 0.0
	main.leash._needs_release = false
	main.leash.selected = null
	Input.action_release("spectral_leash")

func _begin(c: Node3D) -> bool:
	Input.action_press("spectral_leash")
	return main.leash.begin_binding(c)

func _launch(c: Node3D) -> bool:
	main.player.global_position = c.global_position + Vector3(1, 0, 0)
	_stock()
	if not _begin(c): return false
	for i in 90:
		await get_tree().physics_frame
		if not main.leash.flights.is_empty(): return true
	return false

func _arrive() -> void:
	for i in 650:
		if main.leash.flights.is_empty(): return
		await get_tree().physics_frame

func _unlock_charges() -> void:
	await _start(RunState.Mode.SLICE)
	check("SLICE: no controller, no unlock, target 30", main.leash == null and not RunState.leash.unlocked and main.pit.target_energy == 30)
	await _start()
	for i in 3:
		check("%d manual offerings: still locked" % i, not RunState.leash.unlocked)
		_offer()
	check("three Normal below 19: locked", RunState.ledger.deliveries == 3 and main.pit.energy == 9 and not RunState.leash.unlocked)
	_offer(CatRegistry.GHOST)
	check("threshold reached but tablet not chosen: locked", RunState.ledger.ready == 1 and not RunState.leash.unlocked)
	RunState.blessings.take(BlessingRegistry.get_blessing(BlessingRegistry.SCENT_OF_THE_OFFERED))
	check("chosen first blessing opens with one charge", RunState.leash.unlocked and RunState.leash.charges == 1 and RunState.leash.recharge_progress == 0)
	RunState.blessings.take(BlessingRegistry.get_blessing(BlessingRegistry.PURRING_SNARE))
	check("second blessing never resets inventory", RunState.leash.charges == 1)
	_offer()
	check("first post-unlock manual: half recharge", RunState.leash.charges == 1 and RunState.leash.recharge_progress == 1)
	var o := _offer()
	check("second manual restores, capped at two", RunState.leash.charges == 2 and RunState.leash.recharge_progress == 0)
	Events.offering_made.emit(o)
	check("duplicate completed event ignored", RunState.leash.charges == 2 and RunState.leash.recharge_progress == 0)
	for i in 3: _offer()
	check("overflow never banks progress", RunState.leash.charges == 2 and RunState.leash.recharge_progress == 0)
	RunState.leash.charges = 1
	_offer(CatRegistry.NORMAL, false)
	check("spectral offering never recharges", RunState.leash.charges == 1 and RunState.leash.recharge_progress == 0)
	check("invalid spend cannot make charges negative", not RunState.leash.spend(3) and RunState.leash.charges == 1)
	var before := RunState.leash.recharge_progress
	var loose := _cat()
	loose.capture()
	loose.attach_to(main.player.carry_anchor)
	loose.throw_from(Transform3D(Basis.IDENTITY, Vector3(30, 1, 0)), Vector3.RIGHT)
	await _ticks(3)
	check("failed throw/capture is not recharge", RunState.leash.recharge_progress == before)
	await _start()
	check("new run resets all inventory and tokens", not RunState.leash.unlocked and RunState.leash.charges == 0 and RunState.leash.cooldown == 0 and RunState.leash.recharge_progress == 0 and main.leash.flights.is_empty())

func _targets() -> void:
	_unlock()
	_stock()
	var c := _cat()
	main.player.global_position = Vector3(0, 0, 9)
	for s in c.State.values():
		c.state = s
		check("state %s eligibility" % c.State.keys()[s], (main.leash.target_reason(c) == "") == (s == c.State.TIRED))
	c.state = c.State.TIRED
	c._scored = true
	check("scored never eligible", main.leash.target_reason(c) != "")
	c._scored = false
	for id in [CatRegistry.NORMAL, CatRegistry.BLACK, CatRegistry.FAT, CatRegistry.GHOST, CatRegistry.GOLDEN, CatRegistry.ORANGE]:
		c.queue_free()
		await _ticks(1)
		c = _cat(id)
		main.player.global_position = c.global_position + Vector3(1, 0, 0)
		check("species %s permission" % id, (main.leash.target_reason(c) == "") == (id in [CatRegistry.NORMAL, CatRegistry.BLACK, CatRegistry.FAT, CatRegistry.GHOST]))
		if id == CatRegistry.GOLDEN or id == CatRegistry.ORANGE: continue
		var radius := RunState.leash.config.target_range(id)
		main.player.global_position = c.global_position + Vector3(radius + 0.05, 0, 0)
		check("%s range boundary" % id, main.leash.target_reason(c) == "Out of range")
		main.player.global_position = c.global_position + Vector3(radius - 0.05, 0, 0)
		check("%s inside range" % id, main.leash.target_reason(c) == "")
		check("%s cost" % id, RunState.leash.config.cost(id) == (2 if id in [CatRegistry.FAT, CatRegistry.GHOST] else 1))
		if id == CatRegistry.GHOST:
			var phase = c.abilities[0]
			phase._set_ethereal(true)
			check("ethereal Ghost rejected", main.leash.target_reason(c) == "Ghost is ethereal")
			phase._set_ethereal(false)
			RunState.leash.charges = 1
			check("Ghost requires two charges", main.leash.target_reason(c) == "Need 2 charges")
			RunState.leash.charges = 2
	c.queue_free()
	await _ticks(1)
	c = _cat()
	main.player.global_position = c.global_position + Vector3(1, 0, 0)
	World.add_obstacle(c.global_position + Vector3(0.5, 0, 0), 0.2)
	check("LOS blocks even SCENT-marked cat", main.leash.target_reason(c) == "Line is blocked")
	var unknown := CatDefinition.new()
	unknown.id = &"future_cat"
	c.definition = unknown
	check("unknown species defaults forbidden", main.leash.target_reason(c) == "Species unavailable")

func _windup_and_races() -> void:
	await _start()
	_unlock()
	var c := _cat()
	main.player.global_position = Vector3(1, 0, 10)
	_stock()
	RunState.blessings.take(BlessingRegistry.get_blessing(BlessingRegistry.PURRING_SNARE))
	check("binding starts on tired cat", _begin(c))
	check("SNARE does not remove shared windup", main.leash.windup_total > 0.35 and is_equal_approx(main.leash.windup_total, 0.35 + main.player.catch_windup_ms(c) / 1000.0))
	Input.action_release("spectral_leash")
	await _ticks(2)
	check("Q release cancels without spending", main.leash.target == null and RunState.leash.charges == 2)
	for why in ["damage", "dash", "catch"]:
		_stock()
		_begin(c)
		main.player.interaction_interrupted.emit(why)
		check("%s cancels binding" % why, main.leash.target == null and RunState.leash.charges == 2)
	_stock()
	_begin(c)
	c.state = c.State.FLEE
	await _ticks(2)
	check("no automatic replacement when TIRED ends", main.leash.target == null and main.leash.flights.is_empty() and RunState.leash.charges == 2)
	c.state = c.State.TIRED
	_stock()
	_begin(c)
	main.player.global_position += Vector3(8, 0, 0)
	await _ticks(2)
	check("distance loss cancels", main.leash.target == null and RunState.leash.charges == 2)
	# Motion, ordinary autoattack and a newly blocked line during a real windup.
	main.player.global_position = c.global_position + Vector3(1, 0, 0)
	_stock()
	_begin(c)
	var from: Vector3 = main.player.global_position
	Input.action_press("move_down")
	var attacker: Enemy = main.enemy_spawner.spawn(EnemyRegistry.get_enemy(EnemyRegistry.SHADOW_CREATURE), from + Vector3(0, 0, 1))
	attacker.set_physics_process(false)
	var swings := [0]
	var on_swing := func(_yaw: float, _target: Node3D) -> void: swings[0] += 1
	main.player.attack_started.connect(on_swing)
	await _ticks(6)
	Input.action_release("move_down")
	check("movement and autoattack remain active in windup", main.leash.target == c and main.player.global_position != from and swings[0] > 0)
	main.player.attack_started.disconnect(on_swing)
	main.enemy_spawner.clear()
	var blocked_at: Vector3 = (main.player.global_position + c.global_position) * 0.5
	var obstacles := World._grid.duplicate(true)
	World.add_obstacle(blocked_at, 0.25)
	await _ticks(2)
	check("LOS loss cancels without cost", main.leash.target == null and RunState.leash.charges == 2)
	World._grid = obstacles
	main.player.global_position = c.global_position + Vector3(1, 0, 0)
	_stock()
	_begin(c)
	c.capture()
	c.attach_to(main.player.carry_anchor)
	check("normal catch wins same tick; launch refused", not main.leash._launch() and c.ownership() == c.Ownership.PLAYER and RunState.leash.charges == 2)
	c.queue_free()
	await _ticks(2)
	c = _cat()
	_stock()
	main.player.global_position = c.global_position + Vector3(1, 0, 0)
	var demon: Enemy = main.enemy_spawner.spawn(EnemyRegistry.get_enemy(EnemyRegistry.TINY_DEMON), c.global_position)
	demon.set_physics_process(false)
	demon._view._show_tether(c.global_position, c.global_position, 0.5)
	check("vertical demon tether has a valid basis", demon._view._tether.global_transform.basis.determinant() > 0.0)
	var threats := CatThreats.of(get_tree())
	var doomed := _cat()
	threats._candidates = [doomed]
	threats._left = 1.0
	doomed.queue_free()
	await _ticks(2)
	check("thief skips deleted candidate before cache refresh", threats.claim_nearest(demon, c.global_position, 4.0, 3) == null)
	# Theft is normally exempt near the pit, so this race takes place farther out.
	c.global_position = Vector3(0, 0, 20)
	main.player.global_position = Vector3(1, 0, 20)
	demon.global_position = c.global_position
	threats._left = 0.0
	var claimed := threats.claim_nearest(demon, c.global_position, 4.0, 3)
	demon._goal_cat = c
	demon.goal = demon.Goal.LOOSE_CAT
	demon.state = demon.State.WINDUP
	demon._windup_kind = &"grab"
	check("demon claim is not ownership", claimed == c and c.ownership() == c.Ownership.FREE and _begin(c))
	check("Leash beats pending grab atomically", main.leash._launch() and c.ownership() == c.Ownership.LEASH and threats.claimant_of(c) == null and demon.goal_cat() == null)
	demon._release()
	check("grab cannot steal launched cat", not c.is_stolen() and not demon.is_holding())
	check("double launch/catch/throw cannot take LEASHED", not main.leash._launch() and not c.capture() and not c.attach_to(main.player.carry_anchor))
	main.leash.cancel_all()
	check("post-launch cancellation keeps spend and returns origin", RunState.leash.charges == 1 and c.ownership() == c.Ownership.FREE and c.global_position.distance_to(Vector3(0, 0, 20)) < 0.01)
	_stock()
	c.state = c.State.TIRED
	_begin(c)
	check("demon can win before launch", c.steal_by(demon, demon._carry_anchor))
	demon._held_cat = c
	await _ticks(2)
	check("STOLEN cancels without spending", main.leash.target == null and RunState.leash.charges == 2)
	demon._on_died()
	check("demon death frees cat without stuck STOLEN", c.is_tired() and c.holder == null and not demon.is_holding())
	var ghost := _cat(CatRegistry.GHOST, Vector3(0, 0, 12))
	main.player.global_position = Vector3(1, 0, 12)
	_stock()
	RunState.blessings.take(BlessingRegistry.get_blessing(BlessingRegistry.GHOST_WHISPERER))
	_begin(ghost)
	check("Whisperer does not hold Leash phase", not ghost.abilities[0].is_held())
	ghost.abilities[0]._set_ethereal(true)
	await _ticks(2)
	check("phase change cancels without cost", main.leash.target == null and RunState.leash.charges == 2)
	ghost.queue_free()
	c.queue_free()
	await _ticks(2)
	c = _cat()
	main.player.global_position = Vector3(1, 0, 10)
	_stock()
	_begin(c)
	c.queue_free()
	await _ticks(2)
	check("deletion during preparation clears reference", main.leash.target == null and RunState.leash.charges == 2)

func _global_flights() -> void:
	for distance in [5.0, 20.0, 40.0, 40.5]:
		await _start()
		var c := _cat(CatRegistry.NORMAL, Vector3(0, 0, distance))
		var identity := c.get_instance_id()
		var energy: int = main.pit.energy
		check("global launch %.1fm" % distance, await _launch(c))
		var f: Dictionary = main.leash.flights[0]
		check("duration scales at 12m/s %.1fm" % distance, is_equal_approx(f["duration"], 0.25 + distance / 12.0))
		check("no teleport/premature score %.1fm" % distance, c.get_instance_id() == identity and c.global_position.z > 2.0 and main.pit.energy == energy + 23)
		var serial: int = c.serial
		var token: Dictionary = f["token"].duplicate()
		check("premature pit call refused %.1fm" % distance, not main.pit.accept_spectral_delivery(c, token))
		await _ticks(4)
		check("real motion retains identity %.1fm" % distance, is_instance_valid(c) and c.get_instance_id() == identity and c.global_position.z < distance and c.global_position.z > 0.0)
		await _arrive()
		check("single global sacrifice %.1fm" % distance, main.leash.flights.is_empty() and made[-1]["id"] == serial and made[-1]["manual"] == false and made[-1]["source"] == &"spectral_leash" and main.pit.energy == energy + 26)
		check("manual count unchanged %.1fm" % distance, RunState.ledger.deliveries == 3 and RunState.ledger.offerings == 4)
	await _start()
	var fat := _cat(CatRegistry.FAT, Vector3(0, 0, 40))
	check("Fat launch uses two charges", await _launch(fat) and RunState.leash.charges == 0)
	check("Fat 40m duration is over five seconds", is_equal_approx(main.leash.flights[0]["duration"], 5.25))
	var scale_before: Vector3 = fat.presentation().scale
	await _ticks(3)
	check("Fat preserves presentation scale", fat.presentation().scale == scale_before)
	main.leash.cancel_all()
	check("Fat cancellation restores collisions at launch, no refund", fat.collision_layer != 0 and RunState.leash.charges == 0 and fat.global_position.z > 39.0)
	await _start()
	var ghost := _cat(CatRegistry.GHOST, Vector3(0, 0, 20))
	check("solid Ghost launches", await _launch(ghost))
	await _arrive()
	check("Ghost effect and one offering preserved", made[-1]["species"] == CatRegistry.GHOST and made[-1]["effect"] == &"wild_magic" and RunState.ledger.offerings == 4)

func _ritual_and_blessings() -> void:
	await _start()
	_unlock()
	var c := _cat(CatRegistry.BLACK, Vector3(0, 0, 20))
	await _launch(c)
	var token: Dictionary = main.leash.flights[0]["token"].duplicate()
	c.global_position = main.pit.global_position + Vector3.UP * 0.4
	var energy: int = main.pit.energy
	var luck := RunState.value(RunState.LUCK)
	var count := made.size()
	main.pit.set_accepting(false)
	check("closed pit refuses before consume/effect/ledger", not main.pit.accept_spectral_delivery(c, token) and not c.has_scored() and main.pit.energy == energy and made.size() == count and RunState.value(RunState.LUCK) == luck)
	main.pit.set_accepting(true)
	check("open pit accepts same valid arrival once", main.pit.accept_spectral_delivery(c, token))
	check("repeat arrival refused without second effect", not main.pit.accept_spectral_delivery(c, token) and main.pit.energy == energy + 9 and made.size() == count + 1 and is_equal_approx(RunState.value(RunState.LUCK), luck + 0.1))
	main.leash.cancel_all()
	var deliveries := RunState.ledger.deliveries
	var total := RunState.ledger.offerings
	check("Ledger serial duplicate refused", RunState.ledger.record(made[-1])["duplicate"] and RunState.ledger.deliveries == deliveries and RunState.ledger.offerings == total)
	var duplicate_cat := _cat(CatRegistry.BLACK)
	duplicate_cat.serial = made[-1]["id"]
	var luck_before := RunState.value(RunState.LUCK)
	check("different node, same serial refused before effects/consume/energy", not main.pit._swallow(duplicate_cat) and not duplicate_cat.has_scored() and main.pit.energy == energy + 9 and RunState.ledger.offerings == total and RunState.value(RunState.LUCK) == luck_before)
	# Mixed-source ledger edge cases independently of the pit, using unique fixture IDs.
	RunState.blessings.take(BlessingRegistry.get_blessing(BlessingRegistry.THE_PIT_REMEMBERS))
	var ledger := RitualLedger.new(false, 155)
	for i in 5:
		var result := ledger.record({"id": i, "manual": false, "effect": &"fortune_favours", "after": i + 1})
		check("zero-manual echo only fifth #%d" % (i + 1), (result["echo"] != &"") == (i == 4))
	check("zero manual, five total, one echo", ledger.deliveries == 0 and ledger.offerings == 5 and ledger.echoes == 1)
	ledger = RitualLedger.new(false, 155)
	for i in 7:
		ledger.record({"id": i, "manual": i < 5, "effect": &"fortune_favours", "after": i + 1})
	check("manual 5 → leash → leash never repeats echo", ledger.deliveries == 5 and ledger.offerings == 7 and ledger.echoes == 1)
	var charges := RunState.leash.charges
	var recharge := RunState.leash.recharge_progress
	main.pit._echo(&"fortune_favours")
	check("echo has no energy/offering/recharge", main.pit.energy == energy + 9 and made.size() == count + 1 and RunState.leash.charges == charges and RunState.leash.recharge_progress == recharge)
	ledger = RitualLedger.new(false, 155)
	for i in 3: ledger.record({"id": i, "manual": true, "effect": &"", "after": 3 * (i + 1)})
	ledger.record({"id": 3, "manual": false, "effect": &"", "after": 125})
	check("multiple thresholds retained, max one grant", ledger.crossed == [19, 52, 86, 121] and ledger.granted == 1 and ledger.owed == 3)
	ledger.record({"id": 4, "manual": false, "effect": &"", "after": 128})
	check("owed drains on next spectral offering", ledger.granted == 2 and ledger.owed == 2)
	ledger.record({"id": 5, "manual": false, "effect": &"", "after": 155})
	check("completion cancels owed, no extra blessing", ledger.closed and ledger.granted == 2 and ledger.owed == 0 and ledger.ready == 0)
	await _start()
	_unlock()
	for id in [BlessingRegistry.HEAVY_DEVOTION, BlessingRegistry.CONSECRATED_GROUND, BlessingRegistry.PURRING_SNARE,
		BlessingRegistry.GHOST_WHISPERER, BlessingRegistry.SALT_CIRCLE, BlessingRegistry.WARDING_BELL, BlessingRegistry.THE_PIT_REMEMBERS]:
		RunState.blessings.take(BlessingRegistry.get_blessing(id))
	var e: Enemy = main.enemy_spawner.spawn(EnemyRegistry.get_enemy(EnemyRegistry.SHADOW_CREATURE), Vector3(4, 0, 0))
	e.set_physics_process(false)
	var fat := _cat(CatRegistry.FAT, Vector3(0, 0, 20))
	var max_hp := RunState.value(RunState.MAX_HP)
	await _launch(fat)
	await _arrive()
	check("Fat spectral offering: ordinary max HP once", RunState.value(RunState.MAX_HP) == max_hp + 1)
	check("HEAVY and CONSECRATED fire once on spectral offering", e.is_stunned() and e.is_slowed() and main.blessing_effects.uses.get(BlessingRegistry.HEAVY_DEVOTION, 0) == 1 and main.blessing_effects.uses.get(BlessingRegistry.CONSECRATED_GROUND, 0) == 1)
	check("SALT/BELL rules unchanged", BlessingRules.SALT_RADIUS_M == [0.0, 8.0, 10.0] and BlessingRules.BELL_HOLD_S == 6.0)
	await _start()
	_unlock()
	c = _cat(CatRegistry.NORMAL, Vector3(0, 0, 20))
	await _launch(c)
	main.pit.add_energy(155 - 3 - main.pit.energy)
	var before_count := made.size()
	await _arrive()
	check("final offering completely recorded before completion", main.pit.energy == 155 and made.size() == before_count + 1 and made[-1]["after"] == 155 and RunState.ledger.offerings == 4 and RunState.ledger.closed and main.flow.state_name() == "RITUAL_COMPLETE")
	check("no post-completion offering", not main.pit._swallow(_cat()) and made.size() == before_count + 1)

func _pause_lifecycle() -> void:
	await _start()
	var c := _cat(CatRegistry.NORMAL, Vector3(0, 0, 20))
	await _launch(c)
	var at := c.global_position
	var elapsed: float = main.leash.flights[0]["elapsed"]
	var cd := RunState.leash.cooldown
	Pause.request(&"test")
	await get_tree().create_timer(0.1, true, false, true).timeout
	check("pause freezes flight/cooldown/VFX game clock", c.global_position == at and main.leash.flights[0]["elapsed"] == elapsed and RunState.leash.cooldown == cd)
	Pause.release(&"test")
	await _ticks(3)
	check("resume continues existing flight", c.global_position != at)
	main.leash.cancel_all()
	c.state = c.State.TIRED
	_stock()
	_begin(c)
	Pause.request(&"level_up")
	check("modal cancels preparation without cost", main.leash.target == null and RunState.leash.charges == 2)
	Pause.request(&"ritual_blessing")
	Pause.release(&"level_up")
	await get_tree().create_timer(0.05, true, false, true).timeout
	Pause.release(&"ritual_blessing")
	await _ticks(45)
	check("held Q never completes old binding after modal handoff", main.leash.flights.is_empty() and RunState.leash.charges == 2)
	Input.action_release("spectral_leash")
	await _ticks(2)
	check("fresh Q works after modal", _begin(c))
	main.leash.cancel_binding()
	await _launch(c)
	elapsed = main.leash.flights[0]["elapsed"]
	HitStop.request(100)
	await _ticks(3)
	check("HitStop slows physics-driven flight", main.leash.flights[0]["elapsed"] - elapsed < 0.025)
	HitStop.reset()
	main.player.interaction_interrupted.emit("damage")
	check("ordinary damage does not cancel launched flight", main.leash.flights.size() == 1)
	var saved_token: Dictionary = main.leash.flights[0]["token"].duplicate()
	main.leash.flights[0]["token"]["nonce"] = -99
	await _ticks(2)
	check("invalid token cancels without stranded LEASHED", main.leash.flights.is_empty() and c.ownership() == c.Ownership.FREE and not main.pit.accept_spectral_delivery(c, saved_token))
	for phase in ["DEFEAT", "RITUAL_COMPLETE", "BOSS_SUMMON", "VICTORY"]:
		await _start()
		c = _cat(CatRegistry.NORMAL, Vector3(0, 0, 20))
		await _launch(c)
		var energy: int = main.pit.energy
		var before := made.size()
		Events.level_state_changed.emit(phase)
		check("%s cancels flight without result" % phase, main.leash.flights.is_empty() and c.ownership() == c.Ownership.FREE and c.global_position.z > 19 and main.pit.energy == energy and made.size() == before)
	await _start()
	c = _cat(CatRegistry.NORMAL, Vector3(0, 0, 20))
	await _launch(c)
	main.player.health._invuln_left = 0
	main.player.health.apply_damage(1000, null)
	check("player death cancels, spent charge stays spent", main.leash.flights.is_empty() and c.ownership() == c.Ownership.FREE and RunState.leash.charges == 1)
	await _start()
	c = _cat(CatRegistry.NORMAL, Vector3(0, 0, 20))
	await _launch(c)
	c.queue_free()
	await _ticks(2)
	check("cat deletion clears all flight references", main.leash.flights.is_empty())
	await _start()
	c = _cat(CatRegistry.NORMAL, Vector3(0, 0, 20))
	await _launch(c)
	main.pit.queue_free()
	await _ticks(2)
	check("pit deletion returns cat without result", main.leash.flights.is_empty() and c.ownership() == c.Ownership.FREE)
	await _start()
	c = _cat(CatRegistry.NORMAL, Vector3(0, 0, 20))
	await _launch(c)
	saved_token = main.leash.flights[0]["token"].duplicate()
	RunState.begin_run(RunState.Mode.RUN, 515)
	check("run reset aborts old flight and inventory", main.leash.flights.is_empty() and c.ownership() == c.Ownership.FREE and not RunState.leash.unlocked and RunState.leash.charges == 0 and not main.pit.accept_spectral_delivery(c, saved_token))
	main.leash.cancel_all()
	main.leash.cancel_all()
	check("repeated cancellation idempotent", main.leash.flights.is_empty())

func _determinism_and_stress() -> void:
	var snapshots := []
	for repeat in 2:
		await _start()
		_unlock()
		_stock()
		var c := _cat(CatRegistry.NORMAL, Vector3(0, 0, 20))
		var other := _cat(CatRegistry.NORMAL, Vector3(0, 0, 20))
		main.player.global_position = Vector3(0, 0, 19)
		var selected: Node3D = main.leash.select_target(Vector2.INF, Vector3.BACK)
		check("stable serial tie repeat %d" % repeat, selected == c and c.serial < other.serial)
		var rng := RunState.rng(RunState.STREAM_CATS_SPAWN)
		var rng_state := rng.state
		main.leash._binding_view.draw_binding(c.global_position, 0.5, true)
		main.leash._binding_view.draw_flight(c.global_position, main.pit.global_position, 0.2)
		check("VFX consumes no cat spawn RNG", rng.state == rng_state)
		await _launch(c)
		await _arrive()
		snapshots.append([made[-1]["species"], made[-1]["energy"], main.pit.energy, RunState.ledger.deliveries, RunState.ledger.offerings, RunState.leash.charges])
	check("identical seed/actions repeat result", snapshots[0] == snapshots[1])
	await _start()
	_unlock()
	_stock()
	var start_nodes := get_tree().get_node_count()
	var resource_count := Resources.stats()
	var c := _cat(CatRegistry.NORMAL, Vector3(0, 0, 20))
	for i in 200:
		c.state = c.State.TIRED
		var token := {"run": RunState.run_number, "serial": c.serial, "nonce": i + 1000}
		if c.reserve_leash(token): main.leash._start_flight(c, token)
		main.leash.cancel_all()
	await _ticks(3)
	check("200 starts/cancels: bounded nodes/resources", get_tree().get_node_count() <= start_nodes + 45 and Resources.stats() == resource_count and main.leash.flights.is_empty())
	check("all pooled flight VFX hidden", main.leash._views.slice(1).all(func(v: Node3D) -> bool: return not v.visible))
	# Same-scene reset and real scene destruction both release cached references/signals.
	var baseline_connections := Events.offering_made.get_connections().size()
	for repeat in 3:
		await _start()
		c = _cat(CatRegistry.NORMAL, Vector3(0, 0, 20))
		await _launch(c)
		check("restart iteration %d fresh inventory before fixture unlock" % repeat, RunState.leash.launches == 1 and main.leash.flights.size() == 1)
	check("restarts do not accumulate offering listeners", Events.offering_made.get_connections().size() == baseline_connections)
	main.leash.cancel_all()
	await _start()
	_unlock()
	_stock()
	await _ticks(2)
	for i in 4:
		c = _cat(CatRegistry.NORMAL, Vector3(i * 0.2, 0, 20))
		var token := {"run": RunState.run_number, "serial": c.serial, "nonce": i + 2000}
		c.reserve_leash(token)
		main.leash._start_flight(c, token)
		main.leash.flights[-1]["duration"] = 0.5
	check("harness has four, gameplay still refuses fifth", main.leash.flights.size() == 4 and main.leash.target_reason(_cat()) != "")
	var total := RunState.ledger.offerings
	await _arrive()
	check("four same-tick arrivals each score once", RunState.ledger.offerings == total + 4 and main.leash.flights.is_empty())
	await _start()
	_unlock()
	_stock()
	for i in 4:
		c = _cat(CatRegistry.NORMAL, Vector3(i * 0.2, 0, 20))
		var token := {"run": RunState.run_number, "serial": c.serial, "nonce": i + 3000}
		c.reserve_leash(token)
		main.leash._start_flight(c, token)
		main.leash.flights[-1]["duration"] = 0.5
	main.pit.add_energy(155 - 6 - main.pit.energy)
	_offer() # manual while the four deliveries are in flight
	total = RunState.ledger.offerings
	await _arrive()
	check("completion during concurrent arrival scores only first", main.pit.energy == 155 and RunState.ledger.offerings == total + 1 and main.leash.flights.is_empty())
	check("remaining concurrent cats free, no stranded ownership", get_tree().get_nodes_in_group("cats").all(func(cat: Node3D) -> bool: return cat.ownership() != cat.Ownership.LEASH))
