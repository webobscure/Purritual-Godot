extends Node3D
## D15F diagnostic only. This plays the shipped RUN's boss using real movement,
## auto dagger, optional manual cast, Health/hitbox, hit-stop and boss states.
## No damage or HP/cadence tuning; builds are equal-budget deterministic fixtures,
## not claims about which random offers a real run will receive.
const MAIN := preload("res://scenes/world/ritual_clearing.tscn")
const BUILDS := {
	"utility": {&"swift_feet": 3, &"quick_recovery": 2, &"thick_skin": 1},
	"mixed": {&"ritual_strength": 2, &"frenzy": 2, &"wide_swing": 1, &"swift_feet": 1},
	"damage": {&"ritual_strength": 3, &"frenzy": 3},
}
const MOVE_ACTIONS := [&"move_left", &"move_right", &"move_up", &"move_down"]
const NEAR_CENTER_M := 4.2
const GUARDED_CENTER_M := 6.0
const GUARD_CYCLE_S := 4.0
const GUARD_NEAR_S := 1.4
const RADIAL_DEAD_ZONE_M := 0.10

var stage: Node
var p: CharacterBody3D
var boss: CharacterBody3D
var sample: Dictionary = {}
var measuring := false
var policy := "near"
var enable_cast := true
var previous_paw_open := false
var current_hit_streak_s := 0.0
var dagger_this_hit := false
var previous_boss_hp: int = 0
var failures := 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()

