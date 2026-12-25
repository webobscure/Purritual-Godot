extends Node3D
## D16-A: optional real playable scene, deterministic map and deliberate choice.
## Fixtures move the real character/cats and advance the ordinary spawner tick;
## the controller is never told to commit an option, mark a target or score it.
const MAIN := preload("res://scenes/world/ritual_clearing.tscn")
const TRIAL := preload("res://scenes/dev/ritual_route_trial.tscn")
const CAT := preload("res://scenes/entities/cat.tscn")

var checks := 0
var failures := 0
var main: Node3D
var player: CharacterBody3D
var routes: RitualRoutes
var spawner: Node
var offerings: Array[Dictionary] = []
var spawn_events: Array[int] = []

func check(title: String, ok: bool, detail := "") -> void:
	checks += 1
	if not ok:
		failures += 1
	print("  [%s] %s%s" % ["PASS" if ok else "FAIL", title, "   " + detail if detail else ""])

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()

func _run() -> void:
	print("=== FORKED OMENS (D16-A TRIAL) ===")
	get_window().size = Vector2i(1280, 720)
	Events.offering_made.connect(func(o: Dictionary) -> void: offerings.append(o.duplicate(true)))
	Events.cat_spawned.connect(func(c: Node3D) -> void: spawn_events.append(c.get_instance_id()))
	# Separate launch smoke for the real entry scene, including release-mode
	# exports which omit scenes/dev. The ordinary suite runs without this flag.
	if OS.get_cmdline_user_args().has("--route-trial"):
		await _cli_trial()
		return
	_pure()
	await _start(TRIAL, RunState.Mode.RUN, 42)
	if routes != null:
		await _choice_and_scoring()
	await _start(TRIAL, RunState.Mode.RUN, 83)
	if routes != null:
		await _interrupted_run()
	await _start(MAIN, RunState.Mode.RUN, 83)
	check("normal F5 RUN now uses expanded seeded world and optional omen gates", World.layout.seed == RunState.run_seed
		and World.layout.route_variant and World.layout.expanded_run and World.layout.world_radius == WorldLayout.EXPANDED_RADIUS
		and routes != null and routes.selection == -1 and RitualRoutePlan.options(World.layout).size() == 2)
	if routes != null:
		var offer: Dictionary = routes.options[0]
		check("normal expanded RUN accepts one actual valid optional reservation", spawner.reserve_omen(CatRegistry.get_species(offer["species"]),
			offer["zone"], offer["candidates"], RitualRoutes.TICKET) and spawner.has_reserved_omen(RitualRoutes.TICKET))
		spawner.cancel_omen(RitualRoutes.TICKET)
	else:
		check("normal expanded RUN accepts one actual valid optional reservation", false)
	await _start(TRIAL, RunState.Mode.SLICE, 83)
	check("SLICE remains untouched even if the experimental scene is opened", World.layout.seed == WorldLayout.DEFAULT_SEED
		and not World.layout.route_variant and routes == null and main.pit.target_energy == Balance.RITUAL_TARGET
		and spawner.max_alive == Balance.CAT_MAX_ALIVE)
	await _dispose()
	print("checks: %d    failures: %d\nRESULT: %s" % [checks, failures, "ALL PASS" if failures == 0 else "FAILURES PRESENT"])
	TestExit.quit(get_tree(), 0 if failures == 0 else 1)

func _cli_trial() -> void:
	check("explicit command-line route trial does not enable developer mode", not DevMode.enabled())
	var seed_value: int = RunState.requested_seed
	check("command-line replay seed was accepted before starting real scene", seed_value == 42)
	await _start(MAIN, RunState.Mode.RUN, seed_value)
	check("normal entry scene opts into original 41m RUN trial with launch flag", World.layout.route_variant and not World.layout.expanded_run and World.layout.world_radius == WorldLayout.LEGACY_RADIUS and World.layout.seed == seed_value
		and routes != null and routes.visible and routes.selection == -1 and routes.options.size() == 2)
	await _start(MAIN, RunState.Mode.SLICE, seed_value)
	check("the same flag never enables the trial in real SLICE", World.layout.seed == WorldLayout.DEFAULT_SEED and not World.layout.route_variant
		and routes == null and spawner.max_alive == Balance.CAT_MAX_ALIVE)
	await _dispose()
	print("checks: %d    failures: %d\nRESULT: %s" % [checks, failures, "ALL PASS" if failures == 0 else "FAILURES PRESENT"])
	TestExit.quit(get_tree(), 0 if failures == 0 else 1)

