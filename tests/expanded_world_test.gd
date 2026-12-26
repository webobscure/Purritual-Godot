extends Node3D
## D20-A: actual default RUN, not a dev gate. The movement program uses the
## real Input actions and Player.move_and_slide; the chosen cat is made tired
## at its real spawn point only to isolate map traversal from catch RNG.
const MAIN := preload("res://scenes/world/ritual_clearing.tscn")
const ROSTER := preload("res://scripts/bosses/boss_roster.gd")
const MOVE := ["move_left", "move_right", "move_up", "move_down"]

var checks := 0
var failures := 0
var main: Node3D
var player: CharacterBody3D
var spawner: Node
var routes: RitualRoutes
var offerings: Array[Dictionary] = []
var spawn_signals := 0
var traveled := 0.0
var peak_radius := 0.0
var elapsed_ticks := 0

func check(title: String, ok: bool, detail := "") -> void:
	checks += 1
	if not ok:
		failures += 1
	print("  [%s] %s%s" % ["PASS" if ok else "FAIL", title, "   " + detail if detail != "" else ""])

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()

func _run() -> void:
	print("=== EXPANDED PILGRIMAGE (D20-A) ===")
	get_window().size = Vector2i(1280,720)
	Events.offering_made.connect(func(o: Dictionary) -> void: offerings.append(o.duplicate(true)))
	Events.cat_spawned.connect(func(_cat: Node3D) -> void: spawn_signals += 1)
	_layouts()
	await _start(42, RunState.Mode.RUN)
	if routes != null:
		await _traverse_and_offer()
		if not player.is_carrying() and main.flow.state_name()=="HUNT":
			await _retention()
			await _boundary()
		else:
			check("traversal completes before further capacity/boundary fixture",false)
	await _start(83, RunState.Mode.RUN)
	check("another real run restarts the larger world and unchosen optional gates", World.layout.expanded_run and World.layout.seed == 83
		and routes != null and routes.selection == -1 and routes.route_state == RitualRoutes.AVAILABLE)
	await _reservation_capacity()
	await _start(83, RunState.Mode.SLICE)
	check("real SLICE entry is the original compact world, original cap/target, no options/loop",
		not World.layout.expanded_run and not World.layout.route_variant and World.layout.world_radius == WorldLayout.LEGACY_RADIUS
		and World.layout.seed == WorldLayout.DEFAULT_SEED and World.layout.links.is_empty() and routes == null
		and spawner.max_alive == Balance.CAT_MAX_ALIVE and main.pit.target_energy == Balance.RITUAL_TARGET)
	await _dispose()
	print("checks: %d    failures: %d\nRESULT: %s" % [checks,failures,"ALL PASS" if failures == 0 else "FAILURES PRESENT"])
	TestExit.quit(get_tree(), 0 if failures == 0 else 1)

func _len(pts: PackedVector2Array) -> float:
	var length := 0.0
	for i in pts.size() - 1:
		length += pts[i].distance_to(pts[i+1])
	return length

func _total(paths: Array[Dictionary]) -> float:
	var length := 0.0
	for path in paths:
		length += _len(path["points"])
	return length

func _plan_hash(plan: Array[Dictionary]) -> int:
	var parts := PackedStringArray()
	for e in plan:
		var t: Transform3D = e["xform"]
		parts.append("%s %.3f %.3f %.3f" % [e["key"],t.origin.x,t.origin.z,t.basis.x.x])
	return hash("|".join(parts))

