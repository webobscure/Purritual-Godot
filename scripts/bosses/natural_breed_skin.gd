extends RefCounted
## Purely visual original anatomical meshes. Game pivots, collision, clearance
## partitioning, timing, phase, hit flashes and staging remain owned by each boss.
const LIBRARY: MeshLibrary = preload("res://assets/models/great_one/export/boss_feline_anatomy.res")
static func mesh_for(breed: String, joint: String, part: String, fallback: Mesh) -> Mesh:
	var id := LIBRARY.find_item_by_name(breed + "__" + joint + "__" + part)
	if id < 0: id = LIBRARY.find_item_by_name(breed + "__" + part)
	return LIBRARY.get_item_mesh(id) if id >= 0 else fallback


static func apply_coat(mat: StandardMaterial3D, skin: Mesh) -> void:
	var source := skin.surface_get_material(0) as StandardMaterial3D
	if source != null and source.albedo_texture != null: mat.albedo_texture = source.albedo_texture