func _plan_hash(plan: Array[Dictionary]) -> int:
	var parts := PackedStringArray()
	for e in plan:
		var t: Transform3D = e["xform"]
		parts.append("%s %.3f %.3f %.3f %.3f" % [e["key"], t.origin.x, t.origin.z, t.basis.x.x, t.basis.x.z])
	return hash("|".join(parts))

func _pure() -> void:
	var base := WorldLayout.new(42)
	check("default layout is unchanged and has no fork", not base.route_variant and RitualRoutePlan.options(base).is_empty()
		and (base.zone(WorldLayout.FOREST)["centre"] as Vector2).is_equal_approx(Vector2(0, -26)))
	var a := WorldLayout.new(42, true)
	var b := WorldLayout.new(42, true)
	var c := WorldLayout.new(83, true)
	check("one trial seed replays orientation, zones, paths and exact offers", a.zones == b.zones and a.paths == b.paths
		and RitualRoutePlan.options(a) == RitualRoutePlan.options(b))
	check("one trial seed replays matching real decoration plan", _plan_hash(WorldBuilder.plan(a)) == _plan_hash(WorldBuilder.plan(b)))
	check("another seed changes geography or route combination", a.paths != c.paths and _plan_hash(WorldBuilder.plan(a)) != _plan_hash(WorldBuilder.plan(c)))
	RunState.begin_run(RunState.Mode.RUN, 444)
	var spawn_rng := RunState.rng(RunState.STREAM_CATS_SPAWN)
	var point_rng := RunState.rng(RunState.STREAM_CATS_SPAWN_POINT)
	var waves_rng := RunState.rng(RunState.STREAM_WAVES)
	var rewards_rng := RunState.rng(RunState.STREAM_SACRIFICE_EFFECTS)
	var states := [spawn_rng.state, point_rng.state, waves_rng.state, rewards_rng.state]
	RitualRoutePlan.options(WorldLayout.new(444, true))
	check("route and world plans do not consume existing cat, spawn-point, wave or reward streams",
		states == [spawn_rng.state, point_rng.state, waves_rng.state, rewards_rng.state])
	var combinations := {}
	var orientations := {}
	var good_routes := true
	var clear_layouts := true
	var free_offers := true
	var real_zones := true
	var min_obstacles := 100000
	var smallest_diff := INF
	# Different real seeds, not merely a selected golden example. The exact
	# planned collider circles are the same ones the scene builds/registers.
	for seed_value in [0,1,2,3,7,19,42,83,515,777,821,1234,2026,9999,1234567,2147483647]:
		var l := WorldLayout.new(seed_value, true)
		var pair := RitualRoutePlan.options(l)
		var near: Dictionary = pair[0]
		var far: Dictionary = pair[1]
		var near_anchor: Vector3 = near["anchor"]
		var far_anchor: Vector3 = far["anchor"]
		var diff := far_anchor.length() - near_anchor.length()
		smallest_diff = minf(smallest_diff, diff)
		combinations[[near["zone"],near["species"],far["zone"],far["species"]]] = true
		orientations[[l.route_rotation,l.route_mirrored]] = true
		good_routes = good_routes and near["zone"] in RitualRoutePlan.NEAR_ZONES and far["zone"] in RitualRoutePlan.FAR_ZONES \
			and near["species"] in [CatRegistry.FAT,CatRegistry.NORMAL] \
			and far["species"] in [CatRegistry.BLACK,CatRegistry.GHOST] and diff >= 3.0 \
			and not CatRegistry.get_species(near["species"]).unique and not CatRegistry.get_species(far["species"]).unique \
			and CatRegistry.get_species(near["species"]).implemented and CatRegistry.get_species(far["species"]).implemented \
			and near["base_energy"] < far["base_energy"] and l.zone_at(near_anchor) == near["zone"] and l.zone_at(far_anchor) == far["zone"] \
			and l.clearing_radius == 14.0 and l.world_radius == 41.0
		for z in l.zones:
			real_zones = real_zones and l.zone_at_xz(z["centre"]) == z["id"]
		var plan := WorldBuilder.plan(l)
		var circles: Array[Vector3] = []
		var clear := true
		for e in plan:
			if e["zone"] == &"edge": continue
			for col: Vector3 in e["colliders"]:
				var flat := Vector2(col.x,col.y)
				clear = clear and flat.length() - col.z >= l.clearing_radius + WorldBuilder.CLEARING_APRON - 0.01 \
					and flat.length() + col.z <= l.world_radius + 0.01 \
					and l.path_distance_xz(flat) >= l.path_width * 0.5 + col.z + 0.49
				for other in circles:
					# Previous pieces cannot overlap, including offset collision shapes.
					clear = clear and Vector2(other.x,other.y).distance_to(flat) >= other.z + col.z - 0.01
			# The parts of one piece can overlap. Add only after all of them checked.
			circles.append_array(e["colliders"])
		min_obstacles = mini(min_obstacles,circles.size())
		for offer in pair:
			var gate: Vector3 = offer["gate"]
			var points: PackedVector3Array = offer["candidates"]
			var viable := 0
			for at in points:
				var free: bool = l.zone_at(at) == offer["zone"] and l.is_inside(at,2.0) \
					and at.length() >= Balance.run_cat_min_pit_distance() \
					and at.distance_to(gate) >= Balance.run_cat_min_player_distance() \
					and at.distance_to(gate) <= Balance.cat_spawn_max_player_distance()
				for col in circles:
					if Vector2(col.x-at.x,col.y-at.z).length() < col.z + 0.7:
						free = false
						break
				if free: viable += 1
			if viable == 0:
				print("  NO VALID CANDIDATE seed %d %s, %d samples" % [seed_value, offer["id"], points.size()])
			free_offers = free_offers and viable > 0 and gate.length() < l.clearing_radius - 1.4
		if not clear:
			print("  TRIAL CLEARANCE FAIL seed %d" % seed_value)
		clear_layouts = clear_layouts and clear
	check("16 seeds always offer two original near/long routes, distinct real cat skill/reward/energy tradeoffs", good_routes,
		"smallest far-vs-near distance %.1fm, %d option combinations" % [smallest_diff,combinations.size()])
	check("16 seeds genuinely vary orientation and option combinations, all real biome centres remain in their districts",
		orientations.size() >= 6 and combinations.size() >= 4 and real_zones, "%d orientations" % orientations.size())
	check("16 trial worlds protect whole paths including body clearance and actual collider spacing, hub and edge", clear_layouts,
		"min solid circles %d" % min_obstacles)
	check("every offered branch has an actual free spawn inside its own zone and ordinary player-distance band", free_offers)

