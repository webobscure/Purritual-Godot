extends MeshInstance3D
## Ground warnings only. Full extents are visible from the first windup tick;
## charge changes the ink, not the danger boundary. The actor supplies the
## committed aim, current origin and actual check radius. No timers, collision
## queries, gameplay updates or per-actor material allocations.

const LIFT := 0.075
const ARC_SEGMENTS := 32
const RIM_INNER := 0.88
const CHARGE_STEPS := 6

# Shared geometry in local units: sectors/rings use radius 1; the directional
# dash arrow uses X in metres and Z 0..-1. Only instance transforms vary in a crowd.
static var _meshes: Dictionary = {}
static var _inks: Dictionary = {}

var kind: StringName = &""
var reach := 0.0
var half_angle := 0.0
var charge := 0.0
var _mesh_key := ""

func _ready() -> void:
	top_level = true
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hide_tell()

func show_sector(origin: Vector3, direction: Vector3, radius: float, half_arc: float,
		progress: float, at_decoy: bool) -> void:
	_show(&"decoy" if at_decoy else &"melee", origin, direction, radius,
		clampf(half_arc, 0.001, PI), progress)

func show_radial(origin: Vector3, radius: float, progress: float) -> void:
	# A carrier snatch is radial; turning the enemy's model cannot make it a cone.
	_show(&"snatch", origin, Vector3.FORWARD, radius, PI, progress)

func show_lunge(origin: Vector3, direction: Vector3, length: float, progress: float) -> void:
	# The arrow marks nominal travel and direction, not a damage-width or a
	# guaranteed endpoint. Walls, slows and actual physics steps can shorten it.
	_show(&"lunge", origin, direction, length, 0.0, progress)

func hide_tell() -> void:
	visible = false
	kind = &""
	reach = 0.0
	half_angle = 0.0
	charge = 0.0

func _show(style: StringName, origin: Vector3, direction: Vector3, extent: float,
		arc: float, progress: float) -> void:
	if extent <= 0.0:
		hide_tell()
		return
	kind = style
	reach = extent
	half_angle = arc
	charge = clampf(progress, 0.0, 1.0)
	var key := String(style)
	if style in [&"melee", &"decoy"]:
		# Decoy-targeted attacks have identical sector geometry, different ink.
		key = "sector|" + str(arc)
	if _mesh_key != key or mesh == null:
		if not _meshes.has(key):
			_meshes[key] = _make_geometry(style, arc)
		mesh = _meshes[key]
		_mesh_key = key
	var ink := _ink(style, charge)
	if material_override != ink:
		material_override = ink
	var yaw := atan2(-direction.x, -direction.z)
	var stretch := Vector3(1.0, 1.0, reach) if style == &"lunge" else Vector3(reach, 1.0, reach)
	global_transform = Transform3D(Basis(Vector3.UP, yaw).scaled_local(stretch), origin + Vector3.UP * LIFT)
	visible = true

static func _ink(style: StringName, progress: float) -> StandardMaterial3D:
	var step := clampi(floori(progress * CHARGE_STEPS), 0, CHARGE_STEPS - 1)
	var key := "%s|%d" % [style, step]
	if not _inks.has(key):
		# Hostile rose / amber cat threat / grey-bone decoy / violet-red dash.
		# Never use the player's gold dagger or cyan spell as an enemy direction.
		var low := Color("db4659")
		var high := Color("ffae9f")
		match style:
			&"snatch":
				low = Color("e57827")
				high = Color("ffbd69")
			&"decoy":
				low = Color("9b9194")
				high = Color("e2dacf")
			&"lunge":
				low = Color("c85488")
				high = Color("ffb4c3")
		var ink := StandardMaterial3D.new()
		ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		ink.cull_mode = BaseMaterial3D.CULL_DISABLED
		ink.albedo_color = low.lerp(high, float(step) / (CHARGE_STEPS - 1))
		_inks[key] = ink
	return _inks[key]