func _layouts() -> void:
	var baseline := WorldLayout.new(42)
	var trial := WorldLayout.new(42,true)
	var a := WorldLayout.new(42,true,true)
	var b := WorldLayout.new(42,true,true)
	check("direct constructors preserve legacy default and D16 trial geometry", baseline.world_radius == 41.0 and not baseline.route_variant
		and trial.world_radius == 41.0 and trial.route_variant and not trial.expanded_run and trial.links.is_empty()
		and baseline.paths.size() == 4 and trial.paths.size() == 4)
	check("ordinary RUN is 188m diameter (3.03× previous map area), same 14m altar clearing", a.world_radius == 94.0 and a.expanded_run and a.route_variant
		and a.clearing_radius == baseline.clearing_radius and a.paths.size() == 4 and a.links.size() == 4 and a.walkways().size() == 11 + int(not a.swamp_crossing.is_empty()) + 2 * int(not a.graveyard_watch.is_empty()) + int(not a.ruins_gate.is_empty()) + int(not a.quiet_branch.is_empty()) and a.walkways()[8].points == a.forest_shortcut.long and a.rim_lookouts.size()==2,
		"%.3f× old RUN; %.3f× legacy area" % [pow(a.world_radius/54.0,2),pow(a.world_radius/baseline.world_radius,2)])
	check("same seed replays actual topology, four crossroads, exact offers and decor plan", a.paths == b.paths and a.links == b.links
		and a.crossroads == b.crossroads and a.zones == b.zones and RitualRoutePlan.options(a) == RitualRoutePlan.options(b)
		and _plan_hash(WorldBuilder.plan(a)) == _plan_hash(WorldBuilder.plan(b)))
	var c := WorldLayout.new(83,true,true)
	check("new seed changes both real geography and outer links", a.paths != c.paths and a.links != c.links)
	var old_len := _total(baseline.paths)
	var new_len := _total(a.paths)
	var loop_len := _total(a.links)
	check("actual primary walking network is longer and gains a real outer loop", new_len > old_len * 3.2 and loop_len > 320.0,
		"legacy spokes %.1fm, RUN spokes %.1fm, new links %.1fm" % [old_len,new_len,loop_len])
	var geometry_ok := true
	var connections_ok := true
	var offer_ok := true
	var real_content_ok := true
	var min_inner_solids := 99999
	var min_outer_decor := 99999
	var min_delta := INF
	var max_plan_msec := 0
	var orientations := {}
	for seed_value in [0,1,2,7,19,42,83,515,777,2026,9999,2147483647]:
		var l := WorldLayout.new(seed_value,true,true)
		var anchors := {}
		for path in l.paths:
			var end: Vector2 = path["points"][-1]
			anchors[path["zone"]] = end
			connections_ok = connections_ok and l.zone_at_xz(end) == path["zone"]
		var start_zones := {}
		var end_zones := {}
		for link in l.links:
			var points: PackedVector2Array = link["points"]
			connections_ok = connections_ok and points[0].is_equal_approx(anchors[link["from"]])
			connections_ok = connections_ok and points[-1].is_equal_approx(anchors[link["to"]])
			start_zones[link["from"]] = true
			end_zones[link["to"]] = true
			var farthest := 0.0
			for v in points:
				farthest = maxf(farthest,v.length())
				connections_ok = connections_ok and v.length() <= l.world_radius-2.0 and v.length() >= 26.0
			connections_ok = connections_ok and farthest > 82.0
		connections_ok = connections_ok and start_zones.size() == 4 and end_zones.size() == 4
		var pair := RitualRoutePlan.options(l)
		var near: Vector3 = pair[0]["anchor"]
		var far: Vector3 = pair[1]["anchor"]
		min_delta = minf(min_delta,far.length()-near.length())
		offer_ok = offer_ok and pair.size() == 2 and far.length()-near.length() >= 12.0 and near.length()>=44.0
		orientations["%s/%s" % [l.route_rotation,l.route_mirrored]] = true
		var before := Time.get_ticks_msec()
		var plan := WorldBuilder.plan(l)
		max_plan_msec = maxi(max_plan_msec,Time.get_ticks_msec()-before)
		var circles: Array[Vector3] = []
		var site_marks := {}
		var outer := 0
		var outer_biomes := {}
		var clear := true
		for e in plan:
			if e["zone"] == &"edge":
				continue
			var at: Vector3 = (e["xform"] as Transform3D).origin
			if at.length() > 54.0 and e["zone"] in [WorldLayout.FOREST,WorldLayout.SWAMP,WorldLayout.GRAVEYARD,WorldLayout.RUINS]:
				outer += 1
				outer_biomes[e["zone"]] = true
			if String(e["kind"]).begins_with("crossroad_"):
				site_marks[e["zone"]] = true
			for col: Vector3 in e["colliders"]:
				var v := Vector2(col.x,col.y)
				var room := l.path_distance_xz(v) - col.z
				if room < l.path_width*0.5+0.49 or v.length()-col.z < l.clearing_radius+WorldBuilder.CLEARING_APRON-0.01 or v.length()+col.z > l.world_radius+0.01:
					if clear:
						print("  CLEARANCE seed=%d kind=%s room=%.2f radius=%.2f" % [seed_value,e["kind"],room,v.length()])
					clear = false
				for other in circles:
					if Vector2(other.x,other.y).distance_to(v) < col.z+other.z-0.01:
						clear = false
			circles.append_array(e["colliders"])
		geometry_ok = geometry_ok and clear
		min_inner_solids = mini(min_inner_solids,circles.size())
		min_outer_decor = mini(min_outer_decor,outer)
		real_content_ok = real_content_ok and site_marks.size() == 4 and outer >= 160 and outer_biomes.size() == 4
		for option in pair:
			var approach: PackedVector2Array = option["path"]
			var viable := false
			for at: Vector3 in option["candidates"]:
				var free: bool = l.zone_at(at) == option["zone"] and l.is_inside(at,2.0) and at.length() >= Balance.run_cat_min_pit_distance() \
					and at.length()>=float(option.anchor.length())-12.1
				var reachable := false
				for leg in approach.size()-1:
					for t in [0.,.25,.5,.75,1.]:
						var q := approach[leg].lerp(approach[leg+1],t)
						var span := Vector2(at.x,at.z).distance_to(q)
						reachable=reachable or (span>=Balance.run_cat_min_player_distance() and span<=Balance.cat_spawn_max_player_distance())
				free=free and reachable
				for col in circles:
					if Vector2(at.x-col.x,at.z-col.y).length() < col.z+0.7:
						free = false
						break
				if free:
					viable = true
					break
			if not viable:
				print("  NO CANDIDATE %d %s" % [seed_value, option["id"]])
			offer_ok = offer_ok and viable
	check("12 seeds: every link connects real district endpoints, loops beyond old world and stays within bounds",connections_ok)
	check("12 seeds: every traversable primary/outer corridor protected from actual solid circles",geometry_ok,"min interior solid circles %d" % min_inner_solids)
	check("12 seeds: four different authored crossroads and real outer content in all four biomes",real_content_ok,
		"min outer decor %d, max headless plan %dms" % [min_outer_decor,max_plan_msec])
	check("12 seeds: actual near/far choices differ, each has ordinary valid spawn along its own deeper approach",offer_ok,
		"min distance difference %.1fm, %d orientations" % [min_delta,orientations.size()])

