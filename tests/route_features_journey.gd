class_name RouteFeaturesJourneyTree
extends "res://tests/newcomer_journey.gd"
## F5 + real movement. Preview on two genuine seals, language + large type
## from actual settings; no random stream, choice, encounter, or energy forced.
const FEATURES := preload("res://scripts/world/route_features.gd")
const FIELDS := {&"forest": &"forest_shortcut", &"swamp": &"swamp_crossing", &"graveyard": &"graveyard_watch", &"ruins": &"ruins_gate"}
const KEYS_TEXT := ["Windfall: cut / cover", "Muddy ford / dry bank", "Watch aisle / detour", "Postern from far side"]

func _snapshot(main: Node,routes: Node) -> Dictionary:
	var rng := {}
	for key in run_state._streams: rng[key]=run_state._streams[key].state
	return {"streams":rng,"options":routes.options.duplicate(true),"selection":routes.selection,
		"hold":Vector2(routes.hold_index,routes.hold_left),"timer":main.spawner._timer,
		"omen":main.spawner._omen.duplicate(true),"energy":main.pit.energy,"ledger":run_state.ledger.journal.duplicate(true)}

func _rect(label: Label3D) -> Rect2:
	var cam := root.get_camera_3d()
	var measure := label.font.get_multiline_string_size(label.text,HORIZONTAL_ALIGNMENT_CENTER,-1,label.font_size)
	var extent := (measure+Vector2.ONE*(2*label.outline_size))*label.pixel_size*.5
	var upper := cam.unproject_position(label.global_position-cam.global_basis.x*extent.x+cam.global_basis.y*extent.y)
	var lower := cam.unproject_position(label.global_position+cam.global_basis.x*extent.x-cam.global_basis.y*extent.y)
	return Rect2(upper,lower-upper).abs()

func _review(routes: Node,index: int,features_expected: bool,p: Node3D) -> bool:
	var label: Label3D = routes._gates[index].label
	var other: Label3D = routes._gates[1-index].label
	var key := FEATURES.feature_key(routes.layout,routes.options[index].zone)
	if not expect(label.is_visible_in_tree() and key.is_empty()!=features_expected
		and label.text.split("\n").size()==(5 if features_expected else 4)
		and (not features_expected or routes.tr(key) in label.text),"selected seal reveals only its actual generated terrain feature"): return false
	for k in KEYS_TEXT:
		if k!=key and not expect(not routes.tr(k) in label.text,"doesn't leak "+k): return false
	var rect := _rect(label)
	var pix := rect.size.y/label.text.split("\n").size()*root.size.y/root.get_visible_rect().size.y
	var cam := root.get_camera_3d()
	var player_head := cam.unproject_position(p.global_position+Vector3.UP*1.35)
	var seal := cam.unproject_position(routes.options[index].gate+Vector3.UP*.18)
	var access := root.get_node("Accessibility")
	print("projection ",rect," viewport ",root.get_visible_rect()," projected line ",pix," head ",player_head," seal ",seal)
	if not expect(root.get_visible_rect().grow(.7).encloses(rect) and not rect.has_point(player_head) and not rect.has_point(seal)
		and not (other.is_visible_in_tree() and rect.intersects(_rect(other))) and label.font_size==access.type_px(32)
		and pix>= (14 if access.large_text else 12),"both nominal text and current camera projection fit, leaving seal/avatar and other visible label clear"): return false
	return true

