extends Node
## Test the shipping path, not fallback/default legacy procedural geometry.
const LIB:MeshLibrary=preload("res://assets/models/great_one/export/boss_feline_anatomy.res")
const MODELS:Dictionary={"regent":preload("res://scripts/bosses/briar_regent_model.gd"),"bengal":preload("res://scripts/bosses/bengal_huntress_model.gd"),"lunar":preload("res://scripts/bosses/lunar_guardian_model.gd")}
var failures:=0
var checks:=0
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:failures+=1;printerr("[FAIL] ",label)
func _ready()->void:
	var used:Dictionary={};var total:=0
	for breed:String in MODELS:
		var model:BossModel=MODELS[breed].new()
		# Original 48-item MeshLibrary contract must retain its Lunar
		# proxy/fallback unchanged even when the new separate shell ships.
		if breed=="lunar":model._enable_continuous_skin=false
		add_child(model);model.set_process(false)
		var count:=0;var pix:Image;var tex:Texture2D
		for node:MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
			if node.layers!=(1<<11):continue
			if breed=="bengal" and node.name=="BlackenedHuntCollar":continue # legacy fitted ritual accessory, only
			var key:=breed+"__"+String(node.get_parent().name)+"__"+String(node.name);var id:=LIB.find_item_by_name(key)
			if id<0:key=breed+"__"+String(node.name);id=LIB.find_item_by_name(key)
			check(id>=0,"native replacement "+key)
			if id<0:continue
			var mesh:=LIB.get_item_mesh(id)
			check(mesh==node.mesh and mesh.get_faces().size()>=3 and mesh.get_surface_count()==1,"no accidental fallback: "+key)
			used[key]=true;count+=1
			var mat:=node.material_override as StandardMaterial3D
			if mat==model._fur:
				if tex==null:tex=mat.albedo_texture
				check(mat.albedo_texture==tex,"one original shared baked atlas "+key)
		if tex!=null:pix=tex.get_image()
		check(pix!=null and pix.get_width()>512 and pix.get_height()==pix.get_width(),"valid baked coat pixels "+breed)
		if pix!=null:print("BREED_ATLAS ",breed," ",pix.get_size()," stored bytes ",pix.get_data_size()," hash32 ",hash(pix.get_data()))
		print("BREED_NATIVE ",breed," ",count);total+=count;model.free()
	var ids:=LIB.get_item_list();check(ids.size()==48 and used.size()==ids.size() and total==51,"exact authored inventory and expected 51 attached instances")
	for id in ids:check(used.has(LIB.get_item_name(id)),"unused native mesh "+LIB.get_item_name(id))
	print("BOSS_BREED_LIBRARY ",used.size()," unique / ",total," attached; failures: ",failures)
	print("checks: ",checks,"    failures: ",failures)
	print("RESULT: ALL PASS" if failures==0 else "RESULT: FAILURES PRESENT")
	get_tree().quit(0 if failures==0 else 1)
