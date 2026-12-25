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
		await _cursor_inputs()
		await _cursor_auto_buffer()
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
## A synthetic OS mouse position is in window coordinates. Godot converts through
## the final viewport transform before the player's unhandled_input sees it.
func _window_position(world: Vector3) -> Vector2:
	var cam := get_viewport().get_camera_3d()
	return get_viewport().get_final_transform() * cam.unproject_position(world)

func _mouse_button(button: MouseButton, down: bool, world: Vector3) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = button
	e.position = _window_position(world) if world.is_finite() else Vector2(640, 360)
	e.global_position = e.position
	e.pressed = down
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func _move_cursor(world: Vector3) -> void:
	var e := InputEventMouseMotion.new()
	e.position = _window_position(world)
	e.global_position = e.position
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func _button(mouse: bool, down: bool, world: Vector3 = Vector3.INF) -> void:
	if mouse:
		_mouse_button(MOUSE_BUTTON_LEFT, down, world)
	else:
		var e := InputEventKey.new()
		e.physical_keycode = KEY_SPACE
		e.keycode = KEY_SPACE
		e.pressed = down
		Input.parse_input_event(e)
	Input.flush_buffered_events()

func _tap(mouse: bool, world: Vector3 = Vector3.INF) -> void:
	# Godot stamps OS events for its input (idle) step, not the pre-physics signal.
	await get_tree().process_frame
	_button(mouse, true, world)
	_button(mouse, false, world)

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
	await _tap(true, p.global_position + Vector3.FORWARD.rotated(Vector3.UP, yaw) * 3.0)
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
	await _tap(true, e.global_position)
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

