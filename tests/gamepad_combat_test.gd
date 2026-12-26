extends "res://tests/run_recap_test.gd"
## Synthetic standard SDL events through the real input pipeline, not a hardware test.
## Enter via the actual pause menu. No mouse or keyboard during the practice sequence.
const YARD := "res://scenes/training/training_clearing.tscn"
var hits: Array[int] = []

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_test_pad.call_deferred()

func _test_pad() -> void:
	var old_lang := Language.current
	Language._apply("en")
	main = MAIN.instantiate()
	main.process_mode = Node.PROCESS_MODE_PAUSABLE
	get_tree().root.add_child(main)
	get_tree().current_scene = main
	await _until_phase("HUNT")
	var p: CharacterBody3D = main.player
	# Both sticks are transformed in camera space, not in the body's local space.
	var yaw: float = p._camera_yaw
	var old_pos := p.global_position
	_stick(false, Vector2.RIGHT * 0.65)
	_stick(true, Vector2.UP)
	await _ticks(10)
	var travel := p.global_position - old_pos
	check("left analog stick moves; independent right stick turns during strafe", travel.dot(Vector3.RIGHT.rotated(Vector3.UP, yaw)) > 0.1
		and p.ritual_cast_facing().dot(Vector3.FORWARD.rotated(Vector3.UP, yaw)) > 0.99)
	_stick(false, Vector2.ZERO)
	_stick(true, Vector2.ZERO)
	await _ticks(15)
	old_pos = p.global_position
	var facing: Vector3 = p.ritual_cast_facing()
	_stick(false, Vector2(0.10, 0.10))
	_stick(true, Vector2(-0.10, -0.10))
	await _ticks(10)
	check("radial rest drift produces neither a step nor a turn", GamepadControls.movement() == Vector2.ZERO
		and GamepadControls.aim(yaw) == Vector3.ZERO and p.global_position.distance_to(old_pos) < 0.06 and p.ritual_cast_facing().dot(facing) > 0.999)
	_stick(false, Vector2.ZERO)
	_stick(true, Vector2.ZERO)
	p.set_camera_yaw(PI / 2)
	_stick(true, Vector2.RIGHT)
	await _ticks(2)
	check("right stick follows a changed camera yaw", p.ritual_cast_facing().dot(Vector3.FORWARD) > 0.99)
	p.set_camera_yaw(yaw)
	_stick(true, Vector2.ZERO)
	_stick(false, Vector2.LEFT)
	_stick(true, Vector2.RIGHT)
	_press(JOY_BUTTON_B)
	check("B dashes along travel, not the opposite aim", p._dash_left > 0 and p._dash_dir.dot(Vector3.LEFT.rotated(Vector3.UP, yaw)) > 0.99)
	_release(JOY_BUTTON_B)
	_stick(false, Vector2.ZERO)
	_stick(true, Vector2.ZERO)
	await _ticks(18)
	var menu: PauseMenu = main.get_node("PauseMenu")
	_tap_pad(JOY_BUTTON_START)
	await _frames(3)
	check("Start pauses the live hunt", menu.is_open() and get_tree().paused)
	_stick(true, Vector2.LEFT)
	_tap_pad(JOY_BUTTON_RIGHT_SHOULDER)
	_tap_pad(JOY_BUTTON_LEFT_SHOULDER)
	await _frames(2)
	check("paused overlay owns input; RB/LB run no combat", not p.is_swinging() and not p.ritual_cast.pending)
	_tap_pad(JOY_BUTTON_START)
	await _ticks(2)
	check("stick held through resume cannot take over aim until released", not get_tree().paused and GamepadControls.aim(yaw) == Vector3.ZERO)
	_stick(true, Vector2.ZERO)
	_stick(true, Vector2.LEFT)
	await _ticks(2)
	check("fresh right-stick deflection restores aim", GamepadControls.aim(yaw).dot(Vector3.LEFT.rotated(Vector3.UP, yaw)) > 0.99)
	var motion := InputEventMouseMotion.new()
	motion.relative = Vector2(4, 1)
	Input.parse_input_event(motion)
	Input.flush_buffered_events()
	check("real pointer motion wins over a held stick", not GamepadControls.pad_active and GamepadControls.aim(yaw) == Vector3.ZERO)
	_stick(true, Vector2.ZERO)
	_tap_pad(JOY_BUTTON_START)
	await _frames(2)
	await _click_recap(menu._guide)
	var book: FirstRunGuide = get_tree().get_first_node_in_group("first_run_guide")
	# The test must not mark the user's ordinary guide as seen.
	book.config_path = "user://gamepad_test_guide_%d.cfg" % OS.get_process_id()
	check("guide overlays the existing paused menu", book.is_open() and menu.is_open() and Pause.holds(book.REASON))
	_tap_pad(JOY_BUTTON_START)
	await _frames(2)
	check("Start closes only topmost guide and returns focus to paused menu", not book.is_open() and menu.is_open()
		and get_tree().paused and Pause.holds(menu.REASON) and not Pause.holds(book.REASON) and menu._guide.has_focus())
	DirAccess.remove_absolute(ProjectSettings.globalize_path(book.config_path))
	await _click_recap(menu._settings)
	for lang in ["en", "ru"]:
		Language._apply(lang)
		for sz in [Vector2i(800, 600), Vector2i(1280, 720)]:
			get_window().size = sz
			await _frames(3)
			var guide := menu.find_child("GamepadReference", true, false) as Label
			var rect := get_viewport().get_visible_rect()
			check("all Settings controls fit, gamepad guide localized %s %s" % [lang, sz], guide.is_visible_in_tree()
				and guide.tr(guide.text).contains("Геймпад" if lang == "ru" else "Gamepad")
				and rect.encloses(menu._settings_page.get_global_rect()) and rect.encloses(guide.get_global_rect()))
	_tap_pad(JOY_BUTTON_START)
	await _frames(2)
	await _click_recap(menu._practice)
	await _click_recap(menu.find_child("PracticeStart", true, false))
	var yard := get_tree().current_scene
	for i in 100:
		if is_instance_valid(yard) and yard.scene_file_path == YARD: break
		await _frames(1)
		yard = get_tree().current_scene
	var entered := is_instance_valid(yard) and yard.scene_file_path == YARD and RunState.mode == RunState.Mode.PRACTICE
	check("real pause-menu entry opened a practice run", entered)
	if entered: await _practice(yard)
	# Exercise the engine disconnect notification seam; no physical device is implied.
	_stick(true, Vector2.RIGHT)
	_stick(false, Vector2.LEFT)
	Input.joy_connection_changed.emit(3, false)
	check("an unrelated disconnect cannot steal the active pad", GamepadControls.pad_active and GamepadControls.movement() != Vector2.ZERO)
	Input.joy_connection_changed.emit(0, false)
	check("active pad disconnect clears ownership", not GamepadControls.pad_active)
	_tap_pad(JOY_BUTTON_RIGHT_STICK)
	check("a subsequent pad button cannot replay disconnected axes", GamepadControls.movement() == Vector2.ZERO and GamepadControls.aim(0) == Vector3.ZERO)
	get_tree().current_scene = self
	Pause.clear_all()
	if is_instance_valid(yard): yard.queue_free()
	await _ticks(3)
	Language._apply(old_lang)
	print("checks: %d    failures: %d\nRESULT: %s" % [checks, failures, "ALL PASS" if failures == 0 else "FAILURES PRESENT"])
	TestExit.quit(get_tree(), 0 if failures == 0 else 1)

