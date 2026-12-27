extends SkeletonModifier3D
## The original arms each have one bone from shoulder to mitten. The cat has
## its own (possibly fat-morphed/hovering) picture. Solve the TWO fixed-length
## wrist spheres for a position of that picture, then rotate the original arm
## bones to their actual supports. Neither limb length nor cat size is changed.
## Animation still drives torso, head, legs, carry and all throw/hit clips.
const Geometry := preload("res://scripts/presentation/cat_carry_geometry.gd")
const ARM_LENGTH := 0.2776
const PALM_DOWN := 0.027
const PALM_OUT := 0.022 # original leather mitten radius ~.04m
const HEAD_UP := deg_to_rad(8.0)

var holder: Node3D
var valid := false
var pose := Transform3D.IDENTITY # unscaled HOLDER-LOCAL pose (moves with the player between updates)
var contact := PackedVector3Array()
var wrist_targets := PackedVector3Array()
var rendered_wrists := PackedVector3Array()
var rendered_surface := PackedVector3Array()
var local_wrists := PackedVector3Array()
var local_surface := PackedVector3Array()
var _sampler := Geometry.new()
var _arms: Array[int] = []
var _mittens: Array[Vector3] = []
var _cat_instance := -1
var _chosen_yaw := NAN

func release() -> void:
	valid = false
	contact.clear()
	wrist_targets.clear()
	rendered_wrists.clear()
	rendered_surface.clear()
	local_wrists.clear()
	local_surface.clear()
	_sampler.clear()
	_cat_instance = -1
	_chosen_yaw = NAN

func _process_modification_with_delta(_delta: float) -> void:
	valid = false
	var sk := get_skeleton()
	if sk == null or not is_instance_valid(holder) or not holder.is_inside_tree() or not holder.carrying or holder.dead:return
	# A cat can be freed between the visual handoff and this deferred
	# Skeleton3D update. Test instance identity before any typed cast.
	var held = holder.held()
	if not is_instance_valid(held) or not held is CatPresentation:return
	var cat: CatPresentation = held
	if not cat.is_inside_tree() or not holder.get_parent().is_ancestor_of(cat):return
	if _arms.is_empty():
		for i in 2:
			var bone := sk.find_bone("arm_L" if i == 0 else "arm_R")
			if bone < 0:
				_arms.clear()
				_mittens.clear()
				return
			_arms.append(bone)
			var rest := sk.get_bone_global_rest(bone)
			# The actual original molded mitten center, not just the tip of
			# the arm. These offsets are from build_cultist_proto.py.
			_mittens.append(Vector3.UP*ARM_LENGTH+rest.basis.inverse()*Vector3(-0.002 if i==0 else 0.002,-0.012,0.010))
	if _cat_instance != cat.get_instance_id():
		_sampler.clear()
		_chosen_yaw = NAN
		_cat_instance = cat.get_instance_id()
	var supports := _sampler.supports(cat)
	if supports.size() != 2:return
	var size: Vector3 = holder._held_rest.basis.get_scale()
	var shoulders: Array[Vector3] = []
	var lengths: Array[float] = []
	var preferred := Vector3.ZERO
	for i in 2:
		var g := sk.global_transform*sk.get_bone_global_pose(_arms[i])
		shoulders.append(g.origin)
		lengths.append((g.basis*_mittens[i]).length())
		preferred += (g.origin+g.basis.y.normalized()*ARM_LENGTH)*0.5
	preferred += holder.global_basis*holder.hold_offset
	# Wider body silhouettes naturally need to lie a little more across the
	# arms. Audit actual head/paw landmarks, keep an already clear orientation
	# to avoid jitter, and consider nearby yaw only when clearance needs it.
	var wanted: float = holder.hold_yaw - deg_to_rad(clampf((size.x-1.0)*25.0,0.0,9.0))
	var options := [_chosen_yaw,wanted,wanted-deg_to_rad(8),wanted+deg_to_rad(8),wanted-deg_to_rad(16),wanted+deg_to_rad(16)]
	var landmarks := _sampler.landmarks(cat)
	var best: Dictionary = {}
	var margin := -INF
	for yaw: float in options:
		if not is_finite(yaw) or yaw < deg_to_rad(-88) or yaw > deg_to_rad(-38):continue
		var frame: Basis = holder.global_basis.orthonormalized()*Basis(Vector3.UP,yaw)*Basis(Vector3.RIGHT,HEAD_UP)
		var fit := _fit(frame,supports,size,shoulders,lengths,preferred)
		if fit.is_empty():continue
		var clearance := _clearance(fit.pose,size,landmarks)
		if clearance > margin:
			best = fit
			margin = clearance
			_chosen_yaw = yaw
		if clearance > 0.006:break
	if best.is_empty() or margin < -0.035:return
	var next_targets: PackedVector3Array = best.targets
	var next_surface: PackedVector3Array = best.surface
	for i in 2:
		var bone := _arms[i]
		var g := sk.get_bone_global_pose(bone)
		var current := (g.basis*_mittens[i]).normalized()
		var desired := (sk.to_local(next_targets[i])-g.origin).normalized()
		if current.length_squared()<0.9 or desired.length_squared()<0.9:return
		var rotate := Quaternion(current,desired)
		var parent := sk.get_bone_parent(bone)
		var parent_rotation := Quaternion.IDENTITY if parent<0 else sk.get_bone_global_pose(parent).basis.orthonormalized().get_rotation_quaternion()
		sk.set_bone_pose_rotation(bone,(parent_rotation.inverse()*rotate*parent_rotation*sk.get_bone_pose_rotation(bone)).normalized())
	pose = holder.global_transform.affine_inverse()*best.pose
	contact = next_surface
	wrist_targets = next_targets
	valid = true

