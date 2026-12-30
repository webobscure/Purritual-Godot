extends RefCounted
## The one living C2 actor rests on its own actual limb lengths. This small
## victory-only pose is not a new walk/physics/AI state. It uses the real idle
## sample as its endpoint, solves the four legs to their existing planted toes,
## and gives the actor's original AnimationTree back before control returns.
const Geometry := preload("res://scripts/presentation/unbinding/visible_geometry.gd")
const CHAINS := [
	["Thigh_front_L","Calf_Front_L","Foot_front_L2","Foot_front_L"],
	["Thigh_front_R","Calf_Front_R","Foot_front_L2.002","Foot_front_R"],
	["Thigh_Back_L","Calf_back_L","Foot_Back_L","Foot_Back_L2"],
	["Thigh_Back_R","Calf_back_R","Foot_Back_R","Foot_Back_L2.002"],
]
var rig: Node3D
var sk: Skeleton3D
var _source: Array[Dictionary] = []
var _global: Array[Transform3D] = []
var _chains: Array[PackedInt32Array] = []
var _part := {}
var _tail: PackedInt32Array = []
var _applied := false
# Two actual extremal vertices of the approved C2 skin over this single rest/rise,
# not bone origins. The all-breed contact test compares them with *every* vertex
# after morphs/weights. No nine full-skin passes on the first frame of victory.
const C2_SUPPORT := [1797,414]
var _floor_points: Array[Array] = []
var _look_pitch:=0.
var _original_position: Vector3
var _tree_active := true
var _valid := false
var amount := 1.

func prepare(view: Node3D, skeleton: Skeleton3D) -> void:
	rig = view; sk = skeleton
	if not rig is CatModelView or rig.model != CatVisualModel.C2: return
	for names in CHAINS:
		var ids := PackedInt32Array()
		for name in names:
			var index := sk.find_bone(name)
			if index < 0: return
			ids.append(index)
		_chains.append(ids)
	for name in ["Hip","Neck","Shoulder_front_L","Spine","Tail","Head"]:
		var index := sk.find_bone(name)
		if index < 0: return
		_part[name] = index
	for i in 8:
		_tail.append(sk.find_bone("Tail" if i==0 else "Tail.%03d"%i))
	_original_position = rig.position
	_tree_active = rig._tree.active
	rig._tree.active = false
	var player: AnimationPlayer = rig._player
	player.play("idle"); player.advance(0.); player.seek(0., true); player.pause()
	sk.force_update_all_bone_transforms()
	for i in sk.get_bone_count():
		_source.append({"p":sk.get_bone_pose_position(i), "q":sk.get_bone_pose_rotation(i), "s":sk.get_bone_pose_scale(i)})
		_global.append(sk.get_bone_global_pose(i))
	_valid = true
	_cache_sole_weights()
	set_amount(1.)

func _cache_sole_weights() -> void:
	var mesh := rig.get_node_or_null("Facing/Lift/c2_cat/CatRig/Skeleton3D/Body") as MeshInstance3D
	if mesh == null or mesh.skin == null or mesh.mesh.get_surface_count() != 1: return
	var arrays := mesh.mesh.surface_get_arrays(0)
	var positions: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var ids: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var stride:=int(ids.size()/positions.size())
	if stride<=0 or positions.size()<=1797: return
	var shapes: Array = mesh.mesh.surface_get_blend_shape_arrays(0)
	var relative: bool = mesh.mesh.get_blend_shape_mode()==Mesh.BLEND_SHAPE_MODE_RELATIVE
	for i: int in C2_SUPPORT:
		var rest := positions[i]
		var point := rest
		for j in shapes.size():
			var v: PackedVector3Array=shapes[j][Mesh.ARRAY_VERTEX]
			if v.size()==positions.size():
				point+=(v[i] if relative else v[i]-rest)*mesh.get_blend_shape_value(j)
		var influences: Array = []
		for j in stride:
			var k:=i*stride+j
			if weights[k]<=.00001:continue
			var bind:=ids[k]
			var bone:=mesh.skin.get_bind_bone(bind)
			if bone<0:bone=sk.find_bone(mesh.skin.get_bind_name(bind))
			if bone>=0:
				influences.append([bone,mesh.skin.get_bind_pose(bind)*point,weights[k]])
		if not influences.is_empty():_floor_points.append(influences)

