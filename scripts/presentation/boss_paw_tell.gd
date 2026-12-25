extends MeshInstance3D
## Cosmetic floor ink for PawSwipe. Four retained surfaces trace the existing damage
## footprint and indicate its locked forward direction. No timers or collision code:
## the boss's real windup, open and close calls own every change of appearance.

enum Mode { HIDDEN, WINDUP, ACTIVE }

const BONE := Color(1.0, 0.90, 0.73)
const RAIL_WIDTH := 0.18
const ARROW_WIDTH := 0.16
const STROKE_LIFT := 0.035

var mode := Mode.HIDDEN
var charge := 0.0
var flare := 0.0
var aura := Color.WHITE
var _inks: Array[StandardMaterial3D] = []

# Local X/Z coordinates, centered on TelegraphDecal. The existing decal is already
# aligned to the collision box and follows the actual locked attack transform.
func configure(width: float, depth: float) -> void:
	position = Vector3.UP * STROKE_LIFT
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var result := ArrayMesh.new()
	_inks.clear()
	var x := width * 0.5
	var z := depth * 0.5
	var rail := minf(RAIL_WIDTH, minf(x, z) * 0.25)

	# Inside perimeter only; the edges have the exact BoxShape footprint. Avoid
	# translucent corner overdraw by joining the side strips between the end strips.
	var border := PackedVector3Array()
	_append_rect(border, -x, -z, x, -z + rail)
	_append_rect(border, -x, z - rail, x, z)
	_append_rect(border, -x, -z + rail, -x + rail, z - rail)
	_append_rect(border, x - rail, -z + rail, x, z - rail)
	_add_surface(result, border)

	# Near, middle, far. All three aim along local -Z; they are direction and
	# countdown markers, not assertions about whether a particular actor is safe.
	var arm := minf(0.58, x * 0.40)
	var rise := minf(0.50, z * 0.25)
	var stroke := minf(ARROW_WIDTH, rise * 0.35)
	for centre in [z * 0.56, 0.0, -z * 0.56]:
		_add_surface(result, _chevron(float(centre), arm, rise, stroke))
	mesh = result
	hide_tell()

func begin_windup() -> void:
	mode = Mode.WINDUP
	charge = 0.0
	flare = 0.0
	visible = true
	_update_ink()

func set_progress(progress: float, flare_strength: float) -> void:
	if mode != Mode.WINDUP:
		return
	charge = clampf(progress, 0.0, 1.0)
	flare = clampf(flare_strength, 0.0, 1.0)
	_update_ink()

func mark_active() -> void:
	# A cancelled swipe cannot be resurrected by a late presentation call.
	if mode != Mode.WINDUP:
		return
	mode = Mode.ACTIVE
	charge = 1.0
	flare = 1.0
	_update_ink()

func hide_tell() -> void:
	mode = Mode.HIDDEN
	charge = 0.0
	flare = 0.0
	visible = false

func set_aura(colour: Color) -> void:
	aura = colour
	_update_ink()

func _update_ink() -> void:
	if _inks.size() != 4:
		return
	var edge_colour := BONE.lerp(aura, 0.48)
	var bright_colour := BONE.lerp(aura, 0.18)
	if mode == Mode.ACTIVE:
		_inks[0].albedo_color = Color(bright_colour, 1.0)
		for index in range(1, 4):
			_inks[index].albedo_color = Color(bright_colour, 1.0)
		return

	_inks[0].albedo_color = Color(edge_colour.lerp(bright_colour, flare), 0.84 + flare * 0.10)
	for index in range(1, 4):
		var start := float(index - 1) / 3.0
		var fill := smoothstep(start, start + 1.0 / 3.0, charge)
		var ink := edge_colour.lerp(bright_colour, maxf(fill, flare * 0.4))
		_inks[index].albedo_color = Color(ink, lerpf(0.32, 0.91, fill))

func _add_surface(result: ArrayMesh, vertices: PackedVector3Array) -> void:
	var normals := PackedVector3Array()
	normals.resize(vertices.size())
	normals.fill(Vector3.UP)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var ink := StandardMaterial3D.new()
	ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ink.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ink.cull_mode = BaseMaterial3D.CULL_DISABLED
	ink.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	# Draw the depth-tested line over the translucent parent fill.
	ink.render_priority = 1
	result.surface_set_material(result.get_surface_count() - 1, ink)
	_inks.append(ink)

static func _append_rect(vertices: PackedVector3Array, x0: float, z0: float, x1: float, z1: float) -> void:
	_append_quad(vertices, Vector2(x0, z0), Vector2(x1, z0), Vector2(x1, z1), Vector2(x0, z1))

static func _append_quad(vertices: PackedVector3Array, a: Vector2, b: Vector2, c: Vector2, d: Vector2) -> void:
	for point in [a, b, c, a, c, d]:
		vertices.append(Vector3(point.x, 0.0, point.y))

static func _chevron(centre: float, arm: float, rise: float, stroke: float) -> PackedVector3Array:
	var a := Vector2(-arm, centre + rise * 0.5)
	var tip := Vector2(0.0, centre - rise * 0.5)
	var b := Vector2(arm, centre + rise * 0.5)
	var first := (tip - a).normalized()
	var second := (b - tip).normalized()
	var n0 := Vector2(-first.y, first.x)
	var n1 := Vector2(-second.y, second.x)
	var half := stroke * 0.5
	# A mitered join shares its centre vertices; no doubled translucent tip.
	var miter := (n0 + n1).normalized()
	var joint := miter * (half / miter.dot(n0))
	var vertices := PackedVector3Array()
	_append_quad(vertices, a - n0 * half, tip - joint, tip + joint, a + n0 * half)
	_append_quad(vertices, tip - joint, b - n1 * half, b + n1 * half, tip + joint)
	return vertices
