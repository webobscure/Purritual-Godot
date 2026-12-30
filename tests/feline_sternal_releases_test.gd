extends Node3D
## Native weighted skin, deliberate phased support changes, same mesh IDs
## before lethal pose, throughout a grounded rest and guarded freed handoff.
const Great=preload("res://scripts/great_one/great_one_model.gd")
const Lunar=preload("res://scripts/bosses/lunar_guardian_model.gd")
const Kin=preload("res://scripts/great_one/great_one_standing_kinematics.gd")
var checks:=0;var failures:=0
func check(ok:bool,label:String,detail:Variant=""):
	checks+=1;failures+=0 if ok else 1;print("PASS " if ok else "FAIL ",label," ",detail)
func _ready():call_deferred("go")
func go():
	great()
	for entry in [BossModel.STATE_IDLE,BossModel.STATE_RELEASE,BossModel.STATE_CHASE]:lunar(entry)
	print("RESULT ",checks-failures,"/",checks);get_tree().quit(0 if failures==0 else 1)
func identity(root:Node3D,sk:Skeleton3D)->Array:
	var ids:=[]
	for m:MeshInstance3D in root.find_children("*","MeshInstance3D",true,false):
		if m.skin!=null and m.get_node_or_null(m.skeleton)==sk:ids.append([m.get_instance_id(),m.mesh.get_instance_id(),m.skin.get_instance_id(),sk.get_instance_id()])
	return ids
func attach_freed(m:Node3D)->Node3D:
	var adapter:=Node3D.new();adapter.set_meta("freed_guardian",true);add_child(adapter);m.reparent(adapter,true);m.scale*=.12;return adapter
func great():
	var m:=Great.new();add_child(m);m.set_process(false);var sk:Skeleton3D=m._skeleton
	check(m._using_standing,"actual signed Scottish Fold mounted")
	if not m._using_standing:m.free();return
	var original:AnimationLibrary=load(Great.STANDING_CLIPS)
	for key in original.get_animation_list():check((m._anim.get_animation(key)==original.get_animation(key))==(key!=BossModel.STATE_DEFEAT),"clip identity "+key)
	var before:=identity(m,sk);var kin:=Kin.new();check(kin.initialize(sk,m,true) and kin.ready_skin,"all actual weighted skin")
	var hip:=kin.parent_bone_world(kin.hips).y;var chest:=kin.parent_bone_world(kin.chest).y
	m.play_state(BossModel.STATE_DEFEAT,1800.);m._anim.play(BossModel.STATE_DEFEAT,0.);m._anim.advance(0.)
	var lo:=INF;var hi:=-INF;var max_lift:=0.;var min_pad:=INF;var step:=0.;var stable:=0.;var same:=true;var first:Array[Vector3]=[];var settled:Array[Vector3]=[];var roll:=0.
	for i in 145:
		m._anim.seek(1.8*i/144.,true,true);var low:=kin.full_floor_world_y();lo=minf(lo,low);hi=maxf(hi,low);same=same and identity(m,sk)==before
		var axis:=sk.global_transform.basis*sk.get_bone_global_pose(kin.hips).basis*sk.get_bone_global_rest(kin.hips).basis.inverse()*Vector3.RIGHT
		roll=maxf(roll,absf(axis.normalized().y))
		for k in 4:
			var y:=kin.full_pad_world_y(k);max_lift=maxf(max_lift,y);min_pad=minf(min_pad,y);var p:=kin.paw_world(k)
			if i==0:first.append(p)
			if i==136:settled.append(p)
			if i>136:stable=maxf(stable,p.distance_to(settled[k]))
			step=maxf(step,Vector2(p.x-first[k].x,p.z-first[k].z).length())
	# Paired paws move forward along the actual actor heading, not back
	# behind the breed's broad ruff. Both exact weighted pads stay low.
	var paired_forward:=true
	for i in 2:
		var d:Vector3=m.to_local(kin.paw_world(i))-m.to_local(first[i])
		paired_forward=paired_forward and d.z<-.30 and d.z>-.60 and absf(d.x)<.10 and kin.full_pad_world_y(i)<.012
	check(paired_forward,"Fold paired forepaw forward rest at actual floor")
	check(same,"identical actual Fold MeshInstances, meshes, skins, skeleton throughout rest")
	check(lo>=-.003 and hi<=.026,"whole real weighted floor 145 keys/subkeys",[lo,hi]);check(min_pad>=-.006 and max_lift<.18 and step>.20 and step<.56 and stable<.025,"staggered small support steps then settled",[min_pad,max_lift,step,stable]);check(roll<.15 and hip-kin.parent_bone_world(kin.hips).y>1.3 and chest-kin.parent_bone_world(kin.chest).y>1.4,"Fold no roll, actual hip & chest descend",[roll,hip-kin.parent_bone_world(kin.hips).y,chest-kin.parent_bone_world(kin.chest).y])
	m.begin_freed_visual();check(m.current_state()==BossModel.STATE_DEFEAT,"Fold cannot awaken without freed-guardian adapter")
	var adapter:=attach_freed(m);m.begin_freed_visual();check(m.current_state()==BossModel.STATE_IDLE and m._freed_visual and identity(m,sk)==before,"same Fold rig resumes visual idle only after authorized reparent");adapter.free()
