extends Node3D
const PREVIEW = preload("res://scripts/dev/feral_combat_preview.gd")
var checks := 0
var failures := 0
var evidence: Array[Dictionary] = []

func check(title: String, ok: bool, detail := "") -> void:
	checks += 1
	if not ok: failures += 1
	print("  [%s] %s %s" % ["PASS" if ok else "FAIL", title, detail])

func _ready() -> void:
	call_deferred("_run")

func _ticks(n: int) -> void:
	for i in n: await get_tree().physics_frame

func _fixture(feral := true, number := 1) -> Node3D:
	for action in ["move_left", "move_right", "move_up", "move_down"]: Input.action_release(action)
	var lab := PREVIEW.new()
	lab.use_feral = feral
	lab.count = number
	add_child(lab)
	var actors: Array = [lab, lab.player]
	actors.append_array(lab.spawner.alive())
	for actor in actors: actor.set_physics_process(false)
	for enemy in lab.spawner.alive(): enemy.health.set_physics_process(false)
	lab.player.health.set_physics_process(false)
	await _ticks(2)
	for actor in actors: actor.set_physics_process(true)
	for enemy in lab.spawner.alive(): enemy.health.set_physics_process(true)
	lab.player.health.set_physics_process(true)
	return lab

func _clear(lab: Node3D) -> void:
	lab.spawner.clear()
	for a in lab.adapters:
		if is_instance_valid(a): a.queue_free()
	lab.queue_free()
	for action in ["move_left", "move_right", "move_up", "move_down"]: Input.action_release(action)
	await _ticks(3)

func _equivalence(feral: bool) -> Array:
	var lab := await _fixture(feral, 6)
	lab.review_input = true
	var history: Array = []
	for tick in 720:
		await get_tree().physics_frame
		var enemies: Array = []
		for enemy in get_tree().get_nodes_in_group("enemies"):
			enemies.append([enemy.serial, enemy.global_position, enemy.state, enemy.health.hp, enemy._timer, enemy._cooldown, enemy.strike_count()])
		history.append([lab.player.global_position, lab.player.health.hp, enemies])
	await _clear(lab)
	return history

func _attack_cases() -> void:
	var lab := await _fixture()
	lab.player.auto_attack = false
	var enemy: Enemy = lab.spawner.alive()[0]
	# Test setup only; thereafter the original FSM pursues, commits and releases.
	enemy.global_position = lab.player.global_position + Vector3(0,0,-.9)
	var view = enemy._view
	var began := false
	for i in 120:
		await get_tree().physics_frame
		if enemy.state == Enemy.State.WINDUP: began = true; break
	check("real pursuit enters WINDUP / Attack", began and view.pose.state == &"attack")
	var hp: int = lab.player.health.hp
	var before := enemy.strike_count()
	while enemy.strike_count() == before: await get_tree().physics_frame
	check("real strike damages player and matches visual release sample", lab.player.health.hp < hp and enemy.last_strike == "hit" and absf(view.pose.attack_time-.5) < .0001)
	check("strike visual faces the committed gameplay direction", (-view.pose.global_transform.basis.z).angle_to(enemy.aim_dir()) < deg_to_rad(12))
	check("original attack cooldown/recovery remain authoritative", enemy._cooldown == enemy.definition.attack_cooldown_ms and enemy._timer == enemy.definition.recovery_ms)
	# Let a second real attack start; leave its arc through the player's movement code.
	for i in 240:
		await get_tree().physics_frame
		if enemy.state == Enemy.State.WINDUP: break
	Input.action_press("move_right")
	before = enemy.strike_count()
	while enemy.strike_count() == before: await get_tree().physics_frame
	Input.action_release("move_right")
	check("leaving a committed attack gives a real miss", enemy.last_strike in ["out_of_reach","out_of_arc"], enemy.last_strike)
	evidence.append({"case":"hit_and_miss","events":view.traces.duplicate(true)})
	await _clear(lab)