func _practice(yard: Node) -> void:
	await _ticks(3)
	var p: CharacterBody3D = yard.get_node("Player")
	var dummy: StaticBody3D = yard.get_node("PracticeEffigy")
	var slate: Health = dummy.get_node("Health")
	slate.damaged.connect(func(amount: int, _hp: int, from: Node) -> void:
		if from == p: hits.append(amount))
	_press(JOY_BUTTON_A)
	await _ticks(42)
	check("A catches the real cat and holding does not release it", p.is_carrying() and yard.cat.is_carried() and yard.landings == 0)
	_release(JOY_BUTTON_A)
	var aim: Vector3 = Vector3(-p.position.x, 0, -p.position.z).normalized()
	_stick(true, _local_stick(p, aim))
	await _ticks(3)
	check("held-cat stream advertises actual right-stick release", p._offering_aim.state != &"hidden" and p._offering_aim.launch_direction.dot(aim) > 0.995)
	_tap_pad(JOY_BUTTON_A)
	await _ticks(100)
	check("second A throws; flight reaches real pit once without RUN rewards", not p.is_carrying() and yard.landings == 1
		and yard.misses == 0 and RunState.ledger.offerings == 0 and RunState.experience.total_xp == 0)
	_stick(true, Vector2.ZERO)
	# Physically travel to both marked stations. No teleport, aim, attack or damage injection.
	var near: Vector3 = dummy.get_node("NearFooting").global_position
	var far: Vector3 = dummy.get_node("FarFooting").global_position
	await _walk(p, near)
	var to: Vector3 = (dummy.global_position - p.global_position).slide(Vector3.UP).normalized()
	check("left stick can walk to the near footing", p.global_position.slide(Vector3.UP).distance_to(near.slide(Vector3.UP)) < 0.42)
	_stick(true, _local_stick(p, to))
	_press(JOY_BUTTON_RIGHT_SHOULDER)
	check("RB commits a real dagger windup, not an instant mark", p.is_swinging() and hits.is_empty())
	_stick(true, _local_stick(p, -to))
	await _ticks(60)
	_release(JOY_BUTTON_RIGHT_SHOULDER)
	check("committed dagger ignores later aim; held RB does not repeat", hits == [p.attack_area.damage] and dummy.dagger_mark.visible)
	_stick(true, Vector2.ZERO)
	await _walk(p, far)
	to = (dummy.global_position - p.global_position).slide(Vector3.UP).normalized()
	check("left stick can reach the distant casting footing", p.global_position.slide(Vector3.UP).distance_to(far.slide(Vector3.UP)) < 0.42)
	_stick(true, _local_stick(p, to))
	_press(JOY_BUTTON_LEFT_SHOULDER)
	check("LB enters real cast commitment before hitting", p.ritual_cast.pending and not dummy.cast_mark.visible)
	_stick(true, _local_stick(p, -to))
	await _ticks(90)
	_release(JOY_BUTTON_LEFT_SHOULDER)
	_stick(true, Vector2.ZERO)
	check("aimed magic hits the far effigy exactly once; player and target intact", hits == [p.attack_area.damage, Balance.RITUAL_CAST_DAMAGE]
		and p.ritual_cast.last_hit_count == 1 and dummy.cast_mark.visible and slate.hp == slate.max_hp and p.health.hp == p.health.max_hp)

