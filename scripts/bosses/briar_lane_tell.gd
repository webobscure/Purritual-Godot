extends "res://scripts/presentation/boss_preview.gd"
## Retained, depth-tested ground ink. The live paw is the only damage authority.
enum Mode { HIDDEN, WINDUP, ACTIVE }
const R := Balance.BRIAR_LANE_RADIUS
const EDGE := 0.13
const LIFT := 0.075
const ARC_SEGMENTS := 36
var mode := Mode.HIDDEN
var progress := 0.0
var _aura := Color.WHITE
var _start := Vector3.ZERO
var _end := Vector3.ZERO
var _dir := Vector3.FORWARD
var _strip: MeshInstance3D
var _tip: MeshInstance3D
var _marks: Array[MeshInstance3D] = []
var _fill := StandardMaterial3D.new()
var _edge := StandardMaterial3D.new()
var _mark := StandardMaterial3D.new()

func _ready() -> void:
	top_level = true
	for material: StandardMaterial3D in [_fill, _edge, _mark]:
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		material.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	var strip := ArrayMesh.new()
	_surface(strip, _rect(-R, R, 0.0), _fill)
	var sides := _rect(-R, -R + EDGE, 0.012)
	sides.append_array(_rect(R - EDGE, R, 0.012))
	_surface(strip, sides, _edge)
	_strip = _piece("Lane", strip)
	var cap := ArrayMesh.new()
	var fill := PackedVector3Array()
	var rim := PackedVector3Array()
	for i in ARC_SEGMENTS:
		var a := PI * float(i) / ARC_SEGMENTS
		var b := PI * float(i + 1) / ARC_SEGMENTS
		var p := Vector3(cos(a), 0.0, sin(a))
		var q := Vector3(cos(b), 0.0, sin(b))
		fill.append_array(PackedVector3Array([Vector3.ZERO, p * R, q * R]))
		for v: Vector3 in [p * R, q * R, q * (R - EDGE), p * R, q * (R - EDGE), p * (R - EDGE)]:
			rim.append(v + Vector3.UP * 0.012)
	_surface(cap, fill, _fill)
	_surface(cap, rim, _edge)
	_piece("Heel", cap)
	_tip = _piece("Toe", cap)
	_tip.rotation.y = PI
	var arrow := ArrayMesh.new()
	_surface(arrow, PackedVector3Array([Vector3(-0.75,0.023,0.28),Vector3(-0.05,0.023,-0.23),
		Vector3(-0.23,0.023,0.17),Vector3(0.75,0.023,0.28),Vector3(0.05,0.023,-0.23),Vector3(0.23,0.023,0.17)]), _mark)
	for i in 3:
		_marks.append(_piece("Direction%d" % i, arrow))
	hide_tell()
	bind_preview()

static func _rect(x0: float, x1: float, y: float) -> PackedVector3Array:
	return PackedVector3Array([Vector3(x0,y,0), Vector3(x1,y,0), Vector3(x1,y,-1),
		Vector3(x0,y,0), Vector3(x1,y,-1), Vector3(x0,y,-1)])

static func _surface(mesh: ArrayMesh, verts: PackedVector3Array, ink: StandardMaterial3D) -> void:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(mesh.get_surface_count() - 1, ink)

func _piece(label: String, mesh: ArrayMesh) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = label
	node.mesh = mesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node

func begin(origin: Vector3, finish: Vector3, dir: Vector3, aura: Color) -> void:
	_start = origin
	_end = finish
	_dir = dir
	_aura = aura
	progress = 0.0
	mode = Mode.WINDUP
	rotation.y = atan2(-dir.x, -dir.z)
	_place(origin)
	_update_ink()
	show()

func _place(paw: Vector3) -> void:
	var remain := maxf(0.0, (_end - paw).dot(_dir))
	global_position = Vector3(paw.x, LIFT, paw.z)
	_strip.visible = remain > 0.001
	_strip.scale.z = maxf(remain, 0.001)
	_tip.position.z = -remain
	for i in _marks.size():
		var marker := _start.lerp(_end, float(i + 1) / 4.0)
		var dist := (marker - paw).dot(_dir)
		_marks[i].position.z = -dist
		_marks[i].visible = dist >= 0.30 and dist <= remain - 0.30

func set_progress(value: float) -> void:
	if mode == Mode.WINDUP:
		progress = clampf(value, 0.0, 1.0)
		_update_ink()

func mark_active() -> void:
	if mode == Mode.WINDUP:
		mode = Mode.ACTIVE
		progress = 1.0
		_update_ink()

func advance_front(paw: Vector3) -> void:
	if mode == Mode.ACTIVE:
		_place(paw)

func set_aura(value: Color) -> void:
	_aura = value
	_update_ink()

func hide_tell() -> void:
	mode = Mode.HIDDEN
	progress = 0.0
	hide()

func _update_ink() -> void:
	var hot := Color(1.0, 0.86, 0.65).lerp(_aura, 0.25)
	var active := mode == Mode.ACTIVE
	var flare := smoothstep(0.20, 1.0, progress)
	_fill.albedo_color = Color(_aura, 0.38 if active else lerpf(0.16, 0.26, flare))
	_edge.albedo_color = Color(hot, 0.96)
	_mark.albedo_color = Color(hot, 1.0 if active else lerpf(0.52, 1.0, flare))
