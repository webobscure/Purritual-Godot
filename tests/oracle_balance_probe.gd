extends "res://tests/boss_balance_probe.gd"
## Optional trial diagnostic, not part of the ordinary regression runner.
## Reuses D15F's six-pick builds, real Health accounting and game/sim/wall
## clocks. The reactive policy observes real fixed seal tells and requests
## ordinary radial movement. Legacy "paw_*" metrics in BENCHMARK_ROW mean
## Oracle pulse starts/releases here; explicit boss_id/attack_kind mark that.
const TRIAL_SCENE := preload("res://scenes/dev/boss_roster_trial.tscn")
const ORACLE_PRESSURE_RANGE := 3.45

func _fixture(seed: int, build: String, phase_fixture: int) -> bool:
	await _cleanup()
	RunState.requested_mode = RunState.Mode.RUN
	RunState.requested_seed = seed
	stage = TRIAL_SCENE.instantiate()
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
	stage.flow.boss_trial_override = &"veiled_oracle"
	stage.flow.debug_force_summon()
	for i in 1000:
		if stage.flow.state_name() == "BOSS_FIGHT": break
		await _ticks(1)
	if stage.flow.state_name() != "BOSS_FIGHT": return false
	boss = stage.flow.boss
	if boss == null or not is_instance_valid(boss) or boss.boss_id() != &"veiled_oracle": return false
	p.global_position = boss.global_position + Vector3.BACK * ORACLE_PRESSURE_RANGE
	p.velocity = Vector3.ZERO
	p.model_root.rotation.y = 0.0
	if phase_fixture > 1:
		var fraction: float = Balance.ORACLE_PHASES[phase_fixture - 1]["hp_fraction"]
		boss.health.apply_damage(boss.health.hp - int(floor(boss.health.max_hp * fraction)))
	for i in 90:
		if Engine.time_scale >= 0.99: break
		await _ticks(1)
	return p.health.is_alive() and boss.health.is_alive() and p.control_enabled \
		and boss.phase_index == phase_fixture - 1 and stage.flow.state_name() == "BOSS_FIGHT"

func _physics_process(delta: float) -> void:
	if not measuring or not is_instance_valid(p) or not is_instance_valid(boss) or get_tree().paused:
		return
	sample["boss_id"] = "veiled_oracle"
	sample["attack_kind"] = "alternating_disc_annulus"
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
	if distance > melee_limit and distance <= Balance.ORACLE_CHASE_AT:
		sample["melee_standoff_band_s"] += delta
	if distance <= magic_limit: sample["magic_range_s"] += delta
	var bs: String = boss.current_state_name()
	var hist: Dictionary = sample["boss_state_game_s"]
	hist[bs] = float(hist.get(bs, 0.0)) + delta
	var pulse_open := bs == "pulse_active"
	if pulse_open and not previous_paw_open: sample["paw_release_game_s"].append(sample["game_s"])
	previous_paw_open = pulse_open
	var radial: Vector3 = offset / distance if distance > 0.001 else Vector3.BACK
	var away: bool = policy == "guarded" and fmod(sample["game_s"], GUARD_CYCLE_S) >= GUARD_NEAR_S
	var desired: float = GUARDED_CENTER_M if away else ORACLE_PRESSURE_RANGE
	if away: sample["guard_away_requested_s"] += delta
	# Maintain ordinary melee pressure. React only to the actual visible committed
	# mark, and head to its current unmarked side until the active interval ends.
	if policy in ["guarded", "reactive"] and boss._tell.visible:
		var inner: float = boss._tell.inner_radius
		var outer: float = boss._tell.outer_radius
		if inner <= 0.0:
			desired = outer + Balance.player_radius() + 0.20
		else:
			var safe_inside := inner - Balance.player_radius() - 0.20
			var safe_outside := outer + Balance.player_radius() + 0.20
			desired = safe_inside if absf(distance - safe_inside) <= absf(distance - safe_outside) else safe_outside
		sample["guard_sidesteps_s"] += delta # historical alias; this is radial seal evasion
		sample["seal_evade_requested_s"] = float(sample.get("seal_evade_requested_s", 0.0)) + delta
	var error: float = desired - distance
	var move := Vector3.ZERO
	if absf(error) > RADIAL_DEAD_ZONE_M:
		move = radial * clampf(error / 0.45, -1.0, 1.0)
	_motion(move)
	if enable_cast and distance <= magic_limit and p.ritual_cast.is_available():
		if p.try_ritual_cast(-radial): sample["casts_accepted"] += 1

func _boss_state_changed(new_state: String) -> void:
	if measuring and new_state == "pulse_windup":
		sample["paw_starts_game_s"].append(sample["game_s"])