func _ticks(n: int) -> void:
	for i in n: await get_tree().physics_frame

func _frames(n: int) -> void:
	for i in n: await get_tree().process_frame

func _dispose() -> void:
	for action in ["move_left", "move_right", "move_up", "move_down", "interact", "spectral_leash"]:
		Input.action_release(action)
	Pause.clear_all()
	HitStop.reset()
	if is_instance_valid(main):
		if is_instance_valid(main.flow.boss): main.flow.boss.queue_free()
		main.enemy_spawner.clear()
		main.queue_free()
		while is_instance_valid(main): await _ticks(1)
	for cat in get_tree().get_nodes_in_group("cats"):
		cat.queue_free()
	await _ticks(2)

func _start(scene: PackedScene, mode: RunState.Mode, seed: int) -> void:
	await _dispose()
	RunState.requested_mode = mode
	RunState.requested_seed = seed
	main = scene.instantiate()
	main.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(main)
	for i in 180:
		if main.flow.state_name() == "HUNT": break
		await _ticks(1)
	check("real level entered HUNT (%s, seed %d)" % [scene.resource_path,seed],main.flow.state_name() == "HUNT")
	player = main.player
	player.auto_attack = false
	player.health.grant_invulnerability(1e12)
	main.waves.active = false
	main.enemy_spawner.clear()
	spawner = main.spawner
	routes = main.get_node_or_null("World/ForkedOmens") as RitualRoutes
	offerings.clear()
	spawn_events.clear()