## D15-C: the real unhandled_input path, using different aspect ratios. The target
## behind the original facing is a real Enemy/Health, so visual rotation alone can't pass.
func _cursor_inputs() -> void:
	for window_size in [Vector2i(800, 600), Vector2i(1280, 720)]:
		get_window().size = window_size
		await _start()
		p.auto_attack = false
		await get_tree().process_frame
		await get_tree().process_frame
		var tag := str(window_size)
		check(tag + ": real viewport size applied", get_window().size == window_size)
		var right := _dummy(Vector3(1.25, 0, 0))
		var left := _dummy(Vector3(-1.25, 0, 0))
		var right_hp := right.health.hp
		var left_hp := left.health.hp
		p.model_root.rotation.y = PI / 2.0
		await _ticks(2)
		await get_tree().process_frame
		_mouse_button(MOUSE_BUTTON_LEFT, true, right.global_position)
		var nominal_cooldown := 1000.0 / RunState.value(RunState.ATTACK_SPEED)
		check(tag + ": LMB commits one aim opposite to original facing, with the original cooldown",
			swings.size() == 1 and absf(angle_difference(swings[0][0], -PI / 2.0)) < 0.02
			and absf(angle_difference(p.attack_yaw, -PI / 2.0)) < 0.02
			and absf(p._attack_cooldown - nominal_cooldown) < 0.1 and fx.phase == fx.Phase.WINDUP)
		# A second physical press and mouse motion toward the other enemy may not
		# redirect a committed swing or consume another cooldown.
		var old_cd: float = p._attack_cooldown
		_mouse_button(MOUSE_BUTTON_LEFT, false, left.global_position)
		_mouse_button(MOUSE_BUTTON_LEFT, true, left.global_position)
		_move_cursor(left.global_position)
		check(tag + ": moving mouse and pressing again mid-windup does not retarget",
			swings.size() == 1 and absf(angle_difference(p.attack_yaw, -PI / 2.0)) < 0.02
			and is_equal_approx(p._attack_cooldown, old_cd))
		await _ticks(19)
		check(tag + ": aimed LMB hits only the target at the mouse for 12",
			right.health.hp == right_hp - 12 and left.health.hp == left_hp and hits == [12]
			and absf(angle_difference(fx.global_rotation.y, -PI / 2.0)) < 0.03)
		await _cooldown()
		# Keep that click held after it becomes ready; moving the mouse and pressing a
		# noncombat key must not synthesize a fresh attack. This is separate from auto.
		await get_tree().process_frame
		_move_cursor(left.global_position)
		for down in [true, false]:
			var unrelated := InputEventKey.new()
			unrelated.physical_keycode = KEY_U
			unrelated.keycode = KEY_U
			unrelated.pressed = down
			Input.parse_input_event(unrelated)
			Input.flush_buffered_events()
		await _ticks(8)
		check(tag + ": held LMB plus unrelated motion and key events stays one swing",
			swings.size() == 1 and not fx.active and p._attack_cooldown <= 0.0)
		_mouse_button(MOUSE_BUTTON_LEFT, false, left.global_position)
		await _ticks(1)
		# Echoed key repeat is not a fresh press; physical Space still uses facing.
		p.model_root.rotation.y = PI / 2.0
		var echo := InputEventKey.new()
		echo.physical_keycode = KEY_SPACE
		echo.keycode = KEY_SPACE
		echo.pressed = true
		echo.echo = true
		Input.parse_input_event(echo)
		Input.flush_buffered_events()
		_button(false, false)
		await _ticks(1)
		check(tag + ": key echo at ready cooldown cannot start a second swing", swings.size() == 1)
		_move_cursor(right.global_position)
		await _tap(false)
		await _ticks(19)
		check(tag + ": physical Space still strikes model facing, not the mouse",
			swings.size() == 2 and absf(angle_difference(swings[-1][0], PI / 2.0)) < 0.02
			and right.health.hp == right_hp - 12 and left.health.hp == left_hp - 12 and hits == [12, 12])
		await _cooldown()
		# The existing wide rectangular blade hitbox can touch bodies alongside its
		# origin; isolate this fallback miss with both victims well outside the box.
		right.global_position = p.global_position + Vector3(3.5, 0, 0)
		left.global_position = p.global_position + Vector3(-3.5, 0, 0)
		await _ticks(2)
		p.model_root.rotation.y = PI
		await get_tree().process_frame
		check(tag + ": invalid aim deterministically falls back to facing",
			p.ritual_cast_direction_at(Vector2.INF).dot(Vector3.BACK) > 0.999)
		# Mouse exactly at the feet has no horizontal aim; reuse the facing direction.
		await _tap(true, p.global_position)
		check(tag + ": mouse directly at player falls back to facing without NaN",
			swings.size() == 3 and is_finite(p.attack_yaw) and absf(angle_difference(p.attack_yaw, PI)) < 0.03)
		await _cooldown()
		check(tag + ": a fallback cast has no phantom hit", hits == [12, 12])
		# Same physical RMB projection must still drive magic, not the basic attack.
		var magic := _dummy(Vector3(0, 0, -3.2))
		magic.state = Enemy.State.CHASE
		magic.set_active(true)
		magic.set_physics_process(false)
		p.model_root.rotation.y = PI
		await get_tree().process_frame
		_mouse_button(MOUSE_BUTTON_RIGHT, true, magic.global_position)
		_mouse_button(MOUSE_BUTTON_RIGHT, false, magic.global_position)
		check(tag + ": RMB aims the existing magic toward cursor, independently of dagger",
			p.ritual_cast.pending and p.ritual_cast.direction.dot(Vector3.FORWARD) > 0.99
			and swings.size() == 3 and not fx.active)
		await _ticks(25)
		check(tag + ": aimed magic still gives exactly one 16 HP hit, no basic attack",
			magic.health.hp == 14 and p.ritual_cast.last_hit_count == 1 and hits == [12, 12] and swings.size() == 3)
		magic.queue_free()
		await _ticks(2)
		# Auto attacks retain nearest-target selection independently of mouse heading.
		right.global_position = p.global_position + Vector3(1.7, 0, 0)
		left.global_position = p.global_position + Vector3(-1.15, 0, 0)
		_move_cursor(right.global_position)
		p.auto_attack = true
		for i in 12:
			if swings.size() > 3: break
			await _ticks(1)
		check(tag + ": auto attack still turns to nearest target, not cursor",
			swings.size() == 4 and swings[-1][1] == left
			and absf(angle_difference(p.attack_yaw, PI / 2.0)) < 0.03)
		p.auto_attack = false
		await _ticks(19)
		check(tag + ": auto attack hits only nearer target for original 12",
			left.health.hp == left_hp - 24 and right.health.hp == right_hp - 12 and hits == [12, 12, 12])

## In RUN, automatic attacks would otherwise take every ready physics tick in a
## crowd. A single recent click gets priority at the next ready tick, not free damage.
func _wait_swings(count: int, limit: int = 180) -> int:
	var elapsed := 0
	while swings.size() < count and elapsed < limit:
		await _ticks(1)
		elapsed += 1
	return elapsed

