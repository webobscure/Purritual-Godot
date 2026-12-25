extends Node3D
## Short, world-locked contact ink, not a second damage effect. Two shared meshes
## and one opaque depth-tested billboard material. Eight retained nodes, separate
## small budgets so a busy dagger sweep cannot drown out a confirmed ritual hit.

const DAGGER_POOL := 6
const RITUAL_POOL := 2
const DAGGER_FRAME_BUDGET := 3
const RITUAL_FRAME_BUDGET := 1
const DAGGER_S := 0.16
const RITUAL_S := 0.18
const BONE := Color("fff3d4")
const EMBER := Color("ffae52")
const MOON := Color("dcfff5")
const TEAL := Color("8edbd7")

var _dagger: Array[Dictionary] = []
var _ritual: Array[Dictionary] = []
var _frame := -1
var _dagger_this_frame := 0
var _ritual_this_frame := 0
var _serial := 0

## Diagnostic presentation counters, not gameplay statistics.
var dagger_shown := 0
var ritual_shown := 0
var dropped := 0

func _ready() -> void:
	var ink := StandardMaterial3D.new()
	ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ink.cull_mode = BaseMaterial3D.CULL_DISABLED
	ink.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	ink.billboard_keep_scale = true
	ink.vertex_color_use_as_albedo = true
	var dagger_mesh := _make_dagger()
	var ritual_mesh := _make_ritual()
	_build_slots(_dagger, DAGGER_POOL, "DaggerMark", dagger_mesh, ink)
	_build_slots(_ritual, RITUAL_POOL, "RitualMark", ritual_mesh, ink)
	RunState.run_started.connect(clear)
	set_process(false)

func _build_slots(slots: Array[Dictionary], count: int, prefix: String,
		geometry: ArrayMesh, ink: StandardMaterial3D) -> void:
	for i in count:
		var mark := MeshInstance3D.new()
		mark.name = "%s%d" % [prefix, i]
		mark.mesh = geometry
		mark.material_override = ink
		mark.top_level = true
		mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# Account for the billboard's render-time rotation when culling.
		mark.custom_aabb = AABB(Vector3.ONE * -0.55, Vector3.ONE * 1.1)
		mark.visible = false
		add_child(mark)
		slots.append({"node": mark, "age": 0.0, "serial": 0, "size": 1.0})

func show_dagger(at: Vector3, strong: bool) -> bool:
	return _show(at, false, 0.94 if strong else 0.85)

func show_ritual(at: Vector3) -> bool:
	return _show(at, true, 0.91)

func _show(at: Vector3, ritual: bool, size: float) -> bool:
	if not at.is_finite():
		return false
	var frame := Engine.get_process_frames()
	if frame != _frame:
		_frame = frame
		_dagger_this_frame = 0
		_ritual_this_frame = 0
	if (_ritual_this_frame >= RITUAL_FRAME_BUDGET if ritual else _dagger_this_frame >= DAGGER_FRAME_BUDGET):
		dropped += 1
		return false
	var slots := _ritual if ritual else _dagger
	var chosen: Dictionary = slots[0]
	for slot in slots:
		if not (slot["node"] as MeshInstance3D).visible:
			chosen = slot
			break
		if int(slot["serial"]) < int(chosen["serial"]):
			chosen = slot
	_serial += 1
	chosen["serial"] = _serial
	chosen["age"] = 0.0
	chosen["size"] = size
	var mark := chosen["node"] as MeshInstance3D
	mark.global_transform = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * size * 0.80), at)
	mark.visible = true
	if ritual:
		_ritual_this_frame += 1
		ritual_shown += 1
	else:
		_dagger_this_frame += 1
		dagger_shown += 1
	set_process(true)
	return true

func _process(delta: float) -> void:
	# The inherited pausable process and scaled game delta hold the mark during
	# pauses and hit-stop. No wall-clock, shader TIME, per-hit tween or timer.
	var live_dagger := _advance(_dagger, delta, DAGGER_S)
	var live_ritual := _advance(_ritual, delta, RITUAL_S)
	if not live_dagger and not live_ritual:
		set_process(false)

func _advance(slots: Array[Dictionary], delta: float, duration: float) -> bool:
	var live := false
	for slot in slots:
		var mark := slot["node"] as MeshInstance3D
		if not mark.visible:
			continue
		var age := float(slot["age"]) + maxf(delta, 0.0)
		slot["age"] = age
		if age >= duration:
			mark.visible = false
			continue
		live = true
		# Immediate small mark, fast snap to full size, a short hold and collapse.
		var pop := lerpf(0.80, 1.0, smoothstep(0.0, 0.025, age))
		var tail := 1.0 - smoothstep(0.055, duration, age)
		mark.scale = Vector3.ONE * float(slot["size"]) * pop * tail
	return live

