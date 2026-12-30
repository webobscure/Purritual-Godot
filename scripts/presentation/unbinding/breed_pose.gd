extends SkeletonModifier3D
## The existing C2 skin, driven after its real clip. All overrides are pose-only;
## Godot restores the sampled pose after the skeleton has drawn each frame.
var kind: int
var moment := 0.
var cinematic := false
var rest_amount := 0.
var _ears:Array[int]=[]
var _ends:Array[int]=[]
var _head: int
var _neck: int
var _reach_hip: int
var _reach_toe: int
var _paw_knee: int
var _paw: int
var _tail: int
func configure(sk:Skeleton3D,breed:int)->void:
	kind=breed
	for n in ["Ear","Ear.006"]:_ears.append(sk.find_bone(n))
	for n in ["Ear.001","Ear.003"]:_ends.append(sk.find_bone(n))
	_head=sk.find_bone("Head");_neck=sk.find_bone("Neck")
	_reach_hip=sk.find_bone("Thigh_front_R");_reach_toe=sk.find_bone("Foot_front_R")
	_paw_knee=sk.find_bone("Calf_Front_R");_paw=sk.find_bone("Thigh_front_L");_tail=sk.find_bone("Tail")

func _rotate(sk:Skeleton3D,i:int,axis:Vector3,angle:float)->void:
	if i<0:return
	var parent:=sk.get_bone_parent(i)
	var q:=sk.get_bone_global_pose(parent).basis.orthonormalized().get_rotation_quaternion() if parent>=0 else Quaternion.IDENTITY
	sk.set_bone_pose_rotation(i,((q.inverse()*Quaternion(axis,angle)*q)*sk.get_bone_pose_rotation(i)).normalized())

func _aim_bone(sk:Skeleton3D,i:int,old_axis:Vector3,new_axis:Vector3)->void:
	if old_axis.length_squared()<.000001 or new_axis.length_squared()<.000001:return
	var turn:=Quaternion(old_axis.normalized(),new_axis.normalized())
	var parent:=sk.get_bone_parent(i)
	var parent_q:=sk.get_bone_global_pose(parent).basis.orthonormalized().get_rotation_quaternion()
	sk.set_bone_pose_rotation(i,(parent_q.inverse()*turn*parent_q*sk.get_bone_pose_rotation(i)).normalized())

func _test_stone(sk:Skeleton3D,amount:float)->void:
	if amount<.001 or mini(_reach_hip,mini(_reach_toe,_paw_knee))<0:return
	var hip:=sk.get_bone_global_pose(_reach_hip).origin
	var knee:=sk.get_bone_global_pose(_paw_knee).origin
	var toe:=sk.get_bone_global_pose(_reach_toe).origin
	var l1:=hip.distance_to(knee);var l2:=knee.distance_to(toe)
	# Solve the existing two-joint front leg from its current sampled pose:
	# above the floor on the reach, exactly back to the clip at both ends.
	var target:=toe+Vector3(0.,.16,.19)*(l1+l2)*amount
	var direction:=(target-hip).normalized()
	var d:=clampf(hip.distance_to(target),absf(l1-l2)+.0001,l1+l2-.0001)
	target=hip+direction*d
	var lateral:=knee-hip-direction*direction.dot(knee-hip)
	if lateral.length_squared()<.000001:return
	var along:=(l1*l1-l2*l2+d*d)/(2.*d)
	var new_knee:=hip+direction*along+lateral.normalized()*sqrt(maxf(0.,l1*l1-along*along))
	_aim_bone(sk,_reach_hip,knee-hip,new_knee-hip)
	var moved:=sk.get_bone_global_pose(_paw_knee).origin
	_aim_bone(sk,_paw_knee,sk.get_bone_global_pose(_reach_toe).origin-moved,target-moved)

func _scale(sk:Skeleton3D,i:int,factor:Vector3)->void:
	if i>=0:sk.set_bone_pose_scale(i,sk.get_bone_pose_scale(i)*factor)

func _process_modification_with_delta(_dt:float)->void:
	var sk:=get_skeleton()
	if sk==null:return
	for i in _ears:
		var side:=signf(sk.get_bone_global_rest(i).origin.x)
		match kind:
			0:
				_rotate(sk,i,Vector3.RIGHT,.40); _rotate(sk,i,Vector3.BACK,-.11*side); _scale(sk,i,Vector3.ONE*.98)
			1: _rotate(sk,i,Vector3.BACK,-.18*side); _scale(sk,i,Vector3.ONE*1.36)
			2: _scale(sk,i,Vector3.ONE*1.13)
			3: _scale(sk,i,Vector3.ONE*.86)
			4: _scale(sk,i,Vector3.ONE*1.10)
	if kind==0:
		for i in _ends:_rotate(sk,i,Vector3.RIGHT,1.12)
	_rotate(sk,_tail,Vector3.RIGHT,-.49*(1.-rest_amount))
	if kind==2:
		_scale(sk,_tail,Vector3(1.36,1.,1.36))
		_scale(sk,_neck,Vector3(1.065,1.,1.065))
	if Accessibility.reduced:return
	if cinematic:
		# Leave the small resting cat calm while the actual fore/hind legs
		# recover. Breed gestures return after the grounded rise.
		if rest_amount > .08: return
		# Stand still on the real idle clip. Stage gestures only rotate
		# cervical/ear bones; they never translate a foot or the root.
		var notice:=smoothstep(3.43,4.12,moment)
		var settle:=smoothstep(4.29,5.16,moment)
		var lift:=smoothstep(5.36,6.45,moment)
		var bow:=.35 + .14*notice - .06*settle - .42*lift
		_rotate(sk,_neck,Vector3.RIGHT,bow*.48)
		_rotate(sk,_head,Vector3.RIGHT,bow*.52)
		match kind:
			0: _rotate(sk,_head,Vector3.UP,.085*(1.-lift))
			1: _rotate(sk,_head,Vector3.UP,-.14*(notice-lift))
			2: _rotate(sk,_head,Vector3.BACK,.092*(notice-settle)-.065*(settle-lift))
			3:
				_rotate(sk,_head,Vector3.UP,.31*(notice-lift))
				# The Bengal tests the stone with her near paw, hesitates,
				# and sets it back down; the other three stay planted.
				var reach:=smoothstep(4.0,4.59,moment)-smoothstep(5.15,5.78,moment)
				_test_stone(sk,reach)
			4: _rotate(sk,_head,Vector3.UP,-.17*lift)
		_rotate(sk,_ears[0],Vector3.UP,.14*(notice-settle))
		_rotate(sk,_ears[1],Vector3.UP,-.10*(settle-lift))
		return
	var gesture:=sin(PI*smoothstep(3.5,6.8,moment))
	match kind:
		0:_rotate(sk,_paw,Vector3.RIGHT,-.17*gesture)
		1:_rotate(sk,_head,Vector3.RIGHT,-.18*gesture)
		2:_rotate(sk,_head,Vector3.BACK,.092*sin(moment*10.)*gesture)
		3:_rotate(sk,_neck,Vector3.RIGHT,.09*gesture)
		4:_rotate(sk,_head,Vector3.UP,-.22*gesture)
