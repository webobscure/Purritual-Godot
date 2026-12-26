class_name RuinsGateJourneyTree
extends "res://tests/forest_windfall_journey.gd"
## Real F5 and directional input, stock physics and speed. The single tired
## heavy cat and waves disabled are declared fixtures, not a supplied warp.
func _push(dir: Vector2, n: int) -> void:
	var d := dir.normalized()
	for a in ["move_left","move_right","move_up","move_down"]: Input.action_release(a)
	if absf(d.x)>.001: Input.action_press("move_right" if d.x>0 else "move_left",absf(d.x))
	if absf(d.y)>.001: Input.action_press("move_down" if d.y>0 else "move_up",absf(d.y))
	await ticks(n)
	for a in ["move_left","move_right","move_up","move_down"]: Input.action_release(a)

## Use the real camera projection and actual shaped label/font metrics rather
## than treating a visible=true world label as proof it fits the small window.
func _in_frame(label: Label3D) -> bool:
	var camera := root.get_camera_3d()
	if camera == null or not label.is_visible_in_tree() or camera.is_position_behind(label.global_position): return false
	var dim := label.font.get_multiline_string_size(label.text,HORIZONTAL_ALIGNMENT_CENTER,-1,label.font_size)
	var extent := (dim+Vector2.ONE*(2*label.outline_size))*label.pixel_size*.5
	var rect := root.get_visible_rect()
	for i in [-1,1]:
		for j in [-1,1]:
			var corner := label.global_position+camera.global_basis.x*extent.x*float(i)+camera.global_basis.y*extent.y*float(j)
			if not rect.has_point(camera.unproject_position(corner)): return false
	return true

func _left_stick(value: float) -> void:
	var event := InputEventJoypadMotion.new()
	event.device = 0
	event.axis = JOY_AXIS_LEFT_X
	event.axis_value = value
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	await ticks(2)

