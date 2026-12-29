extends RefCounted
## Private presentation-only actual rig kinematics for a *standing* four-chain cat.
## Independent from actor state, collision, warnings and hitboxes. No old seated
## morph, no old authored proportions, no assumption all glTF joint axes align.
## Geometry/hashes and actual skin contact must be audited after neutral art approval.
const NAMES_LR:=["FrontL", "FrontR", "HindL", "HindR"]
const MIN_SEG:=.035
# Exact imported c693… rigid pad convex support witnesses. A matching point
# fingerprint is required; any other skin/order uses every unique rigid
# point. Mixed bone influences ALWAYS remain individual native rows.
# 3,047 omitted points independently reconstituted by nonnegative convex
# combinations of retained native indices (max error 9.32e-16 m).
const RIGID_SOLE_WITNESSES := {
	"Leg_FrontL_Paw": {"sha": "b954c947ab2180daf75e4ffdf3bb95b99a532145bb56c8d257f9ffeab449fe2c", "indices": [30, 31, 37, 60, 61, 62, 64, 65, 66, 77, 81, 90, 91, 105, 106, 108, 114, 118, 120, 121, 126, 136, 139, 161, 162, 173, 177, 178, 179, 181, 182, 183, 191, 202, 203, 210, 211, 212, 216, 218, 228, 231, 232, 234, 252, 263, 284, 288, 289, 293, 330, 334, 344, 345, 350, 359, 360, 361, 371, 373, 378, 379, 382, 383, 384, 385, 386, 426, 428, 429, 430, 434, 438, 439, 440, 442, 443, 444, 445, 446, 447, 448, 449, 450, 454, 488, 492, 495, 524, 583, 586, 589, 590, 644, 651, 654, 670, 671, 672, 673, 696, 697, 699, 701, 706, 707, 710, 711, 712, 713, 714, 715, 716, 717, 718, 720, 721, 722, 723, 724, 725, 726, 727, 728, 729, 742, 747, 748, 751, 774, 786, 787, 795, 821, 845, 867, 871, 872, 886, 888, 890, 893, 894, 902, 910, 911, 931], "margin": 1e-07},
	"Leg_FrontR_Paw": {"sha": "43b9f68f2ef9883e61d720f955fe870035ea6f87522a7748590fcc8eeb854737", "indices": [0, 13, 19, 20, 24, 25, 28, 47, 48, 50, 51, 54, 58, 74, 86, 105, 106, 109, 121, 136, 143, 150, 152, 163, 166, 174, 184, 192, 193, 194, 196, 197, 198, 199, 200, 202, 218, 220, 223, 262, 264, 265, 267, 270, 293, 299, 301, 303, 309, 310, 330, 384, 385, 386, 390, 391, 392, 393, 398, 424, 425, 426, 427, 451, 453, 455, 482, 484, 509, 512, 513, 537, 567, 568, 569, 570, 571, 572, 575, 576, 577, 578, 581, 583, 589, 592, 593, 594, 595, 597, 598, 600, 603, 606, 607, 609, 612, 613, 614, 615, 616, 617, 618, 620, 621, 622, 623, 627, 628, 629, 630, 632, 633, 634, 635, 636, 638, 640, 642, 659, 661, 687, 700, 701, 735, 747, 748, 749, 773, 774, 779, 788, 797, 829, 833, 834, 882, 884, 886, 887, 888, 889, 890, 891, 892, 910, 913, 914, 928, 931, 939, 940], "margin": 1e-07},
	"Leg_HindL_Paw": {"sha": "e792e0a469db262807a775e82eff322d356d6af272075c2fa5500b4a9794433e", "indices": [12, 13, 15, 16, 20, 25, 27, 28, 29, 41, 42, 44, 57, 58, 59, 60, 63, 66, 87, 94, 98, 118, 120, 121, 123, 124, 130, 131, 142, 172, 189, 191, 193, 199, 202, 203, 204, 205, 206, 215, 223, 224, 225, 230, 231, 232, 233, 238, 240, 266, 267, 268, 269, 271, 272, 289, 291, 301, 312, 314, 317, 362, 367, 368, 370, 375, 377, 378, 379, 382, 383, 384, 402, 404, 405, 406, 407, 408, 409, 410, 411, 428, 429, 436, 440, 441, 490, 491, 522, 523, 525, 537, 538, 540, 541, 542, 543, 544, 545, 565, 566, 568, 576, 578, 579, 580, 581, 582, 583, 584, 586, 587, 588, 589, 593, 600, 603, 604, 615, 618, 620, 621, 622, 650, 652, 653, 654, 656, 666, 668, 669, 680, 681, 682, 683, 686, 698, 720, 751, 758, 759, 765, 766, 776, 811, 813, 828, 843, 846], "margin": 1e-07},
	"Leg_HindR_Paw": {"sha": "a7112126f0c1d7af500603fbae80d2a69121694e8de8aa92208b00badf8e19ff", "indices": [5, 15, 16, 20, 24, 27, 28, 29, 31, 33, 35, 41, 49, 52, 65, 66, 67, 76, 101, 113, 114, 117, 118, 119, 120, 121, 125, 130, 148, 150, 158, 161, 177, 187, 188, 190, 191, 193, 194, 205, 208, 210, 211, 212, 213, 214, 222, 224, 225, 226, 228, 231, 233, 239, 240, 242, 246, 248, 250, 301, 306, 308, 310, 315, 317, 351, 375, 385, 391, 420, 448, 449, 451, 453, 460, 470, 489, 508, 513, 514, 516, 517, 518, 521, 522, 523, 525, 528, 537, 538, 539, 540, 542, 544, 548, 551, 552, 553, 554, 555, 556, 557, 558, 560, 561, 562, 563, 564, 565, 570, 573, 577, 578, 579, 580, 594, 610, 611, 613, 615, 616, 617, 618, 619, 627, 652, 654, 663, 666, 668, 669, 678, 691, 713, 739, 743, 756, 757, 768, 803, 806, 807, 810, 825, 844, 845], "margin": 1e-07},
}
var sk:Skeleton3D
var model:Node3D
var chains:Array[Array]=[]
var rest_paw:Array[Vector3]=[]       # model frame, measured neutral paw origins
var local_rest:Array[Transform3D]=[]
var paw_basis:Array[Basis]=[]         # actual skeleton space neutral pads
var pole_parent:Array[Vector3]=[]     # actual rest bend directions parent local
var met_parent:Array[Vector3]=[]      # actual standing hock-to-paw direction
var met_lengths:Array[float]=[]
var lengths:Array[Array]=[]
var pads:Array[Array]=[[],[],[],[]]   # actual imported weighted vertices
var pad_counts:Array[int]=[0,0,0,0]
# Cache precisely the fixed influencing bones for each set of true pad
# vertices; current transforms still sampled afresh per solve.
var pad_bones:Array[Array]=[[],[],[],[]]
var rigid_pad_groups:Array[Array]=[[],[],[],[]]
var weighted_pads:Array[Array]=[[],[],[],[]]
var witness_status:Array=[]
var full_skin_bones:Array=[]
var rest_soles:Array[float]=[]
var all_skin:Array=[]                  # only filled for offline bake/floor audit
var hips:=-1
var chest:=-1
var neck:=-1
var head:=-1
var tail:Array[int]=[]
var scapula:Array[int]=[]
var ready:=false
var ready_skin:=false
var errors:Array[String]=[]

