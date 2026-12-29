extends "res://scripts/dev/feral_hit_impulse_view.gd"
## D13-C only: read physical travel; never translate an actor or alter gameplay timing.
var measured_speed := 0.0
var sample_us := 0
var hit_events := 0
var overlay_age := 10.0
var attack_time := -1.0
## D13-C2: a released world support blends to its new place over this time instead of
## teleporting there in one tick (the approved B already does this inside Hit/_contacts).
const BRIDGE_S := .12
## D13-C2: death starts from the last solved pose (contacts included), not the raw clip.
const DEATH_FROM_S := .15
var _death_from: Array[Transform3D] = []
## Where each paw was last shown (world), so a support handed over mid-way starts from there.
var _last_paw: Dictionary = {}
## Paws whose support was handed over by a state change; bridged once the new pose is solved.
var _pending_bridge: Dictionary = {}

func _ready() -> void:
	move_actor = false
	automatic_recovery = false
	super._ready()

func hit_event() -> void:
	if state == &"death": return
	hit_events += 1
	# Closely spaced hits are coalesced while the approved envelope is active.
	# Never queue a delayed impact or reset the gait/support pose.
	if state == &"hit" or overlay_age < .6:
		return
	_clear_impulse()
	if state == &"attack":
		overlay_age = 0.0
	else:
		request_state(&"hit")

func request_state(next: StringName, blend := .22) -> void:
	# A state change must not cancel a support bridge mid-way (it would teleport the paw
	# after all); Hit installs its own steps and keeps them.
	var moving := {}
	if next != &"hit":
		for prefix in _steps: moving[prefix] = true
	super.request_state(next, blend)
	# Any paw that was mid-step or mid-bridge continues from where it is shown, once the
	# new state's pose has been solved (see _safe_contacts).
	for prefix in moving:
		if not _steps.has(prefix): _pending_bridge[prefix] = true

## Death from the pose on screen: the solved contacts and the hit/attack layers it had.
func begin_death() -> void:
	_clear_impulse()
	_death_from.clear()
	for bone in skeleton.get_bone_count(): _death_from.append(skeleton.get_bone_pose(bone))
	request_state(&"death", .10)

func sample_motion(delta: float, displacement: Vector3, wanted: StringName, strike_sample := -1.0) -> void:
	var start := Time.get_ticks_usec()
	_clear_impulse()
	measured_speed = Vector2(displacement.x, displacement.z).length() / maxf(delta, .000001)
	var travel := Vector2(displacement.x, displacement.z).length()
	if state == &"death":
		age += delta
		skeleton.reset_bone_poses()
		player.advance(delta)
		if age < DEATH_FROM_S and _death_from.size() == skeleton.get_bone_count():
			var w := smoothstep(0, DEATH_FROM_S, age)
			for bone in skeleton.get_bone_count():
				skeleton.set_bone_pose(bone, _death_from[bone].interpolate_with(skeleton.get_bone_pose(bone), w))
	elif strike_sample >= 0.0:
		# Authoritative WINDUP/RECOVER decides the attack sample, never the inverse.
		if state == &"hit": overlay_age = age
		if state != &"attack": request_state(&"attack", .06)
		attack_time = strike_sample
		age = strike_sample
		skeleton.reset_bone_poses()
		player.seek(strike_sample, true)
		_advance_overlay(delta)
		_safe_contacts(delta, false)
	elif state == &"hit":
		age += delta
		speed = measured_speed
		_gait_clock += travel / maxf(float(SPEED.get(hit_gait, 0)), .001) if hit_gait != &"idle" else delta
		skeleton.reset_bone_poses()
		player.seek(fposmod(_gait_clock, player.get_animation(hit_gait).length), true)
		_recoil(minf(age, .6), smoothstep(0, entry_blend, age))
		_safe_contacts(delta, true)
		if age < .44: _apply_impulse(impulse_at(age))
		if age >= .6:
			_clear_impulse()
			request_state(wanted)
	elif _launch and wanted == &"run":
		age += delta
		_launch_age += delta
		speed = measured_speed
		_gait_clock += travel / float(SPEED[&"run"])
		run_cycles = _gait_clock / player.get_animation(&"run").length - launch_phase
		skeleton.reset_bone_poses()
		player.seek(fposmod(_gait_clock, player.get_animation(&"run").length), true)
		for named in ["Root", "Pelvis", "Spine", "Chest", "Neck", "Head", "Jaw", "Scapula_L", "Scapula_R"]:
			var bone := skeleton.find_bone(named)
			skeleton.set_bone_pose(bone, _launch_body[bone].interpolate_with(skeleton.get_bone_pose(bone), smoothstep(0, .12, _launch_age)))
		_advance_overlay(delta)
		_launch_contacts(delta)
		if _launch_age >= .55 and _bridges.is_empty(): _launch = false
	else:
		if state != wanted: request_state(wanted, .12)
		age += delta
		speed = measured_speed
		var rate := measured_speed / float(SPEED[state]) if state in [&"walk", &"run"] else 1.0
		skeleton.reset_bone_poses()
		player.advance(delta * rate)
		_gait_clock = player.current_animation_position
		_advance_overlay(delta)
		_safe_contacts(delta, false)
	if overlay_age < .44 and state not in [&"death", &"hit"]:
		_apply_impulse(impulse_at(overlay_age))
	if state != &"death":
		for prefix in FEET: _last_paw[prefix] = foot_world(prefix)
	sample_us = Time.get_ticks_usec() - start

func _advance_overlay(delta: float) -> void:
	# The original recoil changes shoulder attachments. Solve world supports AFTER it;
	# only approved B's leg-preserving upper layer belongs after contact solving.
	if overlay_age < .6:
		overlay_age += delta
		_recoil(minf(overlay_age,.6), smoothstep(0,entry_blend,overlay_age))