func _journey() -> void:
	if not expect(_isolated(),"disposable F5"): return
	root.size = Vector2i(800,600)
	await ticks(3)
	var main := await arrival(MAIN)
	if not is_instance_valid(main): return
	var guide := get_first_node_in_group("first_run_guide")
	if not await click(guide._skip): return
	if not await hunt(main): return
	main.waves.active = false
	main.enemy_spawner.clear()
	var p: CharacterBody3D = main.player
	var world := root.get_node("World")
	var state := root.get_node("RunState")
	var layout: RefCounted = world.layout
	var seed_id: int = layout.seed
	var g: Dictionary = layout.ruins_gate
	var gate := get_first_node_in_group("ruins_return_gate")
	var journal := main.get_node("PilgrimMapState")
	if not expect(is_instance_valid(gate) and not gate.opened and not g.is_empty(),"ordinary seed %d: real gate starts closed" % seed_id): return
	var f: Vector2 = g.forward
	var at: Vector2 = g.at
	var direct: PackedVector2Array = g.short
	var via: PackedVector2Array = g.long
	var roads: Array = journal.overview_roads()
	if not expect(not journal.discovered_junctions().has(&"ruins_gate") and not roads.has(direct),"no unseen postern or its private cut on the base map"): return
	var ray := PhysicsRayQueryParameters3D.create(xyz(at-f*2)+Vector3.UP*.8,xyz(at+f*2)+Vector3.UP*.8,1)
	var space := p.get_world_3d().direct_space_state
	var closed_hit: Dictionary = space.intersect_ray(ray)
	if not expect(closed_hit.get("collider")==gate.get_node("Portcullis") and not world.segment_clear(xyz(at-f*2),xyz(at+f*2),.4),"same actual grille blocks ray and enemy/cat navigation"): return
	var fork := direct[0]
	var outer := direct[-1]
	var ruins_spoke := PackedVector2Array()
	for s: Dictionary in layout.paths:
		if s.zone==&"ruins": ruins_spoke=s.points
	if not expect(await _walk(p,PackedVector2Array([ruins_spoke[0],fork]),false) and gate._fork_sign.visible,"approach from altar: closed postern marked before committing"): return
	var lang := root.get_node("Language")
	lang.choose("ru")
	if not expect(gate._fork_sign.text.begins_with("КАЛИТКА") and gate._sign.text.contains("РУНЕ") and _in_frame(gate._fork_sign),"Russian near fork sign fits actual 800×600 viewport"): return
	lang.choose("en")
	if not expect(gate._fork_sign.text.contains("BENT ROAD") and _in_frame(gate._fork_sign),"English near fork sign fits actual viewport"): return
	var registry: Script = load("res://scripts/cat/cat_registry.gd")
	carry = main.spawner._spawn_at(xyz(fork+f*.42),registry.get_species(&"fat_cat"))
	carry.state = carry.State.TIRED
	carry._tired_ms = 2000
	await key(KEY_E)
	for i in 100:
		if p.is_carrying(): break
		await ticks(1)
	if not expect(p.is_carrying() and carry.get_parent()==p.carry_anchor and p._carry_factor()<1,"real catch, ordinary carry slowdown"): return
	if not expect(await _walk(p,PackedVector2Array([at-f*2]),true),"walk to home-facing grille"): return
	await _push(f,90)
	var stood := Vector2(p.position.x,p.position.z)
	var along := (stood-at).dot(f)
	if not expect(along < -.48 and along > -1.60 and not gate.opened and p.is_carrying(),"ordinary player carrying cat physically stopped %.2fm before closed bars" % -along): return
	if not expect(await _walk(p,PackedVector2Array([fork]),true),"walk back out, cat never trapped"): return
	distance = 0; frames = 0
	if not expect(await _walk(p,via,true) and not gate.opened and gate._outer_sign.visible and gate._outer_sign.text.contains("CHEVRON") and not journal.discovered_junctions().has(&"ruins_gate"),"signed, unlocked original road reaches ruins with same cat before opening"): return
	lang.choose("ru")
	if not expect(_in_frame(gate._outer_sign) and gate._outer_sign.text.contains("СТРЕЛКЕ"),"Russian outer sign points to the rune and fits actual camera"): return
	lang.choose("en")
	if not expect(_in_frame(gate._outer_sign),"English outer sign fits actual camera"): return
	var long_m := distance
	var long_time := frames
	var switch_at: Vector2 = g.switch_at
	var energy: int = main.pit.energy
	var offerings: int = state.ledger.offerings
	var initial_hp: int = p.health.hp
	if not expect(await _walk(p,PackedVector2Array([switch_at]),true) and not gate.opened and journal.discovered_junctions().has(&"ruins_gate"),"reach actual brass rune from still-open ruins side; no discovery until nearby"): return
	lang.choose("ru")
	if not expect(_in_frame(gate._sign),"Russian switch instruction fits small window on rune"): return
	lang.choose("en")
	if not expect(_in_frame(gate._sign),"English switch instruction fits small window on rune"): return
	await ticks(8)
	await key(KEY_ESCAPE)
	await ticks(70)
	if not expect(paused and not gate.opened,"pause does not finish the switch"): return
	await key(KEY_ESCAPE)
	await _push(f,34)
	if not expect(not gate.opened,"leaving or moving cancels the hold"): return
	if not expect(await _walk(p,PackedVector2Array([switch_at]),true),"return to rune"): return
	# A real axis just outside the controller deadzone barely moves the heavy
	# carrier. It must not be interpreted as a deliberate stationary hold.
	await _left_stick(.231)
	var raw_pad := root.get_node("GamepadControls")
	await ticks(60)
	if not expect(raw_pad.movement().length()>0 and not gate.opened and Vector2(p.position.x,p.position.z).distance_to(switch_at)<gate.PAD_RADIUS,"slight active controller input on the rune does not open it"): return
	await _left_stick(0.0)
	await ticks(68)
	if not expect(gate.opened and main.pit.energy==energy and state.ledger.offerings==offerings and p.health.hp==initial_hp and p.is_carrying(),"stationary carry opens gate without spending cat, HP, energy or offerings"): return
	var anchor: Vector2 = g.fixed[0]
	var fixed_ray := PhysicsRayQueryParameters3D.create(xyz(anchor-f*1.6)+Vector3.UP*.8,xyz(anchor+f*1.6)+Vector3.UP*.8,1)
	if not expect(space.intersect_ray(ray).is_empty() and space.intersect_ray(fixed_ray).get("collider")==gate.get_node("Buttresses")
			and world.segment_clear(xyz(fork),xyz(outer),.4) and not world.is_free(xyz(anchor),.4),"open grille gone from physics and World, adjacent buttress remains"): return
	if not expect(await _walk(p,PackedVector2Array([outer]),true),"arrive at the same outer comparison point"): return
	distance = 0; frames = 0
	if not expect(await _walk(p,PackedVector2Array([fork]),true),"same held cat crosses the open physical gate home"): return
	var cut_m := distance
	var cut_time := frames
	if not expect(cut_m+7<long_m and cut_time+60<long_time,"same cat: old %.2f m/%.2f s vs cut %.2f m/%.2f s" % [long_m,long_time/60.,cut_m,cut_time/60.]): return
	if not expect(await _walk(p,PackedVector2Array([ruins_spoke[0],ruins_spoke[0].normalized()*5.4]),true),"returns all the way to the altar without offering"): return
	if not expect(await _walk(p,PackedVector2Array([ruins_spoke[0],fork,switch_at]),true) and gate.opened,"same opening persists on next visit"): return
	await key(KEY_E)
	if not expect(not p.is_carrying() and gate.opened and main.pit.energy==energy and state.ledger.offerings==offerings,"ordinary E throws the cat at switch with no reward or reclose"): return
	await key(KEY_ESCAPE)
	if not await click(main.get_node("PauseMenu")._replay): return
	main = await arrival(MAIN)
	await ticks(8)
	gate = get_first_node_in_group("ruins_return_gate")
	if not expect(is_instance_valid(gate) and not gate.opened and gate.site==g and state.run_seed==seed_id and not main.get_node("PilgrimMapState").discovered_junctions().has(&"ruins_gate")
			and not world.segment_clear(xyz(fork),xyz(outer),.4),"same-seed replay rebuilds closed gate and clears discovery"): return
	if not await hunt(main): return
	await key(KEY_ESCAPE)
	if not await click(main.get_node("PauseMenu")._restart): return
	main = await arrival(MAIN)
	await ticks(8)
	gate = get_first_node_in_group("ruins_return_gate")
	if not expect(is_instance_valid(gate) and not gate.opened and not main.get_node("PilgrimMapState").discovered_junctions().has(&"ruins_gate"),"new run starts with closed gate and fresh journal"): return
	print("checks: %d    failures: 0\nRESULT: ALL PASS (%d)" % [checks,seed_id])
	quit(0)