func _sole_floor() -> float:
	# A different C2 resource without this layout remains safe; correctness
	# never depends on using the fast path.
	if _floor_points.size()!=C2_SUPPORT.size():return Geometry.bounds(rig).position.y
	var floor_y:=INF
	for influences in _floor_points:
		var world:=Vector3.ZERO
		var total:=0.
		for w in influences:
			world+=(sk.get_bone_global_pose(w[0])*Vector3(w[1]))*float(w[2])
			total+=float(w[2])
		floor_y=minf(floor_y,(sk.global_transform*(world/total)).y)
	return floor_y

## The two living shapes can have a different natural neck height even when
## equally long. Look towards the old guardian's eyes using the actual neck;
## do not float the whole kitten or stretch its skull to meet them. The
## adjustment dies with the ordinary relaxed pose as the cat stands up.
func match_gaze(eyes:Vector3,wanted_y:float)->void:
	if not _valid:return
	var pivot:=sk.get_bone_global_pose(_part.Neck).origin
	var local:=sk.to_local(eyes)
	var target:=sk.to_local(Vector3(eyes.x,wanted_y,eyes.z))
	var v:=local-pivot
	var radius:=Vector2(v.y,v.z).length()
	if radius<.001 or v.z<=.01:return
	var pitch:=atan2(v.y,v.z)-asin(clampf((target.y-pivot.y)/radius,-1.,1.))
	_look_pitch=clampf(pitch,-.55,.65)
	_applied=false
	set_amount(amount)

func _restore_bones() -> void:
	for i in _source.size():
		var row := _source[i]
		sk.set_bone_pose_position(i,row.p)
		sk.set_bone_pose_rotation(i,row.q)
		sk.set_bone_pose_scale(i,row.s)

func _shift(name: String, delta: Vector3) -> void:
	var i: int = _part[name]
	sk.set_bone_pose_position(i,Vector3(_source[i].p)+delta)

func _world_spin(i: int, q: Quaternion) -> void:
	var parent := sk.get_bone_parent(i)
	var pq := sk.get_bone_global_pose(parent).basis.orthonormalized().get_rotation_quaternion() if parent >= 0 else Quaternion.IDENTITY
	sk.set_bone_pose_rotation(i,(pq.inverse()*q*pq*sk.get_bone_pose_rotation(i)).normalized())
	sk.force_update_all_bone_transforms()

func _aim(i: int, old: Vector3, target: Vector3) -> void:
	if old.length_squared() < .000001 or target.length_squared() < .000001: return
	_world_spin(i,Quaternion(old.normalized(),target.normalized()))

func _orient(i: int, absolute: Basis) -> void:
	var here := sk.get_bone_global_pose(i).basis.orthonormalized().get_rotation_quaternion()
	_world_spin(i,absolute.orthonormalized().get_rotation_quaternion()*here.inverse())

