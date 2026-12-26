class_name SecondForkComparisonJourneyTree
extends "res://tests/grand_pilgrimage_journey.gd"
## Real F5: selected quarry spawns on the regular clock, real chase road,
## real E catch and ballistic altar receipt. One additional tired golden
## cat is a declared threshold setup fixture; no ledger writes or scene warp.

func _x(v: Vector3) -> Vector2: return Vector2(v.x,v.z)

func _short_hold(p: CharacterBody3D, at: Vector3, direction: Vector2) -> bool:
	if not await _walk(p,PackedVector2Array([_x(at)]),false): return false
	await ticks(14)
	return await _walk(p,PackedVector2Array([_x(at)+direction*2.7]),false)

func _pad_down(axis: JoyAxis,value: float) -> void:
	var event := InputEventJoypadMotion.new()
	event.axis=axis
	event.device=0
	event.axis_value=value
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	await ticks(2)

func _rect(label: Label3D, camera: Camera3D) -> Rect2:
	var dim := label.font.get_multiline_string_size(label.text,HORIZONTAL_ALIGNMENT_CENTER,-1,label.font_size)
	var extent := (dim+Vector2.ONE*(2*label.outline_size))*label.pixel_size*.5
	var bounds := Rect2()
	for i in [-1,1]:
		for j in [-1,1]:
			var corner := label.global_position+camera.global_basis.x*extent.x*float(i)+camera.global_basis.y*extent.y*float(j)
			var screen := camera.unproject_position(corner)
			bounds = Rect2(screen,Vector2.ZERO) if i==-1 and j==-1 else bounds.expand(screen)
	return bounds

func _fits(routes: Node, p: CharacterBody3D, index: int, min_line: float) -> bool:
	var camera := root.get_camera_3d()
	var label: Label3D=routes._gates[index]["label"]
	if camera==null or not label.is_visible_in_tree() or camera.is_position_behind(label.global_position): return false
	var rect := _rect(label,camera)
	var line_height := rect.size.y*root.get_final_transform().get_scale().y/float(label.text.count("\n")+1)
	var head := camera.unproject_position(p.global_position+Vector3.UP*1.6)
	var feet := camera.unproject_position(p.global_position)
	var seal := camera.unproject_position(routes.options[index].gate+Vector3.UP*.15)
	var other: Label3D = routes._gates[1-index]["label"]
	var overlap := other.is_visible_in_tree() and not camera.is_position_behind(other.global_position) and rect.intersects(_rect(other,camera))
	var ok := root.get_visible_rect().grow(-6).encloses(rect) and line_height>=min_line-.25 and not overlap \
		and not rect.has_point(head) and not rect.has_point(feet) and not rect.has_point(seal)
	if not ok:
		print("PROJECTION out ",rect," head ",head," seal ",seal," overlap ",overlap)
	print("LABEL ",root.size," ",label.text.replace("\n"," | ")," physical line px ",line_height)
	return ok