func _ticks(n: int) -> void:
	for i in n:
		await get_tree().physics_frame

func _release() -> void:
	for name in MOVE:
		Input.action_release(name)

func _dispose() -> void:
	_release()
	Input.action_release("interact")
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

func _start(seed_value: int, mode: RunState.Mode) -> void:
	await _dispose()
	RunState.requested_seed = seed_value
	RunState.requested_mode = mode
	var start_ms := Time.get_ticks_msec()
	main = MAIN.instantiate()
	main.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(main)
	var init_ms := Time.get_ticks_msec()-start_ms
	for i in 200:
		if main.flow.state_name() == "HUNT": break
		await _ticks(1)
	check("actual default MAIN reaches HUNT (%s, seed %d)" % [str(mode),seed_value],main.flow.state_name()=="HUNT",
		"headless instantiate/ready %dms" % init_ms)
	player = main.player
	player.auto_attack = false
	player.health.grant_invulnerability(1e12)
	main.waves.active = false
	main.enemy_spawner.clear()
	spawner = main.spawner
	routes = main.get_node_or_null("World/ForkedOmens") as RitualRoutes
	offerings.clear()
	spawn_signals = 0

func _move_vector(want: Vector2) -> void:
	_release()
	if absf(want.x) > 0.001:
		Input.action_press("move_right" if want.x>0 else "move_left",absf(want.x))
	if absf(want.y) > 0.001:
		Input.action_press("move_down" if want.y>0 else "move_up",absf(want.y))

