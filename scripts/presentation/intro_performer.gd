extends PlayerView
## The actual playable view, without a controller. The director supplies the
## distance travelled, not a second animation clock. Keep the gameplay skin,
## hand meshes, two-palm cradle solve and spring cloth on their normal rig.

var back_rack := Node3D.new()
var travelling_staff := RitualStaffScript.new()

func _ready() -> void:
	super._ready()
	set_katana_visible(true)
	skeleton.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL
	back_rack.name = "TravelHarness"
	add_child(back_rack)
	back_rack.visible = false
	back_rack.add_child(travelling_staff)
	# A dark closed scabbard, brass mouth and wrapped hilt, on the belt.
	# Avoid a second exposed blade crossing the silhouette of the cat.
	var craft := preload("res://scripts/presentation/field_armament_models.gd")
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = .81
	st.set_material(mat)
	craft._rod(st,Vector3(0,.04,0),Vector3(-.05,-.76,0),.040,.021,Color("483a40"))
	craft._rod(st,Vector3(0,.04,0),Vector3(0,.07,0),.052,.052,Color("a58b59"))
	craft._rod(st,Vector3(0,.07,0),Vector3(0,.24,0),.019,.016,Color("60444a"))
	for k in 5: craft._rod(st,Vector3(0,.082+k*.03,0),Vector3(0,.09+k*.03,0),.022,.022,Color("a07d68"))
	var cover := MeshInstance3D.new()
	cover.name = "SheathedKatana"
	cover.mesh = st.commit()
	cover.position = Vector3(-.20,.79,.25)
	cover.rotation = Vector3(-.29,0,.32)
	back_rack.add_child(cover)
	tree.active = false
	anim_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	set_process(false)

func _let_go() -> void:
	# The live player reparents the cat visual to a gameplay anchor on release;
	# here its existing parent is the stage, so don't tween to the world origin.
	_held = null
	_held_placed = false
	if is_instance_valid(cradle): cradle.release()

func base_pose(t: float, distance: float, speed: float, carrying_now: bool) -> void:
	# Clips contain *sparse* tracks. Reset once before layering, or an arm
	# or a folded dagger can retain its previous movie's pose after replay.
	skeleton.reset_bone_poses()
	_sample(&"idle",fposmod(t,2.0),1.0)
	var take := anim_player.get_animation(&"run")
	var clock := fposmod(distance/RUN_STANCE_SPEED+.0625,take.length)
	var gain := smoothstep(.015,.85,speed)
	_sample(&"run",clock,gain)
	# Scale the lift of the swing foot as we brake, but never blend its XZ
	# to the idle position. Blending horizontal tracks by instantaneous
	# speed made the "planted" boot scoot at the exact moment of bracing.
	# Keep this same distance clock through the slow start of the carry.
	for part in ["foot_L","foot_R"]:
		var joint := skeleton.find_bone(part)
		var track := take.find_track(NodePath("%s:%s"%[SKEL,part]),Animation.TYPE_POSITION_3D)
		var pos := take.position_track_interpolate(track,clock)
		pos.y = lerpf(skeleton.get_bone_rest(joint).origin.y,pos.y,gain)
		skeleton.set_bone_pose_position(joint,pos)
	if carrying_now: _sample(&"carry",fposmod(t,1.0),1.0)
	set_pose(POSE_MOVE if gain>.01 else POSE_IDLE,gain,carrying_now)
	lag.body_velocity = Vector3(0,0,speed)

func _sample(clip: StringName, phase: float, weight: float) -> void:
	if weight <= 0.0001: return
	var take := anim_player.get_animation(clip)
	for i in take.get_track_count():
		var path := take.track_get_path(i)
		if path.get_subname_count() == 0: continue
		var b := skeleton.find_bone(path.get_subname(0))
		if b < 0: continue
		# Godot adds a constant reference track for bones animated by OTHER
		# takes. Never let a carried cat or an attack pin the feet at bind pose.
		var part := String(path.get_subname(0))
		if clip == &"carry" and part not in ["spine","head","arm_L","arm_R","dagger"]: continue
		if clip == &"attack" and part not in ["spine","head","arm_R"]: continue
		match take.track_get_type(i):
			Animation.TYPE_POSITION_3D:
				skeleton.set_bone_pose_position(b,skeleton.get_bone_pose_position(b).lerp(take.position_track_interpolate(i,phase),weight))
			Animation.TYPE_ROTATION_3D:
				skeleton.set_bone_pose_rotation(b,skeleton.get_bone_pose_rotation(b).slerp(take.rotation_track_interpolate(i,phase),weight))
			Animation.TYPE_SCALE_3D:
				skeleton.set_bone_pose_scale(b,skeleton.get_bone_pose_scale(b).lerp(take.scale_track_interpolate(i,phase),weight))

func lower_spine(pitch: float, head_pitch: float) -> void:
	# Tilt above the planted hips, not the whole model around the world origin.
	for item in [["spine",pitch],["head",head_pitch]]:
		var b := skeleton.find_bone(item[0])
		var q := skeleton.get_bone_pose_rotation(b)
		skeleton.set_bone_pose_rotation(b,q*Quaternion(Vector3.RIGHT,deg_to_rad(float(item[1]))))

func guard(angle: float) -> void:
	# Keep the edge clear of stone by rotating the whole upper arm, cuff,
	# palm and weapon together. No free-floating prop pitch about the hilt.
	var b := skeleton.find_bone("arm_R")
	var parent := skeleton.get_bone_parent(b)
	var q := skeleton.get_bone_global_pose(parent).basis.orthonormalized().get_rotation_quaternion()
	var delta_q := Quaternion(Vector3.RIGHT,deg_to_rad(-angle))
	skeleton.set_bone_pose_rotation(b,(q.inverse()*delta_q*q*skeleton.get_bone_pose_rotation(b)).normalized())

func pack_weapons(stowed: bool) -> void:
	back_rack.visible = stowed
	if not stowed:
		travelling_staff.place(Transform3D.IDENTITY,RitualStaffScript.Mode.HIDDEN)
		return
	var armature := skeleton.global_transform*skeleton.get_bone_global_pose(skeleton.find_bone("spine"))
	var axis := (global_basis*Vector3(.34,.88,.36)).normalized()
	var outward := (global_basis*Vector3.BACK).slide(axis).normalized()
	var grip := armature.origin+global_basis*Vector3(-.06,-.18,.27)
	travelling_staff.place(Transform3D(Basis(axis.cross(outward),axis,outward),grip),RitualStaffScript.Mode.STOWED)
	travelling_staff.set_glow_enabled(false)
