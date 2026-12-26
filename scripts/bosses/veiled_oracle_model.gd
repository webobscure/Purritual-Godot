extends BossModel
## Original procedural Sphynx trial silhouette: tall bare ears, long angular muzzle,
## an elongated lean torso, four jointed limbs and a whip tail. Its game-time poses
## illustrate the committed seals; no visual clock ever calls damage or movement.
const FUR_LAYER := 1 << 11
var _rig: Node3D
var _head: Node3D
var _tail: Node3D
var _legs: Array[Node3D] = []
var _ears: Array[Node3D] = []
var _spheres: Array = []
var _paw: MeshInstance3D
var _form: ArrayMesh
var _skin: StandardMaterial3D
var _shade: StandardMaterial3D
var _gold: StandardMaterial3D
var _eye: StandardMaterial3D
var _dark: StandardMaterial3D
var _aura: OmniLight3D
var _state := STATE_IDLE
var _elapsed := 0.0
var _total := 1.0
var _flash := 0.0
var _annulus := false

func _ready() -> void:
	_form = _faceted_form()
	_skin = _mat(Color(0.39, 0.32, 0.36), 0.85)
	_shade = _mat(Color(0.23, 0.18, 0.25), 0.87)
	_gold = _mat(Color(0.72, 0.47, 0.23), 0.43)
	_eye = _mat(Color(1.0, 0.80, 0.34), 0.52)
	_dark = _mat(Color(0.08, 0.045, 0.09), 0.72)
	_eye.emission_enabled = true
	_eye.emission = Color(1.0, 0.72, 0.22)
	_eye.emission_energy_multiplier = 1.65
	_rig = _pivot(self, "OracleRig", Vector3.ZERO)
	_build_body()
	_build_head()
	_build_legs()
	_build_tail()
	var shadow := BlobShadow.create(2.6, 0.68)
	add_child(shadow)
	shadow.position = Vector3(0, 0.08, 0.15)
	# Use the established boss-only layer so the pit's light does not wash the
	# scene or change gameplay. A modest key keeps the dark skin legible.
	var key := OmniLight3D.new()
	key.name = "OracleKey"
	key.position = Vector3(-2.0, 5.2, -4.1)
	key.omni_range = 11.0
	key.light_energy = 1.9
	key.light_color = Color(0.87, 0.73, 1.0)
	key.light_cull_mask = FUR_LAYER
	key.shadow_enabled = false
	add_child(key)
	_aura = OmniLight3D.new()
	_aura.name = "SealAura"
	_aura.position = Vector3(0.0, 1.10, 0.0)
	_aura.omni_range = 7.0
	_aura.light_energy = 1.4
	_aura.light_cull_mask = 0xFFFFF & ~FUR_LAYER
	_aura.shadow_enabled = false
	add_child(_aura)
	set_phase_aura(Balance.ORACLE_PHASES[0]["aura"])