func _observe(routes: Node, p: CharacterBody3D, index: int, ctx: Dictionary) -> bool:
	var label: Label3D=routes._gates[index]["label"]
	var offer: Dictionary=routes.options[index]
	var lang:= root.get_node("Language")
	var access:=root.get_node("Accessibility")
	if not await _walk(p,PackedVector2Array([_x(offer.gate).normalized()*8.0]),false): return false
	await ticks(4)
	for language in ["en","ru"]:
		lang.choose(language)
		for large in [false,true]:
			access.choose_large_text(large)
			for view in [Vector2i(800,600),Vector2i(850,480),Vector2i(1280,720)]:
				root.size=view
				await ticks(4)
				var before_zone: String = routes.tr(routes.DISTRICT_SIGNS.SHORT[ctx.zone])
				var after_zone: String = routes.tr(routes.DISTRICT_SIGNS.SHORT[offer.zone])
				var before_risk: String = routes.tr(routes.DISTRICT_SIGNS.RISK[ctx.zone])
				var after_risk: String = routes.tr(routes.DISTRICT_SIGNS.RISK[offer.zone])
				var feature: String = routes.ROUTE_FEATURES.feature_key(routes.layout,offer.zone)
				if not expect(ctx.zone!=offer.zone and before_risk!=after_risk
					and label.text.contains(routes.tr("PREVIOUS: %s → %s") % [before_zone,after_zone])
					and label.text.contains("%s → %s" % [before_risk,after_risk])
					and label.text.contains(routes.tr(offer.tradeoff))
					and label.text.contains(str(offer.base_energy))
					and (feature.is_empty() or routes.tr(feature).to_upper() in label.text)
					and _fits(routes,p,index,14.0 if large else 12.0),
					"second option %d %s %s; earlier actual district and risk → actual next, feature and costs fit" % [index,language,large]): return false
				if not expect(routes.last_chosen_omen()==ctx and routes.selection==-1 and routes.route_state==routes.AVAILABLE,
					"looking at a sign does not change committed context"): return false
	return true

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
	# A second offering may be needed after the marked cat. Physically catch
	# one additional real cat and deliver it with the original E mechanics.
	var state := root.get_node("RunState")
	var ctx: Dictionary = routes.last_chosen_omen()
	if not expect(ctx.zone==option.zone and routes.chapter==1 and routes.route_state==routes.FULFILLED,"first real receipt holds original chosen affinity"): return
	main.spawner.set_enabled(false)
	var outer := _x(p.global_position).normalized()
	var catch_at := outer*7.8
	var registry:=load("res://scripts/cat/cat_registry.gd")
	if not await _walk(p,PackedVector2Array([catch_at]),false): return
	# Remove interfering ordinary cats only in this test; the quarry above
	# used the normal reservation, timer and original spawn coordinates.
	for c in get_nodes_in_group("cats"):
		if is_instance_valid(c): c.queue_free()
	await ticks(2)
	carry=main.spawner._spawn_at(xyz(catch_at+outer*.55),registry.get_species(&"golden_cat"))
	carry.state=carry.State.TIRED
	carry._tired_ms=1e5
	carry.set_physics_process(false)
	var threshold_id: int=carry.serial
	await key(KEY_E)
	for i in 150:
		if p.is_carrying(): break
		await ticks(1)
	if not expect(p.is_carrying() and carry.get_parent()==p.carry_anchor,"real additional threshold cat caught"): return
	var throw_at := outer*6.5*float(carry.definition.throw_multiplier)
	if not await _walk(p,PackedVector2Array([outer*9.5,throw_at]),true): return
	carry.set_physics_process(true)
	await key(KEY_E)
	for i in 160:
		if offered.size()>1: break
		await ticks(1)
	if not expect(offered.size()==2 and offered[-1].id==threshold_id and offered[-1].source==&"manual_throw"
			and routes.chapter==2 and routes.route_state==routes.AVAILABLE and routes.last_chosen_omen()==ctx,
			"threshold physically delivered by E, opens second but keeps first context"): return
	# Take the legitimate altar blessing through the player's key as necessary.
	for i in 300:
		if not paused:
			await ticks(2)
			if not paused: break
		await key(KEY_1)
		await ticks(5)
	if not expect(not paused,"complete genuine blessing UI via normal input"): return
	var before_energy: int=main.pit.energy
	var ledger_count: int=state.ledger.offerings
	var stream_ids: Array = [state.STREAM_CATS_SPAWN,state.STREAM_CATS_SPAWN_POINT,state.STREAM_WAVES,state.STREAM_UPGRADES,state.STREAM_BLESSINGS,state.STREAM_SACRIFICE_EFFECTS]
	var stream_states: Array=[]
	for id in stream_ids: stream_states.append(state.rng(id).state)
	var access := root.get_node("Accessibility")
	for i in 2:
		if not await _observe(routes,p,i,ctx): return
		var seal: Vector3=routes.options[i].gate
		if not expect(await _short_hold(p,seal,_x(seal).normalized()) and routes.last_chosen_omen()==ctx
				and routes.selection==-1 and not main.spawner.has_reserved_omen(2),"partial hold and exiting seal does not choose"): return
	var refused: Vector3 = routes.options[0].gate
	if not await _walk(p,PackedVector2Array([_x(refused)]),false): return
	await ticks(55)
	if not expect(routes.selection==-1 and routes.last_chosen_omen()==ctx and not main.spawner.has_reserved_omen(2),
			"spawner legitimately refuses disabled reservation; full hold still keeps first context"): return
	await _walk(p,PackedVector2Array([Vector2.ZERO]),false)
	await ticks(4)
	for gate_view in routes._gates:
		var label: Label3D=gate_view.label
		if not expect(not label.text.contains(routes.tr("PREVIOUS: %s → %s").split(":")[0]),"comparison not advertised away from seal"): return
	if not expect(main.pit.energy==before_energy and state.ledger.offerings==ledger_count
			and stream_states==stream_ids.map(func(id: StringName): return state.rng(id).state),
			"all previews/locale/size changes/partial holds consume no reward or gameplay RNG"): return
	access.choose_large_text(false)
	lang.choose("en")
	var chosen_index := 1-picked
	var next: Dictionary = routes.options[chosen_index]
	# Second actual choice uses the controller for seed83 and keyboard for 42.
	main.spawner.set_enabled(true)
	if seed_arg==83:
		var at: Vector2 = _x(next.gate)
		if not await _walk(p,PackedVector2Array([at.normalized()*8.5]),false): return
		var direction := (at-_x(p.global_position)).normalized()
		for i in 48:
			await _pad_down(JOY_AXIS_LEFT_X,direction.x)
			await _pad_down(JOY_AXIS_LEFT_Y,direction.y)
			if _x(p.global_position).distance_to(at)<.35: break
		await _pad_down(JOY_AXIS_LEFT_X,0.0)
		await _pad_down(JOY_AXIS_LEFT_Y,0.0)
	else:
		if not await _walk(p,PackedVector2Array([_x(next.gate)]),false): return
	await ticks(60)
	if not expect(routes.selection==chosen_index and routes.last_chosen_omen()=={"id":next.id,"zone":next.zone}
			and routes.last_chosen_omen()!=ctx and offered.size()==2 and main.pit.energy==before_energy
			and state.ledger.offerings==ledger_count,"only deliberate accepted second hold supersedes first (keyboard or pad), no reward"): return
	await key(KEY_ESCAPE)
	if not await click(main.get_node("PauseMenu")._replay): return
	main=await arrival(MAIN)
	await ticks(8)
	var fresh := main.get_node("World/ForkedOmens")
	if not expect(fresh.chapter==1 and fresh.last_chosen_omen().is_empty() and fresh.selection==-1
			and fresh.options[picked].zone==ctx.zone,"same-seed replay has fresh first choice, no stale comparison"): return
	print("checks: %d    failures: 0\nRESULT: ALL PASS (%d)" % [checks,seed_arg])
	quit(0)
