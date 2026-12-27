extends Node
## 094 actual RefCounted identity/eviction and active owner safety. No gameplay profile.
var checks:=0
var failures:=0
func check(label:String,yes:bool)->void:
	checks+=1
	if not yes:failures+=1
	print("[PASS] " if yes else "[FAIL] ",label)
func _ready()->void:
	var common:Mesh=Resources.cylinder(.176321,.232137,.827361,7)
	var common_mat:Material=Resources.material(Color(.182,.297,.413),.7321)
	var old:Mesh=Resources.sphere(.173765,7,9)
	var old_mat:Material=Resources.emissive(Color(.137,.279,.381),2.735)
	var old_ref:WeakRef=weakref(old);var old_mat_ref:WeakRef=weakref(old_mat)
	var old_id:=old.get_instance_id();var old_mat_id:=old_mat.get_instance_id()
	var active:MeshInstance3D=MeshInstance3D.new()
	var active_mesh:Mesh=Resources.box(Vector3(.17183,.29357,.43371));var active_mat:Material=Resources.material(Color(.531,.347,.693),.7123)
	active.mesh=active_mesh;active.material_override=active_mat;add_child(active)
	var active_mesh_id:=active_mesh.get_instance_id();var active_mat_id:=active_mat.get_instance_id()
	var blob:=Resources.blob_texture()
	check("same-run requests share exact primitive/material identities",Resources.cylinder(.176321,.232137,.827361,7)==common and Resources.material(Color(.182,.297,.413),.7321)==common_mat and Resources.sphere(.173765,7,9)==old)
	old=null;old_mat=null
	# Advance into same next run: the previous generation is retained.
	Resources.begin_run_cache()
	check("previous-run keys retained, reusable adjacent-run identities",is_instance_id_valid(old_id) and is_instance_id_valid(old_mat_id) and Resources.cylinder(.176321,.232137,.827361,7)==common and Resources.material(Color(.182,.297,.413),.7321)==common_mat)
	# Only the common keys were touched. Old-only keys must release cache refs.
	Resources.begin_run_cache()
	check("old-only mesh/material evicted and real weakrefs released",old_ref.get_ref()==null and old_mat_ref.get_ref()==null and not is_instance_id_valid(old_id) and not is_instance_id_valid(old_mat_id))
	check("live scene owner remains valid when its cached references expire",is_instance_id_valid(active_mesh_id) and is_instance_id_valid(active_mat_id) and active.mesh==active_mesh and active.material_override==active_mat and (active.mesh as BoxMesh).size.is_equal_approx(Vector3(.17183,.29357,.43371)) and not Resources._meshes.values().has(active_mesh) and not Resources._materials.values().has(active_mat))
	check("commonly requested resources and shared static blob survive",Resources.cylinder(.176321,.232137,.827361,7)==common and Resources.material(Color(.182,.297,.413),.7321)==common_mat and Resources.blob_texture()==blob)
	var recreated:Mesh=Resources.box(Vector3(.17183,.29357,.43371))
	check("evicted shape recreation identical geometry and same new-run reuse",recreated!=active_mesh and (recreated as BoxMesh).size.is_equal_approx((active_mesh as BoxMesh).size) and Resources.box(Vector3(.17183,.29357,.43371))==recreated and active.mesh==active_mesh)
	print("checks: %d    failures: %d"%[checks,failures]);print("RESULT: ","ALL PASS" if failures==0 else "FAILURES PRESENT")
	TestExit.quit(get_tree(),0 if failures==0 else 1)
