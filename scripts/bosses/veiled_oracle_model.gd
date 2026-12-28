extends BossModel
## The Veiled Oracle: an original anatomical Sphynx baked offline as one continuous
## skinned surface. The procedural presentation rig and its clearance/attack anchors
## stay independent of the sculpt. No runtime mesh generation or changes to combat.
const FUR_LAYER := 1 << 11
const GLB := preload("res://assets/models/great_one/oracle/oracle_natural.glb")
var _rig: Node3D
var _head: Node3D
var _tail: Node3D
const STRIDE_M := 1.66
var _legs: Array[Node3D] = []
var _hip_heights: Array[float] = []
var _ears: Array[Node3D] = []
var _spheres: Array = []
var _paw: Node3D
var _skin: StandardMaterial3D
var _shade: StandardMaterial3D
var _eye: StandardMaterial3D
var _aura: OmniLight3D
var _skeleton: Skeleton3D
var _drivers: Array[Node3D] = []
var _bones: Array[int] = []
var _state := STATE_IDLE
var _elapsed := 0.0
var _total := 1.0
var _flash := 0.0
var _annulus := false

static func _pivot(parent: Node3D, label: String, at: Vector3) -> Node3D:
	var node := Node3D.new()
	node.name = label
	node.position = at
	parent.add_child(node)
	return node

func _anchor(parent: Node3D, label: String, at: Vector3, radius: float) -> Node3D:
	var anchor := _pivot(parent, label, at)
	_spheres.append([anchor, radius])
	return anchor

func _ready() -> void:
	_rig = _pivot(self, "OracleRig", Vector3.ZERO)
	# Exact legacy exclusion spheres, ordering and transform pivots. These have
	# never been collision shapes or the authority for the committed pulse.
	_anchor(_rig, "LongRibcage", Vector3(0, 1.86, .24), 1.25)
	_anchor(_rig, "Shoulders", Vector3(0, 2.03, -.70), 1.22)
	_anchor(_rig, "Haunch", Vector3(0, 1.70, 1.13), 1.05)
	_anchor(_rig, "BareNeck", (Vector3(0, 1.97, -.87) + Vector3(0, 2.93, -1.08)) * .5, .68)
	_head = _pivot(_rig, "HeadPivot", Vector3(0, 3.02, -1.08))
	_anchor(_head, "AngularSkull", Vector3(0, .06, -.08), .8)
	for side: float in [-1., 1.]:
		var ear := _pivot(_head, "HighEar", Vector3(.52 * side, .39, .03))
		_anchor(ear, "EarClearance", Vector3.ZERO, 1.05)
		_ears.append(ear)
	for fore in [true, false]:
		for side: float in [-1., 1.]:
			var y := 2.04 if fore else 1.70
			var hip := _pivot(_rig, "FrontLeg" if fore else "HindLeg", Vector3(.88 * side, y, -.82 if fore else 1.00))
			var knee := Vector3(.30 * side, -.98 if fore else -.48, -.10 if fore else .50)
			var foot := Vector3(.40 * side, -y + .19, -.38 if fore else .10)
			_anchor(hip, "Upper", knee * .5, .45)
			_anchor(hip, "Lower", (knee + foot) * .5, .34)
			var paw := _anchor(hip, "Paw", foot + Vector3(0, 0, -.14), .44)
			if fore and side > 0.: _paw = paw
			_legs.append(hip)
			_hip_heights.append(hip.position.y)
	_tail = _pivot(_rig, "WhipTail", Vector3(0, 1.82, 1.57))
	var path := [Vector3.ZERO, Vector3(.10,-.28,.54), Vector3(.45,-.55,1.), Vector3(.86,-.45,1.19), Vector3(1.06,-.06,1.10), Vector3(.93,.27,.88), Vector3(.65,.43,.78)]
	for i in path.size()-1:
		var radius := lerpf(.20,.045,float(i)/(path.size()-1))
		var span:float = path[i].distance_to(path[i+1])
		_anchor(_tail,"TailSegment",(path[i]+path[i+1])*.5,radius+.5*span+.05)
	var art := GLB.instantiate() as Node3D
	_rig.add_child(art)
	var skeletons := art.find_children("*", "Skeleton3D", true, false)
	_skeleton = skeletons[0] as Skeleton3D
	var bone_names := ["Head", "Ear_L", "Ear_R", "ForeL", "ForeR", "HindL", "HindR", "Tail"]
	_drivers.assign([_head, _ears[0], _ears[1], _legs[0], _legs[1], _legs[2], _legs[3], _tail])
	for b in bone_names:
		_bones.append(_skeleton.find_bone(b))
	# Import retains raw linear COLOR_0; own per-instance materials for flash/aura.
	var owned := {}
	for mesh: MeshInstance3D in art.find_children("*", "MeshInstance3D", true, false):
		mesh.layers = FUR_LAYER
		for surf in mesh.mesh.get_surface_count():
			var raw := mesh.get_active_material(surf) as StandardMaterial3D
			if not owned.has(raw):
				var mat := raw.duplicate() as StandardMaterial3D
				mat.vertex_color_use_as_albedo = true
				mat.vertex_color_is_srgb = false
				owned[raw] = mat
				if raw.resource_name == "OracleSkin": _skin = mat
				elif raw.resource_name == "OracleFace": _shade = mat
				elif raw.resource_name == "OracleIris":
					_eye = mat
					_eye.emission_enabled = true
					_eye.emission_energy_multiplier = .055
			mesh.set_surface_override_material(surf, owned[raw])
	var shadow := BlobShadow.create(2.6,.68)
	add_child(shadow)
	shadow.position = Vector3(0,.08,.15)
	var key := OmniLight3D.new()
	key.name = "OracleKey"
	key.position = Vector3(-2.,5.2,-4.1)
	key.omni_range = 11.
	key.light_energy = 3.65
	key.light_color = Color("#e8d8dd")
	key.light_cull_mask = FUR_LAYER
	key.shadow_enabled = false
	add_child(key)
	_aura = OmniLight3D.new()
	_aura.name = "SealAura"
	_aura.position = Vector3(0,1.10,0)
	_aura.omni_range = 7.
	_aura.light_energy = 1.4
	_aura.light_cull_mask = 0xFFFFF & ~FUR_LAYER
	_aura.shadow_enabled = false
	add_child(_aura)
	set_phase_aura(Balance.ORACLE_PHASES[0]["aura"])

