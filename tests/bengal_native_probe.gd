extends Node
const Boss=preload("res://scenes/entities/bosses/bengal_huntress.tscn")
var out:="/tmp"
var model:Node3D
var sk:Skeleton3D
var boss:Node3D
var art:Node3D
var surfaces:Array=[]
var frames:Array=[]
var ids_before:Array=[]
var checks:=0
var tick:=0
func tx(t:Transform3D)->Array:return [t.basis.x.x,t.basis.x.y,t.basis.x.z,t.basis.y.x,t.basis.y.y,t.basis.y.z,t.basis.z.x,t.basis.z.y,t.basis.z.z,t.origin.x,t.origin.y,t.origin.z]
func vec(v:Vector3)->Array:return [v.x,v.y,v.z]
func save(path:String,bytes:PackedByteArray)->void:
	var f:=FileAccess.open(out.path_join(path),FileAccess.WRITE);assert(f!=null);f.store_buffer(bytes);f.close()
func j(path:String,value:Variant)->void:
	var f:=FileAccess.open(out.path_join(path),FileAccess.WRITE);assert(f!=null);f.store_string(JSON.stringify(value));f.close()
func check(ok:bool,what:String)->void:
	if not ok:push_error("FAIL "+what);get_tree().quit(4);assert(false,what)
	checks+=1
func visible_ids()->Array:
	var result:Array=[]
	for m:MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
		if m.mesh!=null and m.skin!=null and m.is_visible_in_tree():result.append([m.get_instance_id(),m.mesh.get_instance_id(),m.skin.get_instance_id()])
	return result
func capture(label:String)->void:
	sk.force_update_all_bone_transforms();var gait=model.native_gait
	var bposes:Array=[];var sole:Array=[];var feet:Array=[]
	for b in sk.get_bone_count():bposes.append(tx(sk.global_transform*sk.get_bone_global_pose(b)))
	for i in 4:
		sole.append(gait.kin.full_pad_world_y(i));feet.append(vec(gait.kin.paw_world(i)))
	check(visible_ids()==ids_before,"exact same visible skin/mesh/resource IDs "+label)
	frames.append({"t":float(tick)/60.,"tag":label,"state":model.current_state(),"u":model._age/model._duration,"bones":bposes,"model":tx(model.global_transform),"soles":sole,"feet":feet,"lift":gait.lift.duplicate(),"phase":gait.phase,"reach":gait.reach_error,"trot":gait.trot,"duty":gait.duty.duplicate(),"offsets":gait.offsets.duplicate(),"active":gait.active,"floor":model.native_last_floor})
	tick+=1
