class_name ForestWindfallJourneyTree
extends "res://tests/newcomer_journey.gd"
## Real F5 from a clean profile. No player/cat teleport, stat overrides, movement
## speed changes or fabricated transitions. One tired cat is a declared setup
## fixture. Sampling the director later uses controlled time ONLY for kind weights.
var distance := 0.0
var frames := 0
var max_speed := 0.0
var carry: Node3D
var accepted_cut := Vector3.INF
var accepted_bank := Vector3.INF

func xyz(p: Vector2) -> Vector3: return Vector3(p.x,0,p.y)

func _walk(p: CharacterBody3D, points: PackedVector2Array, carrying: bool) -> bool:
	for goal in points:
		var reached := false
		for i in 1350:
			var old := p.global_position
			var dir := goal - Vector2(old.x,old.z)
			if dir.length() < .18:
				reached = true
				break
			var cmd := dir.normalized()*clampf(dir.length()/1.0,.22,1.0)
			for action in ["move_left","move_right","move_up","move_down"]: Input.action_release(action)
			if absf(cmd.x)>.001: Input.action_press("move_right" if cmd.x>0 else "move_left",absf(cmd.x))
			if absf(cmd.y)>.001: Input.action_press("move_down" if cmd.y>0 else "move_up",absf(cmd.y))
			await ticks(1)
			var walked := p.global_position.distance_to(old)
			distance += walked
			frames += 1
			max_speed = maxf(max_speed,walked*60.0)
			if carrying and (not p.is_carrying() or carry.get_parent()!=p.carry_anchor): return false
		for action in ["move_left","move_right","move_up","move_down"]: Input.action_release(action)
		if not reached:
			print("walk blocked: ",p.global_position," => ",goal)
			return false
	return true

## Ask the *real* off-screen wave placement code while walking the spoke. Keep
## only accepted placements on actual terrain (no spawning at an invalid ring).
func _sample_points(main: Node, f: Dictionary, world: Node) -> void:
	if accepted_cut!=Vector3.INF and accepted_bank!=Vector3.INF: return
	var points: PackedVector2Array = f.long
	var a := points[1]
	var b := points[2]
	for i in 470:
		var at: Vector3 = main.waves.spawn_point()
		if at==Vector3.INF or world.zone_at(at)!=&"forest": continue
		var loc := Vector2(at.x,at.z)
		if world.layout.WINDFALL.on_game_trail(f,loc): accepted_cut = at
		elif Geometry2D.get_closest_point_to_segment(loc,a,b).distance_to(loc)<2: accepted_bank = at
		if accepted_cut!=Vector3.INF and accepted_bank!=Vector3.INF: return

## Depending on camera orientation, forest-bound spawns may only be genuinely
## offscreen from *beyond* the fork. Physically walk the existing outer ring
## to observe its real traffic; don't teleport or disable visibility checks.
func _rim_observer(p: CharacterBody3D, main: Node, f: Dictionary, world: Node) -> bool:
	if accepted_cut!=Vector3.INF and accepted_bank!=Vector3.INF: return true
	var direct: PackedVector2Array = f.short
	var home := PackedVector2Array([direct[-1]])
	for link in world.layout.links:
		var pts: PackedVector2Array = link.points.duplicate()
		if pts[-1].is_equal_approx(f.approach[-2]): pts.reverse()
		if pts.size()<4 or not pts[2].is_equal_approx(direct[-1]): continue
		for j in range(3,pts.size()-1):
			var at := pts[j]
			var last := home[-1]
			for k in range(1,4):
				var stop := last.lerp(at,k/3.0)
				if not await _walk(p,PackedVector2Array([stop]),true): return false
				home.append(stop)
				_sample_points(main,f,world)
				if accepted_cut!=Vector3.INF and accepted_bank!=Vector3.INF: break
			if (accepted_cut!=Vector3.INF and accepted_bank!=Vector3.INF) or at.distance_to(direct[-1])>36: break
		break
	home.reverse()
	return await _walk(p,home,true)

