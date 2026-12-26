class_name GraveyardWatchJourneyTree
extends "res://tests/forest_windfall_journey.gd"
## F5, stock movement/combat, one real wave-born patrol. Isolate other wave
## enemies AFTER real assignment; the bypass avoids this guard, not all waves.
var guard: Node
var alarm_ticks := 0
var combat_ticks := 0
var post_deaths := 0
var post_xp := 0
func _observe() -> void:
	if not is_instance_valid(guard): return
	if guard.watch_alerted: alarm_ticks+=1
	if guard.state in [guard.State.CHASE, guard.State.WINDUP, guard.State.RECOVER] and guard.watch_alerted: combat_ticks+=1

func _visible_from_player(d: Dictionary, p: Node3D) -> bool:
	if not is_instance_valid(guard) or guard.is_dead() or guard.watch_alerted or WorldLayout.GRAVE_WATCH.covers(d,Vector2(p.position.x,p.position.z)):
		print("watch visibility: guard valid=",is_instance_valid(guard)," state=", guard.state_name() if is_instance_valid(guard) else "gone"," player=",p.position)
		return false
	var body_visible := false
	for mesh: MeshInstance3D in guard.model_root.find_children("*","MeshInstance3D",true,false):
		if mesh.mesh!=null and mesh.is_visible_in_tree(): body_visible=true; break
	if not body_visible: return false
	var cam := root.get_camera_3d()
	var target: Vector3 = guard.global_position+Vector3.UP*.75
	var query := PhysicsRayQueryParameters3D.create(cam.global_position,target,1)

	return not cam.is_position_behind(target) and root.get_visible_rect().has_point(cam.unproject_position(target)) \
		and p.get_world_3d().direct_space_state.intersect_ray(query).is_empty() \
		and p.get_node("/root/World").segment_clear(p.global_position,guard.global_position,.18)