static func _make_geometry(style: StringName, arc: float) -> ArrayMesh:
	var vertices := PackedVector3Array()
	match style:
		&"lunge":
			_add_lunge(vertices)
		&"snatch":
			_add_ring(vertices, PI, ARC_SEGMENTS * 2)
			# Four inward teeth in every direction: a closing radial trap, not an
			# aimed slash. The outer extent remains the same throughout windup.
			for i in 4:
				var a := i * TAU / 4.0
				_triangle(vertices, _polar(a - 0.14, RIM_INNER),
					_polar(a, 0.67), _polar(a + 0.14, RIM_INNER))
		_:
			_add_ring(vertices, arc, ARC_SEGMENTS)
			_add_sector_sides(vertices, arc)
			# Two inward fangs inside the original closed danger sector. Do
			# not turn the boundary into a pictogram, move it, or add reach.
			var spread := minf(0.30, arc * 0.55)
			var tooth := minf(0.13, arc * 0.20)
			for axis: float in [-spread, spread]:
				_triangle(vertices, _polar(axis - tooth, RIM_INNER),
					_polar(axis, .53), _polar(axis + tooth, RIM_INNER))

	var normals := PackedVector3Array()
	normals.resize(vertices.size())
	normals.fill(Vector3.UP)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	var result := ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return result

static func _polar(angle: float, r: float) -> Vector2:
	return Vector2(sin(angle), -cos(angle)) * r

static func _add_ring(vertices: PackedVector3Array, arc: float, steps: int) -> void:
	for i in steps:
		var a := lerpf(-arc, arc, float(i) / steps)
		var b := lerpf(-arc, arc, float(i + 1) / steps)
		_quad(vertices, _polar(a, 1.0), _polar(b, 1.0),
			_polar(b, RIM_INNER), _polar(a, RIM_INNER))

static func _add_sector_sides(vertices: PackedVector3Array, arc: float) -> void:
	var near := 0.15
	var outer_inset := minf(arc * 0.7, asin(0.11 / RIM_INNER))
	var inner_inset := minf(arc * 0.7, asin(0.11 / near))
	for side in [-1.0, 1.0]:
		var a: float = side * arc
		_quad(vertices, _polar(a, near), _polar(a, RIM_INNER),
			_polar(side * (arc - outer_inset), RIM_INNER),
			_polar(side * (arc - inner_inset), near))

static func _add_lunge(vertices: PackedVector3Array) -> void:
	# A long, open directional arrow (not rectangular rails that imply safety).
	# Its X widths are presentation-only. Every point lies before the nominal end.
	_quad(vertices, Vector2(-0.15, 0.0), Vector2(0.15, 0.0),
		Vector2(0.15, -0.83), Vector2(-0.15, -0.83))
	var tip := Vector2(0.0, -1.0)
	_triangle(vertices, tip, Vector2(0.40, -0.77), Vector2(0.0, -0.83))
	_triangle(vertices, tip, Vector2(0.0, -0.83), Vector2(-0.40, -0.77))
	for centre in [-0.32, -0.58]:
		var z: float = centre
		_quad(vertices, Vector2(-0.31, z + 0.10), Vector2(0.0, z - 0.02),
			Vector2(0.0, z + 0.07), Vector2(-0.31, z + 0.19))
		_quad(vertices, Vector2(0.0, z - 0.02), Vector2(0.31, z + 0.10),
			Vector2(0.31, z + 0.19), Vector2(0.0, z + 0.07))

static func _quad(vertices: PackedVector3Array, a: Vector2, b: Vector2, c: Vector2, d: Vector2) -> void:
	_triangle(vertices, a, b, c)
	_triangle(vertices, a, c, d)

static func _triangle(vertices: PackedVector3Array, a: Vector2, b: Vector2, c: Vector2) -> void:
	vertices.append(Vector3(a.x, 0.0, a.y))
	vertices.append(Vector3(b.x, 0.0, b.y))
	vertices.append(Vector3(c.x, 0.0, c.y))