func initialize(skeleton:Skeleton3D,owner:Node3D,full_skin:bool=false)->bool:
	sk=skeleton;model=owner;ready=false;ready_skin=false;chains.clear();rest_paw.clear();local_rest.clear();paw_basis.clear();pole_parent.clear();met_parent.clear();met_lengths.clear();lengths.clear();errors.clear();tail.clear();scapula.clear();rest_soles.clear()
	if sk==null or model==null:return false
	for b in sk.get_bone_count():local_rest.append(sk.get_bone_rest(b))
	for i in 4:
		var names:=["Upper","Lower","Paw"] if i<2 else ["Upper","Lower","Hock","Paw"]
		var ids:Array[int]=[]
		for part:String in names:
			var id:=sk.find_bone("Leg_%s_%s"%[NAMES_LR[i],part])
			if id<0:errors.append("Missing native articulated %s %s"%[NAMES_LR[i],part]);return false
			ids.append(id)
		for k in range(1,ids.size()):
			if sk.get_bone_parent(ids[k])!=ids[k-1]:errors.append("Bone chain is not connected: %s"%NAMES_LR[i]);return false
		chains.append(ids)
		var joint:Array[Transform3D]=[]
		for id in ids:joint.append(sk.get_bone_global_rest(id))
		var segment:Array[float]=[]
		for k in range(1,joint.size()):
			var l:=joint[k].origin.distance_to(joint[k-1].origin)
			if l<MIN_SEG:errors.append("Degenerate actual segment: %s %s"%[NAMES_LR[i],k]);return false
			segment.append(l)
		lengths.append(segment)
		var paw:Transform3D=joint.back()
		rest_paw.append(model.to_local(sk.global_transform*paw.origin))
		paw_basis.append(paw.basis.orthonormalized())
		var parent:=sk.get_bone_parent(ids[0])
		var parent_basis:=Basis.IDENTITY if parent<0 else sk.get_bone_global_rest(parent).basis.orthonormalized()
		var leg_dir:Vector3=(joint[2].origin-joint[0].origin).normalized()
		# True rest bend is a stable choice across head/body roll, pivot turns;
		# +Z is the cat's anatomical forward. Fore elbow posterior; hind
		# stifle anterior. If rest is nearly straight use that known plane.
		var pole:Vector3=(joint[1].origin-joint[0].origin).slide(leg_dir)
		var anatomical:Vector3=(Vector3.BACK if i>=2 else Vector3.FORWARD).slide(leg_dir)
		if pole.length()<.015:pole=anatomical
		if pole.length_squared()<.0001:pole=Vector3.RIGHT.slide(leg_dir)
		pole_parent.append(parent_basis.inverse()*pole.normalized())
		if i>=2:
			var met:Vector3=joint[3].origin-joint[2].origin
			met_lengths.append(met.length());met_parent.append(parent_basis.inverse()*met.normalized())
		else:met_lengths.append(0.);met_parent.append(Vector3.ZERO)
	hips=sk.find_bone("Hips");chest=sk.find_bone("Spine_02");neck=sk.find_bone("Neck");head=sk.find_bone("Head")
	for i in 2:
		var shoulder:=sk.find_bone("Scapula_L" if i==0 else "Scapula_R")
		scapula.append(shoulder if shoulder>=0 else int(chains[i][0]))
	for name in ["Tail_01","Tail_02","Tail_03","Tail_04","Tail_05"]:
		var id:=sk.find_bone(name)
		if id>=0:tail.append(id)
	if hips<0 or chest<0 or head<0 or neck<0:errors.append("Missing actual trunk/head bones");return false
	ready=true
	cache_visible_skin(full_skin)
	return ready

