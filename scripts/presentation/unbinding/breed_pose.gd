extends SkeletonModifier3D
## The existing C2 skin, driven after its real clip. All overrides are pose-only;
## Godot restores the sampled pose after the skeleton has drawn each frame.
var kind: int
var moment := 0.
var _ears:Array[int]=[]
var _ends:Array[int]=[]
var _head: int
var _neck: int
var _paw: int
var _tail: int
func configure(sk:Skeleton3D,breed:int)->void:
	kind=breed
	for n in ["Ear","Ear.006"]:_ears.append(sk.find_bone(n))
	for n in ["Ear.001","Ear.003"]:_ends.append(sk.find_bone(n))
	_head=sk.find_bone("Head");_neck=sk.find_bone("Neck")
	_paw=sk.find_bone("Thigh_front_L");_tail=sk.find_bone("Tail")

func _rotate(sk:Skeleton3D,i:int,axis:Vector3,angle:float)->void:
	if i<0:return
	var parent:=sk.get_bone_parent(i)
	var q:=sk.get_bone_global_pose(parent).basis.orthonormalized().get_rotation_quaternion() if parent>=0 else Quaternion.IDENTITY
	sk.set_bone_pose_rotation(i,((q.inverse()*Quaternion(axis,angle)*q)*sk.get_bone_pose_rotation(i)).normalized())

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
	_rotate(sk,_tail,Vector3.RIGHT,-.49)
	if kind==2:
		_scale(sk,_tail,Vector3(1.36,1.,1.36))
		_scale(sk,_neck,Vector3(1.065,1.,1.065))
	if Accessibility.reduced:return
	var gesture:=sin(PI*smoothstep(3.5,6.8,moment))
	match kind:
		0:_rotate(sk,_paw,Vector3.RIGHT,-.17*gesture)
		1:_rotate(sk,_head,Vector3.RIGHT,-.18*gesture)
		2:_rotate(sk,_head,Vector3.BACK,.092*sin(moment*10.)*gesture)
		3:_rotate(sk,_neck,Vector3.RIGHT,.09*gesture)
		4:_rotate(sk,_head,Vector3.UP,-.22*gesture)
