extends Node
## The guide is manually opened in a real RUN, with an isolated disposable preference.
## Gameplay stays PAUSABLE even though this test driver runs while paused.
const MAIN := preload("res://scenes/world/ritual_clearing.tscn")
var checks := 0
var failures := 0
var main: Node
var guide: FirstRunGuide
var config_path: String

func check(title: String, ok: bool, detail := "") -> void:
	checks += 1
	if not ok: failures += 1
	print("  [%s] %s%s" % ["PASS" if ok else "FAIL", title, "   " + detail if detail else ""])

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_start.call_deferred()

func _start() -> void:
	print("=== FIRST RUN GRIMOIRE ===")
	# The headless display defaults to a 64px dummy window; use a supported play size.
	get_window().size = Vector2i(1280, 720)
	config_path = "user://first_run_guide_test_%d.cfg" % OS.get_process_id()
	DirAccess.remove_absolute(config_path)
	RunState.requested_mode = RunState.Mode.RUN
	RunState.requested_seed = 2077
	main = MAIN.instantiate()
	main.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(main)
	guide = main.get_node("FirstRunGuide")
	guide.config_path = config_path
	await _frames(3)
	check("guide does not interrupt a regression / capture scene", not guide.is_open() and not guide.should_auto_open())
	check("fresh isolated preference is unseen", not guide.has_seen_guide())
	guide.open_guide()
	check("manual open works even headless", guide.is_open() and guide.page_index == 0)
	check("guide owns one named pause", Pause.holds(FirstRunGuide.REASON) and get_tree().paused)
	check("opening alone does not write the preference", not FileAccess.file_exists(config_path))
	check("first page disables Back", guide._previous.disabled)
	var timer: float = main.flow._timer_ms
	var position: Vector3 = main.player.global_position
	var run_number: int = RunState.run_number
	await _tap(KEY_SPACE)
	await _tap(KEY_E)
	await _tap(KEY_W)
	await _tap(KEY_SHIFT)
	check("game keys cannot advance the guide", guide.page_index == 0)
	await _tap(KEY_R)
	await _tap(KEY_F10)
	check("R and F10 cannot restart or switch the run", RunState.run_number == run_number and not RunState.is_slice() and is_instance_valid(main))
	await get_tree().create_timer(0.2, true, false, true).timeout
	check("INTRO clock and player stay frozen", main.flow._timer_ms == timer and main.player.global_position == position)
	await _tap(KEY_RIGHT)
	check("Right advances one page", guide.page_index == 1 and not guide._previous.disabled)
	await _tap(KEY_LEFT)
	check("Left returns one page", guide.page_index == 0)
	guide.previous_page()
	check("Back cannot leave page zero", guide.page_index == 0)
	guide._next.grab_focus()
	await _tap(KEY_ENTER)
	check("Enter activates the focused Next button", guide.page_index == 1)
	_click(guide._previous)
	await _frames(2)
	check("mouse click activates Back without leaking into combat", guide.page_index == 0 and not main.player.is_swinging(), "page=%d swing=%s" % [guide.page_index, main.player.is_swinging()])
	for i in FirstRunGuide.PAGES.size() - 1: guide.next_page()
	check("final page has explicit start action", guide.page_index == 4 and guide._next.text == "BEGIN THE RITUAL")
	await _layout_checks()
	guide.next_page()
	check("Finish closes and releases its pause", not guide.is_open() and not Pause.holds(FirstRunGuide.REASON) and not get_tree().paused)
	check("Finish persists seen in only the isolated file", guide.last_save_error == OK and guide.has_seen_guide())
	var reader := FirstRunGuide.new()
	reader.config_path = config_path
	check("a fresh instance reads the saved preference", reader.has_seen_guide())
	reader.free()
	DirAccess.remove_absolute(config_path)
	guide.open_guide()
	await _tap(KEY_ESCAPE)
	check("Esc skips, closes, and remembers the choice", not guide.is_open() and guide.has_seen_guide())
	guide.open_guide()
	await _tap(KEY_TAB)
	check("Tab moves keyboard focus to Skip", guide._skip.has_focus())
	_click(guide._skip)
	await _frames(2)
	check("Skip button closes the guide", not guide.is_open() and not get_tree().paused)
	if guide.is_open(): guide.finish() # keep a failed input check from hanging the suite
	while main.flow.state_name() != "HUNT": await get_tree().physics_frame
	main.waves.active = false
	main.spawner.set_enabled(false)
	main.enemy_spawner.clear()
	var menu: PauseMenu = main.get_node("PauseMenu")
	menu.open()
	menu._guide.grab_focus()
	menu._guide.pressed.emit()
	check("HOW TO PLAY reopens a seen guide at page one", guide.is_open() and guide.page_index == 0)
	check("replay retains the pause menu's separate reason", Pause.holds(PauseMenu.REASON) and Pause.holds(FirstRunGuide.REASON))
	var wave_time: float = main.waves.run_time
	await get_tree().create_timer(0.1, true, false, true).timeout
	check("HUNT wave clock stays frozen while reading", main.waves.run_time == wave_time)
	for i in FirstRunGuide.PAGES.size() - 1: guide.next_page()
	check("replay labels the last action Return to Pause", guide._next.text == "RETURN TO PAUSE")
	guide.next_page()
	check("closing replay leaves the pause menu open and paused", menu.is_open() and get_tree().paused and Pause.holds(PauseMenu.REASON) and not Pause.holds(FirstRunGuide.REASON))
	check("closing replay returns keyboard focus", menu._guide.has_focus())
	menu.resume()
	check("Resume then unpauses normally", not get_tree().paused)
	DevMode.override = 1
	check("developer mode cannot auto-open the guide", not guide.should_auto_open())
	guide.open_guide()
	var lighting: bool = ViewModes.lighting
	await _tap(KEY_F6)
	check("guide also consumes developer view hotkeys", ViewModes.lighting == lighting)
	guide.finish()
	DevMode.override = -1
	guide.open_guide()
	guide.queue_free()
	await _frames(2)
	check("removing an open guide releases its pause", not Pause.holds(FirstRunGuide.REASON) and not get_tree().paused)
	DirAccess.remove_absolute(config_path)
	RunState.requested_seed = -1
	print("checks: %d    failures: %d\nRESULT: %s" % [checks, failures, "ALL PASS" if failures == 0 else "FAILURES PRESENT"])
	TestExit.quit(get_tree(), 0 if failures == 0 else 1)

