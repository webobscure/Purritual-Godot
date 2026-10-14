class_name SpectralLeashView
extends Node3D
## Reused multimeshes, no per-frame geometry/material resources and no gameplay RNG.
const COLOUR := Color("c77cba")
const CORE := Color("eadde8")
const SEGMENTS := 32
const FLIGHT_SEGMENTS := 16
var _thread: MultiMesh
var _motes: MultiMesh
var _ring_transforms: Array[Transform3D] = []
var _mode := ""
var _lit_segments := -1
var _valid := false

func _ready() -> void:
	_thread = _make_mesh(Resources.cylinder(1.0, 1.0, 1.0, 5), SEGMENTS, COLOUR)
	_motes = _make_mesh(Resources.sphere(0.075, 4, 6), 4, CORE)
	for i in 4: _motes.set_instance_color(i, CORE)
	for i in SEGMENTS:
		var a := float(i) / SEGMENTS * TAU + 0.08
		var b := float(i + 1) / SEGMENTS * TAU - 0.015
		var p := Vector3(cos(a) * 0.62, 0.08, sin(a) * 0.62)
		var q := Vector3(cos(b) * 0.62, 0.08, sin(b) * 0.62)
		var delta := q - p
		_ring_transforms.append(Transform3D(Basis(Quaternion(Vector3.UP, delta.normalized())).scaled(Vector3(0.022, delta.length(), 0.022)), (p + q) * 0.5))

func _make_mesh(mesh: Mesh, count: int, colour: Color) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = count
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = mm
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color.WHITE
	mat.emission_enabled = true
	mat.emission = colour
	mat.emission_energy_multiplier = 1.6
	instance.material_override = mat
	add_child(instance)
	return mm

func _segment(index: int, a: Vector3, b: Vector3, radius: float, colour: Color) -> void:
	var delta := b - a
	var length := delta.length()
	var basis := Basis(Quaternion(Vector3.UP, delta / length)) if length > 0.0001 else Basis.IDENTITY
	_thread.set_instance_transform(index, Transform3D(basis.scaled(Vector3(radius, maxf(length, 0.001), radius)), (a + b) * 0.5))
	if _mode != "flight": _thread.set_instance_color(index, colour)

func draw_binding(at: Vector3, progress: float, valid: bool) -> void:
	visible = true
	global_position = at
	_thread.visible_instance_count = SEGMENTS
	_motes.visible_instance_count = 0
	var lit := clampi(floori(progress * SEGMENTS) + 1, 0, SEGMENTS)
	if _mode == "binding" and _lit_segments == lit and _valid == valid:
		return
	for i in SEGMENTS:
		if _mode != "binding": _thread.set_instance_transform(i, _ring_transforms[i])
		_thread.set_instance_color(i, CORE if valid and i < lit else COLOUR * 0.35)
	_mode = "binding"
	_lit_segments = lit
	_valid = valid

func draw_flight(cat_at: Vector3, end: Vector3, progress: float) -> void:
	visible = true
	if _mode != "flight": global_position = Vector3.ZERO
	_thread.visible_instance_count = FLIGHT_SEGMENTS
	_motes.visible_instance_count = 4
	var start := to_local(cat_at + Vector3.UP * 0.25)
	var finish := to_local(end)
	for i in FLIGHT_SEGMENTS:
		var t0 := float(i) / FLIGHT_SEGMENTS
		var t1 := float(i + 1) / FLIGHT_SEGMENTS
		var p := start.lerp(finish, t0) + Vector3.UP * sin(t0 * PI) * 0.3
		var q := start.lerp(finish, t1) + Vector3.UP * sin(t1 * PI) * 0.3
		_segment(i, p, q, 0.025 if i % 4 else 0.045, COLOUR if i % 4 else CORE)
	_mode = "flight"
	for i in 4:
		var t := fposmod(progress * 3.0 + float(i) / 4.0, 1.0)
		var p := start.lerp(finish, t) + Vector3.UP * sin(t * PI) * 0.3
		_motes.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * (1.0 if ViewModes.particles else 0.0)), p))
