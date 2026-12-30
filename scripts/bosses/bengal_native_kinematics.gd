extends "res://scripts/great_one/great_one_standing_kinematics.gd"
## Bengal keeps the standing +Z anatomical rig. Reuse an exact imported
## vertex cache, not the old segmented art, for weighted support contact.
var support: RefCounted
func cache_visible_skin(full_skin:bool=false)->void:
	pads.assign(support.pad_rows);weighted_pads.assign(support.pad_mixed)
	pad_counts.assign(support.pure_counts);witness_status=support.witness_status
	pad_bones=[[],[],[],[]];rigid_pad_groups=[[],[],[],[]]
	ready_skin=true;rest_soles.clear();all_skin.clear();full_skin_bones.clear()
	for i in 4:
		pad_bones[i]=_static_bone_ids(pads[i])
		for j in support.pad_bone_groups[i]:
			var group:Array=support.rigid_groups[j]
			rigid_pad_groups[i].append([j,group[0],group[1]])
		if pads[i].size()<8 or pad_counts[i]<8:ready_skin=false
		rest_soles.append(sole_world_y(i)-model.global_position.y)
	if full_skin:
		all_skin=support.all_rows;full_skin_bones=_static_bone_ids(all_skin)

func place_world(i:int,world_goal:Vector3,floor_y:float,sole_pitch:float=0.,hock_flex:float=0.,correct:bool=true)->Vector3:
	var inv:=sk.global_transform.affine_inverse();var target:=world_goal
	var actual:=solve_leg(i,inv*target,sole_pitch,hock_flex)
	var unit:=maxf(.01,model.global_transform.basis.get_scale().abs().y)
	if correct and ready_skin:
		for j in 3:
			var y:=sole_world_y(i)
			if not is_finite(y):break
			var error:=floor_y-y
			if absf(error)<.0025*unit:break
			target.y+=clampf(error,-.15*unit,.15*unit)
			actual=solve_leg(i,inv*target,sole_pitch,hock_flex)
	return sk.global_transform*actual

func solve_leg(i:int,target:Vector3,sole_pitch:float=0.,hock_flex:float=0.,paw_rotate:float=1.)->Vector3:
	# Normal chase uses ordinary ±.19 radians. For sternal rest only the
	# distal ankle folds almost parallel to floor, instead of forcing the
	# upper thigh to compensate for a standing vertical metatarsal.
	var ids:Array=chains[i]
	if i<2:_two_link(i,target)
	else:
		var met:Vector3=(_parent_basis(i)*met_parent[i]).normalized()
		met=Basis(Vector3.RIGHT,clampf(hock_flex,-1.16,.32))*met
		var hock_target:=target-met*met_lengths[i]
		_two_link(i,hock_target)
		var hock:=sk.get_bone_global_pose(ids[2]).origin;var actual:=sk.get_bone_global_pose(ids[3]).origin
		_apply_from_to(ids[2],actual-hock,target-hock)
	var tip:int=ids.back()
	if paw_rotate>.0:
		var current:=sk.get_bone_global_pose(tip).basis.orthonormalized().get_rotation_quaternion()
		var desired:Quaternion=(Basis(Vector3.RIGHT,sole_pitch)*paw_basis[i]).get_rotation_quaternion()
		rotate_world_axis(tip,current.slerp(desired,clampf(paw_rotate,0.,1.))*current.inverse())
	return sk.get_bone_global_pose(tip).origin

var rest_fold_weight:=0.
var rest_knee_min:=.27
func _two_link(i:int,goal:Vector3)->Vector3:
	if rest_fold_weight<=.00001:return super._two_link(i,goal)
	var ids:Array=chains[i];var start:=sk.get_bone_global_pose(ids[0]).origin
	var knee:=sk.get_bone_global_pose(ids[1]).origin;var end:=sk.get_bone_global_pose(ids[2]).origin
	var v1:=knee-start;var v2:=end-knee;var l1:=v1.length();var l2:=v2.length()
	if l1<MIN_SEG or l2<MIN_SEG:return end
	var want:=goal-start;var direction:=want.normalized()
	if direction.length_squared()<.5:direction=Vector3.DOWN
	var length:=clampf(want.length(),absf(l1-l2)+.002,l1+l2-.003)
	var along:float=(l1*l1-l2*l2+length*length)/(2.*length)
	var centre:=start+direction*along;var radius:=sqrt(maxf(0.,l1*l1-along*along))
	var pole:=(_parent_basis(i)*pole_parent[i]).slide(direction).normalized()
	if pole.length_squared()<.5:pole=(Vector3.BACK if i>=2 else Vector3.FORWARD).slide(direction).normalized()
	if pole.length_squared()<.5:pole=Vector3.RIGHT.slide(direction).normalized()
	# A folded cat's upper limb must never cross the sternum or go beneath
	# its own planted pads. Preserve segment lengths; select the nearest
	# bend branch on the true intersection circle, never scale the chain.
	var normal:=Vector3.UP.slide(direction);var sign_x:float=-1. if i%2==0 else 1.
	var desired_y:=rest_knee_min+(.06 if i>=2 else 0.)
	var current:=centre+radius*pole
	if radius>.001 and normal.length_squared()>.0001 and (current.y<desired_y or sign_x*current.x<.18):
		var up:=normal.normalized();var tangent:=direction.cross(up).normalized()
		var a:=clampf((desired_y-centre.y)/(radius*normal.length()),-1.,1.)
		var b:=sqrt(maxf(0.,1.-a*a));var candidate_a:=a*up+b*tangent;var candidate_b:=a*up-b*tangent
		var ap:=centre+radius*candidate_a;var bp:=centre+radius*candidate_b
		var score_a:=pole.dot(candidate_a)-4.*maxf(0.,.20-sign_x*ap.x)-.25*absf(ap.x-start.x)
		var score_b:=pole.dot(candidate_b)-4.*maxf(0.,.20-sign_x*bp.x)-.25*absf(bp.x-start.x)
		var chosen:=candidate_a if score_a>score_b else candidate_b
		pole=pole.slerp(chosen,rest_fold_weight).normalized()
	var bend:=direction*along+pole*radius
	_apply_from_to(ids[0],v1,bend)
	knee=sk.get_bone_global_pose(ids[1]).origin;end=sk.get_bone_global_pose(ids[2]).origin
	_apply_from_to(ids[1],end-knee,start+direction*length-knee)
	return sk.get_bone_global_pose(ids[2]).origin
