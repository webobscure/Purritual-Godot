class_name FeralHitView
extends FeralReadabilityView
## Isolated Hit experiment. Incoming gait under a local upper-body recoil layer.
const HIT_BODY := ["Spine", "Chest", "Neck", "Head", "Jaw", "Scapula_L", "Scapula_R"]
var entry_blend := .08
var recovery_blend := .24
var polished := true
var hit_clip: Animation
var hit_gait: StringName = &"idle"
var hit_phase := 0.0
var resume_phase := 0.0
var catch_limb := ""
var hit_entry_speed := 0.0
var _hit_tracks: Array[Dictionary] = []
var _steps: Dictionary = {}
var _recover_poses: Array[Transform3D] = []
var _recover_age := 10.0
var _in_recovery := false
var _gait_clock := 0.0

func _ready() -> void:
	super._ready()
	var source: Node3D = load("res://assets/models/feral_hit/export/feral_hit_ash.glb").instantiate()
	var source_player := source.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	hit_clip = source_player.get_animation(&"hit").duplicate(true)
	for track in hit_clip.get_track_count():
		var path := hit_clip.track_get_path(track)
		if path.get_subname_count() == 0: continue
		var name_in_rig := String(path.get_subname(0))
		if name_in_rig not in HIT_BODY: continue
		_hit_tracks.append({"track":track,"bone":skeleton.find_bone(name_in_rig),"type":hit_clip.track_get_type(track)})
	source.free()

func request_state(next: StringName, blend := .22) -> void:
	if not polished:
		super.request_state(next, blend)
		return
	if state == &"death" or state == next: return
	if next == &"hit":
		hit_gait = state if state in [&"walk", &"run"] else &"idle"
		hit_phase = player.current_animation_position / player.get_animation(hit_gait).length
		_gait_clock = player.current_animation_position
		hit_entry_speed = speed
		state = &"hit"
		age = 0
		_in_recovery = false
		_steps.clear()
		catch_limb = ""
		var earliest := 10.0
		for prefix in FEET:
			if _locks.has(prefix): continue
			var foot := foot_world(prefix)
			var landing := .14 if prefix.begins_with("F") else .22
			if prefix == "FR": landing += .045
			var hip := skeleton.global_transform * skeleton.get_bone_global_pose(_bones[prefix][0]).origin
			var goal := hip - basis.z * (hit_entry_speed * .035 + (.035 if prefix.begins_with("F") else -.025))
			goal.y = _ground(goal) + .025
			_steps[prefix] = {"start":foot,"goal":goal,"age":0.0,"duration":landing,"plant":true}
			if prefix.begins_with("F") and landing < earliest:
				earliest = landing
				catch_limb = prefix
		if catch_limb.is_empty():
			catch_limb = "FL" if _locks.has("FL") else "FR"
		return
	if state == &"hit" and next in [&"walk", &"run", &"idle"]:
		_recover_poses.clear()
		for bone in skeleton.get_bone_count(): _recover_poses.append(skeleton.get_bone_pose(bone))
		resume_phase = _compatible_phase(next)
		state = next
		age = 0
		_speed_from = speed
		_blend_age = 0
		_blend_duration = recovery_blend
		_recover_age = 0
		_in_recovery = true
		_gait_clock = resume_phase * player.get_animation(next).length
		player.play(next, 0)
		player.seek(_gait_clock, false)
		for bone in skeleton.get_bone_count(): skeleton.set_bone_pose(bone,_recover_poses[bone])
		return
	_in_recovery = false
	_steps.clear()
	super.request_state(next, blend)

func _phase_stance(clip: StringName, phase: float, prefix: String) -> bool:
	if clip == &"idle": return true
	var offsets := {"HL":0.0,"FL":.25,"HR":.51,"FR":.77} if clip == &"walk" else {"HL":0.0,"HR":.12,"FL":.47,"FR":.59}
	return fposmod(phase + float(offsets[prefix]),1) < (.76 if clip == &"walk" else .43)

func _compatible_phase(clip: StringName) -> float:
	if clip == &"idle": return 0
	var best := fposmod(_gait_clock / player.get_animation(hit_gait).length,1)
	var preferred := best
	var score_best := INF
	player.play(clip, 0)
	for sample in 96:
		var phase := float(sample) / 96
		skeleton.reset_bone_poses()
		player.seek(phase * player.get_animation(clip).length, true)
		var distance := minf(absf(phase-preferred),1-absf(phase-preferred))
		if distance > .18: continue
		var score := distance * .003
		for prefix in FEET:
			if not _locks.has(prefix): continue
			var foot := foot_world(prefix)
			var target: Vector3 = _locks[prefix]
			score += Vector2(foot.x-target.x,foot.z-target.z).length_squared()
			if not _phase_stance(clip,phase,prefix): score += .012
		if score < score_best:
			score_best = score
			best = phase
	return best

