extends Node3D
## DEFEAT, on the shipped scene: the player dies while hunting, and again in the middle of
## the fight. The run ends exactly once, everything stops, the god cannot hand out a
## victory afterwards, and a restart starts a clean run.

const MAIN := preload("res://scenes/world/ritual_clearing.tscn")

var checks: int = 0
var failures: int = 0
var _defeats: int = 0
var _beats: Array[String] = []

func check(name: String, condition: bool, detail: String = "") -> void:
	checks += 1
	if not condition:
		failures += 1
	print("  [%s] %s%s" % ["PASS" if condition else "FAIL", name,
		("   " + detail) if detail != "" else ""])

func _ready() -> void:
	# The vertical slice's economy and its one Common Cat: what this test was written for.
	RunState.requested_mode = RunState.Mode.SLICE
	RunState.begin_run()
	print("=== DEFEAT ===")
	Events.level_state_changed.connect(func(s: String) -> void:
		if s == "DEFEAT":
			_defeats += 1)
	Events.victory_beat.connect(func(b: String) -> void: _beats.append(b))
	await _while_hunting()
	await _in_the_fight()
	await _restart()
	print("\n=================================")
	print("checks: %d    failures: %d" % [checks, failures])
	print("RESULT: %s" % ("ALL PASS" if failures == 0 else "FAILURES PRESENT"))
	print("=================================")
	TestExit.quit(get_tree(), 0 if failures == 0 else 1)

func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame

func _start() -> Node:
	var main := MAIN.instantiate()
	add_child(main)
	while main.flow.state_name() != "HUNT":
		await get_tree().process_frame
	return main

func _hud(main: Node) -> Node:
	for n in main.find_children("*", "CanvasLayer", true, false):
		if n.has_method("banner_text"):
			return n
	return null

func _kill(player: Node) -> void:
	(player.get_node("Health") as Health).apply_damage(1000)

# --- dying while hunting ---------------------------------------------------------------------

func _while_hunting() -> void:
	_defeats = 0
	var main: Node = await _start()
	var player: CharacterBody3D = main.player
	var flow: Node = main.flow
	player._try_attack()                       # a swing in its wind-up when the player dies
	_kill(player)
	await _frames(2)
	check("hunting: the player's death ends the run", flow.state_name() == "DEFEAT", flow.state_name())
	check("control, the cat spawner and the pit all stop",
		not player.control_enabled and not main.spawner._enabled and not main.pit._accepting)
	await _frames(12)
	check("the swing that was winding up never lands", not player.attack_area.is_open() and not player.attack_area.monitoring)
	Input.action_press("move_right")
	await _frames(20)
	Input.action_release("move_right")
	check("input moves nothing", Vector2(player.velocity.x, player.velocity.z).length() < 0.05,
		"%.2f m/s" % Vector2(player.velocity.x, player.velocity.z).length())
	var hud := _hud(main)
	check("the defeat screen: shade and line", hud.banner_text().begins_with(hud.DEFEAT_LINE)
		and hud.banner_text().contains("R — restart") and hud.get_node_or_null("DefeatShade") != null,
		hud.banner_text().replace("\n", " "))
	Events.player_died.emit()
	_kill(player)
	await _frames(2)
	check("dying again changes nothing: DEFEAT entered exactly once", _defeats == 1 and flow.state_name() == "DEFEAT",
		"%d DEFEAT, state %s" % [_defeats, flow.state_name()])
	main.queue_free()
	await _frames(2)

# --- dying in the fight ------------------------------------------------------------------------

func _in_the_fight() -> void:
	_defeats = 0
	_beats.clear()
	var main: Node = await _start()
	var player: CharacterBody3D = main.player
	var flow: Node = main.flow
	flow.debug_force_summon()
	while flow.state_name() != "BOSS_FIGHT":
		await get_tree().process_frame
	var boss: Node3D = flow.boss
	player.global_position = boss.global_position + Vector3(0, 0, 5.0)
	var t := 0
	while boss.current_state_name() != "paw_swipe" and t < 600:
		await _frames(1)
		t += 1
	await _frames(10)
	var telegraph: Node3D = boss.get_node("TelegraphDecal")
	check("(the god is mid-swipe, telegraph up)", boss.current_state_name() == "paw_swipe" and telegraph.visible)
	_kill(player)
	await _frames(2)
	check("in the fight: the player's death ends the run", flow.state_name() == "DEFEAT", flow.state_name())
	check("the swipe is called off: telegraph down, paw closed", not telegraph.visible
		and not (boss.get_node("PawAttackArea") as Area3D).monitoring)
	var opened := false
	var state_before: String = boss.current_state_name()
	for i in 180:
		await _frames(1)
		opened = opened or (boss.get_node("PawAttackArea") as Area3D).monitoring or telegraph.visible
	check("and for 3 s the god attacks no more", not opened and boss.current_state_name() == state_before,
		"state %s" % boss.current_state_name())
	flow.debug_damage_boss(999999)
	await get_tree().create_timer(4.0).timeout
	check("striking the god down afterwards gives no VICTORY", flow.state_name() == "DEFEAT"
		and _beats.is_empty() and main._kitten == null,
		"state %s, beats %s" % [flow.state_name(), str(_beats)])
	check("the defeat line stays up", _hud(main).banner_text().begins_with(_hud(main).DEFEAT_LINE))
	check("DEFEAT entered exactly once", _defeats == 1, "%d" % _defeats)
	main.queue_free()
	await _frames(2)

# --- restart -----------------------------------------------------------------------------------

func _restart() -> void:
	check("R is bound to restart, and the game is not paused", InputMap.has_action("restart")
		and InputMap.action_get_events("restart").size() > 0 and not get_tree().paused)
	var main: Node = await _start()
	RunState.stats.add_modifier(RunState.MOVE_SPEED, StatBlock.MULT, 1.0, &"left over")
	var run_before := RunState.run_number
	_kill(main.player)
	await _frames(2)
	main.queue_free()
	await _frames(2)
	# R reloads the scene; building it again is the same thing from the run's point of view.
	main = await _start()
	var player: CharacterBody3D = main.player
	check("a restarted run is a clean run: fresh stats, full HP, control, HUNT",
		RunState.run_number == run_before + 1 and is_equal_approx(RunState.value(RunState.MOVE_SPEED), 6.0)
		and (player.get_node("Health") as Health).hp == 10 and player.control_enabled
		and main.flow.state_name() == "HUNT",
		"run %d, speed %.1f" % [RunState.run_number, RunState.value(RunState.MOVE_SPEED)])
	main.queue_free()
	await _frames(2)
