extends "res://tests/ritual_cast_integration_test.gd"
## D20-B: real spawned cultist, actual rig endpoints and camera projection,
## physical RMB/C/dagger/dash/E, no test-only geometry in the playable model.
const CAT := preload("res://scenes/entities/cat.tscn")
const Staff := preload("res://scripts/presentation/ritual_staff_view.gd")
var v: PlayerView
var staff: Staff
var mitt_local: Dictionary = {}
var left_vertices := PackedVector3Array()
var right_vertices := PackedVector3Array()
var original_mesh_id: int = 0
# R reloads this actual test scene. Keep the results and old prop identity
# across the reload, just as run_foundation_test does for the real restart.
static var _restart_pending := false
static var _restart_checks := 0
static var _restart_failures := 0
static var _restart_run := 0
static var _restart_staff_id := 0

func _run() -> void:
	if _restart_pending:
		await _after_paused_restart()
		return
	print("=== RITUAL STAFF / ACTUAL PLAYER ===")
	get_window().size = Vector2i(1280,720)
	await _start_staff()
	if is_instance_valid(staff):
		await _model_and_projection()
		await _equipped_grips()
		await _motion_and_dagger()
		await _actual_cast()
		await _carry_and_throw()
		await _hit_and_cancel()
		_detached_attachment()
		await _restart_while_casting()
	await _finish()

func _finish() -> void:
	await _dispose()
	print("checks: %d    failures: %d\nRESULT: %s" % [checks, failures, "ALL PASS" if failures == 0 else "FAILURES PRESENT"])
	TestExit.quit(get_tree(),0 if failures == 0 else 1)

func _start_staff() -> void:
	await _start()
	v = p._view
	staff = v.ritual_staff
	check("actual MAIN instantiates one procedural staff on the visible PlayerView", is_instance_valid(staff) and staff.get_parent() == v \
		and staff.name == "RitualStaff" and staff.is_visible_in_tree() and staff.mode == Staff.Mode.HELD)
	if is_instance_valid(staff):
		original_mesh_id = staff.mesh.get_instance_id()
		mitt_local.clear()
		# Independent of the socket implementation: recover both mitten centres
		# from the approved GLB's rigidly weighted leather vertices and skin.
		var part := v._model.find_child("*Leather*",true,false) as MeshInstance3D
		if part != null:
			var a := part.mesh.surface_get_arrays(0)
			var points: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var bones: PackedInt32Array = a[Mesh.ARRAY_BONES]
			var lo := {}; var hi := {}
			for j in points.size():
				var bind := bones[j*4]
				var name := String(part.skin.get_bind_name(bind))
				if name not in ["arm_L","arm_R"]: continue
				var pt := part.skin.get_bind_pose(bind) * points[j]
				lo[name] = (lo.get(name,pt) as Vector3).min(pt)
				hi[name] = (hi.get(name,pt) as Vector3).max(pt)
			for name in lo: mitt_local[name] = (lo[name]+hi[name])*0.5
		left_vertices = v.staff_hand.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		right_vertices = v.dagger_hand.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]

func _actual_hand(bone: String = "arm_L") -> Vector3:
	if not mitt_local.has(bone): return Vector3(INF,INF,INF)
	var sk := v.skeleton
	return sk.global_transform * sk.get_bone_global_pose(sk.find_bone(bone)) * (mitt_local[bone] as Vector3)

func _nearest_glove_vertex(hand: MeshInstance3D, vertices: PackedVector3Array, wrist: Vector3) -> float:
	if not wrist.is_finite(): return INF
	var needle := hand.to_local(wrist)
	var result := INF
	for pt in vertices: result = minf(result,pt.distance_squared_to(needle))
	return sqrt(result)

func _grip_error() -> float:
	# Positive distance only if the new visible palm actually floats clear of
	# the original 4-cm leather mitten, not a second copy of the socket formula.
	return maxf(0.0, _nearest_glove_vertex(v.staff_hand,left_vertices,_actual_hand()) - 0.040)