func _setting(key: String, default_value: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--bench-" + key + "="):
			return a.get_slice("=", 1)
	return default_value

func _check(label: String, ok: bool) -> void:
	if not ok:
		failures += 1
		push_error("BENCHMARK ASSERTION: " + label)

func _ticks(n: int) -> void:
	for i in n: await get_tree().physics_frame

func _run() -> void:
	print("=== PURRITUAL BOSS BALANCE DIAGNOSTIC ===")
	get_window().size = Vector2i(1280, 720)
	var horizon_s := clampf(float(_setting("seconds", "18")), 8.0, 180.0)
	var seeds: Array[int] = []
	for s in _setting("seeds", "642").split(","):
		if s.is_valid_int(): seeds.append(int(s))
	if seeds.is_empty(): seeds.append(642)
	var build_option := _setting("build", "all")
	var policy_option := _setting("policy", "all")
	var cast_option := _setting("magic", "on")
	# Build typed arrays explicitly rather than infer conditional Array values.
	var builds: Array[String] = []
	builds.assign(["utility", "mixed", "damage"] if build_option == "all" else [build_option])
	var policies: Array[String] = []
	policies.assign(["near", "guarded"] if policy_option == "all" else [policy_option])
	var magic_modes: Array[bool] = []
	magic_modes.assign([true, false] if cast_option == "both" else [cast_option != "off"])
	var phase_fixture := clampi(int(_setting("phase", "1")), 1, 3)
	var before_seed: int = RunState.requested_seed
	var before_mode: RunState.Mode = RunState.requested_mode
	var cases := 0
	for seed in seeds:
		for build in builds:
			if not BUILDS.has(build):
				_check("unknown build " + build, false)
				continue
			for play_style in policies:
				if not play_style in ["near", "guarded", "reactive"]:
					_check("unknown policy " + play_style, false)
					continue
				for magic in magic_modes:
					await _case(seed, build, play_style, magic, horizon_s, phase_fixture)
					cases += 1
	await _cleanup()
	RunState.requested_seed = before_seed
	RunState.requested_mode = before_mode
	print("BENCHMARK CASES=%d failures=%d" % [cases, failures])
	TestExit.quit(get_tree(), 0 if failures == 0 else 1)

func _cleanup() -> void:
	measuring = false
	for action in MOVE_ACTIONS: Input.action_release(action)
	Pause.clear_all()
	HitStop.reset()
	if is_instance_valid(stage):
		stage.waves.active = false
		stage.spawner.set_enabled(false)
		stage.enemy_spawner.clear()
		stage.queue_free()
	if is_instance_valid(boss): boss.queue_free()
	for cat in get_tree().get_nodes_in_group("cats"):
		cat.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	p = null
	boss = null
	stage = null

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
	# Same legal number of picks (6) in every fixture. Taking directly deliberately
	# isolates build effects from random offer luck; this consumes no offer RNG draws.
	var picks: Dictionary = BUILDS[build]
	var taken := 0
	for id in picks:
		for i in int(picks[id]):
			if not RunState.upgrades.take(UpgradeRegistry.get_upgrade(id)): return false
			taken += 1
	if taken != 6: return false
	# This baseline measures the Great One specifically, not the seeded normal boss pool.
	stage.flow.boss_roster_trial = true
	stage.flow.boss_trial_override = &"great_one"
	stage.flow.debug_force_summon()
	for i in 1000:
		if stage.flow.state_name() == "BOSS_FIGHT": break
		await _ticks(1)
	if stage.flow.state_name() != "BOSS_FIGHT": return false
	boss = stage.flow.boss
	if not is_instance_valid(boss) or boss.boss_id() != &"great_one": return false
	# One fixture placement before the measurement, then ordinary movement only.
	p.global_position = boss.global_position + Vector3.BACK * NEAR_CENTER_M
	p.velocity = Vector3.ZERO
	p.model_root.rotation.y = 0.0
	# Optional phase pressure sample uses a legal Health event to enter the phase,
	# exactly as existing boss-phase tests do. Never counted as player DPS.
	# Default phase 1 is untouched 4000 HP; no production balance/value changes.
	if phase_fixture > 1:
		var fraction: float = Balance.PHASES[phase_fixture - 1]["hp_fraction"]
		boss.health.apply_damage(boss.health.hp - int(floor(boss.health.max_hp * fraction)))
	# Ignore the preceding summon landing/optional preconditioning hit-stop. Wait,
	# don't reset the fight timer. The measured pressure starts at ordinary time.
	for i in 90:
		if Engine.time_scale >= 0.99 and boss.current_state_name() != "hit": break
		await _ticks(1)
	return p.health.is_alive() and boss.health.is_alive() and p.control_enabled \
		and boss.phase_index == phase_fixture - 1 and stage.flow.state_name() == "BOSS_FIGHT"

func _case(seed: int, build: String, play_style: String, magic: bool, horizon_s: float, phase_fixture: int) -> void:
	var ok: bool = await _fixture(seed, build, phase_fixture)
	_check("fixture enters live boss fight: %s %s" % [build, play_style], ok)
	if not ok: return
	policy = play_style
	enable_cast = magic
	previous_paw_open = false
	current_hit_streak_s = 0.0
	dagger_this_hit = false
	previous_boss_hp = boss.health.hp
	var hp_start: int = boss.health.hp
	var player_hp_start: int = p.health.hp
	sample = {
		"seed": seed, "build": build, "picks": BUILDS[build], "policy": play_style,
		"magic_enabled": magic, "phase_fixture": phase_fixture, "horizon_game_s": horizon_s,
		"boss_max_hp": boss.health.max_hp, "boss_hp_start": hp_start,
		"player_hp_start": player_hp_start, "player_max_hp": p.health.max_hp,
		"dagger_damage_stat": p.attack_area.damage, "dagger_hz_stat": RunState.value(RunState.ATTACK_SPEED),
		"dagger_reach_stat_m": RunState.value(RunState.ATTACK_RANGE),
		"movement_speed_stat_m_s": RunState.value(RunState.MOVE_SPEED),
		"game_s": 0.0, "physics_ticks": 0, "slow_ticks": 0,
		"melee_eligible_s": 0.0, "melee_standoff_band_s": 0.0, "magic_range_s": 0.0,
		"mean_distance_sum_m_s": 0.0, "max_center_distance_m": 0.0,
		"guard_away_requested_s": 0.0, "guard_sidesteps_s": 0.0,
		"dagger_starts": 0, "dagger_hits": 0, "dagger_damage": 0, "dagger_damage_nominal": 0,
		"casts_accepted": 0, "boss_damage_total_signal": 0, "boss_damage_nominal_signal": 0,
		"boss_hits_incoming": 0, "player_damage": 0,
		"paw_starts_game_s": [], "paw_release_game_s": [], "boss_state_game_s": {},
		"longest_hit_state_game_s": 0.0,
	}
	p.attack_started.connect(_dagger_started)
	p.attack_area.hit_landed.connect(_dagger_landed)
	boss.health.damaged.connect(_boss_damaged)
	p.health.damaged.connect(_player_damaged)
	boss.state_changed.connect(_boss_state_changed)
	p.auto_attack = true
	var wall_begin := Time.get_ticks_usec()
	measuring = true
	var limit := ceili((horizon_s * 8.0 + 10.0) * Engine.physics_ticks_per_second)
	while sample["game_s"] < horizon_s and sample["physics_ticks"] < limit \
			and p.health.is_alive() and boss.health.is_alive() and stage.flow.state_name() == "BOSS_FIGHT":
		await get_tree().physics_frame
	measuring = false
	for action in MOVE_ACTIONS: Input.action_release(action)
	p.auto_attack = false
	# Pending releases at the end of the observation are NOT misses.
	var unresolved_dagger: int = 1 if p.is_swinging() and not dagger_this_hit else 0
	var unresolved_cast: int = 1 if p.ritual_cast.pending else 0
	var hp_end: int = boss.health.hp
	var total_damage: int = hp_start - hp_end
	var time_s: float = maxf(0.001, sample["game_s"])
	var unscaled_s: float = float(sample["physics_ticks"]) / Engine.physics_ticks_per_second
	var host_s: float = float(Time.get_ticks_usec() - wall_begin) / 1000000.0
	var magic_damage: int = total_damage - int(sample["dagger_damage"])
	# No extra weapons are picked, so actual Health reduction not assigned to
	# a real dagger hit is magic. Nominal signal totals allow for final overkill.
	var magic_nominal: int = int(sample["boss_damage_nominal_signal"]) - int(sample["dagger_damage_nominal"])
	var successful_casts: int = roundi(float(magic_nominal) / Balance.RITUAL_CAST_DAMAGE)
	sample["boss_hp_end"] = hp_end
	sample["player_hp_end"] = p.health.hp
	sample["boss_phase_end"] = boss.phase_index + 1
	sample["result"] = stage.flow.state_name()
	sample["outcome"] = "boss_killed" if hp_end <= 0 else ("player_defeated" if p.health.hp <= 0 else "censored")
	sample["unscaled_sim_s"] = unscaled_s
	sample["host_wall_s"] = host_s
	sample["hitstop_lost_sim_s"] = unscaled_s - time_s
	sample["dagger_pending_at_end"] = unresolved_dagger
	sample["dagger_resolved_whiffs"] = maxi(0, int(sample["dagger_starts"]) - int(sample["dagger_hits"]) - unresolved_dagger)
	sample["magic_pending_at_end"] = unresolved_cast
	sample["magic_hits"] = successful_casts
	sample["magic_damage"] = magic_damage
	sample["magic_resolved_whiffs"] = maxi(0, int(sample["casts_accepted"]) - successful_casts - unresolved_cast)
	sample["total_damage"] = total_damage
	sample["actual_dps_game_s"] = total_damage / time_s
	sample["actual_dps_unscaled_s"] = total_damage / maxf(0.001, unscaled_s)
	sample["mean_center_distance_m"] = sample["mean_distance_sum_m_s"] / time_s
	sample["melee_eligible_pct"] = 100.0 * sample["melee_eligible_s"] / time_s
	sample["melee_standoff_band_pct"] = 100.0 * sample["melee_standoff_band_s"] / time_s
	sample["magic_range_pct"] = 100.0 * sample["magic_range_s"] / time_s
	sample["nominal_dagger_dps"] = float(sample["dagger_damage_stat"]) * float(sample["dagger_hz_stat"])
	sample["paw_start_intervals_game_s"] = _intervals(sample["paw_starts_game_s"])
	sample["paw_start_count"] = sample["paw_starts_game_s"].size()
	sample["paw_release_count"] = sample["paw_release_game_s"].size()
	sample["pressure_flag"] = time_s >= 12.0 and sample["paw_starts_game_s"].is_empty() and sample["melee_eligible_pct"] > 60.0
	# These assertions catch invalid diagnostic accounting, not balance targets.
	_check("Health reduction equals actual accepted damage signals", total_damage == sample["boss_damage_total_signal"])
	_check("dagger count fits starts and magic count fits committed casts",
		sample["dagger_hits"] <= sample["dagger_starts"] and magic_damage >= 0 and successful_casts <= sample["casts_accepted"]
		and magic_nominal >= 0 and magic_nominal % Balance.RITUAL_CAST_DAMAGE == 0)
	_check("no magic when disabled", enable_cast or (sample["casts_accepted"] == 0 and magic_nominal == 0))
	_check("observation ended within horizon or actual defeat/victory", sample["game_s"] >= horizon_s
		or not p.health.is_alive() or not boss.health.is_alive())
	_check("terminal health agrees with actual level state",
		(hp_end <= 0 and sample["result"] == "VICTORY")
		or (p.health.hp <= 0 and sample["result"] == "DEFEAT")
		or (hp_end > 0 and p.health.hp > 0 and sample["result"] == "BOSS_FIGHT"))
	print("BENCHMARK_ROW ", JSON.stringify(sample))
	p.attack_started.disconnect(_dagger_started)
	p.attack_area.hit_landed.disconnect(_dagger_landed)
	boss.health.damaged.disconnect(_boss_damaged)
	p.health.damaged.disconnect(_player_damaged)
	boss.state_changed.disconnect(_boss_state_changed)

func _intervals(times: Array) -> Array:
	var result := []
	for i in range(1, times.size()): result.append(float(times[i]) - float(times[i - 1]))
	return result

func _physics_process(delta: float) -> void:
	if not measuring or not is_instance_valid(p) or not is_instance_valid(boss):
		return
	if get_tree().paused:
		return
	sample["game_s"] += delta
	sample["physics_ticks"] += 1
	if delta < 0.9 / Engine.physics_ticks_per_second: sample["slow_ticks"] += 1
	var offset := p.global_position - boss.global_position
	offset.y = 0.0
	var distance := offset.length()
	var melee_limit := Balance.boss_body_radius() + RunState.value(RunState.ATTACK_RANGE)
	var magic_limit := Balance.boss_body_radius() + Balance.RITUAL_CAST_REACH_M
	sample["mean_distance_sum_m_s"] += distance * delta
	sample["max_center_distance_m"] = maxf(sample["max_center_distance_m"], distance)
	if p.auto_target() == boss: sample["melee_eligible_s"] += delta
	if distance > melee_limit and distance <= boss.preferred_range() * 1.35:
		sample["melee_standoff_band_s"] += delta
	if distance <= magic_limit: sample["magic_range_s"] += delta
	var bs: String = boss.current_state_name()
	var hist: Dictionary = sample["boss_state_game_s"]
	hist[bs] = float(hist.get(bs, 0.0)) + delta
	if bs == "hit":
		current_hit_streak_s += delta
		sample["longest_hit_state_game_s"] = maxf(sample["longest_hit_state_game_s"], current_hit_streak_s)
	else:
		current_hit_streak_s = 0.0
	var paw_open: bool = boss.hitbox.is_open()
	if paw_open and not previous_paw_open: sample["paw_release_game_s"].append(sample["game_s"])
	previous_paw_open = paw_open
	# Radial range maintenance uses real camera-relative movement inputs, not
	# position resets. Guarded policy intentionally spends much of each four-second
	# rhythm outside dagger reach, and sidesteps the visible telegraph/release.
	# Reactive policy stays near until an actual paw telegraph asks for a sidestep.
	var radial: Vector3 = offset / distance if distance > 0.001 else Vector3.BACK
	var away: bool = policy == "guarded" and fmod(sample["game_s"], GUARD_CYCLE_S) >= GUARD_NEAR_S
	var desired: float = GUARDED_CENTER_M if away else NEAR_CENTER_M
	if away: sample["guard_away_requested_s"] += delta
	var error: float = desired - distance
	var move := Vector3.ZERO
	if absf(error) > RADIAL_DEAD_ZONE_M:
		move = radial * clampf(error / 0.7, -1.0, 1.0)
	if policy in ["guarded", "reactive"] and bs == "paw_swipe" and (boss.telegraph.visible or paw_open):
		move = (move * 0.6 + Vector3.UP.cross(radial) * 0.85).limit_length()
		sample["guard_sidesteps_s"] += delta
	_motion(move)
	# Deterministic manual release request with a real current direction, never
	# more than the ordinary cooldown allows. No direct damage/forced release.
	if enable_cast and distance <= magic_limit and p.ritual_cast.is_available():
		if p.try_ritual_cast(-radial): sample["casts_accepted"] += 1

func _motion(world: Vector3) -> void:
	var move := world.rotated(Vector3.UP, -p._camera_yaw)
	for a in MOVE_ACTIONS: Input.action_release(a)
	if move.x > 0.0001: Input.action_press(&"move_right", minf(1.0, move.x))
	elif move.x < -0.0001: Input.action_press(&"move_left", minf(1.0, -move.x))
	if move.z > 0.0001: Input.action_press(&"move_down", minf(1.0, move.z))
	elif move.z < -0.0001: Input.action_press(&"move_up", minf(1.0, -move.z))

func _dagger_started(_yaw: float, _target: Node3D) -> void:
	if not measuring: return
	sample["dagger_starts"] += 1
	dagger_this_hit = false

func _dagger_landed(target: Node, amount: int) -> void:
	if not measuring or (target != boss and not boss.is_ancestor_of(target)): return
	sample["dagger_hits"] += 1
	sample["dagger_damage_nominal"] += amount
	# Health.damage signal runs immediately before hit_landed; its last accepted
	# reduction is the effective dagger damage, including a lethal hit's clamp.
	sample["dagger_damage"] += int(sample.get("last_damage_actual", amount))
	dagger_this_hit = true

func _boss_damaged(amount: int, remaining: int, _source: Node) -> void:
	if not measuring: return
	var actual := previous_boss_hp - remaining
	sample["last_damage_actual"] = actual
	sample["boss_damage_total_signal"] += actual
	sample["boss_damage_nominal_signal"] += amount
	previous_boss_hp = remaining

func _player_damaged(amount: int, _remaining: int, _source: Node) -> void:
	if not measuring: return
	sample["boss_hits_incoming"] += 1
	sample["player_damage"] += amount

func _boss_state_changed(new_state: String) -> void:
	if measuring and new_state == "paw_swipe":
		sample["paw_starts_game_s"].append(sample["game_s"])