func reset_pose()->void:
	for b in sk.get_bone_count():sk.reset_bone_pose(b)

func rotate_world_axis(bone:int,turn:Quaternion)->void:
	# "world" here means skeleton-space axes, not actor/world transform.
	if bone<0:return
	var parent:=sk.get_bone_parent(bone);var p:=Quaternion.IDENTITY
	if parent>=0:p=sk.get_bone_global_pose(parent).basis.orthonormalized().get_rotation_quaternion()
	var current:=sk.get_bone_pose_rotation(bone)
	sk.set_bone_pose_rotation(bone,(p.inverse()*turn*p*current).normalized())

func shift_skeleton(bone:int,amount:Vector3)->void:
	if bone<0:return
	var parent:=sk.get_bone_parent(bone)
	var move:=amount if parent<0 else sk.get_bone_global_pose(parent).basis.inverse()*amount
	sk.set_bone_pose_position(bone,sk.get_bone_pose_position(bone)+move)

func _parent_basis(i:int)->Basis:
	var parent:=sk.get_bone_parent(chains[i][0])
	return Basis.IDENTITY if parent<0 else sk.get_bone_global_pose(parent).basis.orthonormalized()

func _apply_from_to(bone:int,old:Vector3,desired:Vector3)->void:
	if old.length_squared()<.000001 or desired.length_squared()<.000001:return
	var a:=old.normalized();var b:=desired.normalized()
	if a.dot(b)>1.-1e-8:return
	rotate_world_axis(bone,Quaternion(a,b))

