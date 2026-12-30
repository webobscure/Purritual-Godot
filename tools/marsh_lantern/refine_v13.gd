extends SceneTree
## Offline, exact V1.2 reference; no per-actor work and no new textures.
## Preserve every untouched mesh/material, all cloth geometry and index
## buffers, weld only smooth circumferential UV seams. Refine near face
## sampling, keep exact prior coarse face and lower LODs. Small cold eyes.
const V12:="res://tools/marsh_lantern/reference/ferryman-v12.res"
const OUT:="res://assets/models/marsh_lantern/export/ferryman.res"
const SEAMS:=["Hood","Sleeves","Hands","LanternFrame","Wick","LampCore"]

func _lods(m:ArrayMesh)->Dictionary:
	var a:Array=m.surface_get_arrays(0)
	var stride:=2 if a[Mesh.ARRAY_VERTEX].size()<=65535 else 4
	var src:=RenderingServer.mesh_get_surface(m.get_rid(),0)
	var result:Dictionary={}
	for l:Dictionary in src["lods"]:
		var raw:PackedByteArray=l.index_data
		var ids:=PackedInt32Array()
		for o in range(0,raw.size(),stride):ids.append(raw.decode_u16(o) if stride==2 else raw.decode_u32(o))
		result[l.edge_length]=ids
	return result

func _mesh(a:Array,mat:Material,lods:Dictionary)->ArrayMesh:
	var m:=ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a,[],lods)
	m.surface_set_material(0,mat)
	return m

func _weld_wraps(a:Array,source:PackedInt32Array,normals:PackedVector3Array)->int:
	# Two points must be the same physical ring endpoint, separated by an
	# integer texture repeat, not a fold contact/hard cap. Resolve only
	# smooth faces, never smooth over a deliberate sharp perpendicular edge.
	var xyz:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
	var uv:PackedVector2Array=a[Mesh.ARRAY_TEX_UV]
	var use:Dictionary={}
	for x:int in source:use[x]=true
	var groups:Dictionary={}
	for i:int in use:
		var q:=Vector3i((xyz[i]*100000.).round())
		if not groups.has(q):groups[q]=[]
		groups[q].append(i)
	var changed:Dictionary={}
	for key in groups:
		var ids:Array=groups[key]
		for ai in ids.size():
			var i:int=ids[ai]
			for bj in range(ai+1,ids.size()):
				var j:int=ids[bj]
				var delta:=uv[i]-uv[j]
				if absf(delta.x)<.8 or absf(delta.x-roundf(delta.x))>.025 or absf(delta.y)>.0001:continue
				if normals[i].dot(normals[j])<=.50:continue
				var n:Vector3=(normals[i]+normals[j]).normalized()
				if normals[i].dot(normals[j])<.99999:
					normals[i]=n;normals[j]=n;changed[i]=true;changed[j]=true
	return changed.size()

func _wrapped_mesh(old:ArrayMesh)->ArrayMesh:
	var a:Array=old.surface_get_arrays(0)
	var lods:=_lods(old)
	var normals:PackedVector3Array=a[Mesh.ARRAY_NORMAL].duplicate()
	var count:=_weld_wraps(a,a[Mesh.ARRAY_INDEX],normals)
	# V1.2 near cloth and complete first coarse level occupy separate vertex
	# ranges. Smooth the exact old coarse wrap independently, preserving all
	# indexed arrays, never blend normals of different resolution samples.
	var used:Dictionary={}
	for i:int in a[Mesh.ARRAY_INDEX]:used[i]=true
	if not lods.is_empty():
		var keys:=lods.keys();keys.sort()
		var coarse:PackedInt32Array=lods[keys[0]];var separate:=true
		for i:int in coarse:
			if used.has(i):separate=false;break
		if separate:count+=_weld_wraps(a,coarse,normals)
	if count==0:return old
	a[Mesh.ARRAY_NORMAL]=normals
	print("Welded smooth UV ring endpoints: ",count)
	return _mesh(a,old.surface_get_material(0),lods)

func _normals(v:PackedVector3Array,idx:PackedInt32Array)->PackedVector3Array:
	var n:=PackedVector3Array();n.resize(v.size())
	for i in range(0,idx.size(),3):
		var a:=idx[i];var b:=idx[i+1];var c:=idx[i+2]
		var normal:Vector3=(v[c]-v[a]).cross(v[b]-v[a])
		if normal.length_squared()<1e-14:continue
		normal=normal.normalized()
		n[a]+=normal*(v[c]-v[a]).angle_to(v[b]-v[a])
		n[b]+=normal*(v[a]-v[b]).angle_to(v[c]-v[b])
		n[c]+=normal*(v[b]-v[c]).angle_to(v[a]-v[c])
	for i in n.size():n[i]=n[i].normalized() if n[i].length_squared()>1e-14 else Vector3.FORWARD
	# Coincident ring endpoints on the continuous face are a sampling seam
	# (UV may be zero for pigment-only skin); smooth them, not real opposed
	# layers or deliberate folds.
	var groups:Dictionary={}
	for i in v.size():
		var q:=Vector3i((v[i]*100000.).round())
		if not groups.has(q):groups[q]=[]
		groups[q].append(i)
	for key in groups:
		var ids:Array=groups[key]
		for ai in ids.size():
			var i:int=ids[ai]
			for bj in range(ai+1,ids.size()):
				var j:int=ids[bj]
				if n[i].dot(n[j])>.55:
					var z:Vector3=(n[i]+n[j]).normalized();n[i]=z;n[j]=z
	return n

