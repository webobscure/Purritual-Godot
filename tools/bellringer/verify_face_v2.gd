extends SceneTree
## Offline role-only reference parity and actual new runtime mesh LODs.
const OLD:="res://tools/bellringer/reference/bellringer-v1.res"
const NEW:="res://assets/models/bellringer/export/bellringer.res"
var checks:=0
var failures:=0
func check(label:String,ok:bool)->void:
	checks+=1;failures+=int(not ok)
	print("%s %s"%["[PASS]" if ok else "[FAIL]",label])
func lods(m:ArrayMesh)->Dictionary:
	var a:=m.surface_get_arrays(0)
	var stride:=2 if a[Mesh.ARRAY_VERTEX].size()<=65535 else 4
	var src:=RenderingServer.mesh_get_surface(m.get_rid(),0)
	var result:Dictionary={}
	for l:Dictionary in src["lods"]:
		var raw:PackedByteArray=l.index_data
		var idx:=PackedInt32Array()
		for o in range(0,raw.size(),stride):idx.append(raw.decode_u16(o) if stride==2 else raw.decode_u32(o))
		result[l.edge_length]=idx
	return result
func same_arrays(a:Array,b:Array)->bool:
	for k in [Mesh.ARRAY_VERTEX,Mesh.ARRAY_NORMAL,Mesh.ARRAY_COLOR,Mesh.ARRAY_TEX_UV,Mesh.ARRAY_INDEX]:
		if a[k]!=b[k]:return false
	return true
func _initialize()->void:
	var old:MeshLibrary=load(OLD)
	var new:MeshLibrary=load(NEW)
	var old_total:=0
	var high:=0
	var other_total:=0
	var face_coarse:=0
	var other_ok:=true
	var materials_ok:=true
	var lod_ok:=true
	for id:int in old.get_item_list():
		var key:=old.get_item_name(id)
		var om:ArrayMesh=old.get_item_mesh(id)
		var nm:ArrayMesh=new.get_item_mesh(new.find_item_by_name(key))
		var a:=om.surface_get_arrays(0);var b:=nm.surface_get_arrays(0)
		var ol:=lods(om);var nl:=lods(nm)
		old_total+=a[Mesh.ARRAY_INDEX].size()/3;high+=b[Mesh.ARRAY_INDEX].size()/3
		var o:StandardMaterial3D=om.surface_get_material(0);var n:StandardMaterial3D=nm.surface_get_material(0)
		materials_ok=materials_ok and o.vertex_color_use_as_albedo==n.vertex_color_use_as_albedo and o.roughness==n.roughness and o.metallic==n.metallic and o.shading_mode==n.shading_mode
		var ot:Texture2D=o.albedo_texture;var nt:Texture2D=n.albedo_texture
		materials_ok=materials_ok and ((ot==null and nt==null) or (ot!=null and nt!=null and ot.get_image().get_data()==nt.get_image().get_data()))
		if key not in ["Skull","Jaw"]:
			other_ok=other_ok and same_arrays(a,b) and ol==nl
			other_total+=a[Mesh.ARRAY_INDEX].size()/3
		else:
			var keys:=nl.keys();keys.sort()
			lod_ok=lod_ok and keys.size()>=3
			var counts:Array=[]
			for k:float in keys:counts.append(nl[k].size()/3)
			print(key," V1=",a[Mesh.ARRAY_INDEX].size()/3," close=",b[Mesh.ARRAY_INDEX].size()/3," actual new LODs=",keys," triangle counts=",counts)
			# At least one real decimation level should retain complexity at or near
			# the old budget rather than keeping only the high-poly skull far away.
			var small:=2147483647
			for c:int in counts:small=mini(small,c)
			face_coarse+=small
	check("all fourteen approved non-face meshes (including eyes) exact source arrays and entire native LOD maps",other_ok)
	check("approved original pigments/material properties and all texture bytes unchanged",materials_ok)
	check("two new sculpts have at least three native LOD buffers and low-detail total <= prior full budget",lod_ok and other_total+face_coarse<=old_total)
	check("near triangle count bounded; same sixteen distinct drawables",high<=15000 and old.get_item_list().size()==16 and new.get_item_list().size()==16)
	check("new runtime MeshLibrary self-contained, no offline reference dependency",ResourceLoader.get_dependencies(NEW).is_empty())
	print("FACE_TOTAL old=",old_total," high=",high," lowest_face_LOD_other_base=",other_total+face_coarse)
	print("checks: %d    failures: %d
RESULT: %s"%[checks,failures,"ALL PASS" if failures==0 else "FAILURES PRESENT"])
	quit(0 if failures==0 else 1)