func _damage_death_cases() -> void:
	for context in ["run","attack","hit"]:
		var lab := await _fixture()
		lab.player.auto_attack = false
		var enemy: Enemy = lab.spawner.alive()[0]
		var view = enemy._view
		if context == "attack": enemy.global_position = lab.player.global_position + Vector3(0,0,-.9)
		for i in 180:
			await get_tree().physics_frame
			if (context == "attack" and enemy.state == Enemy.State.WINDUP) or (context != "attack" and view.pose.state == &"run"): break
		var state_before: int = enemy.state
		enemy.health.apply_damage(1, lab.player)
		check(context+": nonlethal damage presents Hit without changing gameplay state", enemy.state == state_before and (view.pose.state == &"hit" or view.pose.overlay_age == 0))
		if context == "hit":
			for interval in [2,6,12,42]:
				await _ticks(interval)
				var before_hp := enemy.health.hp
				enemy.health.apply_damage(1, lab.player)
				check("repeated hits interval %d ticks: damage is independent of animation" % interval, enemy.health.hp == before_hp-1)
			await _ticks(3)
		if context == "run":
			Input.action_press("move_right", .9)
			await _ticks(60)
			Input.action_release("move_right")
		check(context+": requested death context is actually present", view.pose.state == StringName(context))
		var dead_position := enemy.global_position
		enemy.health.apply_damage(100, lab.player)
		check(context+": lethal event gives terminal Death immediately", enemy.is_dead() and view.corpse and view.pose.state == &"death" and enemy.collision_layer == 0 and enemy.collision_mask == 0)
		var body_ref: WeakRef = weakref(enemy)
		view.flash()
		view.pose.request_state(&"run")
		view.pose.hit_event()
		await _ticks(30)
		check(context+": original body removed after .42s, collapse continues", body_ref.get_ref() == null and is_instance_valid(view) and view.pose.state == &"death" and view.global_position.distance_to(dead_position) < .001)
		await _ticks(130)
		check(context+": corpse presentation removed after complete clip", not is_instance_valid(view))
		await _clear(lab)

func _motion_contacts() -> void:
	var lab := await _fixture(true,6)
	lab.player.auto_attack = false
	lab.review_input = true
	var max_drift := 0.0
	var anchor_error := 0.0
	var stale := 0
	var contacts := 0
	var slides := 0
	var old_locks: Dictionary = {}
	var prev_state: Dictionary = {}
	var lock_age: Dictionary = {}
	var helper := preload("res://tests/feral_hit_test.gd").new()
	var skins: Dictionary = {}
	var min_sole := 10.0
	var lowest_case := {}
	for enemy in lab.spawner.alive(): skins[enemy.serial] = helper._foot_skin(enemy._view.pose)
	helper.free()
	for tick in 600:
		await get_tree().physics_frame
		for enemy in lab.spawner.alive():
			var pose = enemy._view.pose
			if tick % 12 == 0:
				for influences in skins[enemy.serial]:
					var point := Vector3.ZERO
					for item in influences:
						point += (pose.skeleton.global_transform * pose.skeleton.get_bone_global_pose(item.bone) * (item.point as Vector3)) * float(item.weight)
					if point.y - lab.floor_at(point) < min_sole:
						min_sole = point.y - lab.floor_at(point)
						lowest_case = {"tick":tick,"serial":enemy.serial,"point":str(point),"influences":str(influences),"state":String(pose.state),"age":pose.age,"feet":{}}
						for foot in pose.FEET: lowest_case.feet[foot] = str(pose.foot_world(foot))
			anchor_error = maxf(anchor_error, pose.position.distance_to(Vector3(0,.006,0)))
			slides += enemy.get_slide_collision_count()
			for foot in pose.FEET:
				var key: String = str(enemy.serial)+String(foot)
				if pose._locks.has(foot):
					contacts += 1
					var target: Vector3 = pose._locks[foot]
					if old_locks.has(key) and (old_locks[key] as Vector3).distance_to(target) < .00001:
						max_drift = maxf(max_drift,pose.foot_world(foot).distance_to(target))
					old_locks[key] = target
					if pose.state in [&"run",&"walk"] and not pose._phase_stance(pose.state,pose.player.current_animation_position/pose.player.current_animation_length,foot):
						stale += 1
						# D13-C3.1 diagnostics only: what left this support (the check is unchanged).
						print("STALE_SUPPORT ", {"tick":tick,"serial":enemy.serial,"foot":foot,"state":String(pose.state),"prev_state":prev_state.get(enemy.serial,""),
							"phase":pose.player.current_animation_position/pose.player.current_animation_length,"age":pose.age,"lock":str(target),
							"foot_world":str(pose.foot_world(foot)),"lock_age_ticks":lock_age.get(key,0),"launch":pose._launch,"in_recovery":pose._in_recovery,
							"step":str(pose._steps.get(foot,{})),"speed":pose.measured_speed,"game":enemy.state_name(),"time_scale":Engine.time_scale})
				else: old_locks.erase(key)
				lock_age[key] = int(lock_age.get(key,0)) + 1 if pose._locks.has(foot) else 0
			prev_state[enemy.serial] = String(pose.state)
	print("LOWEST_SOLE ", lowest_case)
	check("CPU-skinned soles stay above visible floor within 6mm tolerance", min_sole >= -.006, str(min_sole))
	check("six-body movement never translates visual anchor independently", anchor_error < .000001)
	check("world-planted paws stay at reachable supports", contacts > 100 and max_drift < .002, "contacts %d max error %.6fm" % [contacts,max_drift])
	check("no stale locomotion support after swing release", stale == 0, str(stale))
	evidence.append({"case":"six_physical_contacts", "contacts":contacts,"max_lock_error_m":max_drift,"anchor_error_m":anchor_error,"stale":stale,"min_skinned_sole_clearance_m":min_sole,"slide_collision_observations":slides})
	await _clear(lab)