func _walk(p: CharacterBody3D, at: Vector3) -> void:
	for i in 180:
		var delta := (at - p.global_position).slide(Vector3.UP)
		if delta.length() < 0.12: break
		_stick(false, _local_stick(p, delta.normalized()) * clampf(delta.length(), 0.40, 1.0))
		await _ticks(1)
	_stick(false, Vector2.ZERO)
	await _ticks(12)

func _local_stick(p: CharacterBody3D, world: Vector3) -> Vector2:
	var v := world.rotated(Vector3.UP, -p._camera_yaw)
	return Vector2(v.x, v.z)

func _stick(right: bool, v: Vector2) -> void:
	for i in 2:
		var e := InputEventJoypadMotion.new()
		e.device = 0
		e.axis = [JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y][i] if right else [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y][i]
		e.axis_value = v[i]
		Input.parse_input_event(e)
		Input.flush_buffered_events()

func _button_state(button: JoyButton, down: bool) -> void:
	var e := InputEventJoypadButton.new()
	e.device = 0
	e.button_index = button
	e.pressed = down
	e.pressure = 1.0 if down else 0.0
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func _press(button: JoyButton) -> void: _button_state(button, true)
func _release(button: JoyButton) -> void: _button_state(button, false)
func _tap_pad(button: JoyButton) -> void:
	_press(button)
	_release(button)
