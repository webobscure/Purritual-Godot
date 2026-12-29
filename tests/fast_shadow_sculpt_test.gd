extends Node3D
## Production actor and genuine baked surfaces; no geometry loaded from authoring JSON.
const ENEMY:=preload("res://scenes/entities/enemy.tscn")
const LIB:MeshLibrary=preload("res://assets/models/processional/export/actors.res")
var checks:=0
var failures:=0
func expect(ok:bool,label:String)->void:
	checks+=1
	if not ok:failures+=1
	print("%s %s"%["[PASS]" if ok else "[FAIL]",label])
func _ready()->void:
	RunState.begin_run(RunState.Mode.RUN,1811)
	var enemy:Enemy=ENEMY.instantiate()
	enemy.definition=EnemyRegistry.get_enemy(&"fast_shadow")
	add_child(enemy)
	enemy.set_physics_process(false)
	var v=enemy._view
	expect(v._body.mesh==LIB.get_item_mesh(LIB.find_item_by_name("slim/body/1")),"real Fast actor selects the authored body")
	var ids:=0
	var total:=0
	var atlas_material:StandardMaterial3D=v._body.get_active_material(0)
	for id:int in LIB.get_item_list():
		if not LIB.get_item_name(id).begins_with("slim/"):continue
		ids+=1
		var m:=LIB.get_item_mesh(id)
		var a:=m.surface_get_arrays(0)
		var uv:PackedVector2Array=a[Mesh.ARRAY_TEX_UV]
		var tangents:PackedFloat32Array=a[Mesh.ARRAY_TANGENT]
		var valid:bool=uv.size()==a[Mesh.ARRAY_VERTEX].size() and tangents.size()==uv.size()*4
		var tiles:Dictionary={}
		for p in uv:
			valid=valid and p.is_finite() and p.x>0 and p.x<1 and p.y>0 and p.y<1 and absf(p.x-.5)>.009 and absf(p.y-.5)>.009
			tiles[int(p.x*2)+2*int(p.y*2)]=true
		expect(valid and m.surface_get_material(0)==atlas_material,"guarded UVs, actual tangents, shared surface: "+LIB.get_item_name(id))
		if LIB.get_item_name(id)=="slim/body/1":expect(tiles.size()==4,"cranial skin, ragged linen, leather bindings and eye/tooth surfaces use distinct atlas cells")
		total+=int(a[Mesh.ARRAY_INDEX].size()/3)
	expect(ids==9 and total<=7000,"all nine rig parts remain within role budget")
	expect(atlas_material.resource_path=="res://assets/models/processional/fast/ash.tres" and not atlas_material.uv1_triplanar and atlas_material.normal_enabled and atlas_material.normal_texture!=null and atlas_material.roughness_texture!=null and atlas_material.albedo_texture.get_size()==Vector2(512,512),"runtime uses actual UV colour/normal/roughness maps")
	for eye:MeshInstance3D in v._eyes:
		var ink:=eye.material_override as StandardMaterial3D
		expect(eye.mesh is SphereMesh and is_equal_approx(eye.mesh.radius,.0032) and ink.emission_energy_multiplier<=.4,"small cold eye glint remains inside the lowered eyelids")
	var shape:Shape3D=enemy.get_node("Collision").shape
	var hp:=enemy.health.hp
	v.flash()
	for i in 45:v.update(enemy,1./60)
	expect(shape==enemy.get_node("Collision").shape and hp==enemy.health.hp and v._body.material_override==atlas_material,"real hit flash restores same atlas; physical body and health unchanged")
	enemy.free()
	print("checks: %d    failures: %d\nRESULT: %s"%[checks,failures,"ALL PASS" if failures==0 else "FAILURES PRESENT"])
	TestExit.quit(get_tree(),0 if failures==0 else 1)
