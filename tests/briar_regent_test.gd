extends Node
## A real ritual, target, arena barrier, boss body, Health and end transport.
const BRIAR := preload("res://scripts/bosses/briar_regent.gd")
const TRIAL := preload("res://scenes/dev/boss_roster_trial.tscn")
const EPS := 0.0001
var main: Node
var player: CharacterBody3D
var boss: CharacterBody3D
var checks := 0
var failures := 0

func check(label: String, yes: bool, detail := "") -> void:
	checks += 1
	if not yes: failures += 1
	print("  [%s] %s%s" % ["PASS" if yes else "FAIL", label, "   " + detail if not detail.is_empty() else ""])

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()

func _run() -> void:
	print("=== BRIAR REGENT ===")
	_geometry()
	await _fresh()
	if is_instance_valid(boss) and boss.boss_id() == &"briar_regent":
		_timing()
		_phase_lock()
		await _wall()
		await _evade()
		await _pause_reset()
		await _fresh()
		await _victory()
		await _fresh()
		_defeat()
	await _dispose()
	print("checks: %d    failures: %d" % [checks, failures])
	print("RESULT: %s" % ("ALL PASS" if failures == 0 else "FAILURES PRESENT"))
	TestExit.quit(get_tree(), 0 if failures == 0 else 1)

func _geometry() -> void:
	var r := Balance.player_radius()
	var edge := r + Balance.BRIAR_LANE_RADIUS
	var a := Vector3.ZERO
	var b := Vector3.RIGHT * Balance.BRIAR_CHARGE_M
	var flank := Vector3(3.0,0.0,edge)
	check("sweep includes exact capsule tangent", BRIAR.swept_paw_hit(a,b,flank,flank,r))
	flank.z += 0.002
	check("outside the straight side is safe", not BRIAR.swept_paw_hit(a,b,flank,flank,r))
	var end := b + Vector3.RIGHT * (edge + 0.002)
	check("beyond the end cap is safe", not BRIAR.swept_paw_hit(a,b,end,end,r))
	check("zero travel still samples the paw", BRIAR.swept_paw_hit(a,a,a,a,r))
	check("two moving fronts that meet on the same tick collide", BRIAR.swept_paw_hit(a,b,Vector3(3.5,0,1.0),Vector3(3.5,0,-1.0),r))
	# Player stays over 1.85 m ahead; comparing independent segments would invent a hit.
	check("overlapping paths at different times are safe", not BRIAR.swept_paw_hit(a,Vector3.RIGHT*2.0,Vector3.RIGHT*1.88,Vector3.RIGHT*3.87,r))
	check("teleport across a stationary paw does not sweep a ghost body", not BRIAR.swept_paw_hit(a,a,Vector3.LEFT*4.0,Vector3.RIGHT*4.0,r))
	check("invalid geometric input is never a hit", not BRIAR.swept_paw_hit(a,b,Vector3.INF,a,r) and not BRIAR.swept_paw_hit(a,b,a,a,-1.0))

func _ticks(n: int) -> void:
	for i in n: await get_tree().physics_frame

func _dispose() -> void:
	Pause.clear_all()
	HitStop.reset()
	for action in ["move_right","move_left","move_up","move_down","dash","attack","ritual_cast","interact"]:
		Input.action_release(action)
	if is_instance_valid(main):
		get_tree().current_scene = self
		main.queue_free()
		while is_instance_valid(main): await _ticks(1)
	await get_tree().process_frame

func _fresh() -> void:
	await _dispose()
	RunState.requested_mode = RunState.Mode.RUN
	RunState.requested_seed = 642
	main = TRIAL.instantiate()
	main.process_mode = Node.PROCESS_MODE_PAUSABLE
	get_tree().root.add_child(main)
	get_tree().current_scene = main
	for i in 200:
		if main.flow.state_name() == "HUNT": break
		await _ticks(1)
	player = main.player
	main.waves.active = false
	main.spawner.set_enabled(false)
	main.enemy_spawner.clear()
	for cat in get_tree().get_nodes_in_group("cats"): cat.queue_free()
	main.modals.process_mode = Node.PROCESS_MODE_DISABLED
	main.blessing_screen.process_mode = Node.PROCESS_MODE_DISABLED
	main.level_up.process_mode = Node.PROCESS_MODE_DISABLED
	player.auto_attack = false
	main.flow.boss_trial_override = &"briar_regent"
	main.pit.add_energy(main.pit.target_energy)
	for i in 600:
		if main.flow.state_name() == "BOSS_FIGHT": break
		await _ticks(1)
	boss = main.flow.boss
	check("real ritual spawns Regent at full HP, with HUD attached", is_instance_valid(boss) and boss.boss_id() == &"briar_regent" 		and main.flow.state_name() == "BOSS_FIGHT" and boss.health.hp == Balance.BRIAR_HP 		and main.get_node("HUD").boss_panel.visible and main.get_node("HUD").boss_bar.value == Balance.BRIAR_HP)
	if not is_instance_valid(boss) or boss.boss_id() != &"briar_regent": return
	player.set_physics_process(false)
	boss.set_physics_process(false)
	boss._target = player
	player.velocity = Vector3.ZERO
	player._knockback = Vector3.ZERO
	_place()
	await _ticks(3)