func _blade_error() -> float:
	return maxf(0.0, _nearest_glove_vertex(v.dagger_hand,right_vertices,_actual_hand("arm_R")) - 0.040)

func _equipped_grips() -> void:
	check("both hand landmarks come from the original imported leather skin", mitt_local.size()==2)
	if mitt_local.size()!=2: return
	var okay := true
	# Read the actual wrapped geometry. There must be a finger on each side
	# of the handle (the empty space above the glove is intentionally empty).
	for pair in [[left_vertices,0.027],[right_vertices,0.017]]:
		var contact := [false,false,false,false]
		for pt: Vector3 in pair[0]:
			if absf(pt.y)>0.045: continue
			var r := Vector2(pt.x,pt.z).length()
			if absf(r-float(pair[1]))>0.008: continue
			var quadrant := posmod(floori((atan2(pt.z,pt.x)+PI)/(PI*0.5)),4)
			contact[quadrant]=true
		okay = okay and contact.all(func(on: bool)->bool:return on)
	check("opposing fingers and thumb surround each actual handle on all sides", okay)
	var blade: PackedVector3Array = v.dagger_hand.mesh.surface_get_arrays(1)[Mesh.ARRAY_VERTEX]
	var furthest := Vector3.ZERO
	for pt in blade:
		if pt.y>furthest.y: furthest=pt
	var worst := 0.0; var nearest := INF; var blade_min := INF
	var tracking := 0.0
	for dir in [Vector3.FORWARD,Vector3.BACK,Vector3.LEFT,Vector3.RIGHT]:
		await _ticks(30)
		var prev := v.dagger_hand.global_basis.y.normalized()
		await _tap_mouse(MOUSE_BUTTON_LEFT,p.global_position+dir*4.0)
		for j in 17:
			await _ticks(1); await get_tree().process_frame
			worst = maxf(worst,maxf(_grip_error(),_blade_error()))
			nearest = minf(nearest,_actual_hand().distance_to(staff.grip_position()))
			blade_min = minf(blade_min,v.dagger_hand.to_global(furthest).distance_to(_actual_hand("arm_R")))
			tracking = maxf(tracking,prev.angle_to(v.dagger_hand.global_basis.y.normalized()))
	check("both rendered gloves stay in contact through four cursor-facing swings", worst<0.008, "max visible gap %.4f m" % worst)
	check("staff socket clears the wrist and blade tip extends beyond the right hand", nearest>0.105 and blade_min>0.22, "wrist to staff %.3f m; wrist to tip %.3f m" % [nearest,blade_min])
	check("actual dagger edge swings with its hand rather than remaining in world space", tracking>0.55, "%.1f deg" % rad_to_deg(tracking))

func _projection() -> Vector2:
	var cam := get_viewport().get_camera_3d()
	if cam == null or cam.is_position_behind(staff.tip_position()) or cam.is_position_behind(staff.bottom_position()):
		return Vector2.ZERO
	# The camera returns logical viewport coordinates. Convert to *window* pixels
	# using the same final transform as the actual physical mouse input tests.
	var final := get_viewport().get_final_transform()
	var length := (final * cam.unproject_position(staff.tip_position())).distance_to(final * cam.unproject_position(staff.bottom_position()))
	var crystal: PackedVector3Array = staff.mesh.surface_get_arrays(3)[Mesh.ARRAY_VERTEX]
	var lo := Vector2(INF,INF)
	var hi := Vector2(-INF,-INF)
	for pt in crystal:
		var q := final * cam.unproject_position(staff.global_transform*pt)
		lo = lo.min(q); hi = hi.max(q)
	return Vector2(length,(hi-lo).x)

