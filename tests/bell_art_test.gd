extends Node3D
## Sculpt-only verification; native journey separately tests actual summon.
const ENEMY:=preload("res://scenes/entities/enemy.tscn")
var checks:=0
var failures:=0
func check(label:String,ok:bool)->void:
	checks+=1;failures+=int(not ok)
	print("%s %s"%["[PASS]" if ok else "[FAIL]",label])
func actor()->Enemy:
	var e:Enemy=ENEMY.instantiate();e.definition=EnemyRegistry.get_enemy(&"graveyard_bellringer")
	add_child(e);e.set_physics_process(false);e.state=Enemy.State.CHASE
	return e
func _ready()->void:
	RunState.begin_run(RunState.Mode.RUN,1811)
	var e:=actor();var peer:=actor();var v=e._view
	var other:Node3D=peer._view;var solid:Material=v._body.material_override
	var limbs:Array=v._pivot.find_children("*","MeshInstance3D",true,false).filter(func(n):return n.mesh!=null and n.visible)
	check("actual skull, rib cage, mandible, fingers, bell; 16 visible mesh parts vs 23",limbs.size()==16 and v._bell.has_node("FlaredBronze") and v._bell.has_node("Clapper") and v._bell.has_node("Loop") and v._pivot.has_node("Jaw"))
	var total:=0
	var uv:=true;var shared:=true;var sane:=true
	for n:MeshInstance3D in limbs:
		var mate:MeshInstance3D=other.get_node(v.get_path_to(n))
		shared=shared and n.mesh==mate.mesh and n.material_override==mate.material_override
		var m:=n.mesh as ArrayMesh
		sane=sane and m!=null and m.get_surface_count()==1
		var a:=m.surface_get_arrays(0);total+=a[Mesh.ARRAY_INDEX].size()/3
		uv=uv and a[Mesh.ARRAY_VERTEX].size()==a[Mesh.ARRAY_TEX_UV].size()
		for q:Vector3 in a[Mesh.ARRAY_NORMAL]:sane=sane and q.is_finite() and is_equal_approx(q.length(),1.)
	check("shared actual ArrayMeshes and materials; no per-enemy mesh generation",shared)
	check("original opaque mipmapped 256px bone, metal and shroud tile with sane UV and normals",uv and sane and solid.albedo_texture.get_width()==256 and solid.albedo_texture.get_image().has_mipmaps() and solid.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED and v._bell.get_node("FlaredBronze").material_override.albedo_texture!=solid.albedo_texture and v._pivot.get_node("Pall").material_override.albedo_texture!=solid.albedo_texture)
	var shell:MeshInstance3D=v._bell.get_node("FlaredBronze")
	var a:Array=shell.mesh.surface_get_arrays(0)
	var pp:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
	var low_points:=0;var hollow:=true
	for p:Vector3 in pp:
		if p.y<-.50:
			low_points+=1
			hollow=hollow and Vector2(p.x,p.z).length()>.17
	check("real open, deep concave bell mouth, not capped slab or glowing orb",low_points>100 and hollow and shell.mesh.get_aabb().size.y>.43 and shell.mesh.get_aabb().size.x>.55 and v._pivot.find_children("*","Light3D",true,false).is_empty())
	check("draw budget <=15000 close-only and old BellArm/BronzeBell/Clapper anchors unchanged",total>1000 and total<15000 and v._arm.position==Vector3(.28,1.11,-.06) and v._bell.position==Vector3(.267,-.17,-.33) and v._clapper.position==Vector3(0,-.574,0))
	print("BELL_ART drawables=%d full_triangles=%d"%[limbs.size(),total])
	for i in 200:
		e.velocity=Vector3(3.1,0,-1.7) if i<60 else Vector3(-2,0,1.8)
		v.update(e,1./60)
	var offset:float=v._clapper.position.distance_to(Vector3(0,-.574,0))
	check("real clapper has own shell-relative swing, bounded within deep opening",v._clapper.get_parent()==v._bell and offset<.073 and v._clapper.mesh.get_aabb().size.y>.28)
	e._view.flash();v.update(e,.1)
	check("flash restores exact aged bone material, separate eye notches stay",solid==v._body.material_override and v._eyes[0].material_override!=solid)
	print("checks: %d    failures: %d\nRESULT: %s"%[checks,failures,"ALL PASS" if failures==0 else "FAILURES PRESENT"])
	TestExit.quit(get_tree(),0 if failures==0 else 1)
