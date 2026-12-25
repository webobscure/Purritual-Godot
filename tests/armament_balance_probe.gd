extends "res://tests/boss_balance_probe.gd"
## Optional D17 diagnostic, not a balance gate or a human completion-time claim.
## Equal six-pick builds, real live boss, same reactive input policy. The policy
## sidesteps an actual paw tell and dashes only when already facing sideways/away;
## it never moves actors directly once measurement starts. All damage via Health.
const ARMAMENT_BUILDS := {
	"utility": {&"swift_feet": 3, &"quick_recovery": 2, &"thick_skin": 1},
	"damage": {&"ritual_strength": 3, &"frenzy": 3},
	"seal": {&"grave_seal": 3, &"quick_recovery": 2, &"swift_feet": 1},
	"oath": {&"oathfang": 3, &"ritual_strength": 2, &"swift_feet": 1},
	"bolt": {&"spirit_bolt": 3, &"quick_recovery": 2, &"swift_feet": 1},
}

func _run() -> void:
	print("=== D17 ARMAMENT BALANCE DIAGNOSTIC ===")
	get_window().size = Vector2i(1280,720)
	var builds: Array[String] = []
	var chosen := _setting("build","all")
	builds.assign(ARMAMENT_BUILDS.keys() if chosen == "all" else [chosen])
	var horizon := clampf(float(_setting("seconds","18")),8.0,180.0)
	var phase := clampi(int(_setting("phase","1")),1,3)
	var seed := int(_setting("seeds","642"))
	for build in builds:
		if not ARMAMENT_BUILDS.has(build):
			_check("known build",false)
			continue
		await _armament_case(seed,build,horizon,phase)
	await _cleanup()
	print("ARMAMENT_BENCHMARK failures=%d" % failures)
	TestExit.quit(get_tree(),0 if failures == 0 else 1)

func _armament_fixture(seed: int, build: String, phase: int) -> bool:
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
	for c in get_tree().get_nodes_in_group("cats"): c.queue_free()
	var count := 0
	for id in ARMAMENT_BUILDS[build]:
		for i in int(ARMAMENT_BUILDS[build][id]):
			if not RunState.upgrades.take(UpgradeRegistry.get_upgrade(id)): return false
			count += 1
	if count != 6: return false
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
	p.global_position = boss.global_position + Vector3.BACK * 4.12
	p.velocity = Vector3.ZERO
	p.model_root.rotation.y = 0.0
	if phase > 1:
		var fraction: float = Balance.PHASES[phase-1]["hp_fraction"]
		boss.health.apply_damage(boss.health.hp-int(floor(boss.health.max_hp*fraction)))
	for i in 90:
		if Engine.time_scale >= 0.99 and boss.current_state_name() != "hit": break
		await _ticks(1)
	return p.health.is_alive() and boss.health.is_alive() and p.control_enabled and boss.phase_index == phase-1

