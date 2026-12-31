extends "res://scripts/presentation/boss_preview.gd"
## Presentation of the Oracle's two exact committed X/Z footprints. The controller
## owns the origin, countdown, active window and cancellation. Nothing here hurts.
const Relic := preload("res://scripts/presentation/monsters/relic.gd")
enum Mode { HIDDEN, WINDUP, ACTIVE }
var mode := Mode.HIDDEN
var inner_radius := 0.0
var outer_radius := 0.0
var progress := 0.0
var _aura := Color.WHITE
var _chosen := -1
var _nodes: Array[MeshInstance3D] = []
var _inks: Array = []
const STEPS := 96
const BORDER := 0.17
const LIFT := 0.075
const BONE := Color(1.0, 0.91, 0.72)

func _ready() -> void:
	top_level = true
	_build(0.0, Balance.ORACLE_INNER_RADIUS)
	_build(Balance.ORACLE_INNER_RADIUS, Balance.ORACLE_OUTER_RADIUS)
	hide_tell()
	bind_preview()

func _ink() -> StandardMaterial3D:
	var ink := StandardMaterial3D.new()
	ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ink.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ink.cull_mode = BaseMaterial3D.CULL_DISABLED
	ink.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	return ink

func _add(mesh: ArrayMesh, vertices: PackedVector3Array, inks: Array[StandardMaterial3D]) -> void:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var ink := _ink()
	mesh.surface_set_material(mesh.get_surface_count() - 1, ink)
	inks.append(ink)

static func _strip(vertices: PackedVector3Array, lo: float, hi: float, start: float, end: float, n: int, y: float = 0.0) -> PackedVector3Array:
	# Two triangles per segment; for a disc one triangle is enough at the centre.
	for i in n:
		var a := lerpf(start, end, float(i) / n)
		var b := lerpf(start, end, float(i + 1) / n)
		var va := Vector3(cos(a), 0.0, sin(a))
		var vb := Vector3(cos(b), 0.0, sin(b))
		var lift := Vector3.UP * y
		vertices.append(lift + va * hi)
		vertices.append(lift + vb * hi)
		vertices.append(lift + vb * lo)
		if lo > 0.0:
			vertices.append(lift + va * hi)
			vertices.append(lift + vb * lo)
			vertices.append(lift + va * lo)
	return vertices

func _build(inner: float, outer: float) -> void:
	var mesh := ArrayMesh.new()
	var inks: Array[StandardMaterial3D] = []
	var fill := _strip(PackedVector3Array(), inner, outer, 0.0, TAU, STEPS)
	_add(mesh, fill, inks)
	# Outlines lie entirely inside the actual marked footprint, not in safe space.
	var edge := _strip(PackedVector3Array(), outer - BORDER, outer, 0.0, TAU, STEPS, 0.012)
	if inner > 0.0:
		edge = _strip(edge, inner, inner + BORDER, 0.0, TAU, STEPS, 0.012)
	_add(mesh, edge, inks)
	# Four broad charging quadrants within the dangerous region; no expanding ring
	# implies an attack outside the fixed disc or annulus.
	for i in 4:
		var a := TAU * float(i) * 0.25 + 0.055
		var b := TAU * float(i + 1) * 0.25 - 0.055
		var band := _strip(PackedVector3Array(), outer - 0.48, outer - 0.30, a, b, 24, 0.024)
		_add(mesh, band, inks)
	var draw := MeshInstance3D.new()
	draw.name = "InnerSeal" if inner == 0.0 else "OuterSeal"
	draw.mesh = mesh
	draw.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(draw)
	draw.hide()
	_nodes.append(draw)
	_inks.append(inks)

func begin(origin: Vector3, annulus: bool, aura: Color) -> void:
	_chosen = 1 if annulus else 0
	inner_radius = Balance.ORACLE_INNER_RADIUS if annulus else 0.0
	outer_radius = Balance.ORACLE_OUTER_RADIUS if annulus else Balance.ORACLE_INNER_RADIUS
	global_position = Vector3(origin.x, LIFT, origin.z)
	_aura = aura
	progress = 0.0
	mode = Mode.WINDUP
	set_released_spell(false)
	for i in _nodes.size():
		_nodes[i].visible = i == _chosen
	show()
	_update_ink()

func set_progress(value: float) -> void:
	if mode != Mode.WINDUP:
		return
	progress = clampf(value, 0.0, 1.0)
	_update_ink()

func set_aura(value: Color) -> void:
	_aura = value
	_update_ink()

func mark_active() -> void:
	if mode != Mode.WINDUP:
		return
	mode = Mode.ACTIVE
	set_released_spell(true)
	progress = 1.0
	_update_ink()

func hide_tell() -> void:
	mode = Mode.HIDDEN
	set_released_spell(false)
	progress = 0.0
	_chosen = -1
	hide()
	for draw in _nodes:
		draw.hide()

func _update_ink() -> void:
	if _chosen < 0:
		return
	var inks: Array = _inks[_chosen]
	var active := mode == Mode.ACTIVE
	var tint := Relic.STAFF_RUNE if active else _aura
	var hot := tint.lerp(Color.WHITE,.28) if active else BONE.lerp(tint,.36)
	var flare := smoothstep(0.57, 1.0, progress)
	inks[0].albedo_color = Color(tint, 0.32 if active else lerpf(0.14, 0.27, flare))
	inks[1].albedo_color = Color(hot, 1.0 if active else lerpf(0.82, 0.98, flare))
	for i in 4:
		var fill := smoothstep(float(i) / 4.0, float(i + 1) / 4.0, progress)
		inks[i + 2].albedo_color = Color(tint if active else BONE.lerp(_aura, 0.30), 1.0 if active else lerpf(0.34, 0.98, fill))
