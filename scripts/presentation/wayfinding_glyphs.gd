extends RefCounted
## Three small pictograms with real contours, not font characters. Shape and
## dark/light edges carry the meaning on both bright stone and a dark floor.
## Coordinates are in a unit square centred on the pin (+y down). All faces
## are cached: no glyph resources are created during a frame or charge.
enum { THREAT, HOME, SEAL }
const EDGE := Color("#211b23")
const PAPER := Color("#f4dfbb")
const AMBER := Color("#ffdeaa")
const CORAL := Color("#ffbea9")
const _RIMS := [
	[Vector2(0,-1),Vector2(.94,.72),Vector2(.84,.9),Vector2(-.84,.9),Vector2(-.94,.72)],
	[Vector2(0,-1),Vector2(.97,-.19),Vector2(.97,.03),Vector2(.70,.03),Vector2(.70,.53),Vector2(.88,.53),Vector2(.88,.87),Vector2(-.88,.87),Vector2(-.88,.53),Vector2(-.70,.53),Vector2(-.70,.03),Vector2(-.97,.03),Vector2(-.97,-.19)],
	[Vector2(-.38,-.99),Vector2(.38,-.99),Vector2(.87,-.53),Vector2(.87,.10),Vector2(.55,.41),Vector2(.76,.97),Vector2(.30,.82),Vector2(.05,1.0),Vector2(-.10,.58),Vector2(-.29,.89),Vector2(-.77,1.0),Vector2(-.55,.40),Vector2(-.87,.10),Vector2(-.87,-.53)],
]
# Inset light plates leave a broad continuous dark keyline; the small
# interior cuts remain legible even when the scenery matches the light plate.
const _PLATES := [
	[Vector2(0,-.65),Vector2(.70,.68),Vector2(-.70,.68)],
	[Vector2(0,-.70),Vector2(.70,-.14),Vector2(.49,-.14),Vector2(.49,.69),Vector2(-.49,.69),Vector2(-.49,-.14),Vector2(-.70,-.14)],
	[Vector2(-.32,-.78),Vector2(.32,-.78),Vector2(.65,-.44),Vector2(.65,.02),Vector2(.30,.36),Vector2(-.30,.36),Vector2(-.65,.02),Vector2(-.65,-.44)],
]
const _CUTS := [
	[Vector2(-.34,.09),Vector2(.34,.09),Vector2(.22,.51),Vector2(0,.27),Vector2(-.22,.51)],
	[Vector2(-.22,.70),Vector2(-.22,.26),Vector2(0,.02),Vector2(.22,.26),Vector2(.22,.70)],
	[Vector2(0,-.58),Vector2(.35,-.23),Vector2(0,.12),Vector2(-.35,-.23)],
]
const _TAIL_L := [Vector2(-.39,.43),Vector2(-.17,.49),Vector2(-.37,.74),Vector2(-.51,.79)]
const _TAIL_R := [Vector2(.13,.50),Vector2(.42,.42),Vector2(.51,.73),Vector2(.32,.65),Vector2(.16,.76)]
static var _cache := {}
static var _materials := {}

static func _layers(kind: int) -> Array:
	var result := [_RIMS[kind], _PLATES[kind], _CUTS[kind]]
	if kind == SEAL:
		result.append_array([_TAIL_L, _TAIL_R])
	return result

static func _ink(kind: int, layer: int, urgent := false) -> Color:
	if layer == 0 or layer == 2:
		return EDGE
	if kind == THREAT:
		return CORAL if urgent else AMBER
	return PAPER

## The HUD shrine stays upright; the compass alone places/fades it.
static func home_node(radius: float) -> Node2D:
	var centre := Node2D.new()
	centre.name = "AltarPin"
	for i in 3:
		var face := Polygon2D.new()
		var pts := PackedVector2Array()
		for p: Vector2 in [_RIMS[HOME], _PLATES[HOME], _CUTS[HOME]][i]:
			pts.append(p * radius)
		face.polygon = pts
		face.color = _ink(HOME, i)
		centre.add_child(face)
	return centre

## Billboarded signs and a flat relief for the gate use the same die.
## The ground version stays on the tablet; it is not an attack decal.
static func mesh_for(kind: int, upright: bool, urgent := false) -> ArrayMesh:
	var key := kind * 4 + int(upright) * 2 + int(urgent)
	if _cache.has(key):
		return _cache[key]
	var verts := PackedVector3Array()
	var colors := PackedColorArray()
	var layers := _layers(kind)
	for i in layers.size():
		var path := PackedVector2Array(layers[i])
		var faces := Geometry2D.triangulate_polygon(path)
		for index in faces:
			var p := path[index]
			var h := float(i) * .006
			verts.append(Vector3(p.x,-p.y,h) if upright else Vector3(p.x,h,p.y))
			colors.append(_ink(kind, i, urgent))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_COLOR] = colors
	var result := ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	# A threatened cat must be findable through cover (as with the former !);
	# the selected route remains a world sign and obeys ordinary depth testing.
	var through := kind == THREAT and upright
	var mkey := int(upright) * 2 + int(through)
	if not _materials.has(mkey):
		var ink := StandardMaterial3D.new()
		ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		ink.cull_mode = BaseMaterial3D.CULL_DISABLED
		ink.vertex_color_use_as_albedo = true
		ink.vertex_color_is_srgb = true
		if upright:
			ink.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
			ink.billboard_keep_scale = true
		if through:
			ink.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			ink.no_depth_test = true
		_materials[mkey] = ink
	result.surface_set_material(0, _materials[mkey])
	_cache[key] = result
	return result

static func sign_node(kind: int, radius: float) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh_for(kind, true)
	node.scale = Vector3.ONE * radius
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	# CPU culling cannot infer a camera-facing shader's rotated bounds.
	node.custom_aabb = AABB(Vector3(-1,-1,-1), Vector3(2,2,2))
	return node