func _model_and_projection() -> void:
	var aabb := staff.mesh.get_aabb()
	var triangles := staff.mesh.get_faces().size()/3
	check("one rigid four-surface staff, two gloves and eight skinned body parts, explicit V4 <=1800-triangle budget", staff.mesh.get_surface_count() == 4 \
		and v._model.find_children("*","MeshInstance3D",true,false).size() == 8 \
		and v.find_children("*","MeshInstance3D",true,false).size() == 11 \
		and staff.skin == null and staff.find_children("*","CollisionObject3D",true,false).is_empty() \
		and v.parts == 8 and triangles <= 1800 and triangles > 100, "staff triangles %d" % triangles)
	check("real model has readable grip-to-crown dimensions, flat finite geometry and no added light", absf(aabb.position.y - Staff.BOTTOM_Y)<0.002 \
		and absf(aabb.end.y-Staff.TIP_Y)<0.002 and aabb.size.x > 0.26 and aabb.size.z > 0.25 \
		and staff.find_children("*","Light3D",true,false).is_empty(), str(aabb))
	var finite := true
	for s in staff.mesh.get_surface_count():
		var arr := staff.mesh.surface_get_arrays(s)
		var positions: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		finite = finite and positions.size() == normals.size() and positions.size()%3 == 0
		for i in positions.size():
			finite = finite and positions[i].is_finite() and normals[i].is_finite() and absf(normals[i].length()-1.0)<0.01
	check("all four actual surfaces have finite nondegenerate face normals", finite)
	var other := PlayerView.new()
	other.position = Vector3(20,0,20)
	add_child(other)
	await _ticks(2)
	var other_staff: Staff = other.ritual_staff
	check("one shared staff geometry and static materials, isolated mutable crystals", other_staff.mesh == staff.mesh \
		and other_staff.get_surface_override_material(0) == staff.get_surface_override_material(0) \
		and other_staff.get_surface_override_material(3) != staff.get_surface_override_material(3))
	other.begin_staff_cast(0.18,Vector3.RIGHT)
	other_staff.advance_cast(0.18)
	check("another rig charging cannot light this player's crown", other_staff.crystal_energy() > staff.crystal_energy()+0.5 \
		and staff.phase == Staff.Phase.IDLE)
	# Keep the reference alive through the projection probes, then explicitly
	# exercise its clean teardown while the real player and shared mesh stay.
	v.glow = false
	check("existing no-glow review mode disables crystal emission immediately", is_zero_approx(staff.crystal_energy()) and staff.visible)
	v.glow = true
	check("normal view restores idle teal emission", absf(staff.crystal_energy()-Staff.BASE_EMISSION)<0.001)
	for size in [Vector2i(800,600),Vector2i(1280,720)]:
		get_window().size = size
		await _ticks(6)
		var projected := _projection()
		check("actual gameplay camera %dx%d reads full staff and separate crystal" % [size.x,size.y], projected.x >= 16.0 and projected.y >= 3.0, \
			"shaft %.1f px, crystal %.1f px" % [projected.x,projected.y])
	get_window().size = Vector2i(1280,720)
	await _ticks(3)
	other.queue_free()
	await _ticks(3)
	check("idle wrist cuff overlaps actual rendered left mitten", _grip_error()<0.003 and staff.bottom_position().y>p.global_position.y+0.02, "error %.5f m" % _grip_error())

func _sample_attachment(n: int) -> Vector2:
	var error := 0.0
	var clearance := INF
	for i in n:
		await _ticks(1)
		await get_tree().process_frame
		if staff.mode != Staff.Mode.HELD or not staff.is_visible_in_tree(): error = INF; continue
		error = maxf(error,maxf(_grip_error(),_blade_error()))
		# Actual AABB corners, conservative clearance of every staff vertex.
		var box := staff.mesh.get_aabb()
		for corner in 8:
			var y := (staff.global_transform * box.get_endpoint(corner)).y - p.global_position.y
			clearance = minf(clearance,y)
	return Vector2(error,clearance)

