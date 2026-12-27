extends SkeletonModifier3D
## A non-accumulating, instance-local pose layer on the existing animation.
## The body settles from its actual clip; a two-segment leg solve keeps each
## animated paw planted while the pelvis/chest lower. No collision/skin size
## or existing clip is modified. Cleared immediately for all owned/tired poses.
const Style := preload("res://scripts/presentation/cat_temperament_style.gd")
const C2_LIMBS := [
	["Thigh_front_L","Calf_Front_L","Foot_front_L2",-1.0],
	["Thigh_front_R","Calf_Front_R","Foot_front_L2.002",-1.0],
	["Thigh_Back_L","Calf_back_L","Foot_Back_L",0.64],
	["Thigh_Back_R","Calf_back_R","Foot_Back_R",0.64],
]
const COMMON_LIMBS := [
	["Leg_FrontL_Upper","Leg_FrontL_Lower","Leg_FrontL_Paw",-1.0],
	["Leg_FrontR_Upper","Leg_FrontR_Lower","Leg_FrontR_Paw",-1.0],
	["Leg_BackL_Upper","Leg_BackL_Lower","Leg_BackL_Paw",0.64],
	["Leg_BackR_Upper","Leg_BackR_Lower","Leg_BackR_Paw",0.64],
]
var target:Dictionary=Style.neutral()
var head:=Vector3.ZERO
var ear:=Vector2.ZERO
var tail:=Vector3.ZERO
var lower:=0.0
var tuck:=0.0
var _model:=CatVisualModel.C2
var _unit:=.0554
var _roots:Array[int]=[]
var _limbs:Array[Array]=[]
var _neck:Array[int]=[]
var _head:=-1
var _ears:Array[int]=[]
var _tail:Array[int]=[]
var _configured:=false

func configure(sk:Skeleton3D,model:StringName)->void:
	_model=model
	_unit=float(CatVisualModel.info(model).metres_per_unit)
	var roots: Array = ["Hip","Spine","Neck","Shoulder_front_L","Tail"] if model==CatVisualModel.C2 else ["Root"]
	for name in roots:
		var i:=sk.find_bone(name)
		if i>=0:_roots.append(i)
	for spec in (C2_LIMBS if model==CatVisualModel.C2 else COMMON_LIMBS):
		var a:=sk.find_bone(spec[0]);var b:=sk.find_bone(spec[1]);var c:=sk.find_bone(spec[2])
		if a>=0 and b>=0 and c>=0:_limbs.append([a,b,c,float(spec[3])])
	for name in (["Neck.001","Neck.002"] if model==CatVisualModel.C2 else ["Neck"]):
		var i:=sk.find_bone(name)
		if i>=0:_neck.append(i)
	_head=sk.find_bone("Head")
	for name in (["Ear","Ear.006"] if model==CatVisualModel.C2 else ["Ear_L","Ear_R"]):
		var i:=sk.find_bone(name)
		if i>=0:_ears.append(i)
	for name in (["Tail","Tail.002","Tail.004","Tail.006"] if model==CatVisualModel.C2 else ["Tail_01","Tail_02","Tail_03","Tail_04"]):
		var i:=sk.find_bone(name)
		if i>=0:_tail.append(i)
	_configured=true

func receive(score:Dictionary,snap:=false)->void:
	target=score
	if target.cue==Style.NONE:
		# No personality offset may leak into the capture/hold/throw or out-
		# of-breath clip. The skeleton restores its animation base each tick.
		head=Vector3.ZERO;ear=Vector2.ZERO;tail=Vector3.ZERO;lower=0.;tuck=0.
	elif snap:
		head=score.head;ear=score.ear;tail=score.tail;lower=score.lower;tuck=score.tuck

func _process_modification_with_delta(delta:float)->void:
	var sk:=get_skeleton()
	if not _configured or sk==null or target.cue==Style.NONE:return
	var rate:=24.0 if target.cue in [Style.CURIOUS_LISTEN,Style.COWARD_STARTLE,Style.LAZY_WAKE] else 11.0
	var k:=1.0-exp(-minf(maxf(delta,0.0),.1)*rate)
	head=head.lerp(target.head,k);ear=ear.lerp(target.ear,k);tail=tail.lerp(target.tail,k)
	lower=lerpf(lower,target.lower,k);tuck=lerpf(tuck,target.tuck,k)
	if lower>.0001 or tuck>.0001:
		_grounded_settle(sk)
	# Rotations in the rig's own +Z-forward frame, not arbitrary local bone
	# axes (the imported left/right ears and head have unlike rolls).
	for i in _neck:
		_turn(sk,i,Vector3.RIGHT,head.x*.58/maxi(1,_neck.size()))
		_turn(sk,i,Vector3.UP,head.y*.62/maxi(1,_neck.size()))
	_turn(sk,_head,Vector3.RIGHT,head.x*.42)
	_turn(sk,_head,Vector3.UP,head.y*.38)
	_turn(sk,_head,Vector3.BACK,head.z)
	for i in _ears:
		var side:=signf(sk.get_bone_global_rest(i).origin.x)
		_turn(sk,i,Vector3.RIGHT,-ear.x)
		_turn(sk,i,Vector3.BACK,-side*ear.y)
	for j in _tail.size():
		var i:=_tail[j]
		_turn(sk,i,Vector3.RIGHT,tail.x*(.72 if j==0 else .28/maxi(1,_tail.size()-1)))
		_turn(sk,i,Vector3.UP,tail.y*(.65 if j==0 else .35/maxi(1,_tail.size()-1)))
		_turn(sk,i,Vector3.UP,tail.z*(float(j)/maxi(1,_tail.size()-1))*.34)