func _two_link(i:int,goal:Vector3)->Vector3:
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
	if pole.length_squared()<.5:pole=(Vector3.BACK if i>=2 else Vector3.FORWARD).slide(direction).normalized()
	if pole.length_squared()<.5:pole=Vector3.RIGHT.slide(direction).normalized()
	var bend:=direction*along+pole*sqrt(maxf(0.,l1*l1-along*along))
	_apply_from_to(ids[0],v1,bend)
	knee=sk.get_bone_global_pose(ids[1]).origin;end=sk.get_bone_global_pose(ids[2]).origin
	_apply_from_to(ids[1],end-knee,start+direction*distance-knee)
	return sk.get_bone_global_pose(ids[2]).origin

func solve_leg(i:int,target:Vector3,sole_pitch:float=0.,hock_flex:float=0.,paw_rotate:float=1.)->Vector3:
	# `target` is desired paw origin in skeleton space. Segment lengths and
	# bend planes are measured from the real neutral mesh's anatomical rig.
	# Keep lengths/scale invariant. A goal outside physical reach clamps to
	# reachable chain length and caller observes actual result, no stretching.
	var ids:Array=chains[i]
	if i<2:_two_link(i,target)
	else:
		var met:Vector3=(_parent_basis(i)*met_parent[i]).normalized()
		met=Basis(Vector3.RIGHT,clampf(hock_flex,-.32,.32))*met
		var hock_target:=target-met*met_lengths[i]
		_two_link(i,hock_target)
		var hock:=sk.get_bone_global_pose(ids[2]).origin
		var actual:=sk.get_bone_global_pose(ids[3]).origin
		_apply_from_to(ids[2],actual-hock,target-hock)
	var tip:int=ids.back()
	if paw_rotate>.0:
		var current:=sk.get_bone_global_pose(tip).basis.orthonormalized().get_rotation_quaternion()
		var desired:Quaternion=(Basis(Vector3.RIGHT,sole_pitch)*paw_basis[i]).get_rotation_quaternion()
		var blended:=current.slerp(desired,clampf(paw_rotate,0.,1.))
		rotate_world_axis(tip,blended*current.inverse())
	return sk.get_bone_global_pose(tip).origin

func paw_world(i:int)->Vector3:return sk.global_transform*sk.get_bone_global_pose(chains[i].back()).origin
func parent_bone_world(bone:int)->Vector3:return sk.global_transform*sk.get_bone_global_pose(bone).origin

func _paw_owner(bone:int)->int:
	# Include explicit PawTip/Toe descendants in native soles. Artist freezes
	# actual pad rows rigid to the four paw chains; no guessed foot proxy.
	var b:=bone
	while b>=0:
		for i in chains.size():
			if b==chains[i].back():return i
		b=sk.get_bone_parent(b)
	return -1

