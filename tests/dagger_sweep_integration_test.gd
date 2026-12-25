extends Node3D
## Integration contract for the basic dagger's presentation on the shipped stage.
## Real input events, player, hitbox, victims, XP modal and run lifecycle. No direct
## calls to the FX API: an effect can pass only if gameplay actually drives it.
const MAIN := preload("res://scenes/world/ritual_clearing.tscn")
const ENEMY := preload("res://scenes/entities/enemy.tscn")

var checks := 0
var failures := 0
var main: Node
var p: CharacterBody3D
var fx: MeshInstance3D
var swings: Array = []
var hits: Array[int] = []

func check(label: String, ok: bool) -> void:
	checks += 1
	if not ok: failures += 1
	print("  [%s] %s" % ["PASS" if ok else "FAIL", label])

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()

func _run() -> void:
	print("=== DAGGER SWEEP INTEGRATION ===")
	get_window().size = Vector2i(1280, 720)
	await _start()
	check("one idle presentation mesh on the player, not the animated model", fx != null and not fx.visible and not fx.active
		and fx.get_parent() == p and fx.mesh != null and p.find_children("DaggerSweep", "", true, false).size() == 1)
	if fx != null:
		await _manual()
		await _auto_and_hits()
		await _while_carrying()
		await _modal_and_lifecycle()
	await _dispose()
	print("checks: %d    failures: %d\nRESULT: %s" % [checks, failures, "ALL PASS" if failures == 0 else "FAILURES PRESENT"])
	TestExit.quit(get_tree(), 0 if failures == 0 else 1)

func _ticks(n: int) -> void:
	for i in n: await get_tree().physics_frame

func _start() -> void:
	await _dispose()
	RunState.requested_mode = RunState.Mode.RUN
	RunState.requested_seed = 427
	main = MAIN.instantiate()
	main.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(main)
	for i in 180:
		if main.flow.state_name() == "HUNT": break
		await _ticks(1)
	check("shipped stage reached HUNT", main.flow.state_name() == "HUNT")
	main.waves.active = false
	main.spawner.set_enabled(false)
	main.enemy_spawner.clear()
	p = main.player
	p.global_position = Vector3(0, 0, 10)
	fx = p.get_node_or_null("DaggerSweep")
	swings.clear()
	hits.clear()
	p.attack_started.connect(func(y: float, t: Node3D) -> void: swings.append([y, t]))
	p.attack_area.hit_landed.connect(func(_target: Node, amount: int) -> void: hits.append(amount))
	await _ticks(2)

func _dispose() -> void:
	Input.action_release("move_right")
	Pause.clear_all()
	HitStop.reset()
	if is_instance_valid(main):
		main.queue_free()
		while is_instance_valid(main): await _ticks(1)
	await _ticks(1)

## Pass through the OS input map and _unhandled_input; calling _try_attack or
## action_press would not prove that the playable mouse/key paths work.
func _button(mouse: bool, down: bool) -> void:
	if mouse:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.position = Vector2(640, 360)
		e.global_position = e.position
		e.pressed = down
		Input.parse_input_event(e)
	else:
		var e := InputEventKey.new()
		e.physical_keycode = KEY_SPACE
		e.keycode = KEY_SPACE
		e.pressed = down
		Input.parse_input_event(e)
	Input.flush_buffered_events()

func _tap(mouse: bool) -> void:
	# Godot stamps OS events for its input (idle) step, not the pre-physics signal.
	await get_tree().process_frame
	_button(mouse, true)
	_button(mouse, false)

func _cooldown() -> void:
	for i in 180:
		if p._attack_cooldown <= 0.0 and not p.is_swinging() and not fx.active: break
		await _ticks(1)

func _dummy(offset: Vector3) -> Enemy:
	var e: Enemy = ENEMY.instantiate()
	main.add_child(e)
	e.global_position = p.global_position + offset
	e.set_active(false)
	return e

