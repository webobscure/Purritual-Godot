class_name InputHintsJourneyTree
extends "res://tests/newcomer_journey.gd"
## F5 -> settings capture -> real grimoire -> actual practice catch. Isolated by
## test-newcomer.sh; accidental invocation in a player's profile cannot edit controls.
func mouse_button(button: MouseButton) -> void:
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = button
		e.pressed = down
		Input.parse_input_event(e)
		Input.flush_buffered_events()
		await ticks(2)

func pad_button(button: JoyButton) -> void:
	for down in [true, false]:
		var e := InputEventJoypadButton.new()
		e.button_index = button
		e.pressed = down
		Input.parse_input_event(e)
		Input.flush_buffered_events()
		await ticks(2)

func _find_catch_prompt(game: Node, hud: Node) -> bool:
	for i in 1200:
		if hud.carry_label.visible and game.player.catch_candidate() != null:
			_stop_moving()
			return hud.carry_label.text == ("G  ПОЙМАТЬ" if requested_language == "ru" else "G CATCH")
		var nearest := INF
		var goal := Vector3.ZERO
		for cat: Node3D in get_nodes_in_group("cats"):
			if not cat.is_available(): continue
			var diff: Vector3 = cat.global_position - game.player.global_position
			if diff.length_squared() < nearest:
				nearest = diff.length_squared()
				goal = diff
		movement(goal)
		await ticks(1)
	_stop_moving()
	return false

func _journey() -> void:
	if not expect(_isolated(), "no control writes outside a disposable profile"): return
	requested_language = OS.get_environment("PURRITUAL_JOURNEY_LANGUAGE")
	language = root.get_node("Language")
	root.size = Vector2i(800, 600) if requested_language == "en" else Vector2i(1280, 720)
	var game := await arrival(MAIN)
	await ticks(4)
	var guide: Node = game.get_node("FirstRunGuide")
	if not expect(guide.is_open(), "F5 opened grimoire"): return
	if language.current != requested_language:
		if not await click(guide._language): return
	await key(KEY_ESCAPE)
	if not await hunt(game): return
	var hud: Node = get_first_node_in_group("hud")
	var menu: Node = game.get_node("PauseMenu")
	await key(KEY_ESCAPE)
	if not await click(menu.find_child("Settings", true, false)): return
	if not await click(menu.find_child("Controls", true, false)): return
	if not await click(menu.find_child("BindKey_interact", true, false)): return
	await key(KEY_G)
	if not expect(root.get_node("InputSetup").key_name(&"interact") == "G" and "G" in hud.hints.text, "captured physical G updates the live startup hint behind the pause"): return
	if not await click(menu.find_child("BindNext", true, false)): return
	if not await click(menu.find_child("BindKey_dash", true, false)): return
	await key(KEY_V)
	if not expect(hud._dash_name.text.begins_with("V"), "the live dash plate now names V"): return
	if not await click(menu.find_child("BindNext", true, false)): return
	if not await click(menu.find_child("BindMouse_ritual_cast", true, false)): return
	await mouse_button(MOUSE_BUTTON_MIDDLE)
	var middle := "СКМ" if requested_language == "ru" else "MMB"
	if not expect(middle in hud._cast_name.text and "C" in hud._cast_name.text, "cast plate has real mouse and keyboard alternatives"): return
	if not await click(menu.find_child("BindBack", true, false)): return
	await key(KEY_ESCAPE) # Settings -> pause menu.
	if not await click(menu._guide): return
	await key(KEY_RIGHT)
	if not expect(guide._key.text == "G" and guide._body.text.count("G") >= 2, "remapped catch / throw is on the offering page"): return
	await key(KEY_RIGHT)
	if not expect(middle in guide._key.text and "V" in guide._action.text, "remapped action keys in grimoire"): return
	if not await click(guide._language): return
	if not expect(("MMB" if requested_language == "ru" else "СКМ") in guide._key.text and "V" in guide._action.text and guide.page_index == 2, "visible page changes language without losing the bindings or turning a page"): return
	if not await click(guide._language): return
	var has_pad := root.has_node("GamepadControls")
	if has_pad:
		await pad_button(JOY_BUTTON_RIGHT_SHOULDER)
		if not expect(guide._key.text == "RB  ·  LB" and ("правым стиком" if requested_language == "ru" else "right stick") in guide._body.text and "Start" in guide._help.text and paused and guide.page_index == 2, "physical pad changes open page without a cursor, duplicate button, or lost pause"): return
	for sz in [Vector2i(800, 600), Vector2i(1280, 720)]:
		root.size = sz
		await ticks(4)
		var book: Rect2 = guide._book.get_global_rect()
		if not expect(book.encloses(guide._key.get_global_rect()) and guide._body.get_line_count() <= guide._body.get_visible_line_count() and
				guide._body.position.y + guide._body.size.y <= guide._key.position.y + 0.1 and guide._note.position.y + guide._note.size.y <= guide._rule.position.y + 0.1,
				"combat page fits %s / %s" % [sz, requested_language]): return
	await key(KEY_ESCAPE)
	await key(KEY_ESCAPE)
	if not expect(await _find_catch_prompt(game, hud), "a loose cat in the live hunt shows the new catch button before pressing it"): return
	await key(KEY_ESCAPE)
	if not await click(menu.find_child("PracticeClearing", true, false)): return
	if not await click(menu.find_child("PracticeStart", true, false)): return
	var yard := await arrival(YARD)
	await ticks(5)
	var panel: Node = yard.get_node("TrainingHUD")
	var sign: Label3D = yard.get_node("PracticeEffigy").sign
	if not expect(("Нажми G" if requested_language == "ru" else "Press G") in panel.instruction.text and middle in sign.text, "practice instructions and effigy inherit current controls"): return
	await key(KEY_E)
	await ticks(42)
	if not expect(not yard.get_node("Player").is_carrying(), "former catch key cannot catch the practice cat"): return
	await key(KEY_G)
	await ticks(42)
	if not expect(yard.get_node("Player").is_carrying() and ("Нажми G" if requested_language == "ru" else "press G") in panel.instruction.text, "new physical G catches and is also shown for the throw"): return
	if has_pad:
		await pad_button(JOY_BUTTON_LEFT_STICK)
		if not expect(("правый стик" if requested_language == "ru" else "right stick") in panel.instruction.text and "RB" in sign.text and "LB" in sign.text, "in-place pad switch updates carried-cat coaching and both effigy keycaps"): return
		await key(KEY_V)
		if not expect("G" in panel.instruction.text and middle in sign.text, "keyboard input returns to actual keyboard/mouse bindings"): return
	print("checks: %d    failures: 0\nRESULT: ALL PASS (%s)" % [checks, requested_language])
	quit(0)