## The real player starts at its real spawn; every leg of the traversal is
## input-driven movement. Record actual distance and radial extent, not sums
## only from theoretical paths. Slow approach avoids overshooting junctions.
func _walk(at: Vector2, max_ticks: int = 1700) -> bool:
	for i in max_ticks:
		var old := player.global_position
		var delta := at-Vector2(old.x,old.z)
		if delta.length() < 0.36:
			_release()
			await _ticks(8)
			return Vector2(player.global_position.x,player.global_position.z).distance_to(at) < 0.9
		_move_vector(delta.normalized()*clampf(delta.length()/1.4,0.22,1.0))
		await _ticks(1)
		traveled += old.distance_to(player.global_position)
		peak_radius = maxf(peak_radius,Vector2(player.global_position.x,player.global_position.z).length())
		elapsed_ticks += 1
	_release()
	print("  WALK STUCK at %s target %s" % [player.global_position,at])
	return false

func _walk_path(points: PackedVector2Array) -> bool:
	for point in points:
		if not await _walk(point): return false
	return true

func _press_e(on: bool) -> void:
	var key := InputEventKey.new()
	key.physical_keycode = KEY_E
	key.pressed = on
	Input.parse_input_event(key)

func _traverse_and_offer() -> void:
	var l := World.layout
	check("ordinary RUN expanded seeded layout, optional two gates and original pit/cap (no debug opt in)",
		l.expanded_run and l.world_radius==94.0 and l.seed==42 and routes.selection==-1 and routes.options.size()==2
		and main.pit.target_energy==Balance.RUN_RITUAL_TARGET and spawner.max_alive==Balance.RUN_CAT_MAX_ALIVE
		and not main.flow.boss_roster_trial and not DevMode.enabled())
	var builder := main.get_node("World")
	var labels := builder.get_node_or_null("DistrictWaymarks")
	var shapes := 0
	for body in builder.find_children("Solids_*","StaticBody3D",false,false): shapes += body.get_child_count()
	# The new return gate deliberately owns two separately changeable bodies;
	# account for their currently registered physical circles, not meshes or
	# arbitrary offsets in the steering total. The gate starts closed.
	var gate_node := builder.get_node_or_null("RuinsGate")
	var gate_ok := l.ruins_gate.is_empty() == (gate_node == null)
	if gate_node != null:
		var door: StaticBody3D = gate_node.get_node("Portcullis")
		var fixed: StaticBody3D = gate_node.get_node("Buttresses")
		gate_ok = gate_ok and not gate_node.opened and door.collision_layer == 1 and fixed.collision_layer == 1 \
			and door.get_child_count() == l.ruins_gate.moving.size() and fixed.get_child_count() == l.ruins_gate.fixed.size()
		shapes += door.get_child_count() + fixed.get_child_count()
	var mmis := builder.get_node("Decor").find_children("*","MultiMeshInstance3D",true,false)
	var direct := main.find_children("*","MeshInstance3D",true,false).size()
	check("actual decor still batched and steering count matches all physical solids including gate",gate_ok and shapes==World.obstacle_count() and
		mmis.size()>100 and mmis.all(func(m: Node) -> bool: return (m as VisualInstance3D).layers==WorldBuilder.DECOR_LAYER),
		"%d colliders, %d decor multimeshes, %d separate scene meshes" % [shapes,mmis.size(),direct])
	check("four retained world-space crossroads labels; no HUD overlay",labels!=null and labels.labels.size()==4 and labels is Node3D)
	var opt: Dictionary = routes.options[0]
	var gate: Vector3 = opt["gate"]
	var path: PackedVector2Array = opt["path"]
	check("walk from real initial spawn to first gate",await _walk(Vector2(gate.x,gate.z)))
	for i in 65:
		if routes.selection>=0:break
		await _ticks(1)
	check("a real deliberate stop chooses one offered hunt in ordinary RUN",routes.selection==0 and routes.route_state in [RitualRoutes.RESERVED,RitualRoutes.TRACKING])
	if routes.selection!=0:return
	check("chosen seal requires real movement up its own primary road",await _walk(path[0]) and await _walk(path[1]))
	var target: Node3D
	for i in 450:
		if is_instance_valid(routes.target_cat):
			target=routes.target_cat
			break
		await _ticks(1)
	check("ordinary timed spawner produced one actual chosen cat, not a free award",is_instance_valid(target)
		and target.definition.id==opt["species"] and target.get_meta(&"omen_target",false)
		and main.pit.energy==0 and offerings.is_empty())
	if not is_instance_valid(target):return
	var serial: int = target.serial
	var base_energy: int = target.definition.ritual_energy
	target.set_physics_process(false)
	target.state=target.State.TIRED
	target._tired_ms=1e5
	# Keep the real chosen cat at its actual spawn. Walk the new route then to it.
	check("player traverses the actual longer primary trail",await _walk_path(path.slice(1)))
	var point := Vector2(target.global_position.x,target.global_position.z)
	var at := point + (Vector2(player.global_position.x,player.global_position.z)-point).normalized()*0.55
	check("real approach reaches actual target without teleporting player or cat",await _walk(at))
	_press_e(true)
	await _ticks(2)
	_press_e(false)
	for i in 100:
		if player.is_carrying():break
		await _ticks(1)
	check("physical E caught the actual marked cat in its own district",player.is_carrying() and target.get_parent()==player.carry_anchor
		and routes.route_state==RitualRoutes.TRACKING and main.pit.energy==0)
	if not player.is_carrying():return
	check("carrying player returned to the genuine outer junction",await _walk(path[-1]))
	if labels!=null:
		check("district junction has a nearby visible name/risk guide",labels.labels.any(func(label:Label3D)->bool:return label.visible and label.text.contains("LOOP")))
	# Follow one fully connected longer branch rather than teleporting between
	# zones. The actual held-cat slow-down is retained throughout.
	var chosen_link: Dictionary
	for link in l.links:
		if link["from"]==opt["zone"]:
			chosen_link=link
			break
	var link_points: PackedVector2Array=chosen_link["points"]
	check("real carrying player walks an outer connector to its adjacent district",await _walk_path(link_points))
	check("the same physical cat crossed beyond the old 54m world and remains held",peak_radius>82.0
		and target.get_parent()==player.carry_anchor and World.zone_at(player.global_position)==chosen_link["to"],
		"peak %.1fm, actual walk %.1fm, %d physics ticks" % [peak_radius,traveled,elapsed_ticks])
	var home := RitualRoutePlan.path_for(l,chosen_link["to"])
	home.reverse()
	check("carrying player can return by the adjacent district's actual primary trail",await _walk_path(home))
	var facing := Vector2(player.global_position.x,player.global_position.z).normalized()
	var throw_at: Vector2 = facing*(6.5*float(target.definition.throw_multiplier))
	check("real player walks within ordinary altar throw range, no enlarged pit",await _walk(throw_at))
	target.set_physics_process(true)
	_press_e(true)
	await _ticks(2)
	_press_e(false)
	for i in 180:
		if not offerings.is_empty():break
		await _ticks(1)
	check("real E throw/ballistic arrival scores once through original pit and completes omen",
		offerings.size()==1 and offerings[0]["id"]==serial and main.pit.energy==base_energy
		and RunState.ledger.offerings==1 and routes.route_state==RitualRoutes.FULFILLED,
		"expected %d, got %d" % [base_energy,main.pit.energy])
	check("actual walk connected districts and home, no free energy from movement",traveled>160.0 and main.pit.energy==base_energy,
		"total %.1fm (movement time %.1fs)" % [traveled,elapsed_ticks/60.0])