func _spark_count() -> int:
	return get_tree().get_first_node_in_group("effects").get_node("CombatFeedback").paw_sparks

func _manual() -> void:
	var mesh_id := fx.mesh.get_instance_id()
	var sparks := _spark_count()
	var yaw := 0.67
	p.model_root.rotation.y = yaw
	await _tap(true)
	check("LMB in empty space commits exactly one windup, before the hitbox opens", swings.size() == 1
		and fx.active and fx.visible and fx.phase == fx.Phase.WINDUP and not p.attack_area.is_open())
	# Stretch this one windup only: a second, visual copy of the nominal 70 ms
	# timer would now show a damaging stroke well before the real weapon is open.
	p._attack_windup = 280.0
	Input.action_press("move_right")
	var initial_pos: Vector3 = p.global_position
	await _ticks(7)
	check("after the nominal windup the drawn dagger still waits for the real hitbox",
		fx.phase == fx.Phase.WINDUP and is_equal_approx(fx.compact, 1.0) and fx.intensity < 0.6
		and not p.attack_area.is_open())
	var before: float = fx.age
	await _tap(false)
	check("Space during LMB cooldown neither restarts the motion nor emits a swing",
		swings.size() == 1 and fx.phase == fx.Phase.WINDUP and fx.age >= before)
	var gate_ok := true
	for i in 40:
		if p.attack_area.is_open(): break
		gate_ok = gate_ok and fx.phase == fx.Phase.WINDUP
		await _ticks(1)
	check("on the first open physics tick the sweep releases, not one tick earlier",
		gate_ok and p.attack_area.is_open() and fx.phase == fx.Phase.CUTTING)
	Input.action_release("move_right")
	# Presentation may update on a physics tick or a rendered frame.
	await get_tree().process_frame
	await get_tree().process_frame
	var mount: Vector3 = p.global_position + Vector3.UP * fx.mount_height
	check("movement carries the stroke; the locked yaw ignores the new movement direction",
		p.global_position.distance_to(initial_pos) > 0.3 and fx.global_position.distance_to(mount) < 0.15
		and absf(angle_difference(fx.global_rotation.y, yaw)) < 0.01)
	await _cooldown()
	check("a miss: no hits or impact sparks; ribbon disappears without reallocating its mesh",
		hits.is_empty() and _spark_count() == sparks and not fx.active and not fx.visible and fx.mesh.get_instance_id() == mesh_id)
	await _tap(false)
	check("after cooldown physical Space commits a fresh sweep", swings.size() == 2 and fx.phase == fx.Phase.WINDUP)
	await _cooldown()

func _auto_and_hits() -> void:
	var starts := swings.size()
	var sparks := _spark_count()
	var e := _dummy(Vector3(1.25, 0, 0))
	var hp := e.health.hp
	for i in 10:
		if swings.size() > starts: break
		await _ticks(1)
	check("real RUN auto-target commits a sweep facing the actual nearest foe", swings.size() == starts + 1
		and swings[-1][1] == e and fx.phase == fx.Phase.WINDUP and absf(angle_difference(fx.global_rotation.y, -PI / 2)) < 0.03)
	await _ticks(19)
	check("one accepted basic swing still inflicts exactly 12 HP and one original impact",
		hits == [12] and hp - e.health.hp == 12 and _spark_count() == sparks + 1)
	p.auto_attack = false
	e.health.grant_invulnerability(1e9)
	await _cooldown()
	sparks = _spark_count()
	hp = e.health.hp
	p.model_root.rotation.y = -PI / 2
	await _tap(true)
	check("an invulnerable opponent does not hide a committed attack", fx.phase == fx.Phase.WINDUP)
	await _cooldown()
	check("a refused hit emits no fake damage, impact spark or landed event", hp == e.health.hp and hits == [12] and _spark_count() == sparks)
	e.queue_free()
	await _ticks(2)

