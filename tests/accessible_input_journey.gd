class_name AccessibleInputJourneyTree
extends "res://tests/gamepad_menu_journey.gd"
## Read the live world to steer. Only submit physical input: no changes to world,
## cat, RNG, pause, rewards, settings or controls except through the actual UI.
## One fresh keyboard run and one process reload/gamepad run per language.
var stage := ""
var access: Node
var pad: Node
var audio: Node
var moves := Vector2.ZERO
var aims := Vector2.ZERO

func _journey() -> void:
	if not expect(_isolated(), "disposable F5 profile only"): return
	stage = OS.get_environment("PURRITUAL_ACCESS_STAGE")
	requested_language = OS.get_environment("PURRITUAL_JOURNEY_LANGUAGE")
	if not expect(stage in ["keyboard", "pad"] and requested_language in ["en", "ru"], "known test stage and locale"): return
	root.size = Vector2i(800, 600)
	language = root.get_node("Language")
	run_state = root.get_node("RunState")
	events = root.get_node("Events")
	access = root.get_node("Accessibility")
	pad = root.get_node("GamepadControls")
	audio = root.get_node("AudioManager")
	var game := await arrival(MAIN)
	if game == null: return
	await ticks(6)
	var guide: Node = game.get_node("FirstRunGuide")
	var menu: Node = game.get_node("PauseMenu")
	if not expect(run_state.is_ordinary_clearing() and root.size == Vector2i(800, 600), "real RUN at 800×600 without a scene override"): return
	if stage == "keyboard":
		if not expect(guide.is_open() and paused and not FileAccess.file_exists(access.FILE) and not FileAccess.file_exists("user://controls_v1.json"), "new profile opens the grimoire with no fabricated preferences"): return
		if language.current != requested_language:
			await press(UP)
			if not await reach(guide._language, LEFT, 3): return
			await press(A)
		await key(KEY_ESCAPE)
		if not await hunt(game) or not await _configure(game, menu): return
	else:
		if not expect(not guide.is_open() and guide.has_seen_guide() and language.current == requested_language, "fresh process restores locale and guide progress"): return
		if not await hunt(game): return
		if not _prefs(): return
		await press(START)
		if not await reach(menu._settings): return
		await press(A)
		var large := menu.find_child("LargeText", true, false) as BaseButton
		var cursor := menu.find_child("LargeCursor", true, false) as BaseButton
		var motion := menu.find_child("MotionEffects", true, false) as BaseButton
		if not expect(is_instance_valid(large) and is_instance_valid(cursor) and is_instance_valid(motion) and large.button_pressed and cursor.button_pressed and motion.button_pressed, "persisted options appear enabled on the real Settings page"): return
		await press(B)
		await press(B)
	if not _prefs(): return
	var hud: Node = get_first_node_in_group("hud")
	if not expect(not paused and game.player.control_enabled and hud.hp_label.is_visible_in_tree() and root.get_visible_rect().grow(1).encloses(hud.hp_label.get_global_rect()), "large HP remains visible as live play resumes"): return
	# Muting audio must not make a committed spell or its countdown unreadable.
	if stage == "pad": await press(JOY_BUTTON_LEFT_SHOULDER)
	else: await key(KEY_C)
	await ticks(18)
	var cast: Label = hud._cast_name
	var cooldown: Label = hud._cast_status
	if not expect(game.player.ritual_cast.remaining > 0.0 and hud._cast_bar.value < 1.0 and cast.is_visible_in_tree() and
			cooldown.is_visible_in_tree() and cooldown.text.left(1).is_valid_int() and
			root.get_visible_rect().encloses(cast.get_global_rect()) and root.get_visible_rect().encloses(cooldown.get_global_rect()) and
			not cast.get_global_rect().intersects(cooldown.get_global_rect()),
			"muted real cast still shows its key and live cooldown separately inside the viewport"): return
	if not await _deliver(game, hud, stage == "pad"): return
	if not await _restart(game, stage == "pad"): return
	print("checks: %d    failures: 0\nRESULT: ALL PASS (%s/%s)" % [checks, requested_language, stage])
	quit(0)

func _prefs() -> bool:
	return expect(access.get("large_text") == true and access.reduced and access.get("large_cursor") == true and
			audio.volume(&"master") == 0 and AudioServer.is_bus_mute(0) and root.get_node("InputSetup").key_name(&"interact") == "G",
			"large text, reduced effects, outlined cursor, master mute and physical G all active")

func _select(button: BaseButton) -> bool:
	if not expect(is_instance_valid(button) and not button.disabled, "enabled menu choice exists"): return false
	if not await reach(button): return false
	await press(A)
	return true