func _leg(chain: PackedInt32Array, fore: bool, a: float) -> void:
	var upper := chain[0]; var lower := chain[1]; var wrist := chain[2]; var toe := chain[3]
	var hip := sk.get_bone_global_pose(upper).origin
	var source_hip := _global[upper].origin
	var source_knee := _global[lower].origin
	var source_wrist := _global[wrist].origin
	var target_toe := _global[toe].origin
	var side := signf(target_toe.x)
	# With the chest resting low and knees folded backwards, the forelegs
	# are tucked under rather than crossing the ribcage. The rear hock lies
	# below the haunch; its stifle folds forward/outward. Both toe pads keep
	# their authored ground height and orientation.
	var target_wrist := source_wrist
	if not fore:
		var hock_dir := (_global[wrist].origin-_global[toe].origin).normalized()
		var folded := Vector3(side*.14,.25,-1.).normalized()
		target_wrist = target_toe + hock_dir.slerp(folded,a)*source_wrist.distance_to(target_toe)
	var l1 := source_hip.distance_to(source_knee)
	var l2 := source_knee.distance_to(source_wrist)
	var direction := (target_wrist-hip).normalized()
	var distance := clampf(hip.distance_to(target_wrist),absf(l1-l2)+.0001,l1+l2-.0001)
	target_wrist = hip+direction*distance
	var original_pole := source_knee-source_hip
	var pole := original_pole.lerp(Vector3(side*.12,-.75,-1.) if fore else Vector3(side*.48,-.10,1.0),a)
	pole = (pole-direction*direction.dot(pole)).normalized()
	if pole.length_squared() < .01: pole = Vector3(side,0,0)
	var along := (l1*l1-l2*l2+distance*distance)/(2.*distance)
	var knee := hip+direction*along+pole*sqrt(maxf(0.,l1*l1-along*along))
	_aim(upper,sk.get_bone_global_pose(lower).origin-hip,knee-hip)
	var actual_knee := sk.get_bone_global_pose(lower).origin
	_aim(lower,sk.get_bone_global_pose(wrist).origin-actual_knee,target_wrist-actual_knee)
	var actual_wrist := sk.get_bone_global_pose(wrist).origin
	_aim(wrist,sk.get_bone_global_pose(toe).origin-actual_wrist,target_toe-actual_wrist)
	_orient(toe,_global[toe].basis)

func _shape(a: float) -> void:
	_restore_bones()
	if a <= .00001:
		sk.force_update_all_bone_transforms();return
	# Separate pelvis and forequarter timing: a resting animal first lifts
	# its head/chest onto the forepaws, then brings the haunch up beneath it.
	var chest := smoothstep(.10,1.,a)
	var pelvis := smoothstep(0.,.88,a)
	_shift("Hip",Vector3(0.,-2.03,.12)*pelvis)
	_shift("Tail",Vector3(0.,-2.03,.12)*pelvis)
	_shift("Spine",Vector3(0.,-1.74,-1.23)*chest)
	_shift("Neck",Vector3(0.,-1.72,-1.23)*chest)
	_shift("Shoulder_front_L",Vector3(0.,-1.72,-1.23)*chest)
	sk.force_update_all_bone_transforms()
	for i in 4: _leg(_chains[i],i<2,chest if i<2 else pelvis)
	# Relax the alert head into a lower, steady gaze; the normal breed
	# modifier still owns its ears/face and the subsequent small gesture.
	_world_spin(_part.Head,Quaternion(Vector3.RIGHT,-.11*chest))
	if absf(_look_pitch)>.00001:
		_world_spin(_part.Neck,Quaternion(Vector3.RIGHT,_look_pitch*chest))
	# The tail follows the pelvis into a low curved arc. Aim the real
	# successive tail joints, preserving every segment length; no rigid
	# flag sticking up from a cat lying on its breast.
	for j in _tail.size()-1:
		var i:=_tail[j]; var child:=_tail[j+1]
		if i<0 or child<0:continue
		var from:=sk.get_bone_global_pose(i).origin
		var old:=sk.get_bone_global_pose(child).origin-from
		var source:=_global[child].origin-_global[i].origin
		var fraction:=float(j)/float(_tail.size()-2)
		var rest_dir:=Vector3(.06+.86*pow(fraction,3.),-.72*(1.-fraction)-.04,-.9+.43*fraction).normalized()
		if from.y+rest_dir.y*source.length()<-2.46:
			rest_dir.y=(-2.46-from.y)/source.length()
			rest_dir=rest_dir.normalized()
		_aim(i,old,source.normalized().slerp(rest_dir,pelvis))

func set_amount(a: float) -> void:
	a = clampf(a,0.,1.)
	if _applied and is_equal_approx(amount,a):return
	amount = a
	_applied = true
	if not _valid: return
	_shape(amount)
	# Do not move the gameplay actor, only this visual rig's floor fit.
	var lift := rig.global_position.y-_sole_floor()
	var at := _original_position
	at.y += lift / maxf(.001,rig.get_parent().global_basis.y.length())
	rig.position = at

func finish() -> void:
	if not _valid: return
	set_amount(0.)
	rig.position = _original_position
	rig._tree.active = _tree_active
	rig.sync_pose("idle")
	_valid = false