func _free_remote(near: Vector3, n: int, from: Vector3) -> Array[Vector3]:
	var found: Array[Vector3] = []
	for ring in range(1,11):
		for step in 24:
			var a := TAU*float(step)/24.0
			var at := near+Vector3(cos(a)*ring*1.1,0,sin(a)*ring*1.1)
			if not World.is_inside(at,2.0) or not World.is_free(at,0.7) or at.distance_to(from)<35.0:
				continue
			if found.any(func(old:Vector3)->bool:return old.distance_squared_to(at)<4.0):
				continue
			found.append(at)
			if found.size()>=n:return found
	return found

func _retention() -> void:
	# Separate stationary-cap fixture: prove the actual timed tick will make
	# one conservative ordinary cat accessible, without moving any rare/marked
	# or recently engaged neighbour. Actual player traversal was checked above.
	spawner._timer=spawner.interval_ms
	for c in get_tree().get_nodes_in_group("cats"):
		c.queue_free()
	await _ticks(2)
	var far: Vector2=World.layout.links[0]["points"][2]
	player.global_position=Vector3(far.x,0,far.y)
	player.velocity=Vector3.ZERO
	player._knockback=Vector3.ZERO
	var remote_center := Vector3(-far.x*0.82,0,-far.y*0.82)
	var sites := _free_remote(remote_center,spawner.max_alive,player.global_position)
	check("cap fixture finds actual remote free positions",sites.size()==spawner.max_alive)
	if sites.size()!=spawner.max_alive:return
	var cats: Array[Node3D]=[]
	for i in sites.size():
		var definition:=CatRegistry.get_species(CatRegistry.BLACK if i==1 else CatRegistry.NORMAL)
		var cat:Node3D=spawner._spawn_at(sites[i],definition)
		cat.state=cat.State.IDLE
		cat.set_physics_process(false)
		if i>=2:cat.set_meta(&"omen_target",true)
		cats.append(cat)
	var candidate:=cats[0]
	var start_at:=candidate.global_position
	var serial:int=candidate.serial
	var seed_spawn:=RunState.rng(RunState.STREAM_CATS_SPAWN).state
	var seed_points:=RunState.rng(RunState.STREAM_CATS_SPAWN_POINT).state
	var energy:int=main.pit.energy
	var events:=spawn_signals
	var identities:=cats.map(func(c:Node3D)->int:return c.get_instance_id())
	spawner._remote_age.clear()
	spawner._migration_sample_left=0.0
	spawner._timer=spawner.interval_ms
	await _ticks(305)
	check("full cap before six quiet seconds does not move a cat",candidate.global_position.is_equal_approx(start_at) and spawner.alive_count()==spawner.max_alive)
	var clock:float=spawner._timer
	Pause.request(&"migration_qa")
	await _ticks(70)
	check("pause freezes ordinary migration timer and cannot relocate",is_equal_approx(spawner._timer,clock) and candidate.global_position.is_equal_approx(start_at))
	Pause.release(&"migration_qa")
	for i in 365:
		if not candidate.global_position.is_equal_approx(start_at):break
		await _ticks(1)
	var at:=candidate.global_position
	var dist:=at.distance_to(player.global_position)
	check("next real capped spawn tick relocates only remote unmarked quiet Normal into valid local range",not at.is_equal_approx(start_at)
		and dist>=12.0 and dist<=19.6 and World.is_free(at,0.7) and World.zone_at(at)!=WorldLayout.CLEARING
		and not main.waves.is_visible(at), "distance %.1fm" % dist)
	check("migration preserves cap, cat identity/serial/species, no spawn or energy/ledger changes",
		spawner.alive_count()==spawner.max_alive and candidate.serial==serial and candidate.definition.id==CatRegistry.NORMAL
		and cats.map(func(c:Node3D)->int:return c.get_instance_id())==identities and spawn_signals==events and main.pit.energy==energy)
	var protected_ok:=true
	for i in range(1,cats.size()):protected_ok=protected_ok and cats[i].global_position.is_equal_approx(sites[i])
	check("rare and marked cats are never migrated, old species/placement RNG states intact",protected_ok
		and RunState.rng(RunState.STREAM_CATS_SPAWN).state==seed_spawn and RunState.rng(RunState.STREAM_CATS_SPAWN_POINT).state==seed_points)
	await _ticks(360)
	check("available local cat prevents subsequent migration",candidate.global_position.is_equal_approx(at) and spawner.alive_count()==spawner.max_alive)