func _journey() -> void:
	if not expect(_isolated(),"fresh disposable F5 only"): return
	root.size=Vector2i(800,600) if OS.get_cmdline_user_args().has("--run-seed=42") else Vector2i(1280,720)
	run_state=root.get_node("RunState")
	language=root.get_node("Language")
	requested_language="ru" if OS.get_cmdline_user_args().has("--run-seed=42") else "en"
	await ticks(3)
	var main := await arrival(MAIN)
	if not is_instance_valid(main): return
	var guide := get_first_node_in_group("first_run_guide")
	if language.current!=requested_language and not await click(guide._language): return
	if not await click(guide._skip): return
	if not await hunt(main): return
	var routes := get_first_node_in_group("ordinary_omen_route")
	if not expect(is_instance_valid(routes) and routes.selection==-1,"unselected ordinary first fork"): return
	var p: CharacterBody3D=main.player
	# Traversal regression isolates normal world actors, not route state,
	# terrain, UI, timer implementation or the player/altar/physics.
	main.waves.active=false
	main.enemy_spawner.clear()
	# Don't disable CatSpawner: its genuine ticket acceptance is tested.
	var menu: Node=main.get_node("PauseMenu")
	if not expect(routes._offer_text(routes.options[0],false).split("\n").size()==2,"distant sign remains exactly two lines"): return
	for i in 2:
		var option: Dictionary=routes.options[i]
		var gate: Vector3=option.gate
		var approach:=gate-gate.normalized()*2.2
		if not await walk_to(p,approach,.32,600): return
		await ticks(35)
		if not expect(routes.selection==-1 and routes.hold_index==-1 and routes.hold_left==0 and main.pit.energy==0,"reading a nearby seal cannot choose it"): return
		# Real settings action: resize the world sign without changing options.
		var access:=root.get_node("Accessibility")
		await key(KEY_ESCAPE)
		if not await click(menu._settings): return
		if access.large_text and not await click(menu._large_text): return
		await key(KEY_ESCAPE)
		await key(KEY_ESCAPE)
		await ticks(12)
		var key:=FEATURES.feature_key(routes.layout,option.zone)
		if not await _review(routes,i,not key.is_empty(),p): return
		var options_before:Array=routes.options.duplicate(true)
		await key(KEY_ESCAPE)
		if not await click(menu._settings): return
		if not access.large_text and not await click(menu._large_text): return
		await key(KEY_ESCAPE)
		await key(KEY_ESCAPE)
		await ticks(12)
		if not await _review(routes,i,not key.is_empty(),p): return
		if not expect(routes.options==options_before and routes.selection==-1 and routes.hold_left==0 and main.pit.energy==0,"large text changes presentation, not option plan/energy/hold"):return
		var snapshot := _snapshot(main,routes)
		routes._update_labels()
		if not expect(_snapshot(main,routes)==snapshot,"actual live preview refresh consumes no RNG, spawn timer, ticket, energy, receipt or hold"):return
		# Omission fixture: removing only the planner's metadata reproduces
		# feature rejected by preflight. Existing label must immediately omit it.
		var field: StringName=FIELDS[option.zone]
		var original: Dictionary=routes.layout.get(field)
		routes.layout.set(field,{})
		await ticks(3)
		if not await _review(routes,i,false,p): return
		routes.layout.set(field,original)
		await ticks(3)
		if not await _review(routes,i,not key.is_empty(),p):return
		var tangent := Vector3(-gate.z,0,gate.x).normalized()
		for desired in [gate+tangent*3.2-gate.normalized()*2.2,gate+tangent*3.2,gate+tangent*3.2+gate.normalized()*2.2]:
			if not await walk_to(p,desired,.35):return
		await ticks(30)
		if not await _review(routes,i,not key.is_empty(),p):return
	var at: Vector3=routes.options[1].gate
	if not await walk_to(p,at,.21):return
	for tick in range(90):
		if routes.selection==1: break
		await ticks(1)
	if not expect(routes.selection==1 and routes.route_state in [&"reserved",&"tracking"] and main.pit.energy==0,"physical hold still chooses the real offered ticket, no energy grant"):return
	var label: Label3D=routes._gates[1].label
	for feature in KEYS_TEXT:
		if not expect(not routes.tr(feature) in label.text,"terrain preview retires after commitment"):return
	print("checks: %d    failures: 0\nRESULT: ALL PASS (%d)" % [checks,routes.layout.seed])
	quit(0)
