class_name KeyBindingsJourney
extends "res://tests/newcomer_journey.gd"
## Runs only from test-key-bindings.sh with disposable Linux profiles. Real
## main, ordinary menu controls and physical inputs; no writes to real saves.
var setup: Node
var menu: Node
var sheet: Node

func _initialize() -> void:
	call_deferred("_exercise")

func _exercise() -> void:
	var dir := OS.get_environment("PURRITUAL_BINDING_USER").simplify_path()
	if not expect(DisplayServer.get_name() == "headless" and dir != "" and dir != "." and
			dir == OS.get_user_data_dir().simplify_path() and FileAccess.file_exists("user://.binding-test"), "disposable exact profile"): return
	root.size = Vector2i(800, 600)
	setup = root.get_node("InputSetup")
	run_state = root.get_node("RunState")
	var lang: Node = root.get_node("Language")
	var stage := OS.get_environment("PURRITUAL_BINDING_STAGE")
	var main := await arrival(MAIN)
	if main == null or not await hunt(main): return
	menu = main.get_node("PauseMenu")
	if stage == "corrupt":
		# The previous real reset left the prior complete custom assignment in
		# the backup. 074 restores it, never installs the damaged duplicate.
		var bad=JSON.parse_string(FileAccess.get_file_as_string(setup.FILE+".corrupt"))
		if not expect(setup.key_name(&"interact") == "T" and setup.key_name(&"move_up") == "I" and setup.key_name(&"pause") == "P" and setup.mouse_name(&"ritual_cast") == "MMB" and FileAccess.get_file_as_string(setup.FILE)==FileAccess.get_file_as_string(setup.FILE+".bak") and bad is Dictionary and bad.get("keys",{}).get("interact")==bad.get("keys",{}).get("attack"), "corrupt current restored as the complete prior valid custom assignment; original invalid copy kept"): return
	elif stage in ["future", "oversize"]:
		if not expect(setup.key_name(&"interact") == "E" and setup.key_name(&"move_up") == "W" and setup.mouse_name(&"ritual_cast") == "RMB", "future/unreadable profile ignored as a whole; defaults survive"): return
		var before := FileAccess.get_file_as_string(setup.FILE)
		if not expect(setup.reset_bindings() != OK and setup.rebind_key(&"interact", KEY_T) != OK and FileAccess.get_file_as_string(setup.FILE) == before, "future or unreadable file never downgraded by reset or rebind"): return
	elif stage == "set":
		if not expect(setup.key_name(&"interact") == "E" and setup.mouse_name(&"ritual_cast") == "RMB", "clean default keys"): return
		await key(KEY_ESCAPE)
		if not await click(menu._settings): return
		if not await click(menu._russian): return
		if not await click(menu._controls): return
		sheet = menu._bindings
		if not expect(paused and lang.current == "ru" and "Поймать" in _b("BindKey_interact").text, "live Russian controls in existing pause"): return
		if not await click(_b("BindKey_interact")): return
		var number: int = run_state.run_number
		for blocked: Key in [KEY_W, KEY_R, KEY_F10, KEY_1, KEY_TAB, KEY_ENTER, KEY_UP]:
			await key(blocked)
			if not expect(sheet.listening >= 0 and setup.key_name(&"interact") == "E" and paused and run_state.run_number == number, "conflict or reserved key rejected without changing game: %s" % blocked): return
		await key(KEY_ESCAPE)
		if not expect(sheet.listening == -1 and sheet.is_visible_in_tree() and setup.key_name(&"interact") == "E" and _b("BindKey_interact").has_focus(), "Escape cancels capture safely and restores focus"): return
		if not await click(_b("BindKey_interact")): return
		await key(KEY_T)
		if not expect(setup.key_name(&"interact") == "T" and _b("BindKey_interact").text.ends_with("T"), "binding saved from actual T press"): return
		if not await click(_b("BindNext")) or not await click(_b("BindNext")): return
		if not await click(_b("BindKey_pause")): return
		await key(KEY_P)
		if not expect(setup.key_name(&"pause") == "P" and paused and menu.is_open(), "capture pause key without resuming"): return
		if not await click(_b("BindMouse_ritual_cast")): return
		await _mouse(MOUSE_BUTTON_LEFT, Vector2(32,32))
		if not expect(sheet.listening >= 0 and setup.mouse_name(&"ritual_cast") == "RMB", "mouse conflict rejected, original binding intact"): return
		await _mouse(MOUSE_BUTTON_MIDDLE, Vector2(32,32))
		if not expect(sheet.listening == -1 and setup.mouse_name(&"ritual_cast") == "MMB", "new aimed mouse input saved"): return
		# Enter one more keyboard mapping, keeping the pad/stick added by another system.
		var joy := InputEventJoypadButton.new()
		joy.button_index = JOY_BUTTON_PADDLE4
		InputMap.action_add_event("move_up", joy)
		if not expect(setup.rebind_key(&"move_up", KEY_I) == OK and InputMap.action_has_event("move_up", joy)
				and _physical(&"move_up", KEY_UP) and not _physical(&"move_up", KEY_W), "replace primary only, keep secondary arrow and controller event"): return
		if not await click(_b("BindReset")) or not await click(_b("BindKeep")): return
		if not expect(setup.key_name(&"interact") == "T", "confirmed cancels keep previous assignments"): return
		await key(KEY_P)
		if not expect(menu._settings_page.visible and paused, "new pause key backs out to settings"): return
		await key(KEY_P); await key(KEY_P)
		if not expect(not menu.is_open() and not paused, "new pause key resumes normal run"): return
		await key(KEY_P)
		if not expect(menu.is_open() and paused, "new pause key opens from play"): return
		await key(KEY_ESCAPE)
		if not expect(not menu.is_open() and not paused, "Escape is still a safe fallback"): return
	elif stage == "reload":
		if not expect(setup.key_name(&"interact") == "T" and setup.key_name(&"pause") == "P" and
				setup.key_name(&"move_up") == "I" and setup.mouse_name(&"ritual_cast") == "MMB", "second process reads whole saved assignment"): return
		await key(KEY_P)
		if not await click(menu._practice): return
		if not await click(menu.find_child("PracticeStart", true, false)): return
		var yard := await arrival(YARD)
		if yard == null: return
		await ticks(3)
		var p: Node = yard.get_node("Player")
		await _mouse(MOUSE_BUTTON_RIGHT, Vector2(400, 250))
		if not expect(p.ritual_cast.remaining == 0.0, "former mouse button no longer casts"): return
		await _mouse(MOUSE_BUTTON_MIDDLE, Vector2(400, 250))
		if not expect(p.ritual_cast.remaining > 0.0, "remapped mouse starts the normal aimed cast"): return
		await key(KEY_E); await ticks(35)
		if not expect(not p.is_carrying() and yard.cat.is_available(), "old physical E no longer catches"): return
		for down in [true, false]:
			var e := InputEventKey.new()
			e.physical_keycode = KEY_T
			e.keycode = KEY_Y # Different logical layout, identical physical key.
			e.pressed = down
			Input.parse_input_event(e); Input.flush_buffered_events()
			await ticks(2)
		await ticks(35)
		if not expect(p.is_carrying() and yard.cat.is_carried(), "new physical T catches across layouts via normal windup"): return
		await key(KEY_T); await ticks(75)
		if not expect(not p.is_carrying(), "new physical T also throws"): return
		await key(KEY_P)
		if not await click(yard.find_child("PracticeExit", true, false)): return
		main = await arrival(MAIN)
		if not await hunt(main): return
		menu = main.get_node("PauseMenu")
		await key(KEY_P)
		if not await click(menu._settings) or not await click(menu._controls): return
		sheet = menu._bindings
		if not await click(_b("BindReset")) or not await click(_b("BindConfirm")): return
		if not expect(setup.key_name(&"interact") == "E" and setup.key_name(&"pause") == "Esc" and setup.key_name(&"move_up") == "W"
				and setup.mouse_name(&"ritual_cast") == "RMB" and not _physical(&"pause", KEY_P) and not _physical(&"interact", KEY_T), "confirmed reset restores every slot and removes old keys"): return
	else:
		if not expect(false,"known stage"): return
	print("checks: %d    failures: 0\nRESULT: ALL PASS (%s)" % [checks, stage])
	quit(0)

func _b(id: String) -> BaseButton:
	return sheet.find_child(id, true, false)

func _physical(a: StringName, code: Key) -> bool:
	for e in InputMap.action_get_events(a):
		if e is InputEventKey and e.physical_keycode == code: return true
	return false

func _mouse(b: MouseButton, at: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = at
	motion.global_position = at
	Input.parse_input_event(motion); Input.flush_buffered_events()
	for down in [true,false]:
		var e := InputEventMouseButton.new()
		e.pressed = down
		e.button_index = b
		e.position = at; e.global_position = at
		Input.parse_input_event(e); Input.flush_buffered_events()
		await ticks(2)