func _boundary() -> void:
	# Separate genuine physics boundary fixture: find a clear radial line up
	# to the physical world wall, then push real player input against it.
	var ray := Vector3.ZERO
	for i in 64:
		var a := TAU*float(i)/64
		var d := Vector3(cos(a),0,sin(a))
		if World.segment_clear(d*84.0,d*93.2,0.5) and World.is_free(d*84.0,0.5):
			ray=d
			break
	check("expanded world has a real clear approach to physical outer boundary",ray!=Vector3.ZERO)
	if ray==Vector3.ZERO:return
	player.global_position=ray*84.0
	player.velocity=Vector3.ZERO
	player._knockback=Vector3.ZERO
	var max_radius:=84.0
	_move_vector(Vector2(ray.x,ray.z))
	for i in 240:
		await _ticks(1)
		max_radius=maxf(max_radius,Vector2(player.global_position.x,player.global_position.z).length())
	_release()
	check("actual player can reach expanded edge but cannot pass physical 94m boundary",max_radius>92.5 and max_radius<=94.0,
		"furthest %.2fm" % max_radius)
	await _ticks(65)
	var compass:=main.get_node("HUD/PitCompass")
	check("existing pit compass remains fully useful out at radius94",compass.strength()>0.9)
	main.flow.debug_force_summon()
	for i in 350:
		if main.flow.state_name()=="BOSS_SUMMON":break
		await _ticks(1)
	check("actual original boss barrier draws outer player back, not an expanded boss arena",main.flow.state_name()=="BOSS_SUMMON"
		and main.get_node("World").is_barrier_on() and player.global_position.length()<14.6
		and is_instance_valid(main.flow.boss) and main.flow.selected_boss_id()==main.flow.boss.boss_id()
		and main.flow._boss_route==&"hearth" and main.flow.selected_boss_id() == ROSTER.select(false, &"hearth", main.flow._boss_zone))