func _place(at: Vector3) -> void:
	player.global_position = at
	player.velocity = Vector3.ZERO
	player._knockback = Vector3.ZERO

func _ids() -> Array[int]:
	var ids: Array[int] = []
	for cat in get_tree().get_nodes_in_group("cats"):
		ids.append(cat.get_instance_id())
	ids.sort()
	return ids

func _choice_and_scoring() -> void:
	check("explicit trial scene used run seed; two retained markers in original clearing", World.layout.seed == RunState.run_seed
		and World.layout.route_variant and routes.options.size() == 2 and routes.visible and routes.selection == -1)
	var builder := main.get_node("World")
	var shapes := 0
	for body in builder.find_children("Solids_*", "StaticBody3D", false, false):
		shapes += body.get_child_count()
	check("trial steering and physical collision map contain the same actual circles", shapes == World.obstacle_count() and shapes > 100)
	var opt: Dictionary = routes.options[0]
	var gate: Vector3 = opt["gate"]
	var other_gate: Vector3 = routes.options[1]["gate"]
	check("both actual gates are walkable and have no collision of their own", World.is_free(gate, 1.4) and World.is_free(other_gate, 1.4)
		and routes.find_children("*", "CollisionObject3D", true, false).is_empty())
	var stats := RunState.stats.snapshot()
	var initial_ids := _ids()
	var initial_count := initial_ids.size()
	spawner._timer = spawner.interval_ms
	# Sprint straight across the seal. Input and real movement must not commit.
	_place(gate + Vector3(-2.2,0,0))
	Input.action_press("move_right")
	await _ticks(55)
	Input.action_release("move_right")
	check("crossing seal on a normal sprint never commits", routes.selection == -1 and routes.route_state == RitualRoutes.AVAILABLE)
	_place(gate)
	await _ticks(15)
	check("deliberate stand starts a partial visible hold, not an instant route", routes.selection == -1
		and routes.hold_index == 0 and routes.hold_left > 0.0 and routes.hold_left < RitualRoutes.HOLD_S)
	var before: float = routes.hold_left
	Pause.request(&"route_qa")
	await _ticks(25)
	check("pause holds choice clock, cannot finish while paused", is_equal_approx(routes.hold_left,before) and routes.selection == -1)
	Pause.release(&"route_qa")
	_place(gate + Vector3(3,0,0))
	await _ticks(2)
	check("leaving the seal aborts a partial hold", routes.hold_index == -1 and is_zero_approx(routes.hold_left) and routes.selection == -1)
	# A cat can be removed while its real catch windup still owns control.
	# The route gate must defer to the timer, not a possibly freed target.
	_place(gate)
	var interrupted: Node3D = CAT.instantiate()
	interrupted.definition = CatRegistry.get_species(CatRegistry.NORMAL)
	main.add_child(interrupted)
	interrupted.global_position = gate + Vector3(0.25,0,0)
	interrupted.state = interrupted.State.TIRED
	interrupted._tired_ms = 1e5
	interrupted.set_physics_process(false)
	player._try_catch()
	check("actual catch windup blocks the seal even before capture", player._catch_windup > 0.0
		and player.catch_target() == interrupted and not routes._can_hold())
	interrupted.queue_free()
	await _frames(1)
	await _ticks(1)
	check("removed catch target does not release its pending windup into choice hold",
		not is_instance_valid(interrupted) and player._catch_windup > 0.0 and routes.hold_index == -1 and not routes._can_hold())
	_place(gate + Vector3(3,0,0))
	for i in 45:
		if player._catch_windup <= 0.0: break
		await _ticks(1)
	check("interrupted catch resolves normally, still no route chosen", player._catch_windup <= 0.0
		and not player.is_carrying() and routes.selection == -1)
	# Real captured cat prerequisite: carrying is a hard selection lock.
	_place(gate + Vector3(2.4,0,0))
	var c: Node3D = CAT.instantiate()
	c.definition = CatRegistry.get_species(CatRegistry.NORMAL)
	main.add_child(c)
	c.global_position = player.global_position + Vector3(0.65,0,0)
	c.state = c.State.TIRED
	c._tired_ms = 1e5
	c.set_physics_process(false)
	await _ticks(2)
	player._try_catch()
	for i in 120:
		if player.is_carrying(): break
		await _ticks(1)
	check("real ordinary catch established carry prerequisite", player.is_carrying() and c.get_parent() == player.carry_anchor)
	_place(gate)
	await _ticks(50)
	check("even a full hold while carrying cannot choose a route", player.is_carrying() and routes.selection == -1 and routes.hold_index == -1)
	_place(gate + Vector3(3,0,0))
	player.model_root.rotation = Vector3(0,PI,0)
	if player.is_carrying(): player._throw_cat()
	c.queue_free()
	await _ticks(2)
	# Give the choice a whole existing interval: acceptance must not spawn a cat
	# or alter/restart that clock before the scheduled tick actually arrives.
	spawner._timer = spawner.interval_ms
	initial_ids = _ids()
	initial_count = initial_ids.size()
	var spawn_before := spawn_events.size()
	_place(gate)
	for i in 55:
		if routes.selection >= 0: break
		await _ticks(1)
	check("standing still empty-handed for the complete hold commits one near omen", routes.selection == 0
		and routes.route_state == RitualRoutes.RESERVED and spawner.has_reserved_omen(RitualRoutes.TICKET))
	check("accepted choice creates no cat, award, buff, HP or timer reset", _ids() == initial_ids and spawn_events.size() == spawn_before
		and main.pit.energy == 0 and RunState.ledger.offerings == 0 and RunState.stats.snapshot() == stats
		and spawner._timer < spawner.interval_ms and spawner._timer > 0.0)
	_place(other_gate)
	await _ticks(50)
	check("second physical seal cannot switch or reserve a second option", routes.selection == 0 and routes.route_state == RitualRoutes.RESERVED
		and spawner.has_reserved_omen(RitualRoutes.TICKET))
	# Temporarily too far away from all chosen candidates. The normal spawn
	# tick still runs; this is one ordinary cat, not a lost or premature omen.
	_place(-gate.normalized() * 32.0)
	spawner._timer = 0.0
	var before_count: int = spawner.alive_count()
	Pause.request(&"route_spawn_qa")
	await _ticks(15)
	check("reserved choice cannot spawn in a paused tree", spawner.alive_count() == before_count and routes.route_state == RitualRoutes.RESERVED)
	Pause.release(&"route_spawn_qa")
	await _ticks(2)
	check("outside destination band, a regular spawn proceeds and the reservation waits", spawner.alive_count() == before_count + 1
		and routes.route_state == RitualRoutes.RESERVED and spawner.has_reserved_omen(RitualRoutes.TICKET))
	# Real population-cap fixture, preserving all other cats. Full cap means the
	# reservation stays pending; opening one actual slot lets the timer consume it.
	var filler: Array[Node3D] = []
	while spawner.alive_count() < spawner.max_alive:
		filler.append(spawner.spawn_one(CatRegistry.get_species(CatRegistry.NORMAL)))
	var cap_ids := _ids()
	_place(gate)
	spawner._timer = 0.0
	await _ticks(2)
	check("full existing population cap cannot create an eleventh-plus-one omen cat", _ids() == cap_ids
		and spawner.alive_count() == spawner.max_alive and routes.route_state == RitualRoutes.RESERVED)
	if not filler.is_empty(): filler[-1].queue_free()
	else: get_tree().get_nodes_in_group("cats")[-1].queue_free()
	await _frames(2)
	var remaining_ids := _ids()
	var before_spawns := spawn_events.size()
	spawner._timer = 0.0
	for i in 8:
		if routes.route_state == RitualRoutes.TRACKING: break
		await _ticks(1)
	var target := routes.target_cat
	check("opening one real ordinary timed slot spawns exactly the chosen cat", is_instance_valid(target)
		and routes.route_state == RitualRoutes.TRACKING and not spawner.has_reserved_omen(RitualRoutes.TICKET)
		and spawner.alive_count() == spawner.max_alive and spawn_events.size() == before_spawns + 1
		and remaining_ids.all(func(id: int) -> bool: return _ids().has(id)))
	if not is_instance_valid(target): return
	var at := routes.target_spawn_at
	var distance := Vector2(at.x-gate.x,at.z-gate.z).length()
	check("real target at spawn is the chosen species, in its actual zone, free ground, ordinary reach", target.definition.id == opt["species"]
		and World.zone_at(at) == opt["zone"] and World.is_free(at,0.7) and distance >= spawner.min_player_distance()
		and distance <= Balance.cat_spawn_max_player_distance() and target.serial == routes.chosen_target_serial)
	check("spawn itself still awards nothing, one actual run serial and no refund", main.pit.energy == 0
		and RunState.ledger.offerings == 0 and RunState.stats.snapshot() == stats and offerings.is_empty())
	await _frames(2)
	check("matching mark follows actual chosen loose cat, not an invented target", routes._target_mark.visible
		and routes._target_mark.global_position.distance_to(target.global_position + Vector3.UP) < 0.15)
	await _projection()
	# Stop only the quiet test's future population and clear other cats for the
	# ballistic scoring fixture. Keep the actual omen target and its identity.
	spawner.set_enabled(false)
	for other in get_tree().get_nodes_in_group("cats"):
		if other != target: other.queue_free()
	await _frames(2)
	await _offer_actual_target(target, opt)