func cache_visible_skin(full_skin:bool=false)->void:
	pads=[[],[],[],[]];pad_counts=[0,0,0,0];pad_bones=[[],[],[],[]];full_skin_bones.clear();all_skin.clear();rest_soles.clear()
	for mesh:MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
		if mesh.mesh==null or mesh.skin==null or mesh.get_node_or_null(mesh.skeleton)!=sk or not mesh.is_visible_in_tree():continue
		var skin:=mesh.skin
		var bind_bones:Array[int]=[];var bind_poses:Array[Transform3D]=[];var owners:Array[int]=[]
		for j in skin.get_bind_count():
			var id:=skin.get_bind_bone(j)
			if id<0:id=sk.find_bone(skin.get_bind_name(j))
			bind_bones.append(id);bind_poses.append(skin.get_bind_pose(j));owners.append(_paw_owner(id))
		for surface in mesh.mesh.get_surface_count():
			var arrays:Array=mesh.mesh.surface_get_arrays(surface)
			if arrays[Mesh.ARRAY_VERTEX]==null or arrays[Mesh.ARRAY_BONES]==null or arrays[Mesh.ARRAY_WEIGHTS]==null:continue
			var vertices:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
			var joints:PackedInt32Array=arrays[Mesh.ARRAY_BONES]
			var weights:PackedFloat32Array=arrays[Mesh.ARRAY_WEIGHTS]
			if vertices.is_empty() or joints.size()!=weights.size() or joints.size()%vertices.size()!=0:continue
			var stride:int=joints.size()/vertices.size()
			for v in vertices.size():
				var paw_weights:=[0.,0.,0.,0.];var total:=0.
				# Every actual vertex still has its weights validated. Do not
				# allocate/transform rows for non-pad fur and body surfaces
				# unless the explicit offline full-skin audit requested them.
				for j in stride:
					var k:=v*stride+j;var w:=float(weights[k]);var bind:=joints[k]
					if w<=.000001:continue
					if bind<0 or bind>=bind_bones.size() or bind_bones[bind]<0:continue
					total+=w
					var paw:int=owners[bind]
					if paw>=0:paw_weights[paw]+=w
				if absf(total-1.)>.0002:errors.append("Unnormalized actual skin %s surface %s vertex %s"%[mesh.name,surface,v]);continue
				var has_pad:=false
				for i in 4:
					if paw_weights[i]>.50:has_pad=true
					if paw_weights[i]>=.999:pad_counts[i]+=1
				if not full_skin and not has_pad:continue
				var rows:Array=[]
				for j in stride:
					var k:=v*stride+j;var w:=float(weights[k]);var bind:=joints[k]
					if w<=.000001:continue
					if bind<0 or bind>=bind_bones.size() or bind_bones[bind]<0:continue
					rows.append([bind_bones[bind],bind_poses[bind]*vertices[v],w])
				if full_skin:all_skin.append(rows)
				for i in 4:
					if paw_weights[i]>.50:pads[i].append(rows)
	for i in 4:pad_bones[i]=_static_bone_ids(pads[i])
	_build_rigid_pad_groups()
	if full_skin:full_skin_bones=_static_bone_ids(all_skin)
	ready_skin=true
	for i in 4:
		if pads[i].size()<8 or pad_counts[i]<8:
			ready_skin=false;errors.append("Insufficient actual distal patch for paw %s: %s, rigid %s"%[NAMES_LR[i],pads[i].size(),pad_counts[i]])
		# Compute actual neutral sole from real current native pose. Caller
		# initializes before any animation plays, or deliberately reset rest.
		rest_soles.append(sole_world_y(i)-model.global_position.y)

func _static_bone_ids(rows: Array)->Array:
	var ids:Dictionary={}
	for row:Array in rows:
		for influence:Array in row:ids[int(influence[0])]=true
	return ids.keys()

func _capture_matrices(ids:Array)->Dictionary:
	var transforms:Dictionary={}
	for bone:int in ids:transforms[bone]=sk.global_transform*sk.get_bone_global_pose(bone)
	return transforms

func _minimum_y(rows:Array,transforms:Dictionary)->float:
	var low:=INF
	for row:Array in rows:
		var y:=0.
		for influence:Array in row:
			var transform:Transform3D=transforms[influence[0]]
			var v:Vector3=influence[1]
			# Exact weighted imported vertex world y, no extra Vec3 allocations.
			y+=(transform.basis.x.y*v.x+transform.basis.y.y*v.y+transform.basis.z.y*v.z+transform.origin.y)*float(influence[2])
		low=minf(low,y)
	return low