func lunar(entry:String):
	var m:=Lunar.new();add_child(m);m.set_process(false);check(m._using_continuous,"actual signed Russian Blue mounted "+entry)
	if not m._using_continuous:m.free();return
	var skin:RefCounted=m._continuous;var motion:RefCounted=skin.motion;check(skin.release_coat_active,"fitted native skin already mounted before any defeat")
	var before:=identity(skin.art,skin.skeleton);var anatomical_distal:=distal_witness(skin,motion._world_pose());var standing:=distal_extrema(anatomical_distal,motion._world_pose());m.play_state(entry,500.)
	for i in 8:m._process(1./60.)
	var p0:Vector3=motion.rig.global_position;var first:Array[Vector3]=[];var settled:Array[Vector3]=[];var same:=true;var lo:=INF;var hi:=-INF;var travel:=0.;var stable:=0.;var roll:=0.;var terminal:=0.;var prev_y:=p0.y;var jump:=0.
	m.play_state(BossModel.STATE_DEFEAT)
	for k in 126:
		m._process(1./60.);var pose:Array[Transform3D]=motion._world_pose();same=same and before==identity(skin.art,skin.skeleton);var floor:float=skin.floor_world_y(pose,false,false)+float(skin.last_floor_shift);lo=minf(lo,floor);hi=maxf(hi,floor);jump=maxf(jump,absf(pose[0].origin.y-prev_y));prev_y=pose[0].origin.y;roll=maxf(roll,absf(motion.rig.rotation.z))
		if k==64:check(absf(m._rig.rotation.z)>1.4 and not skin.settled,"hidden authority terminates on unchanged original clock")
		if skin.settled and terminal==0.:terminal=float(k+1)/60.
		for i in 4:
			var at:Vector3=pose[i+6]*motion.pad_local[i]
			if k==0:first.append(at)
			if k==111:settled.append(at)
			if k>111:stable=maxf(stable,at.distance_to(settled[i]))
			travel=maxf(travel,Vector2(at.x-first[i].x,at.z-first[i].z).length())
	var rest := distal_extrema(anatomical_distal,motion._world_pose())
	var floor_inner:float=skin.floor_world_y(motion._world_pose(),false,false)
	var toes_grounded:=true
	for i in 4:
		toes_grounded=toes_grounded and anatomical_distal[i].size()>100 and rest[i].x-floor_inner>=-.002 and rest[i].x-floor_inner<.035
	check(toes_grounded,"Lunar actual weighted distal paws near the supported breast plane",rest.map(func(v:Vector2):return v.x-floor_inner))
	check(rest[0].y<standing[0].y-.25 and rest[1].y<standing[1].y-.25,"Lunar both actual forepaw toe tips reach ahead",[standing,rest])
	check(same,"identical mounted Lunar mesh/skin IDs from live entry through rest "+entry)
	check(lo>=-.002 and hi<=.017,"whole actual weighted skin floor "+entry,[lo,hi]);check(p0.y-motion.rig.global_position.y>1.0 and roll<.15 and jump<.10,"low sternum/hip without roll or body jump",[p0.y-motion.rig.global_position.y,roll,jump]);check(travel>.15 and travel<2.1 and stable<.001,"sequential support adjustments, still terminal",[travel,stable]);check(terminal>=1.64 and terminal<1.70,"Lunar rest by natural close beat",terminal)
	for i in 2:
		var lower:Node3D=motion.lower[i]
		check(absf(lower.global_basis.y.normalized().z)>.87,"Lunar actual forearm is near horizontal and under breast",lower.global_basis.y.normalized())
	m.begin_freed_visual();check(m.current_state()==BossModel.STATE_DEFEAT,"Lunar cannot awaken outside freed adapter")
	var adapter:=attach_freed(m);m.begin_freed_visual();m._process(1./60.);check(m.current_state()==BossModel.STATE_IDLE and m._freed_visual and identity(skin.art,skin.skeleton)==before,"same Lunar binding resumes visual idle, no mesh swap");adapter.free()

# Choose the standing native distal geometry once by actual weighted
# lower-leg influence and height, then track the identical vertex rows
# through the rest. A bone marker or a low elbow alone is NOT a toe pad.
func distal_witness(skin:RefCounted,pose:Array[Transform3D])->Array[Array]:
	var selected:Array[Array]=[[],[],[],[]]
	for mesh:MeshInstance3D in skin.art.find_children("*","MeshInstance3D",true,false):
		for surface in mesh.mesh.get_surface_count():
			var a:Array=mesh.mesh.surface_get_arrays(surface)
			var vs:PackedVector3Array=a[Mesh.ARRAY_VERTEX];var wts:PackedFloat32Array=a[Mesh.ARRAY_WEIGHTS];var joints:PackedInt32Array=a[Mesh.ARRAY_BONES]
			var stride:int=wts.size()/vs.size()
			for i in vs.size():
				var group:=-1;var row:=[];var p:=Vector3.ZERO
				for k in stride:
					var w:float=wts[i*stride+k];if w<=0.:continue
					var bind:int=joints[i*stride+k];var bi:int=mesh.skin.get_bind_bone(bind)
					if bi<0:bi=skin.skeleton.find_bone(mesh.skin.get_bind_name(bind))
					var b:int=skin.mapping[bi];var point:Vector3=mesh.skin.get_bind_pose(bind)*vs[i]
					row.append([b,point,w]);p+=pose[b]*point*w
					if b in [6,7,8,9] and w>.65:group=b-6
				if group>=0 and p.y<.30:selected[group].append(row)
	return selected
func distal_extrema(rows:Array[Array],pose:Array[Transform3D])->Array[Vector2]:
	var out:Array[Vector2]=[]
	for group:Array in rows:
		var min_y:=INF;var min_z:=INF
		for row:Array in group:
			var p:=Vector3.ZERO
			for e:Array in row:p+=pose[e[0]]*e[1]*e[2]
			min_y=minf(min_y,p.y);min_z=minf(min_z,p.z)
		out.append(Vector2(min_y,min_z))
	return out