func _motion_and_dagger() -> void:
	Input.action_press("move_right")
	var run := await _sample_attachment(25)
	Input.action_release("move_right")
	check("real locomotion keeps staff on hand with no floor clipping", run.x < 0.02 and run.y >= 0.0, "max %.4f m; clearance %.3f m" % [run.x,run.y])
	await _ticks(8)
	p.model_root.rotation.y = 0.0
	await _tap_key(KEY_SHIFT)
	var dash := await _sample_attachment(12)
	check("real dash keeps free hand prop attached and above ground", dash.x < 0.02 and dash.y >= 0.0, "max %.4f m; clearance %.3f m" % [dash.x,dash.y])
	await _ticks(10)
	var count := v.attacks
	await _tap_mouse(MOUSE_BUTTON_LEFT,p.global_position+Vector3.RIGHT*3.0)
	var attack := await _sample_attachment(22)
	check("right dagger swing leaves staff attached only to free arm without new attack", v.attacks == count+1 and attack.x<0.02 \
		and attack.y>=0.0 and staff.phase == Staff.Phase.IDLE, "max %.4f m; clearance %.3f m" % [attack.x,attack.y])
	check("all movement and attacks preserve the single retained mesh", staff.mesh.get_instance_id()==original_mesh_id \
		and p.find_children("RitualStaff","",true,false).size()==1)

func _actual_cast() -> void:
	await _start_staff()
	if not is_instance_valid(staff): return
	var enemy := _dummy(Vector3(0,0,-1.25))
	var aim_world := p.global_position+Vector3.FORWARD*4.0
	await _tap_mouse(MOUSE_BUTTON_RIGHT,aim_world)
	check("accepted physical RMB starts real staff windup and commits same aim", p.ritual_cast.pending and staff.phase == Staff.Phase.WINDUP \
		and staff.aim.dot(p.ritual_cast.direction)>0.999 and staff.visible)
	await _ticks(5)
	await get_tree().process_frame
	check("crown charges during actual windup and grip remains on rendered gesture", staff.charge>0.15 and staff.phase==Staff.Phase.WINDUP \
		and staff.crystal_energy()>Staff.BASE_EMISSION and _grip_error()<0.02 and enemy.health.hp==100)
	var age := staff.age
	var charge := staff.charge
	var energy := staff.crystal_energy()
	var left: float = p.ritual_cast.windup_left
	Pause.request(&"staff_test")
	await _ticks(25)
	check("pause freezes real pending cast, crown and pose", staff.age==age and staff.charge==charge and staff.crystal_energy()==energy \
		and p.ritual_cast.windup_left==left and staff.phase==Staff.Phase.WINDUP)
	Pause.release(&"staff_test")
	# Concurrent ordinary dagger remains the same 12 HP, independent clock.
	await _tap_mouse(MOUSE_BUTTON_LEFT,enemy.global_position)
	for i in 45:
		if not p.ritual_cast.pending: break
		await _ticks(1)
	check("real ritual release alone flashes crown; simultaneous dagger remains a separate attack", staff.phase==Staff.Phase.RELEASED \
		and staff.crystal_energy()>Staff.WINDUP_EMISSION and staff.visible and v.attacks==1)
	await _ticks(30)
	check("after release idle staff remains visible, and exactly 16+12 damage landed", staff.phase==Staff.Phase.IDLE and staff.mode==Staff.Mode.HELD \
		and absf(staff.crystal_energy()-Staff.BASE_EMISSION)<0.001 and enemy.health.hp==72 and _hits(enemy,16)==1 and _hits(enemy,12)==1)
	var id := staff.mesh.get_instance_id()
	await _tap_mouse(MOUSE_BUTTON_RIGHT,aim_world)
	check("cooling-down RMB does not relight or allocate staff", staff.phase == Staff.Phase.IDLE and staff.mesh.get_instance_id()==id)
	await _cooldown()
	p.model_root.rotation.y = 0.0
	await _tap_key(KEY_C)
	check("physical C has same staff lifecycle", staff.phase==Staff.Phase.WINDUP and staff.aim.dot(Vector3.FORWARD)>0.95)
	RunState.begin_run(RunState.Mode.RUN,643)
	check("same-player run reset clears old staff aim, charge and cast immediately", staff.phase==Staff.Phase.IDLE and staff.aim==Vector3.ZERO \
		and not p.ritual_cast.pending and staff.mesh.get_instance_id()==id and staff.visible)

