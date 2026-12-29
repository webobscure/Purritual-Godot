extends SceneTree
## Original face-only bake. Preserve exact approved V1 bone material, all
## non-face meshes (including their native LODs) and original pose anchors.
## Run FACE_DATA=/tmp/face.json godot --headless --path . --script res://tools/bellringer/bake_face_v2.gd
const OLD:="res://tools/bellringer/reference/bellringer-v1.res"
func _normals(xyz:PackedVector3Array,idx:PackedInt32Array)->PackedVector3Array:
	var normals:=PackedVector3Array();normals.resize(xyz.size())
	var is_cloth:=true
	var adjacent:Array[Dictionary]=[]
	if is_cloth:
		for i in xyz.size():adjacent.append({})
	for i in range(0,idx.size(),3):
		var a:=idx[i];var b:=idx[i+1];var c:=idx[i+2]
		var n:Vector3=(xyz[c]-xyz[a]).cross(xyz[b]-xyz[a])
		if not is_cloth:
			normals[a]+=n;normals[b]+=n;normals[c]+=n
		elif n.length_squared()>1e-14:
			# Corner-angle weighting prevents sparse broad faces from biasing
			# dense folded bands across a cloth transition.
			var u:=n.normalized()
			normals[a]+=u*(xyz[c]-xyz[a]).angle_to(xyz[b]-xyz[a])
			normals[b]+=u*(xyz[a]-xyz[b]).angle_to(xyz[c]-xyz[b])
			normals[c]+=u*(xyz[b]-xyz[c]).angle_to(xyz[a]-xyz[c])
			adjacent[a][b]=true;adjacent[a][c]=true
			adjacent[b][a]=true;adjacent[b][c]=true
			adjacent[c][a]=true;adjacent[c][b]=true
	for i in normals.size():normals[i]=normals[i].normalized() if normals[i].length_squared()>1e-14 else Vector3.UP
	if is_cloth:
		# Smooth coincident UV-seam positions, but not turned-back hems or
		# genuinely separate oppositely facing fabric layers.
		var groups:Dictionary={}
		for i in xyz.size():
			var q:=Vector3i((xyz[i]*100000.).round())
			if not groups.has(q):groups[q]=[]
			groups[q].append(i)
		var merged:=normals.duplicate()
		for i in xyz.size():
			var n:=normals[i];var q:=Vector3i((xyz[i]*100000.).round())
			var combined:=n
			for j:int in groups[q]:
				if i!=j and normals[j].dot(n)>.55:combined+=normals[j]
			merged[i]=combined.normalized()
		normals=merged
		# One small, crease-preserving normal relaxation over textile only.
		var relaxed:=normals.duplicate()
		for i in normals.size():
			var n:=normals[i]
			var v:=Vector3.ZERO;var count:=0
			for j:int in adjacent[i]:
				if n.dot(normals[j])>.86:v+=normals[j];count+=1
			if count>0:relaxed[i]=n.lerp(v.normalized(),.27).normalized()
		normals=relaxed
	return normals

func _initialize()->void:
	var input:=FileAccess.open(OS.get_environment("FACE_DATA"),FileAccess.READ)
	if input==null:push_error("FACE_DATA missing");quit(1);return
	var parsed:Dictionary=JSON.parse_string(input.get_as_text())
	var old:MeshLibrary=load(OLD)
	if old==null or parsed.size()!=2 or not parsed.has("Skull") or not parsed.has("Jaw"):
		push_error("Missing exact approved body or malformed face input");quit(1);return
	var lib:=MeshLibrary.new()
	for id:int in old.get_item_list():
		var key:=old.get_item_name(id)
		var reference:ArrayMesh=old.get_item_mesh(id)
		lib.create_item(id);lib.set_item_name(id,key)
		if key not in ["Skull","Jaw"]:
			lib.set_item_mesh(id,reference);print("%s exact approved V1 mesh + LODs"%key);continue
		var record:Array=parsed[key]
		var xyz:=PackedVector3Array();var colors:=PackedColorArray()
		for q:Array in record[0]:xyz.append(Vector3(q[0],q[1],q[2]))
		for q:Array in record[1]:colors.append(Color(q[0],q[1],q[2],1.))
		var uv:=PackedVector2Array()
		for q:Array in record[3]:uv.append(Vector2(q[0],q[1]))
		var idx:=PackedInt32Array(record[2])
		var normals:=_normals(xyz,idx)
		var arr:=[];arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_TEX_UV]=uv;arr[Mesh.ARRAY_VERTEX]=xyz;arr[Mesh.ARRAY_NORMAL]=normals;arr[Mesh.ARRAY_COLOR]=colors;arr[Mesh.ARRAY_INDEX]=idx
		var d:=ImporterMesh.new()
		d.add_surface(Mesh.PRIMITIVE_TRIANGLES,arr)
		d.generate_lods(60.,30.,[])
		var m:=d.get_mesh()
		m.surface_set_material(0,reference.surface_get_material(0))
		lib.set_item_mesh(id,m)
		print("%s %d triangles, %d generated LODs"%[key,idx.size()/3,d.get_surface_lod_count(0)])
	var err:=ResourceSaver.save(lib,"res://assets/models/bellringer/export/bellringer.res",ResourceSaver.FLAG_COMPRESS|ResourceSaver.FLAG_BUNDLE_RESOURCES)
	quit(0 if err==OK else 1)