## The deep marked cat must retain an available normal timed slot even when
## a long walk would otherwise fill it with a common remote spawn.
func _reservation_capacity() -> void:
	var option: Dictionary=routes.options[1]
	spawner._timer=spawner.interval_ms
	for c in get_tree().get_nodes_in_group("cats"):c.queue_free()
	await _ticks(2)
	var gate: Vector3=option.gate
	var sites := _free_remote(-gate.normalized()*55.0,spawner.max_alive-1,Vector3.ZERO)
	check("far reservation cap fixture uses real free remote ground",sites.size()==spawner.max_alive-1)
	if sites.size()!=spawner.max_alive-1: return
	# The fixture positions only dormant remote cats, never the player or
	# the future marked quarry. Keep their IDs for a conservation check.
	var identities: Array[int]=[]
	for site in sites:
		var c: Node3D=spawner._spawn_at(site,CatRegistry.get_species(CatRegistry.NORMAL))
		c.state=c.State.IDLE
		c.set_physics_process(false)
		identities.append(c.serial)
	spawner._timer=0
	await _ticks(2)
	check("unchosen real seals preserve a normal slot even after long loiter at hub",routes.wants_population_slot() and spawner.alive_count()==spawner.max_alive-1)
	spawner._timer=spawner.interval_ms
	check("actual player walks onto deep gate before filling final population slot",await _walk(Vector2(gate.x,gate.z)))
	await _ticks(60)
	check("deep reservation accepted at cap minus one",routes.selection==1 and routes.route_state==RitualRoutes.RESERVED)
	if routes.selection!=1:return
	spawner._timer=0
	await _ticks(2)
	check("one free slot stays reserved at the hub, no early invented quarry",spawner.alive_count()==spawner.max_alive-1 and routes.target_cat==null)
	var path: PackedVector2Array=option.path
	for i in range(1,path.size()-1):
		if routes.target_cat!=null:break
		if not await _walk(path[i]):break
		spawner._timer=0
		await _ticks(3)
	var target: Node3D=routes.target_cat
	var ids := get_tree().get_nodes_in_group("cats").map(func(c:Node3D):return c.serial)
	check("normal timed distant spawn consumes only the retained slot at real district depth",is_instance_valid(target) and spawner.alive_count()==spawner.max_alive
		and target.definition.id==option.species and not routes.wants_population_slot() and World.zone_at(routes.target_spawn_at)==option.zone and identities.all(func(id:int):return ids.has(id)))
