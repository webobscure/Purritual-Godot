class_name GrandPilgrimageJourneyTree
extends "res://tests/forest_windfall_journey.gd"
## Real configured F5: optional seal choice, distinct destination, ordinary
## timer-spawned quarry, E-capture and physics return. To isolate map validity
## the already-spawned marked cat is made tired at its ORIGINAL coordinates.
## Combat is paused independently using the director's fixture switch, not
## by changing player health/stats, opening barriers or faking movement.

func _expedition_route(layout: RefCounted) -> PackedVector2Array:
	var chosen := PackedVector2Array()
	var chosen_score := INF
	for lookout: Dictionary in layout.rim_lookouts:
		var end := Vector2(lookout.at)
		var anchor: Vector2 = lookout.points[0]
		for link: Dictionary in layout.links:
			if link.from!=lookout.from or link.to!=lookout.to: continue
			for reverse in [false,true]:
				var loop: PackedVector2Array = link.points.duplicate()
				if reverse: loop.reverse()
				var zone: StringName = link.to if reverse else link.from
				var route := PackedVector2Array()
				for road: Dictionary in layout.paths:
					if road.zone==zone: route=road.points.duplicate()
				for i in range(1,loop.size()):
					route.append(loop[i])
					if loop[i].is_equal_approx(anchor): break
				route.append(end)
				var score: float = absf(layout.trail_length(route,true)-139.0)
				if score<chosen_score:
					chosen=route
					chosen_score=score
	return chosen

# Validate the actual scene's chunk boxes against its real F5 camera. It is a
# geometric culling check, not a graphics screenshot or hardware FPS claim.
func _near_decor_visible(game: Node, player: Node3D) -> bool:
	# In the headless renderer MultiMesh readback may return identity transforms.
	# Use the deterministic *actual builder inputs* for the identical mounted
	# batches, then compare their real Node range settings and F5 camera.
	var builder := game.get_node("World")
	var groups: Dictionary={}
	var cam := root.get_camera_3d()
	for entry: Dictionary in builder.plan(builder.layout):
		var at: Vector3=entry.xform.origin
		var chunk := Vector2i(floori(at.x/builder.RUN_CHUNK),floori(at.z/builder.RUN_CHUNK))
		var key := ("%s_%d_%d" % [entry.key,chunk.x,chunk.y]).validate_node_name()
		if not groups.has(key):groups[key]=[]
		groups[key].append(at)
	var close_count := 0
	var min_margin := INF
	for key: String in groups:
		var near_count := 0
		var origins: Array=groups[key]
		var box := AABB(origins[0],Vector3.ZERO)
		for at:Vector3 in origins:
			box=box.expand(at)
			if at.distance_to(player.global_position)<17 and cam.is_position_in_frustum(at+Vector3.UP*.8):near_count+=1
		if near_count==0:continue
		var mmi := builder.get_node_or_null("Decor/"+key) as MultiMeshInstance3D
		if not is_instance_valid(mmi):mmi=builder.get_node_or_null("Decor/"+key+"_glow") as MultiMeshInstance3D
		if not is_instance_valid(mmi):return false
		close_count+=near_count
		# Origins' box centre plus a conservative 5m margin for actual art
		# bounds (including a pine canopy and its vertical height). World
		# landmarks use the same chunk accounting, never camera-driven scaling.
		var margin := mmi.visibility_range_end-mmi.to_global(box.get_center()).distance_to(cam.global_position)-5.0
		min_margin=minf(min_margin,margin)
		if not mmi.is_visible_in_tree() or margin<=0:return false
	print("NEAR FRUSTUM batch input instances ",close_count," min culling margin ",min_margin,"m")
	return close_count>=12 and min_margin>=0

