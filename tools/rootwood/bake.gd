extends SceneTree
## Offline; packed single-surface pieces use automatic original-vertex reindex LOD.
## Run after sculpt.py: ROOTWOOD_DATA=/tmp/yew.json godot --headless --path . --script res://tools/rootwood/bake.gd
func _initialize()->void:
	var input:=FileAccess.open(OS.get_environment("ROOTWOOD_DATA"),FileAccess.READ)
	if input==null:push_error("ROOTWOOD_DATA missing");quit(1);return
	var parsed:Dictionary=JSON.parse_string(input.get_as_text())
	var lib:=MeshLibrary.new()
	var image:=Image.load_from_file(OS.get_environment("ROOTWOOD_DATA").get_base_dir().path_join("rootwood_bark.png"))
	image.generate_mipmaps()
	var wood:=StandardMaterial3D.new()
	wood.resource_name="Storm-split yew"
	wood.vertex_color_use_as_albedo=true
	wood.vertex_color_is_srgb=true
	wood.roughness=.91
	wood.albedo_texture=ImageTexture.create_from_image(image)
	var ids:=parsed.keys();ids.sort()
	for key:String in ids:
		var record:Array=parsed[key]
		var xyz:=PackedVector3Array();var colors:=PackedColorArray()
		for q:Array in record[0]:xyz.append(Vector3(q[0],q[1],q[2]))
		for q:Array in record[1]:colors.append(Color(q[0],q[1],q[2],1.))
		var uv:=PackedVector2Array()
		for q:Array in record[3]:uv.append(Vector2(q[0],q[1]))
		var idx:=PackedInt32Array(record[2])
		var normals:=PackedVector3Array();normals.resize(xyz.size())
		for i in range(0,idx.size(),3):
			var a:=idx[i];var b:=idx[i+1];var c:=idx[i+2]
			var n:Vector3=(xyz[c]-xyz[a]).cross(xyz[b]-xyz[a])
			normals[a]+=n;normals[b]+=n;normals[c]+=n
		for i in normals.size():normals[i]=normals[i].normalized() if normals[i].length_squared()>1e-14 else Vector3.UP
		var arr:=[];arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_TEX_UV]=uv;arr[Mesh.ARRAY_VERTEX]=xyz;arr[Mesh.ARRAY_NORMAL]=normals;arr[Mesh.ARRAY_COLOR]=colors;arr[Mesh.ARRAY_INDEX]=idx
		var d:=ImporterMesh.new()
		d.add_surface(Mesh.PRIMITIVE_TRIANGLES,arr)
		d.generate_lods(60.,30.,[])
		var m:=d.get_mesh()
		m.surface_set_material(0,wood)
		var id:=lib.get_last_unused_item_id();lib.create_item(id);lib.set_item_name(id,key);lib.set_item_mesh(id,m)
		print("%s %d triangles, %d generated LODs"%[key,idx.size()/3,d.get_surface_lod_count(0)])
	var err:=ResourceSaver.save(lib,"res://assets/models/rootwood/export/rootwood.res",ResourceSaver.FLAG_COMPRESS)
	quit(0 if err==OK else 1)