func _turn(sk:Skeleton3D,bone:int,axis:Vector3,angle:float)->void:
	if bone<0 or absf(angle)<.00001:return
	var parent:=sk.get_bone_parent(bone)
	var q:=Quaternion.IDENTITY if parent<0 else sk.get_bone_global_pose(parent).basis.orthonormalized().get_rotation_quaternion()
	var rot:=Quaternion(axis,angle)
	sk.set_bone_pose_rotation(bone,((q.inverse()*rot*q)*sk.get_bone_pose_rotation(bone)).normalized())

func _apply_world_rotation(sk:Skeleton3D,bone:int,rotation:Quaternion)->void:
	var parent:=sk.get_bone_parent(bone)
	var q:=Quaternion.IDENTITY if parent<0 else sk.get_bone_global_pose(parent).basis.orthonormalized().get_rotation_quaternion()
	sk.set_bone_pose_rotation(bone,((q.inverse()*rotation*q)*sk.get_bone_pose_rotation(bone)).normalized())

func _aim(sk:Skeleton3D,bone:int,child:int,at:Vector3)->void:
	var from:=sk.get_bone_global_pose(bone).origin
	var a:=sk.get_bone_global_pose(child).origin-from
	var b:=at-from
	if a.length_squared()>.000001 and b.length_squared()>.000001:
		_apply_world_rotation(sk,bone,Quaternion(a.normalized(),b.normalized()))

func _grounded_settle(sk:Skeleton3D)->void:
	# Retain the actual sampled ankle/wrist target/rotation from the current
	# animation. Small signed fore/hind tuck offsets shorten the footprint
	# during a loaf, preserving the original ground height of the foot.
	var old:Array[Array]=[]
	for limb in _limbs:
		var a:=sk.get_bone_global_pose(limb[0]);var b:=sk.get_bone_global_pose(limb[1]);var c:=sk.get_bone_global_pose(limb[2])
		old.append([a.origin,b.origin,c, a.origin.distance_to(b.origin),b.origin.distance_to(c.origin)])
	for i in _roots:
		sk.set_bone_pose_position(i,sk.get_bone_pose_position(i)-Vector3.UP*(lower/_unit))
	for i in _limbs.size():
		var limb:=_limbs[i];var data:=old[i]
		var shoulder:=sk.get_bone_global_pose(limb[0]).origin
		var target_foot:Transform3D=data[2]
		var goal:=target_foot.origin+Vector3.BACK*(tuck/_unit*float(limb[3]))
		var toward:=goal-shoulder
		if toward.length_squared()<.000001:continue
		var dir:=toward.normalized()
		var l1:float=data[3];var l2:float=data[4]
		var d:=clampf(toward.length(),absf(l1-l2)+.0001,l1+l2-.0001)
		goal=shoulder+dir*d
		var along:float=(l1*l1-l2*l2+d*d)/(2.0*d)
		var bend:Vector3=((data[1] as Vector3)-(data[0] as Vector3)).slide(dir)
		if bend.length_squared()<.000001:bend=Vector3.BACK.slide(dir)
		if bend.length_squared()<.000001:bend=Vector3.RIGHT.slide(dir)
		var elbow:=shoulder+dir*along+bend.normalized()*sqrt(maxf(0.0,l1*l1-along*along))
		_aim(sk,limb[0],limb[1],elbow)
		_aim(sk,limb[1],limb[2],goal)
		# Restore the end-bone's actual sampled orientation, so the distal
		# paw is not rotated into the floor by the bent leg parent.
		var parent:=sk.get_bone_parent(limb[2])
		var parent_rotation:=sk.get_bone_global_pose(parent).basis.orthonormalized().get_rotation_quaternion()
		sk.set_bone_pose_rotation(limb[2],(parent_rotation.inverse()*target_foot.basis.orthonormalized().get_rotation_quaternion()).normalized())
