extends Node
## Shared Mesh and Material cache.
##
## The first pass built a fresh StandardMaterial3D and a fresh primitive mesh for every
## placeholder part — roughly 400 unique resources for one arena. Godot cannot batch draws
## that do not share a material, so that cost showed up directly as draw calls.
##
## Everything visual now asks here instead. Identical requests return the SAME resource,
## so the arena's hundreds of grass blades are one mesh and one material.
##
## Call sites look unchanged; only the allocation behaviour differs.

var _materials: Dictionary = {}
var _meshes: Dictionary = {}
# Random procedural map dimensions generate different keys every fresh seed.
# Retain shared identities across adjacent runs but never pin every historic
# map's primitives. Erasing a cache reference does not mutate or free a
# resource still owned by an active mesh, model or static shared template.
var _material_used: Dictionary = {}
var _mesh_used: Dictionary = {}

func begin_run_cache() -> void:
	for key in _materials.keys():
		if not _material_used.has(key):_materials.erase(key)
	for key in _meshes.keys():
		if not _mesh_used.has(key):_meshes.erase(key)
	_material_used.clear()
	_mesh_used.clear()

func _key(parts: Array) -> String:
	var s := ""
	for p in parts:
		s += str(p) + "|"
	return s

## An opaque stylized surface. Same colour + roughness -> same material instance.
func material(colour: Color, roughness: float = 0.92) -> StandardMaterial3D:
	var key := _key(["m", colour.to_html(), roughness])
	_material_used[key] = true
	if _materials.has(key):
		return _materials[key]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = colour
	mat.roughness = roughness
	mat.metallic = 0.0
	mat.metallic_specular = 0.15
	_materials[key] = mat
	return mat

## An emissive surface. Shared the same way.
func emissive(colour: Color, energy: float = 2.0) -> StandardMaterial3D:
	var key := _key(["e", colour.to_html(), energy])
	_material_used[key] = true
	if _materials.has(key):
		return _materials[key]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = colour
	mat.emission_enabled = true
	mat.emission = colour
	mat.emission_energy_multiplier = energy
	mat.roughness = 0.6
	_materials[key] = mat
	return mat

## A transparent emissive surface, for rings and telegraphs.
func emissive_alpha(colour: Color, energy: float, alpha: float) -> StandardMaterial3D:
	var key := _key(["ea", colour.to_html(), energy, alpha])
	_material_used[key] = true
	if _materials.has(key):
		return _materials[key]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(colour.r, colour.g, colour.b, alpha)
	mat.emission_enabled = true
	mat.emission = colour
	mat.emission_energy_multiplier = energy
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = 0.6
	_materials[key] = mat
	return mat

# --- meshes ---------------------------------------------------------------------------
# Primitives are cached by their defining numbers. A sphere of radius 0.15 exists once
# however many cats ask for one.

func sphere(radius: float, rings: int = 12, radial: int = 16) -> SphereMesh:
	var key := _key(["s", radius, rings, radial])
	_mesh_used[key] = true
	if _meshes.has(key):
		return _meshes[key]
	var m := SphereMesh.new()
	m.radius = radius
	m.height = radius * 2.0
	m.rings = rings
	m.radial_segments = radial
	_meshes[key] = m
	return m

func box(size: Vector3) -> BoxMesh:
	var key := _key(["b", size])
	_mesh_used[key] = true
	if _meshes.has(key):
		return _meshes[key]
	var m := BoxMesh.new()
	m.size = size
	_meshes[key] = m
	return m

func capsule(radius: float, height: float) -> CapsuleMesh:
	var h := maxf(height, radius * 2.0 + 0.001)
	var key := _key(["c", radius, h])
	_mesh_used[key] = true
	if _meshes.has(key):
		return _meshes[key]
	var m := CapsuleMesh.new()
	m.radius = radius
	m.height = h
	_meshes[key] = m
	return m

func cylinder(top: float, bottom: float, height: float, segments: int = 12) -> CylinderMesh:
	var key := _key(["y", top, bottom, height, segments])
	_mesh_used[key] = true
	if _meshes.has(key):
		return _meshes[key]
	var m := CylinderMesh.new()
	m.top_radius = top
	m.bottom_radius = bottom
	m.height = height
	m.radial_segments = segments
	_meshes[key] = m
	return m

func torus(inner: float, outer: float) -> TorusMesh:
	var key := _key(["t", inner, outer])
	_mesh_used[key] = true
	if _meshes.has(key):
		return _meshes[key]
	var m := TorusMesh.new()
	m.inner_radius = inner
	m.outer_radius = outer
	_meshes[key] = m
	return m

## The shared radial falloff used by every blob shadow.
var _blob: GradientTexture2D

func blob_texture() -> GradientTexture2D:
	if _blob != null:
		return _blob
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	g.colors = PackedColorArray([
		Color(1, 1, 1, 1),
		Color(1, 1, 1, 0.55),
		Color(1, 1, 1, 0.0)])
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 128
	t.height = 128
	_blob = t
	return _blob

## Counts, for the debug overlay.
func stats() -> Dictionary:
	return {"materials": _materials.size(), "meshes": _meshes.size()}
