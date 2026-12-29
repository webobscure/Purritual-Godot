extends SceneTree
## Original authored arrays, detailed flat facet normals + real mipmapped pigments.
func _initialize()->void:
	var input:=OS.get_environment("WARDER_DATA")
	if not FileAccess.file_exists(input):push_error("WARDER_DATA must point to carve.py output");quit(1);return
	var doc:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(input))
	var materials:={}
	for key:String in ["stone","iron","core","eye"]:
		var m:=StandardMaterial3D.new()
		m.resource_name="Warder "+key
		m.vertex_color_use_as_albedo=true
		m.vertex_color_is_srgb=true
		m.roughness=.92 if key=="stone" else .72
		if key in ["stone","iron"]:
			var image:=Image.load_from_file(input.get_base_dir().path_join(key+"_grain.png"))
			image.generate_mipmaps()
			m.albedo_texture=ImageTexture.create_from_image(image)
		if key=="iron":m.metallic=.55
		if key in ["core","eye"]:
			m.emission_enabled=true
			m.emission=Color("cf8953") if key=="core" else Color("e4b580")
			m.emission_energy_multiplier=1.28 if key=="core" else .82
		materials[key]=m
	var library:=MeshLibrary.new()
	var names:Array=doc.pieces.keys();names.sort()
	for key:String in names:
		var r:Array=doc.pieces[key]
		var positions:=PackedVector3Array();var colors:=PackedColorArray();var uv:=PackedVector2Array();var norms:=PackedVector3Array()
		for q:Array in r[0]:positions.append(Vector3(q[0],q[1],q[2]))
		for q:Array in r[1]:colors.append(Color(q[0],q[1],q[2]))
		for q:Array in r[3]:uv.append(Vector2(q[0],q[1]))
		for q:Array in r[4]:norms.append(Vector3(q[0],q[1],q[2]))
		var a:=[];a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX]=positions;a[Mesh.ARRAY_NORMAL]=norms;a[Mesh.ARRAY_COLOR]=colors;a[Mesh.ARRAY_INDEX]=PackedInt32Array(r[2]);a[Mesh.ARRAY_TEX_UV]=uv
		var mesh:=ImporterMesh.new();mesh.add_surface(Mesh.PRIMITIVE_TRIANGLES,a);mesh.generate_lods(60.,30.,[])
		var m:=mesh.get_mesh();m.resource_name=key;m.surface_set_material(0,materials[doc.kinds[key]])
		var id:=library.get_last_unused_item_id();library.create_item(id);library.set_item_name(id,key);library.set_item_mesh(id,m)
		print(key," ",r[2].size()/3," triangles; ",mesh.get_surface_lod_count(0)," generated LODs")
	var status:=ResourceSaver.save(library,"res://assets/models/sentinel_stone/export/warder.res",ResourceSaver.FLAG_COMPRESS)
	quit(0 if status==OK else 1)