func go()->void:
	out=OS.get_cmdline_user_args()[0]
	boss=Boss.instantiate();add_child(boss);boss.set_physics_process(false)
	model=boss.get_node("ModelRoot/BengalHuntressModel");model.set_process(false)
	check(model.native_ok,"native locked")
	art=model.native_art;sk=model.native_sk;ids_before=visible_ids();check(ids_before.size()==12,"all native meshes mounted")
	var tris:=0
	for m:MeshInstance3D in art.find_children("*","MeshInstance3D",true,false):
		assert(m.skin!=null and m.get_node_or_null(m.skeleton)==sk)
		for k in m.mesh.get_surface_count():
			var a:Array=m.mesh.surface_get_arrays(k);var v:PackedVector3Array=a[Mesh.ARRAY_VERTEX];var n:PackedVector3Array=a[Mesh.ARRAY_NORMAL];var u:PackedVector2Array=a[Mesh.ARRAY_TEX_UV] if a[Mesh.ARRAY_TEX_UV]!=null else PackedVector2Array();var bn:PackedInt32Array=a[Mesh.ARRAY_BONES];var w:PackedFloat32Array=a[Mesh.ARRAY_WEIGHTS];var ix:PackedInt32Array=a[Mesh.ARRAY_INDEX];assert(bn.size()==w.size() and bn.size()%v.size()==0)
			var id:=str(surfaces.size());var mat:=m.get_active_material(k) as StandardMaterial3D;assert(mat!=null);var bones:Array=[];var binds:Array=[]
			for b in m.skin.get_bind_count():
				var i:=m.skin.get_bind_bone(b);if i<0:i=sk.find_bone(m.skin.get_bind_name(b))
				assert(i>=0);bones.append(i);binds.append(tx(m.skin.get_bind_pose(b)))
			var tex:=""
			if mat.albedo_texture!=null:tex=mat.albedo_texture.resource_path
			var col:=mat.albedo_color
			save(id+".pos",v.to_byte_array());save(id+".norm",n.to_byte_array());save(id+".uv",u.to_byte_array());save(id+".bn",bn.to_byte_array());save(id+".wt",w.to_byte_array());save(id+".idx",ix.to_byte_array());surfaces.append({"id":id,"mesh":m.name,"vertices":v.size(),"triangles":ix.size()/3,"bind_bones":bones,"binds":binds,"material":[col.r,col.g,col.b],"texture":tex});tris+=ix.size()/3
	j("surfaces.json",surfaces)

	var bn_names:Array=[]
	for b in sk.get_bone_count():bn_names.append(String(sk.get_bone_name(b)))
	j("bones.json",bn_names)
	model._process(0.);capture("idle")

	model.play_state(BossModel.STATE_CHASE)
	for i in 90:
		boss.position.z-=1.1/60.;model._process(1./60.);capture("walk")
	for i in 105:
		boss.position.z-=2.55/60.;model._process(1./60.);capture("trot")
	for i in 30:
		var yaw:float=1.6*float(i)/29.;model.set_facing(yaw,1./60.);model._process(1./60.);capture("turn")
	for i in 30:
		model._process(1./60.);capture("stop")
	model.play_state(BossModel.STATE_WINDUP,960.)
	for i in 58:
		model._process(1./60.);capture("windup")
	model.play_state(BossModel.STATE_RELEASE,520.)
	var from:Vector3=boss.position
	for i in 32:
		var u:=minf(1.,float(i+1)/31.2);boss.position=from+Vector3(2.8*u,4.*1.55*u*(1.-u),-2.8*u)
		model._process(1./60.);capture("air")
	model.play_state(BossModel.STATE_RECOVERY,1150.)
	for i in 69:
		model._process(1./60.);capture("land")
	model.play_state(BossModel.STATE_CHASE)
	for i in 43:
		boss.position.z-=2.45/60.;model.set_facing(.35,1./60.);model._process(1./60.);capture("entry")
	model.play_state(BossModel.STATE_DEFEAT,1800.)
	model._process(0.);capture("defeat_entry")
	for i in 108:
		model._process(1./60.);capture("defeat")
	for i in 6:
		model._process(1./60.);capture("hold")
	check(model.current_state()==BossModel.STATE_DEFEAT,"terminal guard")
	model.begin_freed_visual();check(model.current_state()==BossModel.STATE_DEFEAT,"combat cannot thaw")
	var holder:=CharacterBody3D.new();holder.set_meta("freed_guardian",true);add_child(holder);holder.global_position=boss.global_position
	model.reparent(holder,true);model.scale=Vector3.ONE*.15
	model.begin_freed_visual();check(model.current_state()==BossModel.STATE_IDLE,"freed same instance thaw")
	model._process(1./60.);capture("small_idle")
	model.play_state(BossModel.STATE_CHASE)
	for i in 50:
		holder.position.z-=.80/60.;model._process(1./60.);capture("small_walk")
	check(visible_ids()==ids_before,"same all final mesh identifiers")
	j("frames.json",frames)
	j("report.json",{"checks":checks,"frames":frames.size(),"triangles":tris,"meshes":surfaces.size(),"signature":model.native_signature,"expected":model.EXPECTED_SIGNATURE,"rest_soles":model.native_gait.kin.rest_soles,"bones":sk.get_bone_count(),"certified_floor_fast":model.native_support.fast_calls,"full_floor_fallback":model.native_support.fallback_calls})
	print("PASS ",checks," checks and ",frames.size()," exact weighted poses")
	get_tree().quit()
func _ready()->void:call_deferred("go")