func _cursor_auto_buffer() -> void:
	await _start()
	var front := _dummy(Vector3(0, 0, -1.15))
	var back := _dummy(Vector3(0, 0, 1.65))
	for e in [front, back]:
		e.health.max_hp = 1000
		e.health.hp = 1000
	p.auto_attack = true
	await _wait_swings(1, 15)
	check("crowd: ordinary nearest auto attack is already committed", swings.size() == 1 and swings[0][1] == front)
	var first_cd: float = p._attack_cooldown
	await get_tree().process_frame
	_mouse_button(MOUSE_BUTTON_LEFT, true, p.global_position + Vector3.RIGHT * 3.0)
	check("blocked LMB during auto cadence remembers a bounded one-shot aim without attacking",
		swings.size() == 1 and p._manual_aim_left > 0.0 and p._manual_aim_left <= 0.5
		and absf(angle_difference(p._manual_aim_yaw, -PI / 2.0)) < 0.03 and p._attack_cooldown <= first_cd)
	_mouse_button(MOUSE_BUTTON_LEFT, false, back.global_position)
	var cd: float = p._attack_cooldown
	_mouse_button(MOUSE_BUTTON_LEFT, true, back.global_position)
	check("latest actual click replaces pending aim, does not restart the auto cooldown",
		swings.size() == 1 and absf(angle_difference(p._manual_aim_yaw, PI)) < 0.03
		and is_equal_approx(p._attack_cooldown, cd))
	Pause.request(&"dagger_cursor_test")
	var before_left: float = p._manual_aim_left
	await _ticks(40)
	_mouse_button(MOUSE_BUTTON_LEFT, false, front.global_position)
	_mouse_button(MOUSE_BUTTON_LEFT, true, front.global_position)
	check("paused tree neither spends cooldown or pending game time nor accepts a new aim",
		swings.size() == 1 and is_equal_approx(p._attack_cooldown, cd)
		and is_equal_approx(p._manual_aim_left, before_left) and absf(angle_difference(p._manual_aim_yaw, PI)) < 0.03)
	Pause.release(&"dagger_cursor_test")
	var expected_ticks := ceili(cd / (1000.0 / Engine.physics_ticks_per_second))
	var elapsed := await _wait_swings(2, 60)
	check("pending manual aim wins next READY physics tick, preserving ordinary cadence",
		swings.size() == 2 and swings[-1][1] == null and absf(angle_difference(swings[-1][0], PI)) < 0.03
		and absi(elapsed - expected_ticks) <= 1 and p._manual_aim_left <= 0.0)
	await _ticks(19)
	check("buffered aim actually hits opposite victim, never earlier or extra hit",
		front.health.hp == 988 and back.health.hp == 988 and hits == [12, 12])
	# The mouse was held during the buffered swing. No repeat: subsequent actual
	# automatic target selection is again nearest.
	await _wait_swings(3, 60)
	check("after the single buffered swing, holding LMB does not override the next auto",
		swings.size() == 3 and swings[-1][1] == front and p._manual_aim_left <= 0.0)
	_mouse_button(MOUSE_BUTTON_LEFT, false, back.global_position)
	await get_tree().process_frame
	_mouse_button(MOUSE_BUTTON_LEFT, true, back.global_position)
	_mouse_button(MOUSE_BUTTON_LEFT, false, back.global_position)
	check("next blocked press installs one new intent", p._manual_aim_left > 0.0)
	p.control_enabled = false
	check("losing control clears pending intent immediately", p._manual_aim_left <= 0.0)
	await _ticks(3)
	p.control_enabled = true
	await _wait_swings(4, 60)
	check("after regaining control an old click cannot override automatic aim",
		swings.size() == 4 and swings[-1][1] == front)
	await get_tree().process_frame
	_mouse_button(MOUSE_BUTTON_LEFT, true, back.global_position)
	_mouse_button(MOUSE_BUTTON_LEFT, false, back.global_position)
	check("new intent exists before a run reset", p._manual_aim_left > 0.0)
	RunState.begin_run(RunState.Mode.RUN, 428)
	check("new run clears pending manual aim", p._manual_aim_left <= 0.0)
	await _wait_swings(5, 75)
	check("reset leaves auto on and nearest target unchanged", swings.size() == 5 and swings[-1][1] == front)
	# Expiry is bounded on game time, even if a future balance modifier makes
	# one auto cooldown longer than the one-shot input window.
	RunState.stats.add_modifier(RunState.ATTACK_SPEED, StatBlock.MULT, -0.5, &"dagger_test")
	await _wait_swings(6, 90)
	await get_tree().process_frame
	_mouse_button(MOUSE_BUTTON_LEFT, true, back.global_position)
	_mouse_button(MOUSE_BUTTON_LEFT, false, back.global_position)
	check("slow-cadence click still queues for only a half-second", p._manual_aim_left > 0.0 and p._manual_aim_left <= 0.5)
	await _ticks(34)
	check("unspent intent expires before a long cooldown finishes",
		swings.size() == 6 and p._manual_aim_left <= 0.0 and p._attack_cooldown > 0.0)
	await _wait_swings(7, 90)
	check("expired aim cannot change a later auto attack", swings.size() == 7 and swings[-1][1] == front)
	front.queue_free()
	back.queue_free()
	await _ticks(2)
	await _cooldown()
	# RUN with no target near enough: ordinary manual miss and no hidden queue.
	await _tap(true, p.global_position + Vector3.RIGHT * 3.0)
	var empty_count := swings.size()
	await _tap(true, p.global_position + Vector3.LEFT * 3.0)
	check("without nearby auto competition a blocked manual miss is not buffered",
		swings.size() == empty_count and p._manual_aim_left <= 0.0)
	await _cooldown()
	await _ticks(12)
	check("empty-space extra click never fires later", swings.size() == empty_count)