func _recoil(at: float, weight: float) -> void:
	for item in _hit_tracks:
		var track: int = item.track
		var bone: int = item.bone
		if item.type == Animation.TYPE_POSITION_3D:
			var offset := hit_clip.position_track_interpolate(track, at) - hit_clip.position_track_interpolate(track, 0)
			skeleton.set_bone_pose_position(bone, skeleton.get_bone_pose_position(bone) + offset * weight)
		elif item.type == Animation.TYPE_ROTATION_3D:
			var neutral := hit_clip.rotation_track_interpolate(track, 0)
			var delta := neutral.inverse() * hit_clip.rotation_track_interpolate(track, at)
			skeleton.set_bone_pose_rotation(bone, skeleton.get_bone_pose_rotation(bone) * Quaternion.IDENTITY.slerp(delta,weight))

func _step(prefix: String, delta: float) -> bool:
	if not _steps.has(prefix): return false
	var step: Dictionary = _steps[prefix]
	step.age = float(step.age) + delta
	var u := clampf(float(step.age) / float(step.duration),0,1)
	var point: Vector3
	if step.get("dynamic",false):
		point = foot_world(prefix) + (step.offset as Vector3) * (1-smoothstep(0,1,u))
		point.y += .035 * sin(PI*u)
		point.y = maxf(point.y,_ground(point)+.025)
	else:
		point = (step.start as Vector3).lerp(step.goal, smoothstep(0,1,u))
		point.y += .035 * sin(PI*u)
	_solve_leg(prefix,point)
	if u >= 1:
		if step.plant: _locks[prefix] = step.goal
		_steps.erase(prefix)
	return true

func _reach_margin(prefix: String, target: Vector3) -> float:
	var ids: Array = _bones[prefix]
	var ankle := skeleton.global_transform.affine_inverse()*target + skeleton.get_bone_global_pose(ids[2]).origin-skeleton.get_bone_global_pose(ids[3]).origin
	var lengths: Vector2 = _lengths[prefix]
	return lengths.x+lengths.y-ankle.distance_to(skeleton.get_bone_global_pose(ids[0]).origin)

func _landing_goal(prefix: String) -> Vector3:
	var hip := skeleton.global_transform*skeleton.get_bone_global_pose(_bones[prefix][0]).origin
	var goal := hip - basis.z * (.045 if prefix.begins_with("F") else -.02)
	goal.y = _ground(goal)+.025
	return goal

func _contacts(delta: float, hit := false) -> void:
	for prefix in FEET:
		if _step(prefix,delta): continue
		var foot := foot_world(prefix)
		var support := (age > .20 or _phase_stance(hit_gait,player.current_animation_position/player.get_animation(hit_gait).length,prefix)) if hit else _phase_stance(state,player.current_animation_position/player.get_animation(state).length,prefix)
		if _locks.has(prefix) and _reach_margin(prefix,_locks[prefix]) < .055:
			var from: Vector3 = _locks[prefix]
			_locks.erase(prefix)
			_steps[prefix] = {"start":from,"goal":_landing_goal(prefix),"age":0.0,"duration":.12,"plant":true}
			_step(prefix,0)
			continue
		if _locks.has(prefix) and not support:
			var from: Vector3 = _locks[prefix]
			_locks.erase(prefix)
			if hit:
				_steps[prefix] = {"start":from,"goal":_landing_goal(prefix),"age":0.0,"duration":.14,"plant":true}
			else:
				_steps[prefix] = {"offset":from-foot,"dynamic":true,"age":0.0,"duration":.12,"plant":false}
			_step(prefix,0)
			continue
		if _locks.has(prefix): _solve_leg(prefix,_locks[prefix])
		elif support:
			var goal := Vector3(foot.x,_ground(foot)+.025,foot.z)
			if foot.y < goal.y + .007 and _reach_margin(prefix,goal) > .001:
				_locks[prefix] = goal
				_solve_leg(prefix,goal)
			else:
				_steps[prefix] = {"start":foot,"goal":_landing_goal(prefix),"age":0.0,"duration":.09,"plant":true}
		elif foot.y < _ground(foot)+.024:
			foot.y = _ground(foot)+.024
			_solve_leg(prefix,foot)

func advance(delta: float) -> void:
	if not polished or (state != &"hit" and not _in_recovery):
		super.advance(delta)
		return
	if frozen: return
	age += delta
	skeleton.reset_bone_poses()
	if state == &"hit":
		speed = hit_entry_speed * (1-smoothstep(0,.16,age))
		if move_actor: position += -basis.z * speed * delta
		_gait_clock += delta * speed / maxf(hit_entry_speed,.001)
		player.seek(fposmod(_gait_clock,player.get_animation(hit_gait).length),true)
		_recoil(minf(age,.6),smoothstep(0,entry_blend,age) if entry_blend > 0 else 1)
		if contact_ik: _contacts(delta,true)
		if automatic_recovery and age >= .6: request_state(hit_gait)
	else:
		_recover_age += delta
		var weight := smoothstep(0,recovery_blend,_recover_age)
		speed = lerpf(_speed_from,float(SPEED.get(state,0)),weight)
		if move_actor: position += -basis.z * speed * delta
		_gait_clock += delta * speed / maxf(float(SPEED.get(state,.001)),.001)
		player.seek(fposmod(_gait_clock,player.get_animation(state).length),true)
		for bone in skeleton.get_bone_count():
			skeleton.set_bone_pose(bone,_recover_poses[bone].interpolate_with(skeleton.get_bone_pose(bone),weight))
		if contact_ik: _contacts(delta)
		# Continue the phase clock and support bridges after the body blend completes.