func _e(pressed: bool) -> void:
	var key := InputEventKey.new()
	key.physical_keycode = KEY_E
	key.pressed = pressed
	Input.parse_input_event(key)

func _offer_actual_target(target: Node3D, opt: Dictionary) -> void:
	var serial: int = target.serial
	var base: int = target.definition.ritual_energy
	var throw_mult: float = target.definition.throw_multiplier
	var distance := 6.5 * throw_mult
	_place(main.pit.global_position + Vector3(0,0,distance))
	player.model_root.rotation = Vector3.ZERO
	target.global_position = player.global_position + Vector3(0.65,0,0)
	target.state = target.State.TIRED
	target._tired_ms = 1e5
	target.set_physics_process(false)
	await _ticks(2)
	_e(true)
	await _ticks(2)
	_e(false)
	for i in 120:
		if player.is_carrying(): break
		await _ticks(1)
	check("physical E catches exactly the actual omen cat with original capture semantics", player.is_carrying()
		and target.get_parent() == player.carry_anchor and routes.route_state == RitualRoutes.TRACKING
		and main.pit.energy == 0 and offerings.is_empty())
	if not player.is_carrying(): return
	await _ticks(2)
	check("held omen needs no floating chase marker, but remains unfinished", not routes._target_mark.visible
		and routes.route_state == RitualRoutes.TRACKING)
	target.set_physics_process(true)
	player.model_root.rotation = Vector3.ZERO
	_e(true)
	await _ticks(2)
	_e(false)
	check("physical E throw does not itself fulfill the trail", not player.is_carrying() and routes.route_state == RitualRoutes.TRACKING
		and main.pit.energy == 0 and offerings.is_empty())
	for i in 140:
		if not offerings.is_empty(): break
		await _ticks(1)
	check("actual ballistic pit arrival, one original offering and only innate credit, fulfills omen", offerings.size() == 1
		and offerings[-1]["id"] == serial and offerings[-1]["species"] == opt["species"] and offerings[-1]["source"] == &"manual_throw"
		and main.pit.energy == base and RunState.ledger.offerings == 1 and routes.route_state == RitualRoutes.FULFILLED
		and not routes._target_mark.visible and main.get_node("HUD").offering_receipt_text() == "OFFERING +%d" % base,
		"base %d, energy %d, stage %s" % [base,main.pit.energy,routes.route_state])
	var count := offerings.size()
	await _ticks(30)
	check("no repeat completion or extra scoring after target leaves", offerings.size() == count and main.pit.energy == base)
	main.flow.debug_force_summon()
	check("ritual completion closes the prototype gates and pending spawns, without changing boss flow", not routes.visible
		and routes.route_state == RitualRoutes.CLOSED and not spawner.has_reserved_omen(RitualRoutes.TICKET)
		and main.flow.state_name() == "RITUAL_COMPLETE")

