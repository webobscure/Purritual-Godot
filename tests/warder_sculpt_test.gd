extends Node3D
## Artist-facing contracts of the baked Ruins Sentinel, independent of AI tests.
const ACTOR:=preload("res://scenes/entities/enemy.tscn")
const STONE:=preload("res://assets/models/sentinel_stone/export/warder.res")
var checks:=0
var failures:=0
func expect(ok:bool,label:String,detail:Variant="")->void:
	checks+=1
	if not ok:failures+=1
	print("%s %s %s"%["[PASS]" if ok else "[FAIL]",label,detail])
func actor()->Enemy:
	var e:Enemy=ACTOR.instantiate();e.definition=EnemyRegistry.get_enemy(&"ruins_sentinel");add_child(e);e.set_physics_process(false);e.state=Enemy.State.CHASE;return e
func _ready()->void:
	RunState.begin_run(RunState.Mode.RUN,141)
	var first:=actor();var second:=actor();var view=first._view;var other=second._view
	for i in 100:view.update(first,1./60.)
	var pieces:Array[Node]=view._pivot.find_children("*","MeshInstance3D",true,false)
	var count:=0;var triangles:=0;var shared:=true;var opaque:=true
	for piece:MeshInstance3D in pieces:
		if piece.mesh==null:continue
		count+=1
		var sibling:MeshInstance3D=other._pivot.find_child(str(piece.name),true,false)
		var id:=STONE.find_item_by_name(str(piece.name))
		shared=shared and id>=0 and sibling!=null and piece.mesh==sibling.mesh and STONE.get_item_mesh(id)==piece.mesh
		opaque=opaque and piece.mesh is ArrayMesh and piece.mesh.get_surface_count()==1 and piece.get_active_material(0).transparency==BaseMaterial3D.TRANSPARENCY_DISABLED
		triangles+=piece.mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX].size()/3
	expect(count==21 and count==STONE.get_item_list().size() and shared and opaque,"21 opaque, single-surface pieces reuse shared baked geometry across actors")
	expect(triangles>=4300 and triangles<=8000,"whole actor near-LOD triangle ceiling",triangles)
	var rear:MeshInstance3D=view._pivot.get_node("ExposedCore");var face:MeshInstance3D=view._shield_face
	expect(face.global_position.z<-.3 and rear.global_position.z>.45 and face.mesh.get_aabb().size.x>1. and rear.mesh.get_aabb().size.x>.22,"shield is broad and forward; independent ember projects from open rear")
	var stone:StandardMaterial3D=view._body.material_override;var metal:StandardMaterial3D=view._pivot.get_node("FrontShield/BronzeRim").material_override
	expect(stone!=metal and metal.metallic>.4 and stone.metallic<.1 and stone.roughness>.85 and stone.albedo_texture.get_width()==256 and metal.albedo_texture.get_width()==256,"rough cut stone and weathered metal are separate, embedded 256px layers")
	var left:MeshInstance3D=view._eyes[0];var right:MeshInstance3D=view._eyes[1]
	expect(left.position.x*right.position.x<0 and left.position.y>1.58 and left.position.z<-.31 and left.mesh.get_aabb().size.x>.16 and left.material_override.emission_enabled,"two angled eye slits rise above the top course, no new light node")
	# Check actual geometry, not an assumed centre point under the boot.
	var touch:=true;var ground:=0
	for d:Vector3 in [Vector3.FORWARD,Vector3.LEFT,Vector3.BACK]:
		first.velocity=d*first.definition.chase_speed()*.8
		for f in 100:
			view.update(first,1./60.)
			if f<26:continue
			for boot:MeshInstance3D in view._boots:
				var minimum:=INF
				for v:Vector3 in boot.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:minimum=minf(minimum,boot.to_global(v).y)
				touch=touch and minimum>=-.001 and minimum<.14
				if absf(minimum)<.001:ground+=1
	expect(touch and ground>96,"actual carved sole vertices contact floor through three headings",ground)
	var was:=Accessibility.reduced
	Accessibility.reduced=false
	view.guard_flash(7);expect(view._shield_face.material_override!=view._shield_ink,"front damage swaps ONLY accepted guard face")
	view.calm();expect(view._shield_face.material_override==view._shield_ink and view._body.material_override==stone,"calming restores both original materials")
	Accessibility.reduced=true;view.guard_flash(7);expect(view._shield_face.material_override==view._shield_ink,"reduced motion stays free of guard flash")
	Accessibility.reduced=was;view.flash();for i in 12:view.update(first,1./60.)
	expect(view._body.material_override==stone,"ordinary hit settles to textured stone, not legacy flat fallback")
	first.free();second.free();print("checks: %d    failures: %d\nRESULT: %s"%[checks,failures,"ALL PASS" if failures==0 else "FAILURES PRESENT"])
	TestExit.quit(get_tree(),0 if failures==0 else 1)