func _fit(frame: Basis, supports: PackedVector3Array, size: Vector3, shoulders: Array[Vector3], lengths: Array[float], preferred: Vector3) -> Dictionary:
	var surface: Array[Vector3] = [frame*(supports[0]*size),frame*(supports[1]*size)]
	var axis := (surface[0]-surface[1]).slide(Vector3.UP)
	if axis.length_squared()<0.0004:return {}
	axis=axis.normalized()
	var offsets: Array[Vector3] = [surface[0]+axis*PALM_OUT+Vector3.DOWN*PALM_DOWN,surface[1]-axis*PALM_OUT+Vector3.DOWN*PALM_DOWN]
	# Intersect two spheres for the CAT origin: S_i - body support_i, radius
	# actual shoulder-to-mitten length. Choose the point nearest authored cradle.
	var a := shoulders[0]-offsets[0]
	var b := shoulders[1]-offsets[1]
	var line := b-a
	var d := line.length()
	if d < 0.0001 or d >= lengths[0]+lengths[1] or d <= absf(lengths[0]-lengths[1]):return {}
	var n := line/d
	var along := (lengths[0]*lengths[0]-lengths[1]*lengths[1]+d*d)/(2.0*d)
	var centre := a+n*along
	var r := sqrt(maxf(0.0,lengths[0]*lengths[0]-along*along))
	var toward := (preferred-centre).slide(n)
	if toward.length_squared()<0.000001:toward=(-holder.global_basis.z).slide(n)
	if toward.length_squared()<0.000001:return {}
	var at := centre+toward.normalized()*r
	var local: Vector3 = holder.to_local(at)
	# Reject degenerate/out-of-front solutions rather than stretching limbs
	# or yanking a cat inside the hood. Original pose remains conservative fallback.
	if not at.is_finite() or local.z > -0.13 or local.y < 0.38 or local.y > 0.76 or absf(local.x)>0.26:return {}
	return {"pose":Transform3D(frame,at),"targets":PackedVector3Array([at+offsets[0],at+offsets[1]]),"surface":PackedVector3Array([at+surface[0],at+surface[1]])}

func _clearance(at: Transform3D, size: Vector3, landmarks: PackedVector3Array) -> float:
	var margin := 1.0
	for point in landmarks:
		var q: Vector3 = holder.to_local(at*(point*size))
		# Approximate front of the robe/chest and hood brow; finite clearance
		# of actual head/paw landmarks, not a full-mesh penetration proof.
		margin = minf(margin,minf(maxf(-q.z-0.115,absf(q.x)-0.23),1.10-q.y))
	return margin

## Read AFTER the final Skeleton3D update, at the exact visual transform placed
## on this frame. Not used by gameplay. Tests audit both rendered mittens
## and the two current skinned body surfaces, rather than a guessed hand midpoint.
func observe_final(cat: CatPresentation) -> void:
	if not valid or not is_instance_valid(cat):return
	var sk := get_skeleton()
	rendered_wrists = PackedVector3Array()
	for i in 2:
		var g := sk.global_transform*sk.get_bone_global_pose(_arms[i])
		rendered_wrists.append(g*_mittens[i])
	rendered_surface = PackedVector3Array()
	for point in _sampler.supports(cat):rendered_surface.append(cat.to_global(point))
	local_wrists = PackedVector3Array()
	local_surface = PackedVector3Array()
	for point in rendered_wrists:local_wrists.append(holder.to_local(point))
	for point in rendered_surface:local_surface.append(holder.to_local(point))