func _place(x: float = 6.0) -> void:
	boss.global_position = Vector3.ZERO
	player.global_position = Vector3.RIGHT * x
	player.health.hp = player.health.max_hp
	player.health._invuln_left = 0.0
	HitStop.reset()

func _release() -> void:
	boss._physics_process(boss._left + 0.001)

func _finish() -> void:
	if boss.current_state_name() == "charge_windup": _release()
	for i in 120:
		if boss.current_state_name() != "charge_active": break
		boss._physics_process(1.0/60.0)
	if boss.current_state_name() == "recovery":
		boss._physics_process(boss._left + 0.001)

func _timing() -> void:
	var max_hp: int = player.health.max_hp
	var t: Node3D = boss._tell
	var nodes := t.get_child_count()
	var shape: CylinderShape3D = boss.get_node("Collision").shape
	check("scene body and presentation marker use authored dimensions", is_equal_approx(shape.radius,Balance.BRIAR_RADIUS) and is_equal_approx(shape.height,Balance.BRIAR_HEIGHT) 		and is_equal_approx(boss.boss_marker_height(),4.85))
	boss._begin_charge()
	check("warning locks a full 7m front-paw lane", t.visible and t.mode == t.Mode.WINDUP and is_equal_approx(t._strip.scale.z,7.0) 		and boss._attack_origin.is_equal_approx(Vector3.RIGHT * Balance.BRIAR_PAW_OFFSET))
	boss._physics_process(boss._windup_total - 0.02)
	check("no pre-release body movement or damage", boss.charge_attempts == 0 and player.health.hp == max_hp and boss.global_position.is_zero_approx())
	_release()
	check("release at distant end of lane cannot hit instantly", boss.charge_releases == 1 and boss.charge_attempts == 0 and t.mode == t.Mode.ACTIVE)
	boss._physics_process(0.1)
	check("travelled area no longer marked, endpoint stays locked", t._strip.scale.z < 6.01 and is_equal_approx(t.global_position.x,boss.global_position.x + Balance.BRIAR_PAW_OFFSET))
	for i in 60:
		if boss.charge_attempts > 0: break
		boss._physics_process(1.0/60.0)
	check("only the advancing physical paw lands one HP", boss.charge_attempts == 1 and boss.charge_accepted_hits == 1 and player.health.hp == max_hp-1)
	player.health._invuln_left = 0.0
	_finish()
	check("one attempt for entire charge, even if invulnerability ends", boss.charge_attempts == 1 and player.health.hp == max_hp-1 and not t.visible)
	check("full charge stops exactly at committed body endpoint", is_equal_approx(boss.global_position.x,7.0) and boss.current_state_name() == "idle")
	_place(2.6)
	player.health.grant_invulnerability(999.0)
	boss._begin_charge()
	_release()
	check("real Health can refuse a contact", boss.charge_attempts == 2 and boss.charge_accepted_hits == 1 and player.health.hp == max_hp)
	player.health._invuln_left = 0
	_finish()
	check("refused contact cannot retry after dash i-frames end", boss.charge_attempts == 2 and player.health.hp == max_hp)
	check("lane mesh nodes are retained across attacks", nodes == 6 and t.get_child_count() == nodes)

