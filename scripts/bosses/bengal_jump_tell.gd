extends "res://scripts/presentation/boss_preview.gd"
## Retained ground engraving: this is the exact committed landing disc, not
## the airborne cat, its shadow, or an approximation that follows the player.
## All marks are inside the disc. The controller alone can award damage.
enum Mode { HIDDEN, WINDUP, AIR }
enum Pattern { PRIMARY, COUNTER }
const STEPS := 96
const LIFT := 0.075
const BONE := Color("#ffe4ac")
const COUNTER_BONE := Color("#aef8ff")
var mode := Mode.HIDDEN
var pattern := Pattern.PRIMARY
var radius := 0.0
var progress := 0.0
var _aura := Color.WHITE
var _inks: Array[StandardMaterial3D] = []
var _counter_inks: Array[StandardMaterial3D] = []
var _primary_draw: MeshInstance3D
var _counter_draw: MeshInstance3D

func _ready() -> void:
	top_level = true
	var mesh := ArrayMesh.new()
	_surface(mesh, _band(0.0, 1.0, 0.0))
	_surface(mesh, _band(0.925, 1.0, 0.012))
	# Four inward claw stamps, conspicuously NOT an Oracle annulus or the
	# Regent's lane. Progress fills the four marks without moving the boundary.
	for i in 4:
		var a := TAU * float(i) / 4.0 + PI / 4.0
		var forward := Vector3(cos(a), 0.0, sin(a))
		var across := Vector3(-sin(a), 0.0, cos(a))
		var points := PackedVector3Array()
		for sign_value: float in [-1.0, 1.0]:
			var base: Vector3 = forward * 0.87 + across * (0.105 * sign_value) + Vector3.UP * 0.024
			var tip: Vector3 = forward * 0.60 + across * (0.065 * sign_value) + Vector3.UP * 0.024
			points.append_array(PackedVector3Array([base + across * 0.04, base - across * 0.04, tip]))
		_surface(mesh, points)
	var draw := MeshInstance3D.new()
	draw.name = "LandingClaws"
	draw.mesh = mesh
	draw.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(draw)
	_primary_draw = draw
	_build_counter()
	Accessibility.changed.connect(_sync)
	hide_tell()
	bind_preview()

## Same exact disc boundary, but six angular inward V's and a central
## hexagonal engraving. Readable without relying on colour, even reduced motion.
func _build_counter() -> void:
	var mesh := ArrayMesh.new()
	_surface(mesh, _band(0.0, 1.0, 0.0), true)
	_surface(mesh, _band(0.925, 1.0, 0.012), true)
	for i in 6:
		var a := TAU * float(i) / 6.0
		var across := Vector3(-sin(a), 0.0, cos(a))
		var forward := Vector3(cos(a), 0.0, sin(a))
		var lift := Vector3.UP * 0.024
		var outer_left := forward * 0.84 - across * 0.18 + lift
		var outer_right := forward * 0.84 + across * 0.18 + lift
		var notch := forward * 0.67 + lift
		var inner_tip := forward * 0.49 + lift
		var inner_left := forward * 0.73 - across * 0.18 + lift
		var inner_right := forward * 0.73 + across * 0.18 + lift
		_surface(mesh, PackedVector3Array([outer_left, notch, inner_tip, outer_left, inner_tip, inner_left,
			outer_right, inner_right, inner_tip, outer_right, inner_tip, notch]), true)
	var hex := PackedVector3Array()
	for i in 6:
		var a := TAU * float(i) / 6.0
		var b := TAU * float(i + 1) / 6.0
		var p := Vector3(cos(a), 0.0, sin(a))
		var q := Vector3(cos(b), 0.0, sin(b))
		var lift := Vector3.UP * 0.026
		hex.append_array(PackedVector3Array([p * 0.31 + lift, q * 0.31 + lift, q * 0.235 + lift,
			p * 0.31 + lift, q * 0.235 + lift, p * 0.235 + lift]))
	_surface(mesh, hex, true)
	_counter_draw = MeshInstance3D.new()
	_counter_draw.name = "CounterChevrons"
	_counter_draw.mesh = mesh
	_counter_draw.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_counter_draw)

