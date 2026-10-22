extends "res://scripts/dev/feral_run_recovery_view.gd"
## Presentation-only upper-body impulse over the preserved recovery candidate.
## Remove the layer before simulation/state changes; contacts never consume it.
var impulse_enabled := true
var _underlay: Dictionary = {}

static func impulse_at(at: float) -> float:
	var primary := smoothstep(0.0, .08, at) * (1.0 - smoothstep(.08, .19, at))
	var settling := .16 * smoothstep(.19, .28, at) * (1.0 - smoothstep(.28, .44, at))
	return primary - settling

func _clear_impulse() -> void:
	for bone: int in _underlay:
		skeleton.set_bone_pose(bone, _underlay[bone])
	_underlay.clear()

func request_state(next: StringName, blend := .22) -> void:
	_clear_impulse()
	super.request_state(next, blend)

func advance(delta: float) -> void:
	if frozen: return
	_clear_impulse()
	super.advance(delta)
	if impulse_enabled and state == &"hit" and age < .44:
		_apply_impulse(impulse_at(age))

func _apply_impulse(pulse: float) -> void:
	if is_zero_approx(pulse): return
	var original: Array[Transform3D] = []
	for bone in skeleton.get_bone_count():
		original.append(skeleton.get_bone_global_pose(bone))
	# Keep the chest/pelvis and all leg transforms on their baseline solution.
	# Scapular roll changes the shoulder mass around its insertion axis; the
	# upper arm counter-rotates without moving either end of the shoulder bone.
	for side in ["L", "R"]:
		var scapula := skeleton.find_bone("Scapula_" + side)
		var upper_arm: int = _bones["F" + side][0]
		_underlay[scapula] = skeleton.get_bone_pose(scapula)
		_underlay[upper_arm] = skeleton.get_bone_pose(upper_arm)
		var pose := original[scapula]
		var axis := (original[upper_arm].origin - pose.origin).normalized()
		pose.basis = Basis(axis, (.20 if side == "L" else -.20) * pulse) * pose.basis
		skeleton.set_bone_global_pose(scapula, pose)
		skeleton.set_bone_global_pose(upper_arm, original[upper_arm])
	# Fold the long head/neck sideways and slightly down, changing the external
	# silhouette rather than hiding the impulse in small internal rotations.
	var neck := skeleton.find_bone("Neck")
	var head := skeleton.find_bone("Head")
	var jaw := skeleton.find_bone("Jaw")
	for bone in [neck, head, jaw]: _underlay[bone] = skeleton.get_bone_pose(bone)
	var pivot := original[neck].origin
	var forward := (original[head].origin - pivot).normalized()
	var right := forward.cross(Vector3.UP).normalized()
	var turn := Basis(Vector3.UP, -.42 * pulse) * Basis(right, -.18 * pulse)
	for bone in [neck, head, jaw]:
		var pose := original[bone]
		pose.origin = pivot + turn * (pose.origin - pivot)
		pose.basis = turn * pose.basis
		skeleton.set_bone_global_pose(bone, pose)
	# A small counter-turn prevents a dramatic head toss and preserves neck
	# attachment; the jaw remains rigidly carried by the head.
	var head_pivot := skeleton.get_bone_global_pose(head).origin
	var counter := Basis(Vector3.UP, .12 * pulse)
	for bone in [head, jaw]:
		var pose := skeleton.get_bone_global_pose(bone)
		pose.origin = head_pivot + counter * (pose.origin - head_pivot)
		pose.basis = counter * pose.basis
		skeleton.set_bone_global_pose(bone, pose)
