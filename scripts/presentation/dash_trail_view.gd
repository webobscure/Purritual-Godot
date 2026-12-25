extends Node3D
## Cosmetic record of the player's ACTUAL dash displacement, not a projected
## destination or an invulnerability zone. The player supplies each unblocked
## movement sample after move_and_slide(). Nothing here moves the actor, decides
## a hit, reads an input, or changes the dash's clocks.

const POOL := 12
const LIFE_S := 0.16
const STROKE_LIFT := 0.08
const MIN_LENGTH := 0.025
const TRAVEL_TOLERANCE := 0.04
const MOON_SILVER := Color("d5d9ef")
const MOON_VIOLET := Color("a39abd")
const ALPHAS := [0.70, 0.54, 0.40, 0.27, 0.16, 0.08]

var recording := false
var samples_shown := 0
var slots: Array[Dictionary] = []
var _inks: Array[StandardMaterial3D] = []
var _serial := 0

func _ready() -> void:
	var geometry := _make_streak()
	for alpha in ALPHAS:
		var ink := StandardMaterial3D.new()
		ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		ink.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		ink.cull_mode = BaseMaterial3D.CULL_DISABLED
		ink.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		ink.vertex_color_use_as_albedo = true
		ink.albedo_color = Color(1.0, 1.0, 1.0, float(alpha))
		_inks.append(ink)
	for i in POOL:
		var streak := MeshInstance3D.new()
		streak.name = "DashStreak%d" % i
		streak.mesh = geometry
		streak.material_override = _inks[0]
		streak.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		streak.top_level = true
		streak.visible = false
		add_child(streak)
		slots.append({"node": streak, "age": 0.0, "serial": 0,
			"from": Vector3.ZERO, "to": Vector3.ZERO})
	set_process(false)

func begin_dash() -> void:
	# The first recorded movement is itself the start cue. A dash that does
	# not move (e.g. into a wall) does not pretend to have left a path.
	recording = true

func end_dash() -> void:
	recording = false

func cancel() -> void:
	recording = false
	for slot in slots:
		(slot["node"] as MeshInstance3D).visible = false
		slot["age"] = 0.0
	set_process(false)

## max_distance is the actual commanded speed times this physics tick's game
## delta, before sliding. Never bridge a teleport, a stopped tick or the chord
## of a bent path around an obstacle. A wall-contact tick may be omitted rather
## than draw a warning through it.
func record_segment(from: Vector3, to: Vector3, max_distance: float, blocked: bool = false) -> bool:
	if not recording or blocked or not from.is_finite() or not to.is_finite() \
			or not is_finite(max_distance) or max_distance <= 0.0:
		return false
	var direction := (to - from) * Vector3(1.0, 0.0, 1.0)
	var length := direction.length()
	if length < MIN_LENGTH or length > max_distance + TRAVEL_TOLERANCE \
			or absf(to.y - from.y) > TRAVEL_TOLERANCE:
		return false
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
	chosen["from"] = from
	chosen["to"] = to
	var streak := chosen["node"] as MeshInstance3D
	# Mesh covers local Z 0..-1 exactly. Position at the sampled start and
	# stretch only its length: lateral strokes remain within the player's width.
	var yaw := atan2(-direction.x, -direction.z)
	var at := Vector3(from.x, maxf(from.y, to.y) + STROKE_LIFT, from.z)
	streak.global_transform = Transform3D(Basis(Vector3.UP, yaw).scaled_local(Vector3(1.0, 1.0, length)), at)
	streak.material_override = _inks[0]
	streak.visible = true
	samples_shown += 1
	set_process(true)
	return true

func _process(delta: float) -> void:
	# Pausable, scaled game time. No transient tweens, timers, materials or
	# meshes; each slot switches between six shared immutable opacity steps.
	var live := false
	for slot in slots:
		var streak := slot["node"] as MeshInstance3D
		if not streak.visible:
			continue
		var age := float(slot["age"]) + maxf(delta, 0.0)
		slot["age"] = age
		if age >= LIFE_S:
			streak.visible = false
			continue
		var step := clampi(floori(age / LIFE_S * _inks.size()), 0, _inks.size() - 1)
		if streak.material_override != _inks[step]:
			streak.material_override = _inks[step]
		live = true
	if not live:
		set_process(false)

func segments_showing() -> int:
	var count := 0
	for slot in slots:
		if (slot["node"] as MeshInstance3D).visible:
			count += 1
	return count

static func _make_streak() -> ArrayMesh:
	# Three fine moon-silver/violet cuts trailing along the completed movement.
	# Every vertex lies between its sampled start/end and inside actor width.
	var vertices := PackedVector3Array()
	var colours := PackedColorArray()
	_quad(vertices, colours, Vector2(-0.035, 0.0), Vector2(0.035, 0.0),
		Vector2(0.095, -0.88), Vector2(-0.095, -0.88), MOON_SILVER)
	_triangle(vertices, colours, Vector2(-0.095, -0.88), Vector2(0.095, -0.88),
		Vector2(0.0, -1.0), MOON_SILVER)
	for side in [-1.0, 1.0]:
		var x: float = side * 0.17
		_triangle(vertices, colours, Vector2(x, -0.10), Vector2(x - 0.045, -0.55),
			Vector2(x, -0.94), MOON_VIOLET)
		_triangle(vertices, colours, Vector2(x, -0.10), Vector2(x, -0.94),
			Vector2(x + 0.045, -0.55), MOON_VIOLET)
	var normals := PackedVector3Array()
	normals.resize(vertices.size())
	normals.fill(Vector3.UP)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_COLOR] = colours
	arrays[Mesh.ARRAY_NORMAL] = normals
	var geometry := ArrayMesh.new()
	geometry.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return geometry

static func _quad(vertices: PackedVector3Array, colours: PackedColorArray, a: Vector2, b: Vector2,
		c: Vector2, d: Vector2, colour: Color) -> void:
	_triangle(vertices, colours, a, b, c, colour)
	_triangle(vertices, colours, a, c, d, colour)

static func _triangle(vertices: PackedVector3Array, colours: PackedColorArray, a: Vector2,
		b: Vector2, c: Vector2, colour: Color) -> void:
	for point in [a, b, c]:
		vertices.append(Vector3(point.x, 0.0, point.y))
		colours.append(colour)
