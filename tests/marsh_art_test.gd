extends Node3D
## Sculpt-only verification; ordinary journey covers rules independent of mesh.
const ENEMY:=preload("res://scenes/entities/enemy.tscn")
var checks:=0
var failures:=0
func check(label:String,ok:bool)->void:
	checks+=1;failures+=int(not ok)
	print("%s %s"%["[PASS]" if ok else "[FAIL]",label])
func actor()->Enemy:
	var e:Enemy=ENEMY.instantiate();e.definition=EnemyRegistry.get_enemy(&"marsh_lantern")
	add_child(e);e.set_physics_process(false);e.state=Enemy.State.CHASE
	return e
func _ready()->void:
	RunState.begin_run(RunState.Mode.RUN,1811)
	var e:=actor();var peer:=actor();var v=e._view
	var other:Node3D=peer._view;var solid:Material=v._body.material_override
	var limbs:Array=v._pivot.find_children("*","MeshInstance3D",true,false)
	check("actual open hood, tattered cloth, cage and 3 links; 16 drawables versus prior 26",limbs.size()==16 and v._chain.size()==3 and v._cage.has_node("LanternFrame") and v._cage.has_node("LampCore"))
	var total:=0
	var coarse:=0
	var lod_ok:=true
	var uv:=true;var shared:=true;var sane:=true
	for n:MeshInstance3D in limbs:
		var mate:MeshInstance3D=other.get_node(v.get_path_to(n))
		shared=shared and n.mesh==mate.mesh and n.material_override==mate.material_override
		var m:=n.mesh as ArrayMesh
		sane=sane and m!=null and m.get_surface_count()==1
		var a:=m.surface_get_arrays(0);total+=a[Mesh.ARRAY_INDEX].size()/3
		if str(n.name) in ["Hood","Shroud","SoakedMantle","Sleeves"]:
			var surf:Dictionary=RenderingServer.mesh_get_surface(m.get_rid(),0)
			var lods:Array=surf["lods"]
			lod_ok=lod_ok and lods.size()>=2
			if not lods.is_empty():
				var stride:=2 if a[Mesh.ARRAY_VERTEX].size()<=65535 else 4
				var entry:Dictionary=lods[0]
				coarse+=entry.index_data.size()/(stride*3)
				lod_ok=lod_ok and entry.edge_length<=.003001
		else:
			coarse+=a[Mesh.ARRAY_INDEX].size()/3
		uv=uv and a[Mesh.ARRAY_VERTEX].size()==a[Mesh.ARRAY_TEX_UV].size()
		for q:Vector3 in a[Mesh.ARRAY_NORMAL]:sane=sane and q.is_finite() and is_equal_approx(q.length(),1.)
	check("shared actual ArrayMeshes and materials; no per-enemy mesh generation",shared)
	check("opaque original mipmapped 256px linen, valid baked UV and normals",uv and sane and solid.albedo_texture.get_width()==256 and solid.albedo_texture.get_image().has_mipmaps() and solid.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED)
	var flame:MeshInstance3D=v._cage.get_node("LampCore")
	var frame:MeshInstance3D=v._cage.get_node("LanternFrame")
	check("small soft glint, not dynamic light or giant sphere; opaque cage has visible area",flame.mesh.get_aabb().size.x<.075 and flame.mesh.get_aabb().size.y<.27 and frame.mesh.get_aabb().size.y>.5 and v._pivot.find_children("*","Light3D",true,false).is_empty())
	check("draw budget <=15000 close-only triangles and old HANGER anchor unchanged",total>1000 and total<15000 and v.HANGER==Vector3(.73,1.19,-.13))
	check("close-only cloth uses real first LOD at prior game-scale budget (<=9700 triangles), no reference asset dependency",lod_ok and coarse<=9700 and ResourceLoader.get_dependencies("res://assets/models/marsh_lantern/export/ferryman.res").is_empty())
	print("MARSH_ART drawables=%d full_triangles=%d first_coarse_triangles=%d"%[limbs.size(),total,coarse])
	for i in 200:
		e.velocity=Vector3(3.1,0,-1.7) if i<60 else Vector3(-2,0,1.8)
		v.update(e,1./60)
	var top:=v._chain[2] as MeshInstance3D
	var bottom:=v._chain[0] as MeshInstance3D
	var chain_ok:=true
	for i in 3:
		var n:MeshInstance3D=v._chain[i]
		var aabb:=n.mesh.get_aabb()
		chain_ok=chain_ok and aabb.position.y<-.05 and aabb.end.y>.05
	chain_ok=chain_ok and (v.HANGER-top.position).length()<.032 and absf(v._cage.position.distance_to(bottom.position)-.37)<.00001
	check("swinging cage retains interlocking links at its authored socket",chain_ok)
	e._view.flash();v.update(e,.1)
	check("hit flash restores exact material, eye glints remain separate",solid==v._body.material_override and v._eyes[0].material_override!=solid)
	print("checks: %d    failures: %d\nRESULT: %s"%[checks,failures,"ALL PASS" if failures==0 else "FAILURES PRESENT"])
	TestExit.quit(get_tree(),0 if failures==0 else 1)
