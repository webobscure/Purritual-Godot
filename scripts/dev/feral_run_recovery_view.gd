class_name FeralRunRecoveryView
extends FeralHitView
## Development-only recovery experiment. Original clips and Hit controller are controls.
var phase_search := true
var paw_holds := true
var corrected := true

func _compatible_phase(clip: StringName) -> float:
	if phase_search: return super._compatible_phase(clip)
	return fposmod(_gait_clock / player.get_animation(hit_gait).length, 1.0)

func _contacts(delta: float, hit := false) -> void:
	if hit or paw_holds:
		super._contacts(delta, hit)
		return
	_locks.clear()
	_steps.clear()
	for prefix in FEET:
		var foot := foot_world(prefix)
		if foot.y < _ground(foot) + .024:
			foot.y = _ground(foot) + .024
			_solve_leg(prefix, foot)

var _launch := false
var _launch_age := 0.0
var _launch_body: Array[Transform3D] = []
var _bridges: Dictionary = {}
var _released: Dictionary = {}
var _paw_bases: Dictionary = {}
var launch_phase := 0.0
var run_cycles := 0.0

func request_state(next: StringName, blend := .22) -> void:
	if not corrected or state != &"hit" or next != &"run":
		_launch = false
		super.request_state(next, blend)
		return
	# A stopped animal needs a gathering stride before the hind feet can propel it.
	# Select a fore-support/hind-swing pose, matching BOTH fore paws, not stale locks.
	var feet: Dictionary = {}
	_launch_body.clear()
	for bone in skeleton.get_bone_count(): _launch_body.append(skeleton.get_bone_pose(bone))
	_paw_bases.clear()
	for prefix in FEET:
		feet[prefix] = foot_world(prefix)
		_paw_bases[prefix] = skeleton.get_bone_global_pose(_bones[prefix][3]).basis
	launch_phase = _gather_phase(feet)
	resume_phase = launch_phase
	state = &"run"
	age = 0.0
	_launch_age = 0.0
	_launch = true
	_in_recovery = false
	_steps.clear()
	_bridges.clear()
	_released.clear()
	_gait_clock = launch_phase * player.get_animation(&"run").length
	player.play(&"run", 0)
	skeleton.reset_bone_poses()
	player.seek(_gait_clock, true)
	for prefix in FEET:
		if not _phase_stance(&"run", launch_phase, prefix) or not _locks.has(prefix):
			_locks.erase(prefix)
			_bridge(prefix, feet[prefix], .18 if prefix.begins_with("H") else .10)
			_bridges[prefix]["landing"] = prefix.begins_with("F")
	for bone in skeleton.get_bone_count(): skeleton.set_bone_pose(bone, _launch_body[bone])

func _gather_phase(feet: Dictionary) -> float:
	var best := .75
	var score_best := INF
	player.play(&"run", 0)
	# All candidates share one complete source pose: torso, shoulders, hips and legs.
	for sample in range(64, 80):
		var phase := float(sample) / 96.0
		if not _phase_stance(&"run",phase,"FL") or not _phase_stance(&"run",phase,"FR"): continue
		skeleton.reset_bone_poses()
		player.seek(phase * player.get_animation(&"run").length, true)
		var score := 0.0
		for prefix in FEET:
			var difference: Vector3 = foot_world(prefix) - (feet[prefix] as Vector3)
			score += Vector2(difference.x,difference.z).length_squared() * (4.0 if prefix.begins_with("F") else .2)
		if score < score_best:
			score_best = score
			best = phase
	return best

func _bridge(prefix: String, from: Vector3, duration: float) -> void:
	_bridges[prefix] = {"from":from,"age":0.0,"duration":duration,"basis":_paw_bases.get(prefix,skeleton.get_bone_global_pose(_bones[prefix][3]).basis)}
	_paw_bases.erase(prefix)