func clear() -> void:
	for slots in [_dagger, _ritual]:
		for slot in slots:
			(slot["node"] as MeshInstance3D).visible = false
			slot["age"] = 0.0
	_frame = -1
	_dagger_this_frame = 0
	_ritual_this_frame = 0
	set_process(false)

func marks_showing() -> int:
	var count := 0
	for slots in [_dagger, _ritual]:
		for slot in slots:
			if (slot["node"] as MeshInstance3D).visible:
				count += 1
	return count

static func _make_dagger() -> ArrayMesh:
	# A tight diagonal strike, two offset splinters and a bright central nick.
	# Local plane XY, around its true contact. All tips taper; no filled flash disk.
	var vertices := PackedVector3Array()
	var colours := PackedColorArray()
	# Use vertex-colour interpolation on one non-overlapping central stroke:
	# no coplanar warm/ivory surfaces fighting each other in the depth buffer.
	_warm_kite(vertices, colours, Vector2(-0.45, -0.25), Vector2(0.43, 0.25), 0.075)
	_kite(vertices, colours, Vector2(-0.05, 0.11), Vector2(-0.17, 0.38), 0.045, BONE)
	_kite(vertices, colours, Vector2(0.06, -0.10), Vector2(0.23, -0.35), 0.043, EMBER)
	_kite(vertices, colours, Vector2(-0.22, 0.02), Vector2(-0.42, 0.16), 0.035, BONE)
	return _surface(vertices, colours)

static func _make_ritual() -> ArrayMesh:
	# The spell's own icy geometry: four disconnected diamond brackets around a
	# smaller ivory seal. No dagger slash, generic flash or extra particle cloud.
	var vertices := PackedVector3Array()
	var colours := PackedColorArray()
	for i in 4:
		var angle := i * PI * 0.5
		var a := Vector2(-0.19, 0.23).rotated(angle)
		var tip := Vector2(0.0, 0.46).rotated(angle)
		var b := Vector2(0.19, 0.23).rotated(angle)
		_kite(vertices, colours, a, tip, 0.043, TEAL)
		_kite(vertices, colours, tip, b, 0.043, MOON)
	_triangle(vertices, colours, Vector2(0, 0.105), Vector2(0.095, 0), Vector2(0, -0.105), MOON)
	_triangle(vertices, colours, Vector2(0, 0.105), Vector2(0, -0.105), Vector2(-0.095, 0), MOON)
	return _surface(vertices, colours)

static func _warm_kite(vertices: PackedVector3Array, colours: PackedColorArray, a: Vector2,
		b: Vector2, half_width: float) -> void:
	var axis := (b - a).normalized()
	var cross := Vector2(-axis.y, axis.x) * half_width
	var middle := a.lerp(b, 0.48)
	var left := middle + cross
	var right := middle - cross
	for points in [[a, left, middle], [b, middle, left], [b, right, middle], [a, middle, right]]:
		for i in 3:
			var point: Vector2 = points[i]
			vertices.append(Vector3(point.x, point.y, 0.0))
			colours.append(EMBER if i == 0 else BONE)

static func _kite(vertices: PackedVector3Array, colours: PackedColorArray, a: Vector2, b: Vector2,
		half_width: float, colour: Color) -> void:
	var axis := (b - a).normalized()
	var cross := Vector2(-axis.y, axis.x) * half_width
	var middle := a.lerp(b, 0.48)
	_triangle(vertices, colours, a, middle + cross, b, colour)
	_triangle(vertices, colours, a, b, middle - cross, colour)

static func _triangle(vertices: PackedVector3Array, colours: PackedColorArray, a: Vector2,
		b: Vector2, c: Vector2, colour: Color) -> void:
	for point in [a, b, c]:
		vertices.append(Vector3(point.x, point.y, 0.0))
		colours.append(colour)

static func _surface(vertices: PackedVector3Array, colours: PackedColorArray) -> ArrayMesh:
	var normals := PackedVector3Array()
	normals.resize(vertices.size())
	normals.fill(Vector3.BACK)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_COLOR] = colours
	arrays[Mesh.ARRAY_NORMAL] = normals
	var geometry := ArrayMesh.new()
	geometry.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return geometry
