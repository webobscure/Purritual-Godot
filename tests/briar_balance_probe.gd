extends "res://tests/boss_balance_probe.gd"
## Optional Regent diagnostic. The same six-pick builds, real input, player damage
## and clocks as the D15F diagnostic. No developer command, HP modification or
## relocation after measurement begins. In this subclass historical "paw"
## column names denote committed charges, not the Great One's paw swipe.
const PRESSURE_RANGE := 3.65
var dodge_sign := 1.0

func _fixture(seed: int, build: String, phase_fixture: int) -> bool:
	await _cleanup()
	RunState.requested_mode = RunState.Mode.RUN
	RunState.requested_seed = seed
	stage = MAIN.instantiate()
	stage.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(stage)
	p = stage.player
	p.auto_attack = false
	for i in 300:
		if stage.flow.state_name() == "HUNT": break
		await _ticks(1)
	if stage.flow.state_name() != "HUNT": return false
	stage.waves.active = false
	stage.spawner.set_enabled(false)
	stage.enemy_spawner.clear()
	for cat in get_tree().get_nodes_in_group("cats"): cat.queue_free()
	var picks: Dictionary = BUILDS[build]
	var taken := 0
	for id in picks:
		for i in int(picks[id]):
			if not RunState.upgrades.take(UpgradeRegistry.get_upgrade(id)): return false
			taken += 1
	if taken != 6: return false
	stage.flow.boss_roster_trial = true
	stage.flow.boss_trial_override = &"briar_regent"
	stage.flow.debug_force_summon()
	for i in 1000:
		if stage.flow.state_name() == "BOSS_FIGHT": break
		await _ticks(1)
	if stage.flow.state_name() != "BOSS_FIGHT": return false
	boss = stage.flow.boss
	if boss == null or not is_instance_valid(boss) or boss.boss_id() != &"briar_regent": return false
	p.global_position = boss.global_position + Vector3.BACK * PRESSURE_RANGE
	p.velocity = Vector3.ZERO
	p.model_root.rotation.y = 0.0
	if phase_fixture > 1:
		var fraction: float = Balance.BRIAR_PHASES[phase_fixture - 1]["hp_fraction"]
		boss.health.apply_damage(boss.health.hp - int(floor(boss.health.max_hp * fraction)))
	for i in 90:
		if Engine.time_scale >= 0.99: break
		await _ticks(1)
	return p.health.is_alive() and boss.health.is_alive() and p.control_enabled \
		and boss.phase_index == phase_fixture - 1 and stage.flow.state_name() == "BOSS_FIGHT"

func _physics_process(delta: float) -> void:
	if not measuring or not is_instance_valid(p) or not is_instance_valid(boss) or get_tree().paused:
		return
	sample["boss_id"] = "briar_regent"
	sample["attack_kind"] = "locked_charge"
	sample["game_s"] += delta
	sample["physics_ticks"] += 1
	if delta < 0.9 / Engine.physics_ticks_per_second: sample["slow_ticks"] += 1
	var offset := p.global_position - boss.global_position
	offset.y = 0.0
	var distance := offset.length()
	var melee_limit := Balance.boss_radius_for(boss) + RunState.value(RunState.ATTACK_RANGE)
	var magic_limit := Balance.boss_radius_for(boss) + Balance.RITUAL_CAST_REACH_M
	sample["mean_distance_sum_m_s"] += distance * delta
	sample["max_center_distance_m"] = maxf(sample["max_center_distance_m"], distance)
	if p.auto_target() == boss: sample["melee_eligible_s"] += delta
	if distance > melee_limit and distance <= Balance.BRIAR_CHASE_AT:
		sample["melee_standoff_band_s"] += delta
	if distance <= magic_limit: sample["magic_range_s"] += delta
	var bs: String = boss.current_state_name()
	var hist: Dictionary = sample["boss_state_game_s"]
	hist[bs] = float(hist.get(bs, 0.0)) + delta
	var lane_open := bs == "charge_active"
	if lane_open and not previous_paw_open: sample["paw_release_game_s"].append(sample["game_s"])
	previous_paw_open = lane_open
	var radial: Vector3 = offset / distance if distance > 0.001 else Vector3.BACK
	var away: bool = policy == "guarded" and fmod(sample["game_s"], GUARD_CYCLE_S) >= GUARD_NEAR_S
	var desired: float = GUARDED_CENTER_M if away else PRESSURE_RANGE
	if away: sample["guard_away_requested_s"] += delta
	var error: float = desired - distance
	var move := Vector3.ZERO
	if absf(error) > RADIAL_DEAD_ZONE_M:
		move = radial * clampf(error / 0.45, -1.0, 1.0)
	# Respond only to the actual, committed floor mark. Pick a side once at
	# wind-up and hold the safe line until the telegraph itself disappears.
	if policy in ["guarded", "reactive"] and boss._tell.visible:
		var side := Vector3(-boss._charge_dir.z, 0.0, boss._charge_dir.x)
		var signed_distance: float = (p.global_position - boss._attack_origin).dot(side)
		var stand_off: float = Balance.BRIAR_LANE_RADIUS + Balance.player_radius() + 0.32
		var lateral_error := stand_off - dodge_sign * signed_distance
		move = side * dodge_sign * clampf(lateral_error / 0.35, 0.0, 1.0)
		sample["guard_sidesteps_s"] += delta
		sample["lane_evade_requested_s"] = float(sample.get("lane_evade_requested_s", 0.0)) + delta
	_motion(move)
	if enable_cast and distance <= magic_limit and p.ritual_cast.is_available():
		if p.try_ritual_cast(-radial): sample["casts_accepted"] += 1

func _boss_state_changed(new_state: String) -> void:
	if measuring and new_state == "charge_windup":
		var side := Vector3(-boss._charge_dir.z, 0.0, boss._charge_dir.x)
		var signed_distance: float = (p.global_position - boss._attack_origin).dot(side)
		dodge_sign = signf(signed_distance) if absf(signed_distance) > 0.02 else 1.0
		sample["paw_starts_game_s"].append(sample["game_s"])