func _armament_case(seed: int, build: String, horizon: float, phase: int) -> void:
	var ok := await _armament_fixture(seed,build,phase)
	_check("actual boss fixture " + build,ok)
	if not ok: return
	var seal: Node = p.weapons.weapon(UpgradeRegistry.GRAVE_SEAL)
	var oath: Node = p.weapons.weapon(UpgradeRegistry.OATHFANG)
	var bolt: Node = p.weapons.weapon(UpgradeRegistry.SPIRIT_BOLT)
	var seal_start: int = seal.hits if is_instance_valid(seal) else 0
	var deployed_start: int = seal.deployments if is_instance_valid(seal) else 0
	var oath_start: int = oath.hits if is_instance_valid(oath) else 0
	var mark_start: int = oath.marks if is_instance_valid(oath) else 0
	var bolt_start: int = bolt.hits if is_instance_valid(bolt) else 0
	var boss_before: int = boss.health.hp
	var hp_before: int = p.health.hp
	previous_boss_hp = boss_before
	sample = {"seed":seed,"build":build,"picks":ARMAMENT_BUILDS[build],"phase":phase,"horizon_s":horizon,
		"game_s":0.0,"ticks":0,"dagger_hits":0,"dagger_nominal":0,"cast_accepted":0,"dash_requests":0,
		"incoming":0,"paw_count":0,"boss_nominal":0,"boss_actual":0,"near_time":0.0,"distance_sum":0.0}
	p.attack_area.hit_landed.connect(_arm_dagger)
	boss.health.damaged.connect(_arm_boss_damage)
	p.health.damaged.connect(_arm_player_damage)
	boss.state_changed.connect(_arm_state)
	p.auto_attack = true
	measuring = true
	var wall := Time.get_ticks_usec()
	var limit := ceili((horizon*8.0+10.0)*Engine.physics_ticks_per_second)
	while sample.game_s < horizon and sample.ticks < limit and p.health.is_alive() and boss.health.is_alive() \
			and stage.flow.state_name() == "BOSS_FIGHT":
		await get_tree().physics_frame
	measuring = false
	p.auto_attack = false
	for action in MOVE_ACTIONS: Input.action_release(action)
	var seal_hits: int = seal.hits-seal_start if is_instance_valid(seal) else 0
	var oath_hits: int = oath.hits-oath_start if is_instance_valid(oath) else 0
	var bolt_hits: int = bolt.hits-bolt_start if is_instance_valid(bolt) else 0
	var extra := seal_hits*9 + oath_hits*13 + bolt_hits*14 # all fixture weapons are level 3
	var cast_nominal: int = sample.boss_nominal-sample.dagger_nominal-extra
	var actual: int = boss_before-boss.health.hp
	var elapsed := maxf(0.001,float(sample.game_s))
	sample["seal_deployed"] = seal.deployments-deployed_start if is_instance_valid(seal) else 0
	sample["seal_hits"] = seal_hits
	sample["oath_marks"] = oath.marks-mark_start if is_instance_valid(oath) else 0
	sample["oath_hits"] = oath_hits
	sample["bolt_hits"] = bolt_hits
	sample["extra_nominal"] = extra
	sample["cast_nominal"] = cast_nominal
	sample["boss_hp_start"] = boss_before
	sample["boss_hp_end"] = boss.health.hp
	sample["player_hp_start"] = hp_before
	sample["player_hp_end"] = p.health.hp
	sample["actual_damage"] = actual
	sample["actual_dps"] = actual/elapsed
	sample["near_pct"] = 100.0*sample.near_time/elapsed
	sample["mean_distance"] = sample.distance_sum/elapsed
	sample["host_s"] = (Time.get_ticks_usec()-wall)/1000000.0
	sample["outcome"] = "victory" if boss.health.hp<=0 else ("defeat" if p.health.hp<=0 else "censored")
	_check("Health accounting " + build,actual == sample.boss_actual and cast_nominal >= 0 and cast_nominal % Balance.RITUAL_CAST_DAMAGE == 0)
	_check("cast count accounting " + build,cast_nominal/Balance.RITUAL_CAST_DAMAGE <= int(sample.cast_accepted))
	_check("time horizon or terminal outcome " + build,sample.game_s >= horizon or not p.health.is_alive() or not boss.health.is_alive())
	print("ARMAMENT_ROW ",JSON.stringify(sample))

func _physics_process(delta: float) -> void:
	if not measuring or not is_instance_valid(p) or not is_instance_valid(boss) or get_tree().paused: return
	sample.game_s += delta
	sample.ticks += 1
	var offset := (p.global_position-boss.global_position)*Vector3(1,0,1)
	var dist := offset.length()
	var radial := offset/dist if dist>0.001 else Vector3.BACK
	var tangent := Vector3.UP.cross(radial)
	sample.distance_sum += dist*delta
	if p.auto_target() == boss: sample.near_time += delta
	var desired := 4.12
	var error := desired-dist
	var move := Vector3.ZERO if absf(error)<0.10 else radial*clampf(error/0.7,-1,1)
	var warning: bool = boss.current_state_name()=="paw_swipe" and (boss.telegraph.visible or boss.hitbox.is_open())
	if warning:
		move = (move*0.6+tangent*0.85).limit_length()
		# Same physical dash rule in ALL builds, never overwrite facing or position.
		var face: Vector3 = p.ritual_cast_facing()
		if p.dash_available() and not p.is_swinging() and face.dot(radial)>-0.15 and absf(face.dot(tangent))>0.55:
			p._try_dash()
			sample.dash_requests += 1
	_motion(move)
	if dist<=Balance.boss_body_radius()+Balance.RITUAL_CAST_REACH_M and p.ritual_cast.is_available():
		if p.try_ritual_cast(-radial): sample.cast_accepted += 1

func _arm_dagger(target: Node, amount: int) -> void:
	if measuring and (target == boss or boss.is_ancestor_of(target)):
		sample.dagger_hits += 1
		sample.dagger_nominal += amount

func _arm_boss_damage(amount: int, left: int, _source: Node) -> void:
	if measuring:
		sample.boss_nominal += amount
		sample.boss_actual += previous_boss_hp-left
		previous_boss_hp = left

func _arm_player_damage(_amount: int, _left: int, _source: Node) -> void:
	if measuring: sample.incoming += 1

func _arm_state(s: String) -> void:
	if measuring and s=="paw_swipe": sample.paw_count += 1