func _cat_at(at: Vector3) -> Node3D:
	var cat: Node3D = CAT.instantiate()
	cat.definition = CatRegistry.get_species(CatRegistry.NORMAL)
	main.add_child(cat)
	cat.global_position = at
	cat.state = cat.State.TIRED
	cat._tired_ms = 100000.0
	cat.set_physics_process(false)
	return cat

func _carry_and_throw() -> void:
	await _start_staff()
	if not is_instance_valid(staff): return
	main.waves.active=false
	main.modals.process_mode=Node.PROCESS_MODE_DISABLED
	main.level_up.process_mode=Node.PROCESS_MODE_DISABLED
	main.blessing_screen.process_mode=Node.PROCESS_MODE_DISABLED
	var observations: Array = []
	var watch := func(held: bool) -> void: observations.append([held,staff.visible,staff.mode])
	Events.player_carry_changed.connect(watch)
	var cat := _cat_at(p.global_position+Vector3.RIGHT*0.70)
	await _ticks(2)
	await _tap_key(KEY_E)
	for i in 90:
		if p.is_carrying(): break
		await _ticks(1)
	check("real E catch dismisses staff synchronously before two-handed cradle", p.is_carrying() and p._carried_cat==cat \
		and not observations.is_empty() and observations[-1]==[true,false,Staff.Mode.HIDDEN] and not staff.visible)
	await _ticks(10)
	var held := v.held()
	check("carried cat remains the existing held visual and staff stays hidden", held==cat.presentation() and not staff.visible and not v.dagger_hand.visible)
	await _tap_key(KEY_C)
	check("ritual while carrying is still committed, but staff cannot pass through cat", p.ritual_cast.pending \
		and staff.phase==Staff.Phase.WINDUP and not staff.visible)
	await _ticks(4)
	await _tap_key(KEY_E)
	check("actual E throw restores stowed staff synchronously instead of in throwing hands", not p.is_carrying() \
		and not observations.is_empty() and observations[-1]==[false,true,Staff.Mode.STOWED] and staff.visible)
	await _ticks(50)
	check("after offering clip staff returns to original free hand, same mesh and no lingering glow", staff.mode==Staff.Mode.HELD \
		and staff.visible and _grip_error()<0.02 and staff.mesh.get_instance_id()==original_mesh_id and staff.phase==Staff.Phase.IDLE)
	Events.player_carry_changed.disconnect(watch)

func _hit_and_cancel() -> void:
	await _start_staff()
	if not is_instance_valid(staff): return
	p.model_root.rotation.y=0.0
	var enemy := _dummy(Vector3(0,0,-3.0))
	await _tap_key(KEY_C)
	p.health.apply_damage(1)
	check("actual accepted flinch stows staff and cancels just arm gesture, not real spell", p.ritual_cast.pending \
		and v.ritual_gesture_phase==v.RitualGesturePhase.IDLE and staff.phase==Staff.Phase.WINDUP and staff.mode==Staff.Mode.STOWED)
	for i in 90:
		if not p.ritual_cast.pending: break
		await _ticks(1)
	check("real release still lights stowed crown after interrupted gesture", staff.phase==Staff.Phase.RELEASED \
		and staff.crystal_energy()>Staff.WINDUP_EMISSION and enemy.health.hp==84)
	await _cooldown()
	await _tap_key(KEY_C)
	p.control_enabled=false
	check("control cancellation clears crown synchronously without changing spent ritual recovery", staff.phase==Staff.Phase.IDLE \
		and not p.ritual_cast.pending and p.ritual_cast.remaining>0 and absf(staff.crystal_energy()-Staff.BASE_EMISSION)<0.001)
	p.control_enabled=true
	await _cooldown()
	await _tap_key(KEY_C)
	p.health._invuln_left=0.0
	p.health.apply_damage(p.health.hp)
	check("actual death dismisses staff and pending crown immediately", v.dead and not staff.visible and staff.mode==Staff.Mode.HIDDEN \
		and staff.phase==Staff.Phase.IDLE and not p.ritual_cast.pending)
	await _ticks(20)
	check("no late release resurrects staff during defeat", not staff.visible and staff.phase==Staff.Phase.IDLE and main.flow.state_name()=="DEFEAT")