func _arrays(data:Dictionary)->Array:
	var xyz:=PackedVector3Array();var uv:=PackedVector2Array();var colors:=PackedColorArray()
	for p in data.vertices:xyz.append(Vector3(p[0],p[1],p[2]))
	for p in data.uv:uv.append(Vector2(p[0],p[1]))
	for p in data.colors:colors.append(Color(p[0],p[1],p[2],p[3]))
	var idx:=PackedInt32Array(data.idx)
	var a:=[];a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX]=xyz;a[Mesh.ARRAY_NORMAL]=_normals(xyz,idx);a[Mesh.ARRAY_TEX_UV]=uv;a[Mesh.ARRAY_COLOR]=colors;a[Mesh.ARRAY_INDEX]=idx
	return a

func _new_face(old:ArrayMesh,data:Dictionary)->ArrayMesh:
	var a:=_arrays(data);var lower:=old.surface_get_arrays(0)
	var off:int=a[Mesh.ARRAY_VERTEX].size()
	# Same parametric controls only resampled at close range. At normal camera
	# distance the exact previous geometry and prior LOD thresholds remain.
	for attr:int in [Mesh.ARRAY_VERTEX,Mesh.ARRAY_NORMAL,Mesh.ARRAY_TEX_UV,Mesh.ARRAY_COLOR]:
		var joined:Variant=a[attr];joined.append_array(lower[attr]);a[attr]=joined
	var lods:Dictionary={};var coarse:=PackedInt32Array()
	for i:int in lower[Mesh.ARRAY_INDEX]:coarse.append(i+off)
	lods[.0025]=coarse
	for key:float in _lods(old):
		var shifted:=PackedInt32Array()
		for i:int in _lods(old)[key]:shifted.append(i+off)
		lods[key]=shifted
	return _mesh(a,old.surface_get_material(0),lods)

func _initialize()->void:
	var input:=FileAccess.open(OS.get_environment("MARSH_REFINEMENT"),FileAccess.READ)
	if input==null:push_error("MARSH_REFINEMENT missing");quit(1);return
	var parsed:Dictionary=JSON.parse_string(input.get_as_text())
	var old:MeshLibrary=load(V12)
	if old==null:push_error("Missing exact V1.2 authoring reference");quit(1);return
	var lib:=MeshLibrary.new()
	var eye_mat:=StandardMaterial3D.new()
	eye_mat.resource_name="MarshV13_ColdIris"
	eye_mat.vertex_color_use_as_albedo=true
	eye_mat.vertex_color_is_srgb=true
	# Original glint material was not emissive in the Godot source. A narrow
	# restrained glow multiplies the cold iris pigment (no dynamic light).
	eye_mat.emission_enabled=true
	eye_mat.emission=Color.WHITE
	eye_mat.emission_operator=BaseMaterial3D.EMISSION_OP_MULTIPLY
	eye_mat.emission_energy_multiplier=.62
	eye_mat.roughness=.53
	for id in old.get_item_list():
		var key:=old.get_item_name(id)
		var previous:ArrayMesh=old.get_item_mesh(id)
		var current:=previous
		if key in SEAMS:
			print(key,": ")
			current=_wrapped_mesh(previous)
		elif key=="HollowMask":
			current=_new_face(previous,parsed[key])
		elif key.begins_with("Eye"):
			var lods:Dictionary={};var prior_keys:=_lods(previous).keys();prior_keys.sort()
			lods[prior_keys[0]]=PackedInt32Array(parsed[key].coarse_idx)
			current=_mesh(_arrays(parsed[key]),eye_mat,lods)
		lib.create_item(id);lib.set_item_name(id,key);lib.set_item_mesh(id,current)
		var a:=current.surface_get_arrays(0)
		print(key," main triangles ",a[Mesh.ARRAY_INDEX].size()/3," same_resource=",current==previous)
	var err:=ResourceSaver.save(lib,OUT,ResourceSaver.FLAG_COMPRESS|ResourceSaver.FLAG_BUNDLE_RESOURCES)
	quit(0 if err==OK else 1)