func _build_rigid_pad_groups()->void:
	rigid_pad_groups=[[],[],[],[]];weighted_pads=[[],[],[],[]];witness_status.clear()
	for i in 4:
		var groups:Dictionary={}
		for row:Array in pads[i]:
			# No approximation of almost-rigid or mixed influences.
			if row.size()!=1 or float(row[0][2])!=1.:
				weighted_pads[i].append(row);continue
			var bone:int=row[0][0];var point:Vector3=row[0][1]
			if not groups.has(bone):groups[bone]=Dictionary()
			groups[bone][point]=true
		for bone:int in groups:
			var unique:=PackedVector3Array(groups[bone].keys())
			var name:String=sk.get_bone_name(bone)
			var digest:=HashingContext.new();digest.start(HashingContext.HASH_SHA256)
			digest.update(var_to_bytes([name,unique]))
			var sha:=digest.finish().hex_encode()
			var witness:Dictionary=RIGID_SOLE_WITNESSES.get(name,{})
			var chosen:=PackedVector3Array();var margin:=0.
			var accepted:bool=not witness.is_empty() and sha==witness.sha
			if accepted:
				for index:int in witness.indices:
					if index<0 or index>=unique.size():accepted=false;break
					chosen.append(unique[index])
				accepted=accepted and not chosen.is_empty()
				if accepted:margin=float(witness.margin)
			if not accepted:chosen=unique
			rigid_pad_groups[i].append([bone,chosen,margin])
			witness_status.append({"paw":i,"bone":name,"accepted":accepted,"sha":sha,"unique":unique.size(),"selected":chosen.size(),"mixed":weighted_pads[i].size()})

func full_pad_world_y(i:int)->float:
	# Audit path: all native pad vertices, including duplicates.
	return _minimum_y(pads[i],_capture_matrices(pad_bones[i]))

func sole_world_y(i:int)->float:
	# For a single rigid bone, world y is an affine function of local
	# vertex position, so its minimum over a convex hull occurs at a
	# retained hull vertex. The checked nonnegative combinations justify
	# this exact support bound for *every* new pose, rotation, or scale.
	# Tiny conservative bound for conversion/rounding, not a sampled LOD.
	if pads[i].is_empty():return INF
	var transforms:=_capture_matrices(pad_bones[i])
	var low:=_minimum_y(weighted_pads[i],transforms)
	for group:Array in rigid_pad_groups[i]:
		var transform:Transform3D=transforms[group[0]]
		var points:PackedVector3Array=group[1]
		var x:=float(transform.basis.x.y);var y:=float(transform.basis.y.y);var z:=float(transform.basis.z.y);var origin:=float(transform.origin.y)
		var rigid_low:=INF
		for p in points:rigid_low=minf(rigid_low,x*p.x+y*p.y+z*p.z+origin)
		var margin:float=float(group[2])*sqrt(x*x+y*y+z*z)
		low=minf(low,rigid_low-margin)
	return low

func full_floor_world_y()->float:
	# Offline authoring/test only; never scan all vertices per gameplay frame.
	if all_skin.is_empty():return INF
	return _minimum_y(all_skin,_capture_matrices(full_skin_bones))

func place_world(i:int,world_goal:Vector3,floor_y:float,sole_pitch:float=0.,hock_flex:float=0.,correct:bool=true)->Vector3:
	var inv:=sk.global_transform.affine_inverse()
	var target:=world_goal
	var actual:=solve_leg(i,inv*target,sole_pitch,hock_flex)
	if correct and ready_skin:
		for j in 2:
			var y:=sole_world_y(i)
			if not is_finite(y):break
			var error:=floor_y-y
			if absf(error)<.004:break
			target.y+=clampf(error,-.15,.15)
			actual=solve_leg(i,inv*target,sole_pitch,hock_flex)
	return sk.global_transform*actual
