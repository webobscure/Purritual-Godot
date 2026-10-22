extends "res://scripts/dev/feral_hit_impulse_view.gd"
## D13-C only: read physical travel; never translate an actor or alter gameplay timing.
var measured_speed := 0.0
var sample_us := 0
var hit_events := 0
var overlay_age := 10.0
var attack_time := -1.0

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

func sample_motion(delta: float, displacement: Vector3, wanted: StringName, strike_sample := -1.0) -> void:
	var start := Time.get_ticks_usec()
	_clear_impulse()
	measured_speed = Vector2(displacement.x, displacement.z).length() / maxf(delta, .000001)
	var travel := Vector2(displacement.x, displacement.z).length()
	if state == &"death":
		age += delta
		skeleton.reset_bone_poses()
		player.advance(delta)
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
	for prefix in FEET:
		if _locks.has(prefix) and _reach_margin(prefix, _locks[prefix]) <= .002:
			_locks.erase(prefix)
		if _steps.has(prefix) and not _steps[prefix].get("dynamic", false):
			if _reach_margin(prefix, _steps[prefix].goal) <= .002: _steps.erase(prefix)
	if hit: _contacts(delta, true)
	else: _place_feet()