static func _mat(colour: Color, roughness: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = colour
	m.roughness = roughness
	return m

static func _pivot(parent: Node3D, label: String, at: Vector3) -> Node3D:
	var node := Node3D.new()
	node.name = label
	node.position = at
	parent.add_child(node)
	return node

static func _mesh(parent: Node3D, label: String, geometry: Mesh,
		at: Vector3, ink: StandardMaterial3D) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = label
	node.mesh = geometry
	node.material_override = ink
	node.position = at
	node.layers = FUR_LAYER
	parent.add_child(node)
	return node

func _form_at(parent: Node3D, label: String, at: Vector3, scale_value: Vector3,
		ink: StandardMaterial3D, sphere: float = 0.0) -> MeshInstance3D:
	var node := _mesh(parent, label, _form, at, ink)
	node.scale = scale_value
	if sphere > 0.0:
		_spheres.append([node, sphere])
	return node

func _limb(parent: Node3D, label: String, a: Vector3, b: Vector3,
		r0: float, r1: float, ink: StandardMaterial3D, sphere: float = 0.0) -> MeshInstance3D:
	var cylinder := CylinderMesh.new()
	cylinder.radial_segments = 8
	cylinder.rings = 1
	cylinder.bottom_radius = r0
	cylinder.top_radius = r1
	cylinder.height = maxf(0.01, a.distance_to(b))
	var node := _mesh(parent, label, cylinder, (a + b) * 0.5, ink)
	var axis := b - a
	if axis.length_squared() > 0.0001:
		node.quaternion = Quaternion(Vector3.UP, axis.normalized())
	if sphere > 0.0:
		_spheres.append([node, sphere])
	return node

## Flat facets on a shared unit ellipsoid. One geometry is reused across the
## whole boss so the sculpt reads as a stone-like hairless cat, never a plush sphere.
static func _faceted_form() -> ArrayMesh:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	const AZ := 14
	const LAT := 7
	for i in LAT:
		var lat0 := -PI * 0.5 + PI * float(i) / LAT
		var lat1 := -PI * 0.5 + PI * float(i + 1) / LAT
		for j in AZ:
			var a := TAU * float(j) / AZ
			var b := TAU * float(j + 1) / AZ
			var p := Vector3(cos(lat0) * cos(a), sin(lat0), cos(lat0) * sin(a))
			var q := Vector3(cos(lat0) * cos(b), sin(lat0), cos(lat0) * sin(b))
			var r := Vector3(cos(lat1) * cos(b), sin(lat1), cos(lat1) * sin(b))
			var s := Vector3(cos(lat1) * cos(a), sin(lat1), cos(lat1) * sin(a))
			if i != 0:
				_triangle(vertices, normals, p, q, r, Vector3.ZERO)
			if i != LAT - 1:
				_triangle(vertices, normals, p, r, s, Vector3.ZERO)
	return _surface(vertices, normals)

static func _triangle(vertices: PackedVector3Array, normals: PackedVector3Array,
		a: Vector3, b: Vector3, c: Vector3, inside: Vector3) -> void:
	var n := (b - a).cross(c - a)
	if n.length_squared() < 0.0000001:
		return
	if n.dot((a + b + c) / 3.0 - inside) < 0.0:
		var swap := b
		b = c
		c = swap
		n = -n
	n = n.normalized()
	# Godot's front face is clockwise; use outward normals with clockwise positions.
	vertices.append(a)
	vertices.append(c)
	vertices.append(b)
	normals.append(n)
	normals.append(n)
	normals.append(n)

static func _surface(vertices: PackedVector3Array, normals: PackedVector3Array) -> ArrayMesh:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

func _build_body() -> void:
	_form_at(_rig, "LongRibcage", Vector3(0, 1.86, 0.24), Vector3(1.12, 0.80, 1.44), _skin, 1.25)
	_form_at(_rig, "Shoulders", Vector3(0, 2.03, -0.70), Vector3(1.22, 0.75, 0.85), _skin, 1.22)
	_form_at(_rig, "Haunch", Vector3(0, 1.70, 1.13), Vector3(1.04, 0.73, 0.82), _skin, 1.05)
	_limb(_rig, "BareNeck", Vector3(0, 1.97, -0.87), Vector3(0, 2.93, -1.08), 0.66, 0.44, _skin, 0.68)
	_form_at(_rig, "ChestPlane", Vector3(0, 1.66, -1.04), Vector3(0.78, 0.76, 0.59), _shade)
	var collar := TorusMesh.new()
	collar.inner_radius = 0.48
	collar.outer_radius = 0.62
	collar.rings = 16
	collar.ring_segments = 6
	_mesh(_rig, "CopperNeckSeal", collar, Vector3(0, 2.63, -1.02), _gold)
	# Thin anatomical folds, rather than a mane or a cloth beard.
	for side in [-1.0, 1.0]:
		for i in 3:
			var at := Vector3(0.57 * side, 2.33 + float(i) * 0.10, -1.02)
			_limb(_rig, "NeckFold", at, at + Vector3(-0.15 * side, -0.04, -0.35), 0.027, 0.019, _shade)

func _build_head() -> void:
	_head = _pivot(_rig, "HeadPivot", Vector3(0, 3.02, -1.08))
	_form_at(_head, "AngularSkull", Vector3(0, 0.06, -0.08), Vector3(0.73, 0.61, 0.63), _skin, 0.80)
	_form_at(_head, "LongMuzzle", Vector3(0, -0.21, -0.54), Vector3(0.39, 0.27, 0.31), _skin)
	_form_at(_head, "Nose", Vector3(0, -0.16, -0.84), Vector3(0.16, 0.11, 0.075), _dark)
	for side in [-1.0, 1.0]:
		var brow := _form_at(_head, "Brow", Vector3(0.35 * side, 0.18, -0.52), Vector3(0.32, 0.12, 0.11), _shade)
		brow.rotation.z = side * 0.18
		var iris := _form_at(_head, "OracleEye", Vector3(0.34 * side, 0.06, -0.59), Vector3(0.23, 0.105, 0.075), _eye)
		iris.rotation.z = side * 0.17
		_form_at(_head, "SlitPupil", Vector3(0.34 * side, 0.06, -0.657), Vector3(0.034, 0.10, 0.021), _dark)
		_form_at(_head, "Fang", Vector3(0.18 * side, -0.36, -0.74), Vector3(0.052, 0.15, 0.06), _gold)
		var ear := _pivot(_head, "HighEar", Vector3(0.52 * side, 0.39, 0.03))
		_build_ear(ear, side)
		_ears.append(ear)
	# A carved forehead seal is readable from the actual pulled-back camera.
	var mark := _form_at(_head, "ForeheadSeal", Vector3(0, 0.33, -0.58), Vector3(0.14, 0.21, 0.06), _gold)
	mark.rotation.z = PI * 0.25

func _build_ear(ear: Node3D, side: float) -> void:
	var a := Vector3(-0.27 * side, -0.05, -0.09)
	var b := Vector3(0.35 * side, -0.10, -0.10)
	var c := Vector3(0.44 * side, 0.92, 0.05)
	var d := Vector3(0.08 * side, 0.25, 0.26)
	var centre := (a + b + c + d) * 0.25
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	_triangle(verts, norms, a, b, c, centre)
	_triangle(verts, norms, a, d, b, centre)
	_triangle(verts, norms, b, d, c, centre)
	_triangle(verts, norms, c, d, a, centre)
	var outer := _mesh(ear, "TallBareEar", _surface(verts, norms), Vector3.ZERO, _skin)
	_spheres.append([outer, 1.05])
	# Dark inset close to the forward face of the broad upright ear.
	var f := (a + b + c) / 3.0
	var inset := PackedVector3Array()
	var inset_norm := PackedVector3Array()
	var z := Vector3(0, 0, -0.012)
	_triangle(inset, inset_norm, f.lerp(a, 0.68) + z, f.lerp(b, 0.68) + z, f.lerp(c, 0.76) + z, centre)
	_mesh(ear, "EarHollow", _surface(inset, inset_norm), Vector3.ZERO, _shade)

func _build_legs() -> void:
	for front in [true, false]:
		for side in [-1.0, 1.0]:
			var y := 2.04 if front else 1.70
			var z := -0.82 if front else 1.00
			var hip := _pivot(_rig, "FrontLeg" if front else "HindLeg", Vector3(0.88 * side, y, z))
			var knee := Vector3(0.30 * side, -0.98 if front else -0.48, -0.10 if front else 0.50)
			var foot := Vector3(0.40 * side, -y + 0.19, -0.38 if front else 0.10)
			_limb(hip, "Upper", Vector3.ZERO, knee, 0.40 if front else 0.48, 0.27, _skin, 0.45)
			_limb(hip, "Lower", knee, foot, 0.27, 0.21, _skin, 0.34)
			var pad := _form_at(hip, "Paw", foot + Vector3(0, 0, -0.14), Vector3(0.34, 0.19, 0.50), _shade, 0.44)
			if front and side > 0.0:
				_paw = pad
			for i in [-1, 0, 1]:
				var from := foot + Vector3(float(i) * 0.17, 0.0, -0.48)
				_limb(hip, "Claw", from, from + Vector3(0, -0.05, -0.13), 0.055, 0.012, _gold)
			_legs.append(hip)

func _build_tail() -> void:
	_tail = _pivot(_rig, "WhipTail", Vector3(0, 1.82, 1.57))
	var points := [
		Vector3.ZERO, Vector3(0.10, -0.28, 0.54), Vector3(0.45, -0.55, 1.00),
		Vector3(0.86, -0.45, 1.19), Vector3(1.06, -0.06, 1.10), Vector3(0.93, 0.27, 0.88),
		Vector3(0.65, 0.43, 0.78),
	]
	for i in points.size() - 1:
		var r := lerpf(0.20, 0.045, float(i) / (points.size() - 1))
		var next := lerpf(0.20, 0.035, float(i + 1) / (points.size() - 1))
		var span: float = points[i].distance_to(points[i + 1])
		_limb(_tail, "TailSegment", points[i], points[i + 1], r, next, _skin, r + 0.5 * span + 0.05)
		_form_at(_tail, "TailJoint", points[i], Vector3.ONE * r, _skin)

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
		for leg in _legs:
			leg.rotation.x = lerpf(leg.rotation.x, 0.0, k)
	else:
		_rig.rotation.z = 0.0
		_rig.position.y = lerpf(_rig.position.y, lift, k)
		_rig.scale = _rig.scale.lerp(body_scale, k)
		_head.rotation.x = lerpf(_head.rotation.x, head_pitch, k)
		_tail.rotation.y = lerpf(_tail.rotation.y, tail_turn, k)
		for i in _legs.size():
			var phase := 1.0 if i in [0, 3] else -1.0
			var angle := leg_step * phase if _state == STATE_CHASE else leg_step if i < 2 else 0.0
			_legs[i].rotation.x = lerpf(_legs[i].rotation.x, angle, k)
		for i in _ears.size():
			_ears[i].rotation.z = lerpf(_ears[i].rotation.z, ears * (-1.0 if i == 0 else 1.0), k)
	if _flash > 0.0:
		_flash = maxf(0.0, _flash - delta)
		var intensity := _flash / (Balance.BOSS_HIT_REACTION_MS / 1000.0)
		for mat in [_skin, _shade]:
			mat.emission_enabled = _flash > 0.0
			mat.emission = Color.WHITE
			mat.emission_energy_multiplier = intensity * 0.85 * Accessibility.flash_gain()