func _surface(mesh: ArrayMesh, verts: PackedVector3Array, counter := false) -> void:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var ink := StandardMaterial3D.new()
	ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ink.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ink.cull_mode = BaseMaterial3D.CULL_DISABLED
	ink.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mesh.surface_set_material(mesh.get_surface_count() - 1, ink)
	if counter: _counter_inks.append(ink)
	else: _inks.append(ink)

static func _band(lo: float, hi: float, y: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in STEPS:
		var a := TAU * float(i) / STEPS
		var b := TAU * float(i + 1) / STEPS
		var p := Vector3(cos(a), 0.0, sin(a))
		var q := Vector3(cos(b), 0.0, sin(b))
		var lift := Vector3.UP * y
		out.append_array(PackedVector3Array([p * hi + lift, q * hi + lift, q * lo + lift]))
		if lo > 0.0:
			out.append_array(PackedVector3Array([p * hi + lift, q * lo + lift, p * lo + lift]))
	return out

func begin(centre: Vector3, footprint: float, aura: Color, style := Pattern.PRIMARY) -> void:
	global_position = Vector3(centre.x, LIFT, centre.z)
	global_rotation = Vector3.ZERO
	scale = Vector3(footprint, 1.0, footprint)
	radius = footprint
	pattern = style
	_primary_draw.visible = pattern == Pattern.PRIMARY
	_counter_draw.visible = pattern == Pattern.COUNTER
	_aura = aura
	progress = 0.0
	mode = Mode.WINDUP
	show()
	_sync()

func set_progress(value: float) -> void:
	if mode != Mode.WINDUP: return
	progress = clampf(value, 0.0, 1.0)
	_sync()

func mark_airborne() -> void:
	if mode != Mode.WINDUP: return
	mode = Mode.AIR
	progress = 1.0
	_sync()

func set_aura(value: Color) -> void:
	_aura = value
	_sync()

func owns_commit(centre: Vector3, footprint: float, expected_pattern := -1) -> bool:
	var active := _counter_draw if pattern == Pattern.COUNTER else _primary_draw
	return is_visible_in_tree() and is_instance_valid(active) and active.is_visible_in_tree() and mode != Mode.HIDDEN and is_equal_approx(radius, footprint) \
		and (expected_pattern < 0 or pattern == expected_pattern) \
		and Vector2(global_position.x, global_position.z).distance_squared_to(Vector2(centre.x, centre.z)) < 0.000001

func hide_tell() -> void:
	mode = Mode.HIDDEN
	if is_instance_valid(_primary_draw): _primary_draw.hide()
	if is_instance_valid(_counter_draw): _counter_draw.hide()
	radius = 0.0
	progress = 0.0
	hide()

func _sync() -> void:
	if mode == Mode.HIDDEN: return
	var complete := mode == Mode.AIR
	var quiet := Accessibility.reduced
	var flare := 0.0 if quiet else smoothstep(0.55, 1.0, progress)
	var inks := _counter_inks if pattern == Pattern.COUNTER else _inks
	var bone := COUNTER_BONE if pattern == Pattern.COUNTER else BONE
	inks[0].albedo_color = Color(_aura, 0.20 if quiet else lerpf(0.15, 0.29, flare))
	inks[1].albedo_color = Color(bone.lerp(_aura, 0.28), 0.96 if quiet or complete else lerpf(0.86, 1.0, flare))
	var count := inks.size() - 2
	for i in count:
		var fill := 1.0 if quiet else smoothstep(float(i) / float(count), float(i + 1) / float(count), progress)
		inks[i + 2].albedo_color = Color(bone.lerp(_aura, 0.22), lerpf(0.46, 1.0, fill))