func _phase_lock() -> void:
	_place()
	boss._begin_charge()
	var end: Vector3 = boss._attack_end
	var old_speed: float = boss._charge_speed
	boss._physics_process(0.2)
	var left: float = boss._left
	player.global_position = Vector3.FORWARD * 4.0
	boss.health.apply_damage(boss.health.hp-int(Balance.BRIAR_HP*0.65))
	check("65% phase updates without retargeting or stealing windup", boss.phase_index == 1 and boss._attack_end == end and boss._left == left 		and boss._charge_speed == old_speed and is_equal_approx(boss._recovery_total,1.25))
	HitStop.reset()
	_finish()
	check("sideways target stayed safe; old charge still ended on +X", player.health.hp == player.health.max_hp and boss.global_position.x > 6.99)
	_place()
	boss._begin_charge()
	check("next attack uses phase two timings", is_equal_approx(boss._left,1.03) and is_equal_approx(boss._charge_speed,11.5))
	boss.health.apply_damage(boss.health.hp-int(Balance.BRIAR_HP*0.30))
	HitStop.reset()
	check("30% phase preserves an already locked charge", boss.phase_index == 2 and is_equal_approx(boss._left,1.03) and is_equal_approx(boss._recovery_total,1.18))
	_finish()

func _wall() -> void:
	_place()
	boss.global_position = Vector3.RIGHT * 10
	player.global_position = Vector3.RIGHT * 14
	await _ticks(2)
	boss._begin_charge()
	var clipped: float = boss._body_end.x
	check("real arena wall clips telegraph using cylinder, not center ray", clipped > 10.1 and clipped < 13.0 		and is_equal_approx(boss._attack_end.x, clipped + Balance.BRIAR_PAW_OFFSET), "x %.4f" % clipped)
	_finish()
	check("actual charge stops at clipped barrier endpoint without sliding", absf(boss.global_position.x-clipped) < 0.04 and absf(boss.global_position.z) < 0.01)

func _evade() -> void:
	_place(3.65)
	boss._begin_charge()
	check("fastest phase still announces a real 0.98-second windup", is_equal_approx(boss._left,0.98))
	var prev: int = boss.charge_releases
	player.velocity = Vector3.ZERO
	player._knockback = Vector3.ZERO
	player.set_physics_process(true)
	boss.set_physics_process(true)
	var dir := Vector3.BACK.rotated(Vector3.UP, -float(player._camera_yaw))
	if dir.x > 0.001: Input.action_press("move_right",dir.x)
	elif dir.x < -0.001: Input.action_press("move_left",-dir.x)
	if dir.z > 0.001: Input.action_press("move_down",dir.z)
	elif dir.z < -0.001: Input.action_press("move_up",-dir.z)
	for i in 150:
		if boss.charge_releases > prev: break
		await _ticks(1)
	var offset := absf(player.global_position.z)
	check("baseline input clears fastest lane before release, no dash", boss.charge_releases == prev+1 and offset > Balance.BRIAR_LANE_RADIUS + Balance.player_radius() 		and player.health.hp == player.health.max_hp,"%.2fm lateral" % offset)
	for a in ["move_right","move_left","move_up","move_down"]: Input.action_release(a)
	boss.set_physics_process(false)
	player.set_physics_process(false)
	_finish()

func _pause_reset() -> void:
	_place()
	boss._begin_charge()
	var left: float = boss._left
	boss.set_physics_process(true)
	Pause.request(&"regent_test")
	await _ticks(35)
	check("tree pause freezes windup and tell", left == boss._left and boss._tell.visible and player.health.hp == player.health.max_hp)
	Pause.release(&"regent_test")
	boss.set_physics_process(false)
	var count: int = boss.charge_releases
	RunState.begin_run(RunState.Mode.RUN, 123)
	boss._physics_process(10.0)
	check("old Regent cannot act after run reset", not boss._fight_active and not boss._tell.visible and count == boss.charge_releases)

func _victory() -> void:
	boss._begin_charge()
	boss.health.apply_damage(boss.health.hp)
	check("lethal boss hit resolves victory and clears warning", main.flow.state_name() == "VICTORY" and boss.current_state_name() == "defeat" and not boss._tell.visible)
	boss._physics_process(5.0)
	check("fallen Regent cannot release a pending attack", boss.charge_releases == 0)
	HitStop.reset()
	for i in 500:
		if is_instance_valid(main._kitten) and main.player.control_enabled: break
		await _ticks(1)
	check("actual victory reveals kitten and returns control", is_instance_valid(main._kitten) and main.player.control_enabled)

func _defeat() -> void:
	_place(2.6)
	player.health.hp = 1
	boss._begin_charge()
	_release()
	check("player death during release synchronously clears the fight and warning", player.health.hp == 0 and main.flow.state_name() == "DEFEAT" 		and boss.charge_accepted_hits == 1 and not boss._fight_active and not boss._tell.visible)
	boss._physics_process(10.0)
	check("player defeat cannot restart the charge", boss.charge_releases == 1 and not boss._tell.visible)
