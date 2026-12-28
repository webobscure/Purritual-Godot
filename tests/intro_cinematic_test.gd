extends Node
const Film := preload("res://scenes/presentation/intro_cinematic.tscn")
var checks := 0
var failures := 0
var endings: Array[bool] = []
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures += 1
	print("[PASS] " if ok else "[FAIL] ", label)
func _profile() -> Dictionary:
	var out := {}
	for f in DirAccess.get_files_at("user://"):
		if not f.ends_with(".log"): out[f] = FileAccess.get_sha256("user://"+f)
	return out
func _key(k: Key) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.pressed = true
	get_viewport().push_input(e)
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var original := [RunState.run_number,RunState.run_seed,RunState.ledger,RunState.experience,RunState.upgrades,RunState._streams.duplicate()]
	var files := _profile()
	var film = Film.instantiate()
	add_child(film)
	film.finished.connect(func(skipped: bool): endings.append(skipped))
	check(not film.visible and not film.running,"instantiating never starts gameplay or plays unattended")
	film.start(false)
	check(film.cinema.own_world_3d and film.cinema.world_3d != get_viewport().world_3d,"rendered actors occupy a private 3D world")
	check(film.stage.find_children("*","CollisionObject3D",true,false).is_empty(),"no hitbox, pickup or gameplay bodies in the cinematic")
	check(film.stage.right_socket.bone_name=="dagger" and film.stage.left_socket.bone_name=="arm_L" and film.stage.right_socket!=film.stage.left_socket,"two different native rig sockets")
	check(film.stage.blade.is_visible_in_tree() and film.stage.staff.is_visible_in_tree(),"katana and staff visible together in the opening run")
	var stage = film.stage
	var floor_view: MeshInstance3D = stage.land.get_node_or_null("ForestFloor")
	check(floor_view!=null and floor_view.mesh is ArrayMesh and floor_view.material_override is StandardMaterial3D and floor_view.material_override.vertex_color_use_as_albedo,"actual vertex-coloured district ground instead of theatre flagstones")
	var environment: WorldEnvironment = stage.land.get_node("WorldEnvironment")
	var moon: DirectionalLight3D = stage.land.get_node("Moonlight")
	check(environment.environment.sky!=null and environment.environment.fog_enabled and moon.light_color.is_equal_approx(Palette.MOONLIGHT),"clearing's outdoor sky, fog and moonlight reach the private cinematic world")
	var native_kit := true
	for id in ["pine","log","path_stone","candles_glow","broken_pillar","grass"]:
		var batches: MultiMeshInstance3D = stage.land.get_node_or_null("ForestApproach/"+id)
		if batches==null or batches.multimesh.instance_count<1 or batches.material_override.shader!=WorldBuilder.DECOR_SHADER: native_kit=false
	check(native_kit,"forest, trail and ruined clearing use the exact game decor geometry/material families")
	var axis: Vector3 = -stage.camera.global_basis.z
	check(is_equal_approx(stage.camera.fov,46.0) and rad_to_deg(asin(-axis.y))>37 and rad_to_deg(asin(-axis.y))<43,"opening establishes the playable three-quarter viewpoint and lens")
	var old_x: float = film.stage.hero.position.x
	film._process(2.01)
	check(film.stage.hero.position.x>old_x+2.0 and film.stage._players[film.stage.foes[0]].assigned_animation=="death","forward travel plus contact death, first Feral")
	film._process(2.07)
	check(film.stage.bolt.visible and film.stage.bolt.position.distance_to(film.stage.staff.tip_position())>.03,"second attack travels from the real staff-tip socket")
	film._process(.24)
	check(film.stage._players[film.stage.foes[1]].assigned_animation=="death","second Feral falls after magic reaches it")
	film._process(2.48)
	check(not film.stage.blade.visible and not film.stage.staff.visible and film.stage.cats[0].visible,"weapons put away while carrying the living cat")
	film._process(3.2)
	check(film.stage.cats[0].position.distance_to(film.stage.ALTAR)<.36 and film.stage.cats[1].position.distance_to(film.stage.ALTAR)<.40 and film.stage.sigil.visible,"both cats reach the lit altar")
	check(not film.stage.boss.visible,"boss is withheld until the reverse shot")
	film._process(2)
	check(film.stage.boss.visible and film.stage.blade.visible and film.stage.staff.visible,"real Great One model revealed opposite the armed hero")
	film._process(5)
	check(endings == [false] and not film.running and not film.visible,"natural completion reports once and hides the film")
	film.skip()
	check(endings.size()==1,"double completion cannot route twice")
	for k in [KEY_ESCAPE,KEY_ENTER,KEY_KP_ENTER]:
		film.start(true)
		_key(k)
		check(not film.running and endings.back(),"immediate keyboard skip: %s"%k)
	for b in [JOY_BUTTON_A,JOY_BUTTON_B,JOY_BUTTON_START]:
		film.start(false)
		var event := InputEventJoypadButton.new()
		event.button_index = b
		event.pressed = true
		get_viewport().push_input(event)
		check(not film.running and endings.back(),"immediate controller skip: %s"%b)
	film.start(true)
	film._process(1.9)
	check(not film.stage.slash.visible,"reduced mode suppresses contact streak")
	film.skip_button.pressed.emit()
	check(not film.running,"pointer skip button uses same dismissal")
	Pause.request(&"intro_cinematic_test_hold")
	film.start(false)
	var before: float = film.elapsed
	await get_tree().process_frame
	await get_tree().process_frame
	check(film.elapsed>before and get_tree().paused,"host pause remains; visual clock still advances")
	_key(KEY_ESCAPE)
	check(not film.running and Pause.holds(&"intro_cinematic_test_hold"),"skip never releases another system's pause")
	Pause.release(&"intro_cinematic_test_hold")
	check(original==[RunState.run_number,RunState.run_seed,RunState.ledger,RunState.experience,RunState.upgrades,RunState._streams.duplicate()] and files == _profile(),"no run start, seed stream, progression object, or durable profile mutation")
	await _physical_story(film)
	print("checks: ", checks)
	print("RESULT: ", "ALL PASS" if failures==0 else "FAIL")
	TestExit.quit(get_tree(),0 if failures==0 else 1)

