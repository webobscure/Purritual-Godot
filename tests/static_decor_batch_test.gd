extends Node
## Explicit static-root contract, exact mesh/material/flags/local transforms,
## culling bounds, low-graphics classification and safe rejection of anything
## interactive/special. No renderer readback assumptions.
const Batch := preload("res://scripts/presentation/static_decor_batch.gd")
var checks:=0
var failures:=0
func check(label:String,ok:bool)->void:
	checks+=1
	if not ok:failures+=1
	print("[%s] %s"%["PASS" if ok else "FAIL",label])
func _make(root:Node3D,at:Vector3,colour:=Color("8b6d59"))->MeshInstance3D:
	var m:=Stylized.box(Vector3(.5,.4,.7),colour)
	root.add_child(m);m.position=at;m.rotation.y=at.x*.08
	return m
func _same(a:Dictionary,b:Dictionary)->bool:
	return a.mesh==b.mesh and a.material==b.material and a.transform==b.transform and a.shadow==b.shadow and a.layers==b.layers and a.gi==b.gi and a.micro==b.micro and a.keep==b.keep
func _equal_records(a:Array,b:Array)->bool:
	if a.size()!=b.size():return false
	var left:=b.duplicate()
	for original in a:
		var found:=-1
		for i in left.size():
			if _same(original,left[i]):found=i;break
		if found<0:return false
		left.remove_at(found)
	return left.is_empty()
func _ready()->void:
	var root:=Node3D.new();add_child(root)
	for x in [1.,2.,3.,15.,16.]:_make(root,Vector3(x,0,1.))
	for x in [4.,5.]:_make(root,Vector3(x,0,1.)).set_meta(Batch.MICRO_KEEP,true)
	for x in [6.,7.]:_make(root,Vector3(x,0,1.)).set_meta(Batch.MICRO_KEEP,false)
	var other_colour:=_make(root,Vector3(8,0,1),Color.RED)
	var other_shadow:=_make(root,Vector3(9,0,1));other_shadow.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var hidden:=_make(root,Vector3(10,0,1));hidden.hide()
	var range_mark:=_make(root,Vector3(11,0,1));range_mark.visibility_range_end=10.0
	var special:=_make(root,Vector3(12,0,1));special.set_meta(&"not_a_static_contract",true)
	var child_owner:=_make(root,Vector3(13,0,1));child_owner.add_child(Node3D.new())
	var transparent: Array[MeshInstance3D]=[]
	for x in [1.,2.]:
		var m:=_make(root,Vector3(x,0,3))
		m.material_override=Resources.emissive_alpha(Color.WHITE,1.0,.4)
		transparent.append(m)
	var shader:=_make(root,Vector3(3,0,3));shader.material_override=WorldBuilder.see_through_material(Color.WHITE)
	var nested:=Node3D.new();root.add_child(nested);var nested_mesh:=_make(nested,Vector3(1,0,1))
	var body:=StaticBody3D.new();root.add_child(body);var shape:=CollisionShape3D.new();shape.shape=BoxShape3D.new();body.add_child(shape)
	var light:=OmniLight3D.new();root.add_child(light)
	var records_before:=Batch.records(root,false)
	var saved:=Batch.compact(root)
	var records_after:=Batch.records(root,false)
	check("four exact-compatible batches collapse nine render nodes to four; spatial chunks and graphics keep classes separate",saved==5 and root.find_children("*","MultiMeshInstance3D",false,false).size()==4)
	check("all original geometry/resource identities and exact local transforms preserved",_equal_records(records_before,records_after))
	var kept:=true
	for n in [other_colour,other_shadow,hidden,range_mark,special,child_owner,shader,nested_mesh,body,shape,light]+transparent:
		kept=kept and is_instance_valid(n)
	check("distinct material/shadow/hidden/custom metadata/range/child/shader/translucent/nested/light/collider survive untouched",kept and shape.get_parent()==body and not hidden.visible)
	var counts:Dictionary={}
	var bounds_ok:=true
	for n:MultiMeshInstance3D in root.find_children("*","MultiMeshInstance3D",false,false):
		var tx:Array=n.get_meta(Batch.TRANSFORMS)
		bounds_ok=bounds_ok and tx.size()==n.multimesh.instance_count
		var expected:=AABB()
		for i in tx.size():
			var extent:AABB=tx[i]*n.multimesh.mesh.get_aabb()
			expected=extent if i==0 else expected.merge(extent)
		bounds_ok=bounds_ok and n.multimesh.custom_aabb.is_equal_approx(expected)
		var k:="untagged" if not n.has_meta(Batch.MICRO_KEEP) else str(n.get_meta(Batch.MICRO_KEEP))
		counts[k]=int(counts.get(k,0))+tx.size()
	check("one exact culling AABB per chunk/group encloses every actual submitted transform",bounds_ok)
	check("graphics metadata copied without mixing keep/drop/untagged represented instances",counts=={"untagged":5,"true":2,"false":2})
	check("second compaction idempotent and existing primitive records unchanged",Batch.compact(root)==0 and _equal_records(records_before,Batch.records(root,false)))
	root.hide()
	check("same parent visibility suppresses all batches, no new independent overlays",root.find_children("*","MultiMeshInstance3D",false,false).all(func(n):return not n.is_visible_in_tree()))
	root.show()
	root.free()
	print("checks: %d    failures: %d\nRESULT: %s"%[checks,failures,"ALL PASS" if failures==0 else "FAILURES PRESENT"])
	TestExit.quit(get_tree(),0 if failures==0 else 1)
