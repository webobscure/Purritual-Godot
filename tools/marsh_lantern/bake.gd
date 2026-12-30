extends SceneTree
## Offline V1.2 bake. High-detail cloth only. The authorized prior V1.1 MeshLibrary
## remains offline source; published runtime resource bundles everything it needs.
## Four edited pieces get a high-resolution close surface, then the prior V1.1
## game-scale base and prior simplifications. Hood's prior mesh is regenerated
## after removal of its defective internal fans. No old fan is retained in Hood LODs.
const OLD:="res://tools/marsh_lantern/reference/ferryman-v11.res"
const REFINE:=["Hood","Shroud","SoakedMantle","Sleeves"]
func _normals(xyz:PackedVector3Array,idx:PackedInt32Array,is_cloth:bool)->PackedVector3Array:
	var normals:=PackedVector3Array();normals.resize(xyz.size())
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

func _automatic(arr:Array,mat:Material)->ArrayMesh:
	var d:=ImporterMesh.new()
	d.add_surface(Mesh.PRIMITIVE_TRIANGLES,arr)
	d.generate_lods(60.,30.,[])
	var m:=d.get_mesh()
	m.surface_set_material(0,mat)
	return m

# Surface LOD data is exposed in RenderingServer as packed native indices.
func _lods(m:ArrayMesh)->Dictionary:
	var arr:Array=m.surface_get_arrays(0)
	var bytes_per_index:=2 if arr[Mesh.ARRAY_VERTEX].size()<=65535 else 4
	var src:=RenderingServer.mesh_get_surface(m.get_rid(),0)
	var result:Dictionary={}
	for l:Dictionary in src["lods"]:
		var raw:PackedByteArray=l["index_data"]
		var ids:=PackedInt32Array()
		for o in range(0,raw.size(),bytes_per_index):
			ids.append(raw.decode_u16(o) if bytes_per_index==2 else raw.decode_u32(o))
		result[l["edge_length"]]=ids
	return result

func _clean_old_hood(m:ArrayMesh)->ArrayMesh:
	var a:=m.surface_get_arrays(0)
	var v:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
	var old:PackedInt32Array=a[Mesh.ARRAY_INDEX]
	# V1.1 authoring generated a fan on each of 15 rings. Exactly one
	# (last ring) closes the back. Others share the fixed cap coordinate.
	var keep:=PackedInt32Array()
	var wrong:Dictionary={}
	for i in 14:
		var id:=i*46+45 # the fixed cap vertex after each ring's 45 vertices
		if id>=v.size() or v[id].distance_to(Vector3(-.103,1.246,.173))>.00001:
			push_error("unexpected V1.1 topology: changed reference");return null
		wrong[id]=true
	for i in range(0,old.size(),3):
		if not wrong.has(old[i]) and not wrong.has(old[i+1]) and not wrong.has(old[i+2]):
			keep.append(old[i]);keep.append(old[i+1]);keep.append(old[i+2])
	if old.size()-keep.size()!=14*44*3:
		push_error("unexpected obsolete hood faces");return null
	a[Mesh.ARRAY_INDEX]=keep
	a[Mesh.ARRAY_NORMAL]=_normals(v,keep,true)
	print("V1.1 Hood: removed ",(old.size()-keep.size())/3," erroneous interior triangles; same outer vertices")
	return _automatic(a,m.surface_get_material(0))

func _initialize()->void:
	var input:=FileAccess.open(OS.get_environment("MARSH_DATA"),FileAccess.READ)
	if input==null:push_error("MARSH_DATA missing");quit(1);return
	var parsed:Dictionary=JSON.parse_string(input.get_as_text())
	var lib:=MeshLibrary.new()
	var old:MeshLibrary=load(OLD)
	if old==null:push_error("Missing exact V1.1 authoring reference");quit(1);return
	var ids:=parsed.keys();ids.sort()
	for key:String in ids:
		var prior:ArrayMesh=old.get_item_mesh(old.find_item_by_name(key))
		var id:=lib.get_last_unused_item_id()
		lib.create_item(id);lib.set_item_name(id,key)
		if key not in REFINE:
			# Preserve exact accepted face, eyes, hands, iron, flame, links,
			# fine bindings and trailing hem arrays and all authored LODs.
			lib.set_item_mesh(id,prior)
			print(key," exact V1.1 mesh + LODs")
			continue
		var record:Array=parsed[key]
		var xyz:=PackedVector3Array();var colors:=PackedColorArray()
		for q:Array in record[0]:xyz.append(Vector3(q[0],q[1],q[2]))
		for q:Array in record[1]:colors.append(Color(q[0],q[1],q[2],1.))
		var uv:=PackedVector2Array()
		for q:Array in record[3]:uv.append(Vector2(q[0],q[1]))
		var idx:=PackedInt32Array(record[2])
		var normals:=_normals(xyz,idx,true)
		var original:ArrayMesh=_clean_old_hood(prior) if key=="Hood" else prior
		if original==null:quit(1);return
		var lower:Array=original.surface_get_arrays(0)
		var old_base:PackedInt32Array=lower[Mesh.ARRAY_INDEX]
		var old_lods:=_lods(original)
		var keys:=old_lods.keys();keys.sort()
		# Keep exact old LOD thresholds. The added near threshold only
		# switches *to* the old complete base ahead of its existing simplification.
		# Screen-space selection remains Godot's normal renderer logic.
		var first:=minf(.003,float(keys[0])*.25) if not keys.is_empty() else .003
		var lods:Dictionary={}
		var offset:=xyz.size()
		var base_lod:=PackedInt32Array()
		for j:int in old_base:base_lod.append(j+offset)
		lods[first]=base_lod
		for distance:float in keys:
			var shifted:=PackedInt32Array()
			for j:int in old_lods[distance]:shifted.append(j+offset)
			lods[distance]=shifted
		xyz.append_array(lower[Mesh.ARRAY_VERTEX])
		normals.append_array(lower[Mesh.ARRAY_NORMAL])
		colors.append_array(lower[Mesh.ARRAY_COLOR])
		uv.append_array(lower[Mesh.ARRAY_TEX_UV])
		var arr:=[];arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_TEX_UV]=uv;arr[Mesh.ARRAY_VERTEX]=xyz;arr[Mesh.ARRAY_NORMAL]=normals;arr[Mesh.ARRAY_COLOR]=colors;arr[Mesh.ARRAY_INDEX]=idx
		var m:=ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr,[],lods)
		m.surface_set_material(0,prior.surface_get_material(0))
		lib.set_item_mesh(id,m)
		print("%s close=%d, previous clean base=%d, new near threshold=%f, lods=%d"%[key,idx.size()/3,old_base.size()/3,first,lods.size()])
	var err:=ResourceSaver.save(lib,"res://assets/models/marsh_lantern/export/ferryman.res",ResourceSaver.FLAG_COMPRESS|ResourceSaver.FLAG_BUNDLE_RESOURCES)
	quit(0 if err==OK else 1)