func _interrupted_run() -> void:
	check("new run resets old choice and offers a freshly seeded map", routes.selection == -1 and routes.route_state == RitualRoutes.AVAILABLE
		and World.layout.seed == 83 and routes.chosen_target_serial == -1)
	spawner._timer = spawner.interval_ms
	var gate: Vector3 = routes.options[1]["gate"]
	_place(gate)
	# Instrument only the already independently-tested unlock inventory.
	# Begin and cancel an actual ordinary spectral binding, never fake its timer.
	var qcat: Node3D = CAT.instantiate()
	qcat.definition = CatRegistry.get_species(CatRegistry.NORMAL)
	main.add_child(qcat)
	qcat.global_position = gate + Vector3(0.65,0,0)
	qcat.state = qcat.State.TIRED
	qcat._tired_ms = 1e5
	qcat.set_physics_process(false)
	main.leash.state.unlocked = true
	main.leash.state.charges = 1
	main.leash._needs_release = false
	Input.action_press("spectral_leash")
	check("actual spectral capture binding starts on a route seal", main.leash.begin_binding(qcat)
		and main.leash.windup_left > 0.0)
	await _ticks(5)
	check("real Q binding owns the entire hold while its windup is active",
		main.leash.target == qcat and main.leash.windup_left > 0.0 and routes.hold_index == -1 and routes.selection == -1)
	Input.action_release("spectral_leash")
	_place(gate + Vector3(3,0,0))
	await _ticks(2)
	check("Q release cancels only binding, no route or charge spent", main.leash.target == null
		and is_zero_approx(main.leash.windup_left) and main.leash.state.charges == 1 and routes.selection == -1)
	qcat.queue_free()
	main.leash.state.unlocked = false
	main.leash.state.charges = 0
	await _frames(1)
	_place(gate)
	for i in 55:
		if routes.selection >= 0: break
		await _ticks(1)
	check("the other real route is independently selectable next run", routes.selection == 1 and spawner.has_reserved_omen(RitualRoutes.TICKET))
	player.health._invuln_left = 0.0
	player.health.apply_damage(player.health.hp)
	check("actual death closes the choice and cancels only the unspent reservation", routes.route_state == RitualRoutes.CLOSED
		and not routes.visible and not spawner.has_reserved_omen(RitualRoutes.TICKET) and offerings.is_empty())

## Camera math, not a screenshot: evaluate one line's real font height in the
## production hunt perspective at the smaller and standard gameplay resolutions.
func _projection() -> void:
	var viewport := SubViewport.new()
	add_child(viewport)
	var camera := Camera3D.new()
	viewport.add_child(camera)
	camera.current = true
	camera.fov = main.camera_rig.fov
	var label: Label3D = routes._gates[0]["label"]
	var height := label.font.get_height(label.font_size) * label.pixel_size
	for size in [Vector2i(800,600), Vector2i(1280,720)]:
		viewport.size = size
		await _frames(1)
		var focus := label.global_position + Vector3.DOWN * 0.4
		camera.global_transform = main.camera_rig.view_from(focus)
		var up := camera.global_basis.y.normalized() * height * 0.5
		var px := camera.unproject_position(label.global_position + up).distance_to(camera.unproject_position(label.global_position - up))
		check("nominal world label has at least 12px line height at %s" % size,px >= 12.0,"%.1f px" % px)
	viewport.free()