func _launch_contacts(delta: float) -> void:
	var phase := player.current_animation_position / player.get_animation(&"run").length
	for prefix in FEET:
		var support := _phase_stance(&"run", phase, prefix)
		var foot := foot_world(prefix)
		# Phase release precedes every reach/placement decision. Never replant a swing.
		if not support:
			_released.erase(prefix)
			if _locks.has(prefix):
				var from: Vector3 = _locks[prefix]
				_locks.erase(prefix)
				_bridge(prefix, from, .065)
		if _locks.has(prefix) and _reach_margin(prefix,_locks[prefix]) < .002:
			var from: Vector3 = _locks[prefix]
			_locks.erase(prefix)
			_released[prefix] = true
			_bridge(prefix, from, .065)
		if _bridges.has(prefix):
			var step: Dictionary = _bridges[prefix]
			step.age = float(step.age) + delta
			var u := clampf(float(step.age)/float(step.duration),0,1)
			if support and step.get("landing",false): foot.y = _ground(foot)+.025
			var target := (step.from as Vector3).lerp(foot,smoothstep(0,1,u))
			target.y = maxf(target.y + .018*sin(PI*u), _ground(target)+.025)
			var paw: int = _bones[prefix][3]
			var pose := skeleton.get_bone_global_pose(paw)
			var from: Basis = step.basis
			pose.basis = Basis(from.get_rotation_quaternion().slerp(pose.basis.get_rotation_quaternion(),smoothstep(0,1,u)))
			skeleton.set_bone_global_pose(paw,pose)
			_solve_leg(prefix,target)
			if u >= 1: _bridges.erase(prefix)
			continue
		if not _locks.has(prefix) and support and not _released.has(prefix) and foot.y <= _ground(foot)+.032:
			var target := Vector3(foot.x,_ground(foot)+.025,foot.z)
			if _reach_margin(prefix,target) > .002:
				_locks[prefix] = target
				_paw_bases[prefix] = skeleton.get_bone_global_pose(_bones[prefix][3]).basis
		if _locks.has(prefix):
			var paw: int = _bones[prefix][3]
			var pose := skeleton.get_bone_global_pose(paw)
			pose.basis = _paw_bases[prefix]
			skeleton.set_bone_global_pose(paw,pose)
			_solve_leg(prefix,_locks[prefix])
		elif foot.y < _ground(foot)+.024:
			foot.y = _ground(foot)+.024
			_solve_leg(prefix,foot)

func advance(delta: float) -> void:
	if not _launch:
		super.advance(delta)
		return
	if frozen: return
	age += delta
	_launch_age += delta
	var acceleration := smoothstep(0,.38,_launch_age)
	speed = float(SPEED[&"run"]) * acceleration
	if move_actor: position += -basis.z * speed * delta
	# The gather can advance while travel is slow. Hind landing precedes full speed.
	var clock_rate := lerpf(.55,1.0,acceleration)
	_gait_clock += delta * clock_rate
	run_cycles = (_gait_clock / player.get_animation(&"run").length) - launch_phase
	skeleton.reset_bone_poses()
	player.seek(fposmod(_gait_clock,player.get_animation(&"run").length),true)
	# Only the small torso discontinuity settles; legs always come from this phase.
	var body_weight := smoothstep(0,.12,_launch_age)
	for name_in_rig in ["Root","Pelvis","Spine","Chest","Neck","Head","Jaw","Scapula_L","Scapula_R"]:
		var bone := skeleton.find_bone(name_in_rig)
		if bone >= 0: skeleton.set_bone_pose(bone,_launch_body[bone].interpolate_with(skeleton.get_bone_pose(bone),body_weight))
	if contact_ik: _launch_contacts(delta)
	if _launch_age >= .55 and _bridges.is_empty():
		# Hand back to the unchanged original Run sampler/contact policy after one step.
		_launch = false
		_speed_from = float(SPEED[&"run"])
		_blend_age = 1.0
		_blend_duration = 0.0