func _configure(game: Node, menu: Node) -> bool:
	var hud: Node = get_first_node_in_group("hud")
	var normal_font: int = hud.hp_label.get_theme_font_size("font_size")
	await key(KEY_ESCAPE)
	if not await _select(menu._settings): return false
	for id in ["MotionEffects", "LargeText", "LargeCursor"]:
		var button := menu.find_child(id, true, false) as BaseButton
		if not await _select(button): return false
		await ticks(3)
		if not expect(button.button_pressed and paused and menu.is_open(), "enabled %s within the same pause" % id): return false
	if not expect(hud.hp_label.get_theme_font_size("font_size") > normal_font, "live HP font actually grew"): return false
	var sound := menu.find_child("AudioOptions", true, false) as BaseButton
	if not await click(sound): return false
	var master := menu.find_child("AudioSettings", true, false).find_child("Master", true, false)
	var lower := master.get_node("Lower") as BaseButton
	if not await click(lower): return false
	if not await reach(lower): return false
	for i in 9: await press(A)
	if not expect(audio.volume(&"master") == 0 and AudioServer.is_bus_mute(0), "real audio controls muted the shared Master bus"): return false
	await press(B)
	if not expect(sound.has_focus() and menu._settings_page.visible and paused, "leaving Audio restores its calling button"): return false
	if not await click(menu._controls): return false
	var binding := menu.find_child("BindKey_interact", true, false) as BaseButton
	if not await click(binding): return false
	await key(KEY_G)
	if not expect(root.get_node("InputSetup").key_name(&"interact") == "G" and binding.has_focus() and menu._bindings.listening == -1, "physical G saved and capture returns to its row"): return false
	# Both are normally combat inputs. While a settings modal owns focus neither
	# may start a swing or a catch, even after the active-device hints refresh.
	await press(JOY_BUTTON_RIGHT_SHOULDER)
	if not expect(pad.pad_active and binding.has_focus() and "RS" in hud.hints.text and "LB" in hud._cast_name.text and paused and not game.player.is_swinging(), "switch to gamepad: same focused control, correct hints and no attack"): return false
	await key(KEY_G)
	if not expect(not pad.pad_active and binding.has_focus() and "G" in hud.hints.text and paused and game.player.catch_target() == null and not game.player.is_carrying(), "switch back: G hints, no world interaction or focus loss"): return false
	await key(KEY_ESCAPE)
	await key(KEY_ESCAPE)
	await key(KEY_ESCAPE)
	return expect(not menu.is_open() and not paused and language.current == requested_language, "return to the same live hunt")

func _steer(v: Vector3, player: Node, use_pad: bool) -> void:
	v.y = 0.0
	if not use_pad:
		movement(v)
		return
	var local := v.rotated(Vector3.UP, -float(player._camera_yaw))
	_send_stick(Vector2(local.x, local.z).normalized(), false)

func _send_stick(v: Vector2, aim: bool) -> void:
	var old := aims if aim else moves
	for i in 2:
		if is_equal_approx(old[i], v[i]): continue
		var event := InputEventJoypadMotion.new()
		event.device = 0
		event.axis = (JOY_AXIS_RIGHT_X if i == 0 else JOY_AXIS_RIGHT_Y) if aim else (JOY_AXIS_LEFT_X if i == 0 else JOY_AXIS_LEFT_Y)
		event.axis_value = v[i]
		Input.parse_input_event(event)
	Input.flush_buffered_events()
	if aim: aims = v
	else: moves = v

func _walk(p: Node3D, at: Vector3, tolerance: float, use_pad: bool) -> bool:
	for i in 1200:
		var diff := at - p.global_position
		diff.y = 0
		if diff.length() <= tolerance:
			_steer(Vector3.ZERO, p, use_pad)
			await ticks(4)
			return true
		_steer(diff, p, use_pad)
		await ticks(1)
	_steer(Vector3.ZERO, p, use_pad)
	return false