func _frames(count: int) -> void:
	for i in count: await get_tree().process_frame

func _tap(code: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = pressed
		Input.parse_input_event(event)
		await _frames(2)

func _layout_checks() -> void:
	var original_size := get_window().size
	for window_size in [Vector2i(800, 600), Vector2i(1280, 720)]:
		get_window().size = window_size
		await _frames(3)
		for page in FirstRunGuide.PAGES.size():
			guide.page_index = page
			guide._show_page()
			await _frames(2)
			var book: Rect2 = guide._book.get_global_rect()
			var inside := get_viewport().get_visible_rect().encloses(book)
			for control in [guide._title, guide._body, guide._note, guide._next, guide._previous, guide._skip, guide._caption, guide._help]:
				inside = inside and book.encloses(control.get_global_rect())
			var body_clear := guide._body.position.y + guide._body.size.y <= guide._key.position.y
			var note_clear := guide._note.position.y + guide._note.size.y <= guide._rule.position.y
			check("%s page %d: all text and controls fit without overlap" % [str(window_size), page + 1], inside and body_clear and note_clear,
				"body end %.1f / keys %.1f" % [guide._body.position.y + guide._body.size.y, guide._key.position.y])
	get_window().size = original_size
	await _frames(2)

func _click(control: Control) -> void:
	var at := get_viewport().get_final_transform() * control.get_global_rect().get_center()
	var motion := InputEventMouseMotion.new()
	motion.position = at
	motion.global_position = at
	get_viewport().push_input(motion)
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = at
		event.global_position = at
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		get_viewport().push_input(event)
