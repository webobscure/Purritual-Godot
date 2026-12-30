extends "res://scripts/great_one/great_one_standing_kinematics.gd"
## Oracle's independent native anatomical solve. Reuse the accepted standing
## four-chain solver, not its fitted Fold shape. The Sphynx uses -Z forward,
## original named Fore/Hind roots and native digitigrade hind legs.
var support: RefCounted

func initialize(skeleton:Skeleton3D,owner:Node3D,full_skin:bool=false)->bool:
	sk=skeleton;model=owner;ready=false;ready_skin=false
	chains.clear();rest_paw.clear();local_rest.clear();paw_basis.clear()
	pole_parent.clear();met_parent.clear();met_lengths.clear();lengths.clear()
	errors.clear();tail.clear();scapula.clear();rest_soles.clear()
	if sk==null or model==null or support==null:return false
	for b in sk.get_bone_count():local_rest.append(sk.get_bone_rest(b))
	for i in 4:
		var root:=["ForeL","ForeR","HindL","HindR"][i] as String
		var ids:Array[int]=[sk.find_bone(root)]
		for part:String in (["Lower","Paw"] if i<2 else ["Lower","Hock","Paw"]):
			ids.append(sk.find_bone("Leg_%s_%s"%[NAMES_LR[i],part]))
		for id:int in ids:
			if id<0:return false
		for k in range(1,ids.size()):
			if sk.get_bone_parent(ids[k])!=ids[k-1]:return false
		chains.append(ids)
		var joints:Array[Transform3D]=[]
		for id:int in ids:joints.append(sk.get_bone_global_rest(id))
		var segment:Array[float]=[]
		for k in range(1,joints.size()):
			var l:=joints[k].origin.distance_to(joints[k-1].origin)
			if l<MIN_SEG:return false
			segment.append(l)
		lengths.append(segment)
		var paw:Transform3D=joints.back()
		rest_paw.append(model.to_local(sk.global_transform*paw.origin))
		paw_basis.append(paw.basis.orthonormalized())
		var parent:=sk.get_bone_parent(ids[0])
		var parent_basis:=Basis.IDENTITY if parent<0 else sk.get_bone_global_rest(parent).basis.orthonormalized()
		var dir:Vector3=(joints[2].origin-joints[0].origin).normalized()
		var pole:Vector3=(joints[1].origin-joints[0].origin).slide(dir)
		# Fore elbow posterior (+Z); rear stifle anterior (-Z). The
		# actual rest bend takes precedence where it is well conditioned.
		if pole.length()<.015:pole=(Vector3.FORWARD if i>=2 else Vector3.BACK).slide(dir)
		if pole.length_squared()<.0001:pole=Vector3.RIGHT.slide(dir)
		pole_parent.append(parent_basis.inverse()*pole.normalized())
		if i>=2:
			var met:Vector3=joints[3].origin-joints[2].origin
			met_lengths.append(met.length());met_parent.append(parent_basis.inverse()*met.normalized())
		else:
			met_lengths.append(0.);met_parent.append(Vector3.ZERO)
	hips=sk.find_bone("Hips");chest=sk.find_bone("Spine_02");neck=sk.find_bone("Neck");head=sk.find_bone("Head")
	scapula.assign([sk.find_bone("Scapula_L"),sk.find_bone("Scapula_R")])
	for name:String in ["Tail","Tail_02","Tail_03","Tail_04","Tail_05"]:
		var id:=sk.find_bone(name)
		if id<0:return false
		tail.append(id)
	if minf(minf(hips,chest),minf(neck,head))<0 or minf(scapula[0],scapula[1])<0:return false
	ready=true;cache_visible_skin(full_skin)
	return ready and ready_skin

func cache_visible_skin(full_skin:bool=false)->void:
	# The role-local support cache already validated every actual imported
	# vertex; share immutable per-paw mixed and rigid rows, no second scan.
	pads.assign(support.pad_rows)
	weighted_pads.assign(support.pad_mixed)
	pad_counts.assign(support.pure_counts)
	pad_bones=[[],[],[],[]];rigid_pad_groups=[[],[],[],[]]
	witness_status=support.witness_status
	for i in 4:
		pad_bones[i]=_static_bone_ids(pads[i])
		for j in support.pad_bone_groups[i]:
			var g:Array=support.rigid_groups[j]
			rigid_pad_groups[i].append([j,g[0],g[1]])
	ready_skin=true;rest_soles.clear();all_skin.clear();full_skin_bones.clear()
	for i in 4:
		if pads[i].size()<8 or pad_counts[i]<8:ready_skin=false
		rest_soles.append(sole_world_y(i)-model.global_position.y)
	if full_skin:
		# Explicit audit mode only. Runtime does not scan all skin per solve.
		all_skin=support.all_rows
		full_skin_bones=_static_bone_ids(all_skin)

func _two_link(i:int,goal:Vector3)->Vector3:
	# Same length-preserving solution as the Fold, with Oracle's mirrored
	# anatomical fallback bend plane and actual native segment lengths.
	var ids:Array=chains[i]
	var start:=sk.get_bone_global_pose(ids[0]).origin
	var knee:=sk.get_bone_global_pose(ids[1]).origin
	var end:=sk.get_bone_global_pose(ids[2]).origin
	var v1:=knee-start;var v2:=end-knee
	var l1:=v1.length();var l2:=v2.length()
	if l1<MIN_SEG or l2<MIN_SEG:return end
	var want:=goal-start;var direction:=want.normalized()
	if direction.length_squared()<.5:direction=Vector3.DOWN
	var distance:=clampf(want.length(),absf(l1-l2)+.002,l1+l2-.003)
	var along:float=(l1*l1-l2*l2+distance*distance)/(2.*distance)
	var pole:=(_parent_basis(i)*pole_parent[i]).slide(direction).normalized()
	if pole.length_squared()<.5:pole=(Vector3.FORWARD if i>=2 else Vector3.BACK).slide(direction).normalized()
	if pole.length_squared()<.5:pole=Vector3.RIGHT.slide(direction).normalized()
	var bend:=direction*along+pole*sqrt(maxf(0.,l1*l1-along*along))
	_apply_from_to(ids[0],v1,bend)
	knee=sk.get_bone_global_pose(ids[1]).origin;end=sk.get_bone_global_pose(ids[2]).origin
	_apply_from_to(ids[1],end-knee,start+direction*distance-knee)
	return sk.get_bone_global_pose(ids[2]).origin