func _journey() -> void:
	if not expect(_isolated(),"disposable real F5"): return
	root.size = Vector2i(800,600) if OS.get_cmdline_user_args().has("--run-seed=42") else Vector2i(1280,720)
	await ticks(3)
	var main := await arrival(MAIN)
	if not is_instance_valid(main): return
	var guide := get_first_node_in_group("first_run_guide")
	language=root.get_node("Language")
	requested_language="ru" if OS.get_cmdline_user_args().has("--run-seed=42") else "en"
	if language.current!=requested_language and not await click(guide._language): return
	if not await click(guide._skip): return
	if not await hunt(main): return
	var l: WorldLayout = root.get_node("World").layout
	var d := l.graveyard_watch
	var director: Node = main.waves
	var p: CharacterBody3D = main.player
	var wait_frames := 0
	while wait_frames<900 and not is_instance_valid(guard):
		await ticks(1)
		wait_frames+=1
		guard=get_first_node_in_group("graveyard_sentry") as Node
	if not expect(is_instance_valid(guard) and director.active and director.spawned_by_kind.get(&"shadow_creature",0)>0 \
		and main.enemy_spawner.alive_count()<=director.current_target() and director.max_spawned_in_a_tick<=3,
		"seed %d ordinary HUNT: real melee guard drawn from paid wave ledger in %d ticks, total %d" % [l.seed,wait_frames,director.spawned]): return
	if not expect(not director.is_visible(guard.global_position) and guard.definition.id==&"shadow_creature",
		"unseen post at assignment, existing Feral body, no scripted hazard"): return
	# Fixture only: no positioning/steering/health changes to the chosen enemy.
	director.set_physics_process(false)
	for e in main.enemy_spawner.alive():
		if e!=guard: main.enemy_spawner.remove(e)
	physics_frame.connect(_observe)
	var prev: Vector3 = guard.global_position
	await ticks(60)
	if not expect(prev.distance_to(guard.global_position)>.25 and not guard.watch_alerted,
		"living patrol actually walks between posts before any player approaches"): return
	var map: Node = main.get_node("PilgrimMapState")
	if not expect(map.overview_roads().size()==8 and not map.discovered_junctions().has(&"crypt_watch_inner"),"no preprinted guard aisle or junction id"): return
	if not expect(await _walk(p,d.approach,false),"physically reach the inner fork, no teleport"): return
	var direct: PackedVector2Array = d.short
	var bypass: PackedVector2Array = d.long
	# Fixture: tired heavy cat placed on free ground and caught by genuine E.
	var registry: Script = load("res://scripts/cat/cat_registry.gd")
	carry=main.spawner._spawn_at(xyz(direct[0]+(direct[1]-direct[0]).normalized()*.50),registry.get_species(&"fat_cat"))
	carry.state=carry.State.TIRED
	carry._tired_ms=2000
	await key(KEY_E)
	for i in 100:
		if p.is_carrying(): break
		await ticks(1)
	if not expect(p.is_carrying() and carry.get_parent()==p.carry_anchor and p._carry_factor()<1,"genuine E catch, default heavy carry"): return
	var hp: int = p.get_node("Health").hp
	var back := bypass.duplicate()
	back.reverse()
	var intervals := PackedFloat32Array()

	for i in 2:
		var way := bypass if i==0 else back
		var mouth := 1-i
		distance=0
		if not expect(await _walk(p,way,true) and alarm_ticks==0 and guard.strike_count()==0 and p.get_node("Health").hp==hp,
			"same carried cat traverses actual side trail; guard never notices, strikes or damages"): return
		intervals.append(distance)
		# Approach BOTH entries before any combat. An ordinary cleaver can
		# kill the guard on the first direct crossing; no test-only revival.
		await ticks(12)
		if not expect(_visible_from_player(d,p),"guard's real body visible before choosing, from actual fork %d" % mouth): return
		if not expect(alarm_ticks==0,"time to turn away at the actual fork without committing"): return
	if not expect(map.discovered_junctions().has(&"crypt_watch_inner") and map.discovered_junctions().has(&"crypt_watch_outer"),"junctions discoverable by actual visits"): return
	if not expect(map.junction_label(&"crypt_watch_inner")==("Дозорный проход" if requested_language=="ru" else "Watch aisle")
		and map.junction_label(&"crypt_watch_outer")==("Поворот погребальной тропы" if requested_language=="ru" else "Pallbearers' turn"),"physical discoveries expose both translated names in "+requested_language): return
	var first: int = 0 if l.seed==42 else 1
	if first==1 and not expect(await _walk(p,bypass,true) and alarm_ticks==0,"reach far approach safely"): return
	var guard_id: int = guard.get_instance_id()
	var signal_bus := root.get_node("Events")
	signal_bus.enemy_died.connect(func(e: Node3D,xp: int):
		if e.get_instance_id()==guard_id:
			post_deaths+=1
			post_xp+=xp)
	if not expect(await _walk(p,PackedVector2Array([direct[1-first]]),true) and alarm_ticks>0 and combat_ticks>0,"live patrol notices and chases on centre aisle, direction %d" % first): return
	if not expect(await _walk(p,PackedVector2Array([direct[first]]),true),"same heavy cat crosses the short aisle in the other direction"): return
	if first==1 and not expect(await _walk(p,back,true),"return by the same real side trail"): return
	var home: PackedVector2Array = d.approach.duplicate()
	home.reverse()
	if not expect(await _walk(p,home,true) and await _walk(p,PackedVector2Array([home[-1].normalized()*5.4]),true),"same unmodified heavy cat returns to altar"): return
	director.set_physics_process(true)
	var old_count:int=director.spawned
	# Usually the stock auto-attack already killed it naturally. If not, a
	# declared lethal fixture exercises the exact same health/death handler.
	if is_instance_valid(guard) and not guard.is_dead(): guard.health.apply_damage(guard.health.hp,p)
	if not expect(post_deaths==1 and post_xp==1,"one ordinary shadow death event with standard 1 XP, not a bespoke bonus"): return
	await ticks(340)
	if not expect(get_nodes_in_group("graveyard_sentry").is_empty() and director.spawned>old_count and main.enemy_spawner.alive_count()<=director.current_target(),"post is not refilled, ordinary wave still spawns on budget"): return
	print("seed %d: actual bypass out/back %s m; alert ticks %d, live chase/attack ticks %d" % [l.seed,intervals,alarm_ticks,combat_ticks])
	print("checks: %d    failures: 0\nRESULT: ALL PASS (%d)" % [checks,l.seed])
	quit(0)