## Audit rendered attachments and articulation at the authored events. These tests
## intentionally inspect GAME geometry/rig sockets, not root positions alone.
func _physical_story(film) -> void:
	film.start(false)
	film.set_process(false)
	var s = film.stage
	var best_hit := INF
	var blade_low := INF
	var grip_error := 0.0
	var solved := 0
	var held_samples := 0
	var hand_gap := 0.0
	var max_reveal_step := 0.0
	var last_eye := Vector3.ZERO
	var min_carry_foot_x := INF
	var max_carry_foot_x := -INF
	var sheath_frames := 0
	var ramp_error := 0.0
	var stone: Array[MeshInstance3D] = []
	var magic_clear := true
	var planted_deltas := PackedFloat32Array()
	var last_boot := {}
	for block: MeshInstance3D in s.land.find_children("*","MeshInstance3D",true,false):
		if block.mesh is BoxMesh and Vector2(block.position.x,block.position.z).distance_to(Vector2(-2.27,-.69))<.025:
			stone.append(block)
	var ramp: MeshInstance3D
	for m: MeshInstance3D in s.land.find_children("*","MeshInstance3D",true,false):
		if m.mesh is BoxMesh and absf(m.basis.z.y)>.15 and absf((m.mesh as BoxMesh).size.x-.58)<.001:
			ramp=m
			break
	check(ramp!=null,"inclined walkway is an actual stage mesh")
	for f in 1008:
		var t := f/60.0
		s.pose(t,false)
		await get_tree().process_frame
		if t>=3.96 and t<=4.36:
			var sk: Skeleton3D = s.foes[1].find_children("*","Skeleton3D",true,false)[0]
			for landmark in ["Head","Chest","Pelvis"]:
				var point := sk.to_global(sk.get_bone_global_pose(sk.find_bone(landmark)).origin)
				for block in stone:
					if block.mesh.get_aabb().intersects_segment(block.to_local(s.camera.global_position),block.to_local(point))!=null:
						magic_clear=false
		var distance: float = s._road(t) if t<5.65 else s._carry_path(t)
		var rate: float = (s._road(t+.001)-s._road(t-.001))*500 if t<5.65 else (s._carry_path(t+.001)-s._carry_path(t-.001))*500
		for side in ["foot_L","foot_R"]:
			var sk: Skeleton3D=s.rig
			var boot := sk.to_global(sk.get_bone_global_pose(sk.find_bone(side)).origin)
			var phase := fposmod(distance/PlayerView.RUN_STANCE_SPEED+.0625-(0.0 if side=="foot_L" else 1./6.),1./3.)
			if side in last_boot and rate>.1 and .0167<phase and phase<.105 and t<8.03 and not (t>5.20 and t<5.65 or t>6.05 and t<6.56):
				planted_deltas.append(boot.distance_to(last_boot[side]))
			last_boot[side]=boot
		if s.blade.is_visible_in_tree():
			var grip: Vector3 = s.blade.global_position
			var edge: Vector3 = s.blade.to_global(Vector3(.091,.894,0))
			blade_low = minf(blade_low,edge.y-s.FLOOR)
			if t>=1.91 and t<=1.98:
				var feral: Skeleton3D = s.foes[0].find_children("*","Skeleton3D",true,false)[0]
				var neck := feral.to_global(feral.get_bone_global_pose(feral.find_bone("Neck")).origin)
				best_hit = minf(best_hit,Geometry3D.get_closest_point_to_segment(neck,grip,edge).distance_to(neck))
			var left_wrist: Vector3 = s.staff.to_global(PlayerView.WeaponGrip.LEFT_WRIST)
			grip_error = maxf(grip_error,left_wrist.distance_to(s.hero.staff_hand_position()))
		if t>=6.16 and t<=7.97:
			held_samples += 1
			var a: PackedVector3Array = s.hero.cradle.rendered_wrists
			var b: PackedVector3Array = s.hero.cradle.rendered_surface
			if a.size()==2 and b.size()==2:
				solved += 1
				hand_gap = maxf(hand_gap,maxf(a[0].distance_to(b[0]),a[1].distance_to(b[1])))
			if s.hero.back_rack.is_visible_in_tree() and s.hero.travelling_staff.mode == s.Staff.Mode.STOWED and not s.staff.visible:
				sheath_frames += 1
			var foot := (s.rig as Skeleton3D).get_bone_global_pose(s.rig.find_bone("foot_L")).origin
			min_carry_foot_x = minf(min_carry_foot_x,foot.z)
			max_carry_foot_x = maxf(max_carry_foot_x,foot.z)
		if ramp != null and t>=6.80 and t<9.60:
			var top := (ramp.mesh as BoxMesh).size.y*.5
			ramp_error = maxf(ramp_error,absf(ramp.to_local(s.cats[1].global_position).y-top))
		if t>10.9:max_reveal_step=maxf(max_reveal_step,s.camera.position.distance_to(last_eye))
		last_eye = s.camera.position
	# In the establishing second of the reverse shot, a cat and the lower
	# edge of the hood are not a stand-in for an actual two-character scene.
	# Check projected rig joints against the matte, not just 3D frustum flags.
	for viewport_size: Vector2i in [Vector2i(1024,576),Vector2i(800,600)]:
		film.cinema.size = viewport_size
		var two_shot := true
		for k in 6:
			s.pose(10.85+k*.14,false)
			var anchors: Array[Vector3] = []
			for joint in ["head","arm_L","arm_R"]:
				anchors.append(s.rig.to_global(s.rig.get_bone_global_pose(s.rig.find_bone(joint)).origin))
			var model = s.boss as GreatOneModel
			anchors.append(model._skeleton.to_global(model._skeleton.get_bone_global_pose(model._skeleton.find_bone("Head")).origin))
			for cat in s.cats: anchors.append(cat.global_position+Vector3.UP*.18)
			for mark in anchors:
				var uv: Vector2 = s.camera.unproject_position(mark)/Vector2(viewport_size)
				if s.camera.is_position_behind(mark) or uv.y<.075 or uv.y>.875 or uv.x<.07 or uv.x>.93: two_shot=false
		check(two_shot,"reveal opens with boss, both cats and actual hero shoulders inside the safe picture at %s"%viewport_size)
	planted_deltas.sort()
	check(planted_deltas.size()>135 and planted_deltas[int(planted_deltas.size()*.95)]<.004,"loaded steps on straight approach and carry: P95 boot displacement below four millimetres per 60 Hz frame")
	check(stone.size()==2 and magic_clear,"both parts of the vigil stone clear the camera-to-foe sightline throughout the second hit")
	check(blade_low>=.01 and best_hit<.12,"planted cut: actual katana tip clears the road, blade crosses Feral neck")
	check(grip_error<.025,"the moulded left cuff lands against the staff glove throughout armed shots")
	check(solved == held_samples and solved>90 and hand_gap<.043,"both palms support animated cat chest/hindquarters on every measured carry frame")
	check(sheath_frames==held_samples and max_carry_foot_x-min_carry_foot_x>.21,"sheathed weapons leave both hands free while boots keep striding under the carry")
	check(ramp_error<.006,"second pilgrim crosses the actual inclined mesh surface, not a ballistic tween")
	check(s.cats[0].position.distance_to(s.cats[1].position)>.60,"cats have separate landing places")
	check(max_reveal_step<.012,"finale of the prologue is one continuous camera move, no giant face cut")
	film.skip()
