extends SceneTree
## Offline importer for sculpt_natural_boss_breeds.py (run on original source data only).
func _initialize() -> void:
	var src := OS.get_environment("BREED_ANATOMY_JSON")
	var source_data: Variant = JSON.parse_string(FileAccess.get_file_as_string(src))
	if not source_data is Dictionary:
		printerr("Cannot read sculpt data ", src); quit(1); return
	var library := MeshLibrary.new()
	var materials: Dictionary = {}
	for breed: String in ["regent", "bengal", "lunar"]:
		var pic := Image.load_from_file(src.get_base_dir().path_join(breed + "-pigment.png"))
		if pic == null: quit(1); return
		pic.generate_mipmaps()
		var tx := PortableCompressedTexture2D.new()
		tx.set_keep_compressed_buffer(true)
		tx.create_from_image(pic, PortableCompressedTexture2D.COMPRESSION_MODE_LOSSY, false, 0.91)
		tx.resource_name = breed + "_original_coat_atlas"
		var mat := StandardMaterial3D.new(); mat.albedo_texture = tx; materials[breed] = mat
	var id := 0
	for key: String in source_data:
		var mesh := ArrayMesh.new()
		var v := PackedVector3Array()
		var n := PackedVector3Array()
		var c := PackedColorArray()
		var uv := PackedVector2Array()
		for q: Array in source_data[key]:
			v.append(Vector3(q[0], q[1], q[2])); n.append(Vector3(q[3], q[4], q[5]))
			c.append(Color(q[6], q[7], q[8], 1)); uv.append(Vector2(q[9], q[10]))
		var channels: Array = []; channels.resize(Mesh.ARRAY_MAX)
		channels[Mesh.ARRAY_VERTEX] = v; channels[Mesh.ARRAY_NORMAL] = n
		channels[Mesh.ARRAY_COLOR] = c; channels[Mesh.ARRAY_TEX_UV] = uv
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, channels); mesh.resource_name = key
		mesh.surface_set_material(0, materials[key.get_slice("__",0)])
		library.create_item(id); library.set_item_name(id, key); library.set_item_mesh(id, mesh); id += 1
	var err := ResourceSaver.save(library, "res://assets/models/great_one/export/boss_feline_anatomy.res", ResourceSaver.FLAG_COMPRESS)
	print("BOSS ANATOMY native meshes ", id, " save ", err)
	quit(0 if err == OK else 1)