func _obstacle_case() -> void:
	var lab := await _fixture()
	lab.player.auto_attack = false
	var enemy: Enemy = lab.spawner.alive()[0]
	var chosen := Vector3.ZERO
	var found := false
	# The old 8m query around (-15, 7) no longer contains a usable
	# obstacle on the current expanded seed. Search actual registered
	# solids, closest to that original region first; do not create or
	# substitute an obstacle. Keep the original +/- (radius + .8) setup.
	var registered := World.obstacles_near(Vector3.ZERO, maxf(64.0, World.distance_to_edge(Vector3.ZERO) + 4.0))
	registered.sort_custom(func(a: Vector3, b: Vector3) -> bool:
		var da := Vector2(a.x+15.0,a.y-7.0).length_squared()
		var db := Vector2(b.x+15.0,b.y-7.0).length_squared()
		if da != db: return da < db
		if a.x != b.x: return a.x < b.x
		return a.y < b.y)
	var room := maxf(.5, enemy.definition.body_radius())
	for obstacle: Vector3 in registered:
		if obstacle.z <= 0.0: continue
		var centre := Vector3(obstacle.x,0,obstacle.y)
		for direction in 8:
			var angle := TAU * direction / 8.0
			var offset := Vector3(cos(angle),0,sin(angle)) * (obstacle.z+.8)
			if World.is_free(centre-offset,room) and World.is_free(centre+offset,room) and not World.segment_clear(centre-offset,centre+offset,enemy.definition.body_radius()):
				chosen = obstacle
				lab.player.global_position = centre-offset
				enemy.global_position = centre+offset
				found = true
				break
		if found: break
	var blocked := found and registered.has(chosen) and not World.segment_clear(lab.player.global_position,enemy.global_position,enemy.definition.body_radius())
	check("registered obstacle, both original-offset endpoints free and direct path genuinely blocked", blocked and World.is_free(lab.player.global_position,room) and World.is_free(enemy.global_position,room), "registered %d chosen %s" % [registered.size(),chosen])
	var start := enemy.global_position
	var min_clearance := 100.0
	for tick in 240:
		await get_tree().physics_frame
		var gap := Vector2(enemy.global_position.x-chosen.x,enemy.global_position.z-chosen.y).length()-chosen.z-enemy.definition.body_radius()
		min_clearance = minf(min_clearance,gap)
	check("pursuit steers around an existing world obstacle", found and enemy.global_position.distance_to(start)>1 and min_clearance>=-.02, "gap %.4fm obstacle %s" % [min_clearance,chosen])
	evidence.append({"case":"existing_obstacle","obstacle":str(chosen),"registered_count":registered.size(),"direct_path_blocked":blocked,"min_body_clearance_m":min_clearance,"travel_m":enemy.global_position.distance_to(start)})
	await _clear(lab)