func _while_carrying() -> void:
	var cat: CharacterBody3D = main.spawner.spawn_one(CatRegistry.get_species(CatRegistry.NORMAL))
	cat.global_position = p.global_position + Vector3(0.45, 0, 0)
	cat.state = cat.State.TIRED
	cat._tired_ms = 1e5
	cat.set_physics_process(false)
	p._try_catch()
	for i in 90:
		if p.is_carrying(): break
		await _ticks(1)
	var before_height: float = fx.mount_height
	await _tap(false)
	check("the basic attack still reads while the cat is held: a separate raised sweep, uninterrupted hold",
		p.is_carrying() and cat.get_parent() == p.carry_anchor and fx.visible and fx.phase == fx.Phase.WINDUP
		and fx.mount_height > before_height)
	await _cooldown()
	p._throw_cat()

func _modal_and_lifecycle() -> void:
	await _tap(false)
	RunState.experience.add_xp(RunState.experience.to_next())
	for i in 10:
		if main.level_up.is_open(): break
		await _ticks(1)
	check("real XP decision opens during the windup", main.level_up.is_open() and get_tree().paused and fx.phase == fx.Phase.WINDUP)
	var age: float = fx.age
	var starts := swings.size()
	await _ticks(18)
	check("level-up freezes both hitbox and sweep", not p.attack_area.is_open() and fx.phase == fx.Phase.WINDUP
		and is_equal_approx(fx.age, age))
	main.level_up.choose(0)
	for i in 30:
		if p.attack_area.is_open(): break
		await _ticks(1)
	check("choosing resumes the same swing, without a second commit", not get_tree().paused
		and p.attack_area.is_open() and fx.phase == fx.Phase.CUTTING and swings.size() == starts)
	Pause.request(&"dagger_test")
	age = fx.age
	await _ticks(18)
	check("menu pause freezes a released cut too", fx.phase == fx.Phase.CUTTING and is_equal_approx(fx.age, age))
	Pause.release(&"dagger_test")
	await _cooldown()
	var target := _dummy(Vector3(0, 0, -1.25))
	p.model_root.rotation.y = 0.0
	var hp_before := target.health.hp
	var expected: int = p.attack_area.damage
	var prior_hits := hits.size()
	await _tap(false)
	check("a swing is armed before a cinematic takes control", fx.phase == fx.Phase.WINDUP)
	p.control_enabled = false
	p.auto_attack = true
	starts = swings.size()
	for i in 30:
		if p.attack_area.is_open(): break
		await _ticks(1)
	check("losing input mid-commit does not hide a real damage window", p.attack_area.is_open() and fx.phase == fx.Phase.CUTTING)
	await _cooldown()
	await _tap(false)
	await _ticks(15)
	check("already-committed hit still lands once; neither manual nor auto starts under lost control",
		hp_before - target.health.hp == expected and hits.size() == prior_hits + 1 and swings.size() == starts and not fx.visible)
	target.queue_free()
	await _ticks(2)
	p.auto_attack = false
	p.control_enabled = true
	await _tap(true)
	check("a fresh attack is armed before death", fx.phase == fx.Phase.WINDUP)
	var before_hits := hits.size()
	p.health._invuln_left = 0.0
	p.health.apply_damage(p.health.hp)
	await _ticks(20)
	check("death in windup: DEFEAT, no damage window, cut or extra hit",
		main.flow.state_name() == "DEFEAT" and not fx.visible and not p.attack_area.is_open() and hits.size() == before_hits)
	var old: WeakRef = weakref(fx)
	await _start()
	check("recreated run has a single idle ribbon; the previous node is gone",
		old.get_ref() == null and fx != null and not fx.active and not fx.visible and swings.is_empty())
	await _tap(false)
	check("new player accepts its first attack normally", fx.phase == fx.Phase.WINDUP and swings.size() == 1)
	RunState.begin_run(RunState.Mode.RUN, 428)
	await _ticks(18)
	check("a run reset on a surviving player clears the old ribbon without a stale release", not fx.visible and not fx.active and swings.size() == 1)