func _detached_attachment() -> void:
	var other := PlayerView.new()
	other.position = Vector3(20,0,20)
	add_child(other)
	var prop := other.ritual_staff
	var rig := other.skeleton
	# Simulate the exact late Skeleton3D callback ordering observed on R:
	# the referenced rig still exists but its world transform no longer does.
	rig.get_parent().remove_child(rig)
	var before := prop.global_transform
	rig.skeleton_updated.emit()
	check("late detached-rig update cannot relocate the live prop", prop.global_transform.is_equal_approx(before) \
		and other.staff_hand_position().is_equal_approx(other.global_position))
	remove_child(other)
	other._place_staff()
	prop.place(Transform3D.IDENTITY, Staff.Mode.HELD)
	check("detached view and prop use safe world-space fallbacks and remain hidden", other.staff_hand_position()==Vector3.ZERO \
		and prop.grip_position()==Vector3.ZERO and prop.tip_position()==Vector3.ZERO and prop.bottom_position()==Vector3.ZERO \
		and prop.mode==Staff.Mode.HIDDEN and not prop.visible)
	other.free()
	rig.free()

func _restart_while_casting() -> void:
	await _start_staff()
	if not is_instance_valid(staff): return
	await _tap_key(KEY_C)
	Pause.request(&"staff_restart_test")
	Events.hit_stop.emit(10000.0)
	check("actual ritual is committed when the paused scene is about to restart", get_tree().paused \
		and p.ritual_cast.pending and staff.phase==Staff.Phase.WINDUP and staff.visible)
	_restart_pending = true
	_restart_checks = checks
	_restart_failures = failures
	_restart_run = RunState.run_number
	_restart_staff_id = staff.get_instance_id()
	# The production DebugOverlay polls the actual physical R action even while
	# the game is paused. Release it only after the new scene has entered.
	var e := InputEventKey.new()
	e.physical_keycode = KEY_R
	e.keycode = KEY_R
	e.pressed = true
	Input.parse_input_event(e)
	Input.flush_buffered_events()
	for i in 60:
		await get_tree().process_frame
	_release_restart()
	_restart_pending = false
	check("physical R reloads the scene while paused with a cast", false, "scene did not reload")

func _release_restart() -> void:
	var e := InputEventKey.new()
	e.physical_keycode = KEY_R
	e.keycode = KEY_R
	e.pressed = false
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func _after_paused_restart() -> void:
	_restart_pending = false
	checks = _restart_checks
	failures = _restart_failures
	_release_restart()
	check("physical R reloads the scene while paused with a cast", not get_tree().paused \
		and not Pause.is_paused() and is_equal_approx(Engine.time_scale,1.0))
	await _start_staff()
	if is_instance_valid(staff):
		check("fresh run has one healthy idle staff, old prop gone and original charge", RunState.run_number>_restart_run \
			and not is_instance_id_valid(_restart_staff_id) and staff.mode==Staff.Mode.HELD \
			and staff.phase==Staff.Phase.IDLE and staff.aim==Vector3.ZERO and staff.is_visible_in_tree() \
			and absf(staff.crystal_energy()-Staff.BASE_EMISSION)<0.001 and _grip_error()<0.02 \
			and p.find_children("RitualStaff","",true,false).size()==1)
	await _finish()
