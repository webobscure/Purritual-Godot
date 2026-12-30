extends RefCounted
## Short local crossfade only where the giant and the ordinary cat already
## occupy the same place and size. Never modifies an imported/shared material.
## The opaque resources are restored before the released cat can move again.
const Geometry := preload("res://scripts/presentation/unbinding/visible_geometry.gd")
const CoatAlpha := preload("res://shaders/cat/cat_coat_alpha.gdshader")
const EyeAlpha := preload("res://scripts/presentation/unbinding/eye_fade.gdshader")
const SkinAlpha := preload("res://scripts/presentation/unbinding/sphynx_fade.gdshader")
var _rows: Array[Dictionary] = []
var _decals: Array[Dictionary] = []
var alpha := 1.
var active := false

func prepare(root: Node3D) -> void:
	for m in Geometry.visible_meshes(root):
		var override := m.material_override
		if override != null:
			_add(m, -1, override, override)
		else:
			for i in m.mesh.get_surface_count():
				_add(m, i, m.get_active_material(i), m.get_surface_override_material(i))
	for decal in root.find_children("*", "Decal", true, false):
		_decals.append({"node":decal, "mix":decal.albedo_mix})

func _add(mesh: MeshInstance3D, surface: int, source: Material, original: Material) -> void:
	var fade: Material
	if source is BaseMaterial3D:
		fade = source.duplicate()
		fade.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	elif source is ShaderMaterial:
		var shader := source.shader as Shader
		var path := shader.resource_path
		var replacement: Shader
		if path.ends_with("cat_coat.gdshader"): replacement = CoatAlpha
		elif path.ends_with("cat_eye.gdshader"): replacement = EyeAlpha
		elif path.ends_with("sphynx_skin.gdshader"): replacement = SkinAlpha
		else:
			# No unexpected shader should turn into an opaque duplicate.
			# The current five models and C2 coat use only the explicit paths.
			push_error("Unbinding: unsupported fade shader " + path); return
		fade = ShaderMaterial.new()
		fade.shader = replacement
		for u in shader.get_shader_uniform_list():
			fade.set_shader_parameter(u.name, source.get_shader_parameter(u.name))
	else:
		fade = StandardMaterial3D.new()
		fade.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_rows.append({"mesh":mesh, "surface":surface, "original":original, "fade":fade,
		"colour":source.albedo_color if source is BaseMaterial3D else Color.WHITE})

func set_alpha(value: float) -> void:
	alpha = clampf(value, 0., 1.)
	if not active:
		active = true
		for row in _rows:
			var m: MeshInstance3D = row.mesh
			if row.surface < 0: m.material_override = row.fade
			else: m.set_surface_override_material(row.surface, row.fade)
	for row in _rows:
		var mat: Material = row.fade
		if mat is BaseMaterial3D:
			var c: Color = row.colour
			c.a *= alpha; mat.albedo_color = c
		elif mat.shader == CoatAlpha:
			mat.set_shader_parameter("alpha_center",alpha)
			mat.set_shader_parameter("alpha_edge",alpha)
			mat.set_shader_parameter("solidity",1.)
		else: mat.set_shader_parameter("unbinding_alpha",alpha)
	for row in _decals:
		if is_instance_valid(row.node): row.node.albedo_mix = row.mix * alpha

func restore() -> void:
	if active:
		for row in _rows:
			if not is_instance_valid(row.mesh): continue
			if row.surface < 0: row.mesh.material_override = row.original
			else: row.mesh.set_surface_override_material(row.surface,row.original)
		for row in _decals:
			if is_instance_valid(row.node): row.node.albedo_mix = row.mix
	active = false; alpha = 1.