func _journey() -> void:
	if not expect(_isolated(),"disposable real F5"): return
	root.size = Vector2i(800,600) if OS.get_cmdline_user_args().has("--run-seed=42") else Vector2i(1280,720)
	await ticks(3)
	var main := await arrival(MAIN)
	if not is_instance_valid(main): return
	var guide := get_first_node_in_group("first_run_guide")
	if not expect(guide.is_open(),"opening grimoire visible"): return
	if not await click(guide._skip): return
	if not await hunt(main): return
	var world := root.get_node("World")
	var layout: RefCounted = world.layout
	var f: Dictionary = layout.forest_shortcut
	var seed_id: int = layout.seed
	if not expect(not f.is_empty() and seed_id in [42,83] and main.get_node("World/Decor").find_children("windfall_trunk*","MultiMeshInstance3D",false,false).size()>0,
			"real F5 seed %d: generated windfall mesh/trails" % seed_id): return
	# Isolate traversal from wave pressure, not physics/AI ownership or speed.
	main.waves.active = false
	main.enemy_spawner.clear()
	var p: CharacterBody3D = main.player
	var approach: PackedVector2Array = f.approach
	for goal in approach:
		if not expect(await _walk(p,PackedVector2Array([goal]),false),"physical forest approach via %.1f,%.1f" % [goal.x,goal.y]): return
		_sample_points(main,f,world)
	var direct: PackedVector2Array = f.short
	var bypass: PackedVector2Array = f.long
	var registry: Script = load("res://scripts/cat/cat_registry.gd")
	carry = main.spawner._spawn_at(xyz(direct[0]+(direct[1]-direct[0]).normalized()*.50),registry.get_species(&"fat_cat"))
	carry.state = carry.State.TIRED
	carry._tired_ms = 2000
	await key(KEY_E)
	for i in 100:
		if p.is_carrying(): break
		await ticks(1)
	if not expect(p.is_carrying() and carry.get_parent()==p.carry_anchor and p._carry_factor()<1.0,"E caught the actual heavy cat with stock carry slowdown"): return
	var results: Array[Vector2] = []
	for raw: PackedVector2Array in [direct,direct,bypass,bypass]:
		var pts := raw.duplicate()
		if results.size()%2==1: pts.reverse()
		distance = 0.0
		frames = 0
		max_speed = 0.0
		if not expect(await _walk(p,pts,true),"same held cat crosses passage %d, no changed coordinates" % results.size()): return
		var speed_limit: float = p.move_speed()*p._carry_factor()
		if not expect(max_speed<=speed_limit+.03 and max_speed>speed_limit*.97,"actual speed %.3f ≤ carry cap %.3f m/s" % [max_speed,speed_limit]): return
		results.append(Vector2(distance,frames/60.0))
		if results.size()==1:
			if not expect(await _rim_observer(p,main,f,world),"outer-loop observation walk returned to its true junction"): return
	if not expect(results[0].x+5<results[2].x and results[1].x+5<results[3].x and results[0].y+1<results[2].y and results[1].y+1<results[3].y,
			"seed %d actual (m,s) short out/back, bank out/back: %s" % [seed_id,results]): return
	var hunter := xyz(f.hunter_at)
	var mid := xyz(direct[0].lerp(direct[1],.5))
	var bank := xyz(bypass[1].lerp(bypass[2],.5))
	var physics := p.get_world_3d().direct_space_state
	var across := PhysicsRayQueryParameters3D.create(hunter+Vector3.UP*.7,bank+Vector3.UP*.7,1)
	var lane := PhysicsRayQueryParameters3D.create(hunter+Vector3.UP*.7,mid+Vector3.UP*.7,1)
	if not expect(not physics.intersect_ray(across).is_empty() and physics.intersect_ray(lane).is_empty()
			and not world.segment_clear(hunter,bank,.16) and world.segment_clear(hunter,mid,.16),"real solid windfall shields bank; standard enemy sight reaches exposed lane"): return
	# Witness actual director choices, not a second implementation of probabilities.
	# Mature buildup fixture uses same rolls in both lanes. No forced encounter.
	main.waves.run_time = 300
	var state := root.get_node("RunState")
	var kind_rng: RandomNumberGenerator = state.rng(state.STREAM_WAVE_KINDS)
	var saved := kind_rng.state
	var counts := PackedInt32Array()
	if not expect(accepted_cut!=Vector3.INF and accepted_bank!=Vector3.INF,
			"real director accepted free off-screen spawn sites on both trails: %s vs %s" % [accepted_cut,accepted_bank]): return
	for at: Vector3 in [accepted_cut,accepted_bank]:
		kind_rng.state = saved
		var n := 0
		for i in 400:
			var picked: Resource = main.waves.pick_kind(at)
			if picked.id == &"fast_shadow": n+=1
		counts.append(n)
	kind_rng.state = saved
	if not expect(counts[0]>counts[1]+35,"same 400 real director draws: eligible lungers on cut/bank %s" % [counts]): return
	# Return through both intersections to the pit without forcing a warp/offer.
	var home := approach.duplicate()
	home.reverse()
	if not expect(await _walk(p,home,true) and await _walk(p,PackedVector2Array([home[-1].normalized()*5.4]),true),"same carried cat returns all the way to the altar"): return
	print("checks: %d    failures: 0\nRESULT: ALL PASS (%d)" % [checks,seed_id])
	quit(0)
