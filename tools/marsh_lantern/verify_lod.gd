extends SceneTree
## Offline invariant for V1.1 -> V1.2 authoring; not part of game.
const OLD:="res://tools/marsh_lantern/reference/ferryman-v11.res"
const NEW:="res://assets/models/marsh_lantern/export/ferryman.res"
const REFINE:=["Hood","Shroud","SoakedMantle","Sleeves"]
var checks:=0
var failures:=0
func check(label:String,ok:bool)->void:
	checks+=1;failures+=int(not ok)
	print("%s %s"%["[PASS]" if ok else "[FAIL]",label])
func lods(m:ArrayMesh)->Dictionary:
	var a:=m.surface_get_arrays(0)
	var stride:=2 if a[Mesh.ARRAY_VERTEX].size()<=65535 else 4
	var src:=RenderingServer.mesh_get_surface(m.get_rid(),0)
	var out:Dictionary={}
	for l:Dictionary in src["lods"]:
		var buf:PackedByteArray=l.index_data
		var idx:=PackedInt32Array()
		for o in range(0,buf.size(),stride):idx.append(buf.decode_u16(o) if stride==2 else buf.decode_u32(o))
		out[l.edge_length]=idx
	return out
func exact_arrays(a:Array,b:Array)->bool:
	for k in [Mesh.ARRAY_VERTEX,Mesh.ARRAY_NORMAL,Mesh.ARRAY_COLOR,Mesh.ARRAY_TEX_UV,Mesh.ARRAY_INDEX]:
		if a[k]!=b[k]:return false
	return true
func _initialize()->void:
	var old:MeshLibrary=load(OLD)
	var new:MeshLibrary=load(NEW)
	var total_close:=0
	var total_medium:=0
	var old_total:=0
	var other_exact:=true
	var old_lod_exact:=true
	var hood_exact:=true
	var no_internal:=true
	var tex_exact:=true
	var maxdelta:=0.
	for id:int in old.get_item_list():
		var key:=old.get_item_name(id)
		var om:ArrayMesh=old.get_item_mesh(id)
		var nm:ArrayMesh=new.get_item_mesh(new.find_item_by_name(key))
		var a:=om.surface_get_arrays(0);var b:=nm.surface_get_arrays(0)
		var ol:=lods(om);var nl:=lods(nm);var keys:=nl.keys();keys.sort()
		old_total+=a[Mesh.ARRAY_INDEX].size()/3
		total_close+=b[Mesh.ARRAY_INDEX].size()/3
		var ot:Texture2D=om.surface_get_material(0).albedo_texture
		var nt:Texture2D=nm.surface_get_material(0).albedo_texture
		tex_exact=tex_exact and ((ot==null and nt==null) or (ot!=null and nt!=null and ot.get_image().get_data()==nt.get_image().get_data()))
		if key not in REFINE:
			other_exact=other_exact and exact_arrays(a,b) and ol==nl
			total_medium+=b[Mesh.ARRAY_INDEX].size()/3;continue
		var offset:int=b[Mesh.ARRAY_VERTEX].size()-a[Mesh.ARRAY_VERTEX].size()
		var base:PackedInt32Array=nl[keys[0]]
		total_medium+=base.size()/3
		var av:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
		var bv:PackedVector3Array=b[Mesh.ARRAY_VERTEX]
		var same_vertices:=true
		for i in av.size():same_vertices=same_vertices and av[i]==bv[i+offset]
		var area_delta:Vector3=nm.get_aabb().size-om.get_aabb().size
		maxdelta=maxf(maxdelta,maxf(absf(area_delta.x),maxf(absf(area_delta.y),absf(area_delta.z))))
		if key=="Hood":
			# Exact prior outer geometry, free of 616 obsolete internal fan faces.
			var expected:=PackedInt32Array()
			var wrong:Dictionary={}
			for i in 14:wrong[i*46+45]=true
			var orig:PackedInt32Array=a[Mesh.ARRAY_INDEX]
			for i in range(0,orig.size(),3):
				if not wrong.has(orig[i]) and not wrong.has(orig[i+1]) and not wrong.has(orig[i+2]):
					expected.append(orig[i]+offset);expected.append(orig[i+1]+offset);expected.append(orig[i+2]+offset)
			hood_exact=same_vertices and base==expected and orig.size()-base.size()==616*3
			for j:float in keys:
				for n:int in nl[j]:
					no_internal=no_internal and not wrong.has(n-offset)
		else:
			var expected:=PackedInt32Array()
			for n:int in a[Mesh.ARRAY_INDEX]:expected.append(n+offset)
			var exact:=same_vertices and base==expected and keys.size()==ol.size()+1
			for dist:float in ol:
				var prior:=PackedInt32Array()
				for n:int in ol[dist]:prior.append(n+offset)
				exact=exact and nl.has(dist) and prior==nl.get(dist)
			# Original LOD attributes (including input normals) live in appended slots.
			for i:int in a[Mesh.ARRAY_NORMAL].size():
				exact=exact and a[Mesh.ARRAY_NORMAL][i].distance_to(b[Mesh.ARRAY_NORMAL][i+offset])<.0002
			old_lod_exact=old_lod_exact and exact
		print(key," V1.1=",a[Mesh.ARRAY_INDEX].size()/3," close=",b[Mesh.ARRAY_INDEX].size()/3," near switch=",keys[0]," coarse=",base.size()/3)
	check("12 non-refined parts exact V1.1 array data and identical LOD maps",other_exact)
	check("three refined wide cloth parts retain exact previous base, lower triangle indices, vertices and thresholds",old_lod_exact)
	check("Hood clean V1.1 game-scale base retains old outer vertices and removes exactly 616 internal fan triangles",hood_exact)
	check("all new Hood LOD buffers omit every obsolete fan vertex",no_internal)
	check("all original albedo texture bytes identical",tex_exact)
	check("unchanged old game-scale budget or smaller; close-only limit 15000; max AABB drift < 25mm",total_medium==old_total-616 and total_close<=15000 and maxdelta<.025)
	var deps:=ResourceLoader.get_dependencies(NEW)
	check("runtime asset self-contained, no reference art dependency in shipping",deps.is_empty())
	print("LOD_TOTAL old=",old_total," high=",total_close," medium=",total_medium," maximum_outer_extent_change_mm=",maxdelta*1000.)
	print("checks: %d    failures: %d
RESULT: %s"%[checks,failures,"ALL PASS" if failures==0 else "FAILURES PRESENT"])
	quit(0 if failures==0 else 1)