func _journey() -> void:
	if not expect(_isolated(),"real F5 isolated large-world profile"): return
	var seed_arg := 42 if OS.get_cmdline_user_args().has("--run-seed=42") else 83
	root.size = Vector2i(800,600) if seed_arg==42 else Vector2i(1280,720)
	await ticks(3)
	var main := await arrival(MAIN)
	if not is_instance_valid(main): return
	var guide := get_first_node_in_group("first_run_guide")
	var lang := root.get_node("Language")
	var wanted := "en" if seed_arg==42 else "ru"
	if lang.current!=wanted:
		if not await click(guide._language): return
	if not await click(guide._skip): return
	if not await hunt(main): return
	var world := root.get_node("World")
	var layout: RefCounted = world.layout
	if not expect(layout.world_radius==94.0 and layout.clearing_radius==14.0 and layout.expanded_run,"ordinary RUN 188m across, altar unchanged, actual seed %s" % seed_arg): return
	var p: CharacterBody3D=main.player
	var routes := main.get_node("World/ForkedOmens")
	var picked := 0 if seed_arg==42 else 1
	var option: Dictionary=routes.options[picked]
	var other: Dictionary=routes.options[1-picked]
	var gate: Vector3=option.gate
	if not expect(option.zone!=other.zone and routes.options[1].trail_metres-routes.options[0].trail_metres>12.0,
			"two genuinely distinct destinations %s %.1fm vs %s %.1fm, window %s" % [option.zone,option.trail_metres,other.zone,other.trail_metres,root.size]): return
	main.waves.active=false
	main.enemy_spawner.clear()
	p.auto_attack=false
	var offered: Array[Dictionary]=[]
	root.get_node("Events").offering_made.connect(func(receipt:Dictionary): offered.append(receipt.duplicate()))
	var mark_seen := false
	main.spawner.omen_spawned.connect(func(c:Node3D,_ticket:int):
		c.state=c.State.TIRED
		c._tired_ms=1e5
		c.set_physics_process(false))
	var path: PackedVector2Array=option.path
	distance=0
	frames=0
	max_speed=0
	if not expect(await _walk(p,PackedVector2Array([Vector2(gate.x,gate.z)]),false),"physical walk onto chosen gate"): return
	await ticks(60)
	if not expect(routes.selection==picked and routes.route_state in [&"reserved",&"tracking"],"real gate hold commits chosen district"): return
	var lit := 0
	for marker in routes._trail:
		if marker.visible: lit+=1
	if not expect(lit>=6,"real world-space seal arrows follow all curves on the extended road (%d)" % lit): return
	# The far quarry cannot spawn from this hub. At each bend the original
	# 5.2s timer may legitimately find a valid local candidate.
	if picked==1:
		if not expect(routes.target_cat==null,"far seal cannot conjure the deep target near the altar"): return
	# Walk part of the actual road, hold briefly to let the regular spawn clock
	# find a quarry in the normal 7.2–28m band.
	for i in path.size()-1:
		if not await _walk(p,PackedVector2Array([path[i]]),false):
			expect(false,"walked real longer chosen road")
			return
		if i>0 and routes.target_cat==null: await ticks(318)
		mark_seen=mark_seen or is_instance_valid(routes.target_cat)
	if not expect(mark_seen and is_instance_valid(routes.target_cat),"normal timer produced the selected quarry en route, not a fictional HUD mark"): return
	carry=routes.target_cat
	var spawn: Vector3=routes.target_spawn_at
	var serial: int=carry.serial
	if not expect(world.zone_at(spawn)==option.zone and spawn.length()>=option.anchor.length()-12.1 and main.spawner.alive_count()<=main.spawner.max_alive,
			"chosen %s spawned %.2fm from altar under original cap, unchosen district never used" % [option.zone,spawn.length()]): return
	if not expect(await _walk(p,PackedVector2Array([path[-1]]),false),"actual district crossroads reached"): return
	if not expect(_near_decor_visible(main,p),"actual district props in camera frustum are not distance-culled"): return
	var journal := main.get_node("PilgrimMapState")
	if not expect(journal.discovered_junctions().has(option.zone) and not journal.discovered_junctions().has(other.zone),"visited map names only the reached district"): return
	var to_cat := Vector2(carry.global_position.x,carry.global_position.z)
	var own := Vector2(p.global_position.x,p.global_position.z)
	var goal := to_cat+(own-to_cat).normalized()*.56
	if not expect(await _walk(p,PackedVector2Array([goal]),false),"walked to the actual spawned cat"): return
	await key(KEY_E)
	for i in 100:
		if p.is_carrying(): break
		await ticks(1)
	if not expect(p.is_carrying() and carry.get_parent()==p.carry_anchor,"E captured selected cat without a free award"): return
	print("OUTBOUND seed ",seed_arg," ",distance,"m active ",frames/60.0,"s; spawn radius ",spawn.length())
	distance=0
	frames=0
	max_speed=0
	var home := path.duplicate()
	home.reverse()
	var throw_radius := 6.5*float(carry.definition.throw_multiplier)
	home.append(home[-1].normalized()*throw_radius)
	if not expect(await _walk(p,home,true) and max_speed<=p.move_speed()*p._carry_factor()+.03,"same quarry returns along the unchanged road and ordinary carry speed"): return
	print("RETURN seed ",seed_arg," ",distance,"m active ",frames/60.0,"s max speed ",max_speed)
	carry.set_physics_process(true)
	await key(KEY_E)
	for i in 180:
		if not offered.is_empty(): break
		await ticks(1)
	if not expect(offered.size()==1 and int(offered[0].id)==serial and not p.is_carrying(),"original ballistic offering scored exact same cat once"): return
	# Unburdened walk to a true outlying viewpoint, along the authored route
	# including a distinct outer ridge junction. It starts at the altar; the
	# test follows real trails and doesn't prescribe an artificial extra lap.
	main.spawner.set_enabled(false)
	var expedition := _expedition_route(layout)
	distance=0
	frames=0
	max_speed=0
	if not expect(expedition.size()>4 and await _walk(p,expedition,false),"walked original footpaths all the way to a real rim spur"): return
	var peak := p.global_position.length()
	if not expect(peak>91.5 and distance>104.0 and frames/60.0>=18 and frames/60.0<31 and max_speed<=p.move_speed()+.03,
			"ACTUAL rim walk %.1fm, %.2fs of movement, radius %.2fm, max speed %.3fm/s" % [distance,frames/60.0,peak,max_speed]): return
	var the_end: Vector2=expedition[-1]
	var visited: Dictionary=journal.discovered_junctions()
	if not expect(visited.values().any(func(pt:Vector3):return Vector2(pt.x,pt.z).distance_to(the_end)<.01),"reached real rim endpoint becomes eligible as a map flag"): return
	if not expect(_near_decor_visible(main,p),"nearby rim scenery remains within real camera/batch visibility range"): return
	# Push against actual static boundary from the clear spur. No teleport.
	movement(xyz(the_end.normalized()))
	await ticks(160)
	_stop_moving()
	if not expect(p.global_position.length()>92.6 and p.global_position.length()<=94.0,"physical outer collision holds the walking player at %.2fm" % p.global_position.length()): return
	print("checks: %d    failures: 0\nRESULT: ALL PASS (%d)" % [checks,seed_arg])
	quit(0)