func play_state(state: String, duration_ms: float = 0.0) -> void:
	_state = state
	_elapsed = 0.0
	_total = maxf(0.01, duration_ms / 1000.0) if duration_ms > 0.0 else 1.2

func current_state() -> String:
	return _state

func set_pulse_kind(annulus: bool) -> void:
	_annulus = annulus

func set_facing(yaw: float, delta: float) -> void:
	rotation.y = lerp_angle(rotation.y, yaw, clampf(7.0 * delta, 0.0, 1.0))

func set_phase_aura(colour: Color) -> void:
	if _aura != null:
		_aura.light_color = colour
	if _eye != null:
		_eye.emission = Color(1.0, 0.78, 0.28).lerp(colour, 0.30)

func flash_hit() -> void:
	_flash = Balance.BOSS_HIT_REACTION_MS / 1000.0

func paw_tip_position() -> Vector3:
	return _paw.global_position if is_instance_valid(_paw) else global_position

func body_points() -> Array[Vector4]:
	var out: Array[Vector4] = []
	for entry in _spheres:
		if is_instance_valid(entry[0]):
			var at: Vector3 = entry[0].global_position
			out.append(Vector4(at.x, at.y, at.z, float(entry[1])))
	return out

func _process(delta: float) -> void:
	_elapsed += maxf(delta, 0.0)
	var measured := sample_ground_stride(_state == STATE_CHASE, delta, STRIDE_M)
	var u := clampf(_elapsed / _total, 0.0, 1.0)
	var k := 1.0 - exp(-13.0 * delta)
	var head_pitch := 0.0
	var lift := 0.0
	var body_scale := Vector3.ONE
	var tail_turn := sin(_elapsed * 2.0) * 0.15
	var leg_step := 0.0
	var ears := 0.0
	match _state:
		STATE_IDLE:
			body_scale.y = 1.0 + sin(_elapsed * 2.5) * 0.012
		STATE_CHASE:
			lift = absf(sin(_elapsed * 9.0)) * 0.035
			leg_step = sin(_elapsed * 9.0) * 0.20
			head_pitch = 0.04
			if measured:
				lift = 0.
				tail_turn = .14 * sin(ground_stride.phase*TAU) * ground_stride.weight
		STATE_WINDUP:
			var charge := smoothstep(0.0, 1.0, u)
			head_pitch = (-0.23 if _annulus else 0.24) * charge
			body_scale.y = 1.0 + (0.055 if _annulus else -0.075) * charge
			leg_step = -0.17 * charge if not _annulus else 0.0
			ears = 0.12 * charge
			tail_turn = -0.25 * charge
		STATE_RELEASE:
			var kick := sin(PI * u)
			head_pitch = (0.18 if _annulus else -0.14) * kick
			body_scale.y = 1.0 + (0.045 if _annulus else -0.05) * kick
			leg_step = 0.14 * kick if not _annulus else 0.0
			tail_turn = 0.40 * kick
		STATE_RECOVERY:
			head_pitch = (0.12 if _annulus else -0.12) * (1.0 - u)
			tail_turn = 0.22 * (1.0 - u)
	if _state == STATE_DEFEAT:
		# Finish the fall on the same contact beat as the existing victory sequence.
		# Model-only offset: the inactive collision body never rolls or deals damage.
		var fall := smoothstep(0.0, 1.0, minf(1.0, _elapsed / 0.98))
		_rig.rotation.z = -PI * 0.5 * fall
		_rig.position.y = sin(PI * 0.5 * fall) * 1.62
		_rig.scale = Vector3.ONE
		_head.rotation.x = lerpf(_head.rotation.x, 0.0, k)
		_tail.rotation.y = lerpf(_tail.rotation.y, 0.0, k)
		for i in _legs.size():
			_legs[i].rotation.x = lerpf(_legs[i].rotation.x, 0.0, k)
			_legs[i].position.y = _hip_heights[i]
	else:
		_rig.rotation.z = 0.0
		_rig.position.y = lerpf(_rig.position.y, lift, k)
		_rig.scale = _rig.scale.lerp(body_scale, k)
		_head.rotation.x = lerpf(_head.rotation.x, head_pitch, k)
		_tail.rotation.y = lerpf(_tail.rotation.y, tail_turn, k)
		for i in _legs.size():
			var phase := 1.0 if i in [0, 3] else -1.0
			var angle := leg_step * phase if _state == STATE_CHASE else leg_step if i < 2 else 0.0
			if measured and _state == STATE_CHASE:
				var foot := ground_stride.paw(i, STRIDE_M, .12)
				var leg_length := _hip_heights[i] - .19
				angle = -asin(clampf(foot.x/leg_length, -.65, .65))
				_legs[i].rotation.x = angle
				_legs[i].position.y = _hip_heights[i] + foot.y - leg_length*(1.-cos(angle))
			else:
				_legs[i].rotation.x = lerpf(_legs[i].rotation.x, angle, k)
				_legs[i].position.y = lerpf(_legs[i].position.y, _hip_heights[i], k)
		for i in _ears.size():
			_ears[i].rotation.z = lerpf(_ears[i].rotation.z, ears * (-1.0 if i == 0 else 1.0), k)
	# Skin joints follow exactly the same presentation pivots used for clearance.
	# Share only local rotations; glTF inverse binds preserve a single organic skin.
	if is_instance_valid(_skeleton):
		for i in _bones.size():
			_skeleton.set_bone_pose_rotation(_bones[i], _drivers[i].quaternion)
			if i >= 3 and i <= 6:
				var height := _legs[i-3].position.y - _hip_heights[i-3]
				_skeleton.set_bone_pose_position(_bones[i], _skeleton.get_bone_rest(_bones[i]).origin + Vector3.UP*height)
	if _flash > 0.0:
		_flash = maxf(0.0, _flash - delta)
		var intensity := _flash / (Balance.BOSS_HIT_REACTION_MS / 1000.0)
		for mat in [_skin, _shade]:
			mat.emission_enabled = _flash > 0.0
			mat.emission = Color.WHITE
			mat.emission_energy_multiplier = intensity * 0.85 * Accessibility.flash_gain()