func _safe_contacts(delta: float, hit: bool) -> void:
	# Real collision/knockback can exceed the studio's small travel. Release unreachable
	# world supports before solving. No body relocation or stretched bone is permitted.
	var held := _locks.duplicate()
	var dropped := {}
	for prefix in FEET:
		if _locks.has(prefix) and _reach_margin(prefix, _locks[prefix]) <= .002:
			_locks.erase(prefix)
		if _steps.has(prefix) and not _steps[prefix].get("dynamic", false):
			if _reach_margin(prefix, _steps[prefix].goal) <= .002:
				_steps.erase(prefix)
				dropped[prefix] = true
	# D13-C2: a paw whose support is let go (out of reach, or its stance ended) travels
	# from that support to its new place over BRIDGE_S, lifted a little, instead of
	# appearing there on the next frame.
	if hit:
		for prefix in held:
			if not _locks.has(prefix) and not _steps.has(prefix): _bridge_from(prefix, held[prefix])
		_contacts(delta, true)
		for prefix in FEET:
			if not _last_paw.has(prefix): continue
			var shown: Vector3 = _last_paw[prefix]
			if _steps.has(prefix) and not _steps[prefix].get("dynamic", false) and float(_steps[prefix].age) <= delta + .00001:
				# B's step just began at the raw clip pose: begin it where the paw is shown.
				if shown.distance_to(_steps[prefix].start) > .02:
					_steps[prefix].start = shown
					_solve_leg(prefix, shown)
			elif (dropped.has(prefix) or _pending_bridge.has(prefix)) and not _steps.has(prefix):
				# Its step's goal ran out of reach mid-way: carry on from where it was.
				_bridge_from(prefix, shown)
				if _steps.has(prefix):
					_hold_until_arrival(prefix)
					_step(prefix, 0.0)
		_pending_bridge.clear()
		return
	_place_feet()
	for prefix in FEET:
		var changed: bool = held.has(prefix) and (not _locks.has(prefix) or _locks[prefix] != held[prefix])
		if changed or _pending_bridge.has(prefix):
			# Restart from where the paw is SHOWN (an active bridge's base may just have
			# jumped with its support); with no history, from the support it left.
			var from: Vector3 = _last_paw.get(prefix, held.get(prefix, foot_world(prefix)))
			_steps.erase(prefix)
			_bridge_from(prefix, from)
			if _steps.has(prefix):
				_hold_until_arrival(prefix)
				_step(prefix, 0.0)
			continue
		if _steps.has(prefix) and _steps[prefix].get("dynamic", false):
			_hold_until_arrival(prefix)
			_step(prefix, delta)
	_pending_bridge.clear()

## A paw on its way is not planted. D13-C3: nor does the bridge plant on arrival — the
## support it left (C2 kept it as the step's goal) is behind a body that has moved on, so
## planting there pulled the paw back 0.43-0.47 m on the next tick (four cases in the C2
## reel, all in Hit). On arrival the paw is where it is shown; the ordinary contact pass
## sets a new support there if it bears weight.
var stale_goal_fix := true

func _hold_until_arrival(prefix: String) -> void:
	var step: Dictionary = _steps[prefix]
	if _locks.has(prefix):
		step["goal"] = _locks[prefix]
		_locks.erase(prefix)
	if stale_goal_fix:
		step.erase("goal")
		step["plant"] = false
	else:
		step["plant"] = step.has("goal") and _stance(prefix)

## D13-C2: a target out of the leg's reach used to leave the paw unsolved for that tick
## (its raw clip pose: a one-frame jump), then solved again the next. Aim the straight leg
## at the nearest reachable point instead; the support itself is still released by
## _safe_contacts and bridged, never stretched.
func _solve_leg(prefix: String, world_target: Vector3) -> void:
	# Reach checks and the base solve read the same unmodified bones. Snapshot only
	# for this call. Preserve subtraction order, thresholds and bisection exactly.
	var ids: Array = _bones[prefix]
	var poses: Array[Transform3D] = []
	for id in ids: poses.append(skeleton.get_bone_global_pose(id))
	var world_from_skeleton := skeleton.global_transform
	var to_skeleton := world_from_skeleton.affine_inverse()
	var lengths: Vector2 = _lengths[prefix]
	var reach := lengths.x + lengths.y
	var hip_at := poses[0].origin
	var ankle_at := poses[2].origin
	var paw_at := poses[3].origin
	var ankle := to_skeleton * world_target + ankle_at - paw_at
	if reach - ankle.distance_to(hip_at) >= .0005:
		_solve_leg_sampled(prefix, world_target, ids, poses, to_skeleton)
		return
	var hip := world_from_skeleton * hip_at
	var lo := 0.0
	var hi := 1.0
	for i in 10:
		var mid := (lo + hi) * .5
		ankle = to_skeleton * hip.lerp(world_target, mid) + ankle_at - paw_at
		if reach - ankle.distance_to(hip_at) >= .001: lo = mid
		else: hi = mid
	# The support is out of reach: it is no longer one. Let it go; the paw is bridged on.
	if _locks.has(prefix) and _locks[prefix].is_equal_approx(world_target):
		_locks.erase(prefix)
		_pending_bridge[prefix] = true
	_solve_leg_sampled(prefix, hip.lerp(world_target, lo), ids, poses, to_skeleton)

func _bridge_from(prefix: String, from: Vector3) -> void:
	var offset := from - foot_world(prefix)
	if offset.length() < .02: return
	_steps[prefix] = {"offset": offset, "dynamic": true, "age": 0.0, "duration": BRIDGE_S, "plant": false}