func _deliver(game: Node, hud: Node, use_pad: bool) -> bool:
	var p: Node3D = game.player
	events.offering_made.connect(func(r: Dictionary) -> void: receipts.append(r.duplicate(true)))
	var started := [0]
	p.catch_started.connect(func(_target: Node3D, _s: float) -> void: started[0] += 1)
	var checked_old := false
	var hint_seen := false
	for i in 1800:
		if p.is_carrying() or not p.health.is_alive(): break
		var cat: Node3D = p.catch_target()
		if not is_instance_valid(cat):
			var nearest := INF
			for c: Node3D in get_nodes_in_group("cats"):
				if not c.is_available(): continue
				var d := p.global_position.distance_squared_to(c.global_position)
				if d < nearest:
					nearest = d
					cat = c
		if is_instance_valid(cat):
			var diff := cat.global_position - p.global_position
			_steer(diff if diff.length() > 0.65 else Vector3.ZERO, p, use_pad)
			if p.catch_candidate() != null and p.catch_target() == null:
				if not hint_seen:
					var action := "A" if use_pad else "G"
					hint_seen = hud.carry_label.is_visible_in_tree() and hud.carry_label.text == (action + "  ПОЙМАТЬ" if requested_language == "ru" else action + " CATCH") and root.get_visible_rect().grow(1).encloses(hud.carry_label.get_global_rect())
				if not checked_old and not use_pad:
					await key(KEY_E)
					if not expect(started == [0] and p.catch_target() == null and not p.is_carrying(), "former E cannot start a real capture"): return false
					checked_old = true
				elif hint_seen:
					if use_pad: await press(A)
					else: await key(KEY_G)
		await ticks(1)
	_steer(Vector3.ZERO, p, use_pad)
	if not expect(hint_seen and p.is_carrying() and started[0] > 0 and run_state.ledger.offerings == 0 and game.pit.energy == 0, "localized action hint led to a real caught cat without scoring"): return false
	var start := p.global_position
	var approach := Vector3.ZERO
	var axis_i := 0 if absf(start.x) > absf(start.z) else 2
	approach[axis_i] = 10.0 * signf(start[axis_i])
	if not expect(await _walk(p, approach, 0.42, use_pad), "carried the cat onto the approach"): return false
	if not expect(await _walk(p, Vector3.ZERO, 7.0, use_pad), "carried the cat into throwing range"): return false
	if use_pad:
		var dir := (-p.global_position).rotated(Vector3.UP, -float(p._camera_yaw))
		_send_stick(Vector2(dir.x, dir.z).normalized(), true)
		await ticks(6)
	var action := "A" if use_pad else "G"
	var preview := action + ("  БРОСИТЬ В ЯМУ · ДАТЬ ЭНЕРГИЮ" if requested_language == "ru" else "  THROW INTO PIT · FEED RITUAL")
	if not expect(hud.carry_label.is_visible_in_tree() and hud.carry_label.text == preview and
			root.get_visible_rect().grow(1).encloses(hud.carry_label.get_global_rect()),
			"real lined-up throw hint visible with the active binding: %s" % hud.carry_label.text): return false
	if use_pad:
		await press(A)
		_send_stick(Vector2.ZERO, true)
	else:
		await key(KEY_G)
	await ticks(95)
	return expect(not p.is_carrying() and receipts.size() == 1 and receipts[0].get("source") == &"manual_throw" and receipts[0].get("before") == 0 and
			receipts[0].get("after") == game.pit.energy and game.pit.energy > 0 and run_state.ledger.deliveries == 1 and run_state.ledger.offerings == 1,
			"one physical throw, one pit receipt, +%d energy" % game.pit.energy)

func _restart(game: Node, use_pad: bool) -> bool:
	var menu: Node = game.get_node("PauseMenu")
	var n: int = run_state.run_number
	if use_pad: await press(START)
	else: await key(KEY_ESCAPE)
	var at: Vector3 = game.player.global_position
	if not expect(paused and menu.is_open() and menu._resume.has_focus(), "pause after the marked offering focuses Resume"): return false
	await press(JOY_BUTTON_LEFT_SHOULDER)
	if not expect(paused and menu._resume.has_focus() and is_zero_approx(game.player.ritual_cast.remaining) and game.player.global_position.distance_to(at) < 0.001, "switching inputs while paused cannot fire the spell or move"): return false
	if use_pad:
		if not await reach(menu._restart): return false
		await press(A)
	else: await key(KEY_R)
	for i in 100:
		if run_state.run_number == n + 1 and is_instance_valid(current_scene) and current_scene.scene_file_path == MAIN: break
		await ticks(1)
	var fresh: Node = current_scene
	if not expect(run_state.run_number == n + 1 and is_instance_valid(fresh) and not paused and not fresh.get_node("FirstRunGuide").is_open(), "restart creates exactly one ordinary run"): return false
	if not await hunt(fresh): return false
	return expect(run_state.ledger.offerings == 0 and run_state.ledger.deliveries == 0 and fresh.pit.energy == 0 and fresh.player.health.hp == fresh.player.health.max_hp and
			not fresh.player.is_carrying() and not fresh.player.is_swinging() and fresh.player.ritual_cast.remaining == 0.0 and root.get_node("InputSetup").key_name(&"interact") == "G" and
			access.reduced and access.get("large_text") == true and access.get("large_cursor") == true and AudioServer.is_bus_mute(0), "new run resets gameplay only, preserving the accessible controls")