func _slow_and_freeze() -> void:
	var lab := await _fixture()
	lab.player.auto_attack = false
	var enemy: Enemy = lab.spawner.alive()[0]
	await _ticks(55)
	enemy.slow(.95,.4)
	var walk := false
	for tick in 20:
		await get_tree().physics_frame
		if enemy._view.pose.state == &"walk" and enemy._view.pose.measured_speed > .025 and enemy._view.pose.measured_speed < .6: walk = true
	check("Walk is driven by genuine slow physical travel", walk)
	lab.player.health.apply_damage(100)
	await _ticks(50)
	check("player death freezes gameplay and presentation returns to Idle", not enemy.active and enemy._view.pose.state == &"idle" and enemy.velocity == Vector3.ZERO)
	await _clear(lab)

func _run() -> void:
	print("=== FERAL COMBAT DEV ===")
	AudioManager.set_enabled(false)
	# HitStop's time-scale quirk is documented D0: disable it only in deterministic
	# paired logical checks, identically for both. Ordinary preview/captures retain it.
	Events.hit_stop.disconnect(HitStop.request)
	Events.hit_stop_minor.disconnect(HitStop.request_minor)
	HitStop.reset()
	if "--contacts-only" in OS.get_cmdline_user_args():
		await _motion_contacts()
		TestExit.quit(get_tree(), 0 if failures == 0 else 1)
		return
	var baseline := await _equivalence(false)
	var adapted := await _equivalence(true)
	if baseline != adapted:
		for tick in baseline.size():
			if baseline[tick] != adapted[tick]:
				print("FIRST_DIFFERENCE tick=",tick," baseline=",baseline[tick]," adapted=",adapted[tick])
				break
	if "--paired-only" in OS.get_cmdline_user_args():
		TestExit.quit(get_tree(), 0 if baseline == adapted else 1)
		return
	check("720 ticks / six enemies: body positions, HP, states, timers and strikes match original view", baseline == adapted)
	await _attack_cases()
	await _damage_death_cases()
	await _motion_contacts()
	await _obstacle_case()
	await _slow_and_freeze()
	Events.hit_stop.connect(HitStop.request)
	Events.hit_stop_minor.connect(HitStop.request_minor)
	var fresh := EnemySpawner.ENEMY.instantiate() as Enemy
	add_child(fresh)
	# D13-C5: an ordinary Enemy (its default definition is the Shadow Creature) now creates the
	# production Feral view — not this harness's dev adapter.
	check("ordinary production Enemy creates the production view, not the dev adapter",
		fresh._view.get_script() == load("res://scripts/enemy/feral_view.gd") and fresh._view.get_script() != preload("res://scripts/dev/feral_combat_adapter.gd"))
	fresh.queue_free()
	var file := FileAccess.open("res://assets/models/feral_combat/review/contact_events.json", FileAccess.WRITE)
	file.store_string(JSON.stringify({"checks":checks,"failures":failures,"cases":evidence},"  "))
	file.close()
	print("checks: %d    failures: %d\nRESULT: %s" % [checks,failures,"ALL PASS" if failures==0 else "FAILURES PRESENT"])
	TestExit.quit(get_tree(), 0 if failures==0 else 1)
