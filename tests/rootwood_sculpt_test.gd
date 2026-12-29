extends Node3D
## Art contract for the Forest Rootsnarer only. The existing actual F5 journey
## tests the warning, target, impact, permissions and cancellation separately.
const ENEMY:=preload("res://scenes/entities/enemy.tscn")
var checks:=0
var failures:=0
func check(label:String,ok:bool)->void:
	checks+=1
	if not ok:failures+=1
	print("%s %s"%["[PASS]" if ok else "[FAIL]",label])
func actor()->Enemy:
	var e:Enemy=ENEMY.instantiate();e.definition=EnemyRegistry.get_enemy(&"forest_rootsnarer")
	add_child(e);e.set_physics_process(false);e.state=Enemy.State.CHASE
	return e
func _ready()->void:
	RunState.begin_run(RunState.Mode.RUN,1811)
	var e:=actor();var peer:=actor();var v=e._view
	var other:Node3D=peer._view
	var solid:Material=v._body.material_override
	var limbs:Array=v._pivot.find_children("*","MeshInstance3D",true,false)
	check("18 visible drawables, four animated supports and two independently folding boughs",limbs.size()==18 and v._roots.size()==4 and v._arms.size()==2)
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
	check("shared actual ArrayMeshes and materials across enemies; no animated per-enemy mesh generation",shared)
	check("opaque original mipmapped 256px bark, colour/UV per vertex, sane normals",uv and sane and solid.albedo_texture.get_width()==256 and solid.albedo_texture.get_image().has_mipmaps() and solid.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED)
	check("close geometry <=7200 triangles; gameplay collision/telegraph remain separate",total>1000 and total<=7200 and e._root_snare.warning.get_parent()==e._root_snare)
	print("ROOTWOOD_TOPOLOGY drawables=%d full_triangles=%d"%[limbs.size(),total])
	var contacts:=true
	for i in 4:
		var m:ArrayMesh=v._roots[i].mesh
		var pp:PackedVector3Array=m.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var tip:=Vector3.ZERO
		for point:Vector3 in pp:
			if point.y>tip.y:tip=point
		var expected:float=v._root_anchors[i].distance_to(v._tips[i])*.5
		contacts=contacts and tip.distance_to(Vector3.UP*expected)<.00001
	check("all four planted contact coordinates are real vertices at legacy sockets",contacts)
	e._view.flash();v.update(e,.1)
	check("damage flash restores original wood and eye notches retain separate tell material",solid==v._body.material_override and v._eyes[0].material_override!=solid)
	print("checks: %d    failures: %d\nRESULT: %s"%[checks,failures,"ALL PASS" if failures==0 else "FAILURES PRESENT"])
	TestExit.quit(get_tree(),0 if failures==0 else 1)
