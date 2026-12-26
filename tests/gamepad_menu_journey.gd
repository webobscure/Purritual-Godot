class_name GamepadMenuJourneyTree
extends "res://tests/newcomer_journey.gd"
## Real F5 scene and native SDL-style events. Only the two reward prerequisites
## and terminal conditions are fixtures; UI navigation and game controls aren't invoked directly.
const A := JOY_BUTTON_A
const B := JOY_BUTTON_B
const START := JOY_BUTTON_START
const UP := JOY_BUTTON_DPAD_UP
const DOWN := JOY_BUTTON_DPAD_DOWN
const LEFT := JOY_BUTTON_DPAD_LEFT
const RIGHT := JOY_BUTTON_DPAD_RIGHT

func raw(button: JoyButton, down: bool, device := 0) -> void:
	var event := InputEventJoypadButton.new()
	event.button_index = button
	event.device = device
	event.pressed = down
	event.pressure = 1.0 if down else 0.0
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func press(button: JoyButton) -> void:
	raw(button, true)
	await ticks(2)
	raw(button, false)
	await ticks(2)

func axis(which: JoyAxis, value: float) -> void:
	var event := InputEventJoypadMotion.new()
	event.device = 0
	event.axis = which
	event.axis_value = value
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	await ticks(2)

func reach(button: BaseButton, direction: JoyButton = DOWN, limit: int = 16) -> bool:
	for i in limit:
		if button.has_focus(): break
		await press(direction)
	return expect(button.has_focus() and button.is_visible_in_tree() and root.get_visible_rect().grow(1.0).encloses(button.get_global_rect()), "visible focus: " + String(button.name))

func _journey() -> void:
	if not expect(_isolated(), "disposable F5 profile only"): return
	requested_language = OS.get_environment("PURRITUAL_JOURNEY_LANGUAGE")
	language = root.get_node("Language")
	run_state = root.get_node("RunState")
	root.size = Vector2i(800, 600) if requested_language == "ru" else Vector2i(1280, 720)
	var game := await arrival(MAIN)
	await ticks(5)
	var guide: Node = game.get_node("FirstRunGuide")
	if not expect(guide.is_open() and guide._next.has_focus(), "fresh F5 guide has a safe initial focus"): return
	await press(UP)
	if not await reach(guide._language, LEFT, 3): return
	if language.current != requested_language: await press(A)
	if not expect(language.current == requested_language and guide._language.has_focus(), "language selected without a mouse"): return
	await press(DOWN)
	if not await reach(guide._next, RIGHT, 3): return
	raw(A, true)
	raw(A, false, 1)
	await ticks(3)
	if not expect(guide.page_index == 0 and guide._next.has_focus(), "a second controller's release does not accept a button held on the first"): return
	raw(A, false)
	await ticks(3)
	if not expect(guide.page_index == 1, "the original controller's matching release commits once"): return
	for i in range(1, 4):
		await press(A)
		if not expect(guide.is_open() and guide.page_index == i + 1 and guide._next.has_focus(), "one A release turns exactly one guide page"): return
	await press(A)
	if not await hunt(game): return
	if not expect(not paused and guide.has_seen_guide(), "completed guide returns to real hunt"): return
	var menu: Node = game.get_node("PauseMenu")
	await press(START)
	if not expect(menu.is_open() and menu._resume.has_focus(), "Start opens pause on Resume"): return
	await axis(JOY_AXIS_LEFT_Y, 0.11)
	await axis(JOY_AXIS_LEFT_Y, 0.81)
	await axis(JOY_AXIS_LEFT_Y, 0.92)
	await axis(JOY_AXIS_LEFT_Y, 0.78)
	if not expect(menu._guide.has_focus(), "one left-stick gesture advances once; drift/repeats ignored"): return
	await axis(JOY_AXIS_LEFT_Y, 0.0)
	raw(A, true)
	await press(DOWN)
	raw(A, false)
	await ticks(2)
	if not expect(menu._practice.has_focus() and menu._menu.visible and not menu._practice_page.visible and not guide.is_open(), "moving focus cancels a held A; former and new button stay untouched"): return
	await press(UP)
	await press(A)
	if not expect(guide.is_open(), "A opens replayed guide"): return
	await press(B)
	if not expect(not guide.is_open() and menu._guide.has_focus() and paused, "B closes only guide, restoring invoking focus"): return
	if not await reach(menu._bestiary): return
	await press(A)
	var book: Node = menu._book
	await press(RIGHT)
	await press(A)
	await press(DOWN)
	await press(DOWN)
	await press(A)
	if not expect(book.visible and book.shelf == 1 and book.folio == 1 and book.rows[1].has_focus(), "navigate bestiary chapter and actual second folio"): return
	await press(B)
	if not expect(menu._bestiary.has_focus(), "return from bestiary"): return
	if not await reach(menu._equipment): return
	await press(A)
	await press(RIGHT)
	await press(RIGHT)
	await press(A)
	if not expect(menu._loadout._section == 2, "reach equipment blessings tab"): return
	await press(B)
	if not await reach(menu._settings): return
	await press(A)
	if not await reach(menu._controls): return
	await press(A)
	var bindings: Node = menu._bindings
	await press(A)
	if not expect(bindings.listening == 0 and bindings._cancel.has_focus(), "enter keyboard capture via controller"): return
	await press(B)
	if not expect(bindings.listening == -1 and bindings._rows[0].has_focus(), "B cancels capture, does not exit controls"): return
	if not await reach(bindings._next): return
	await press(A)
	if not expect(bindings.page == 1, "bindings navigate to second page"): return
	if not await reach(bindings._reset): return
	await press(A)
	if not expect(bindings._keep.has_focus(), "reset defaults starts on safe Keep"): return
	await press(START)
	if not expect(bindings._reset.has_focus() and bindings.visible, "Start backs out of reset without closing controls"): return
	await press(B)
	if not expect(menu._controls.has_focus() and menu._settings_page.visible, "back to settings on Controls"): return
	await press(B)
	if not expect(menu._settings.has_focus() and menu.is_open(), "back to pause"): return
	if not await reach(menu._practice, UP): return
	await press(A)
	if not expect(menu._practice_cancel.has_focus(), "abandon-run prompt defaults to stay"): return
	await press(B)
	await press(A)
	await press(DOWN)
	await press(A)
	var practice := await arrival(YARD)
	var hud: Node = practice.get_node("TrainingHUD")
	await press(START)
	if not await reach(hud._pick): return
	await press(A)
	if not expect(hud._back.has_focus(), "rehearsal picker keyboard-free even with no unlocked bosses"): return
	await press(B)
	if not expect(hud._pick.has_focus() and paused, "return to practice menu on invoking button"): return
	await press(DOWN)
	await press(A)
	game = await arrival(MAIN)
	if not await hunt(game): return
	if not expect(not paused and not game.get_node("FirstRunGuide").is_open(), "practice exit starts fresh RUN without showing guide again"): return
	# Fixture only: owe a level and a blessing on the same tick; the real
	# modal director opens, hands off, and releases their genuine pause reasons.
	run_state.experience.add_xp(run_state.experience.to_next())
	run_state.ledger.ready += 1
	await ticks(4)
	var interactions := [0]
	game.player.catch_started.connect(func(_target: Node3D, _windup: float) -> void: interactions[0] += 1)
	game.player.catch_resolved.connect(func(_target: Node3D, _outcome: StringName) -> void: interactions[0] += 1)
	var blessing: Node = game.blessing_screen
	var level: Node = game.level_up
	if not expect(blessing.is_open() and blessing.selected() == 1 and blessing._tablets[1].is_highlighted() and not level.is_open(), "controller starts with visible centre highlight on real blessing"): return
	await press(B)
	await press(JOY_BUTTON_RIGHT_SHOULDER)
	await press(JOY_BUTTON_LEFT_SHOULDER)
	if not expect(blessing.is_open() and not game.player.is_swinging() and not game.player.ritual_cast.pending, "B/RB/LB cannot dismiss a mandatory card or attack"): return
	await press(RIGHT)
	if not expect(blessing.selected() == 2, "D-pad selects right tablet"): return
	var chosen: StringName = blessing.offers[2].id
	await create_timer(0.35, true, false, true).timeout
	# The UI uses real monotonic time for the grace, even in fixed-fps tests.
	while Time.get_ticks_usec() - blessing._opened_usec < 410000: await process_frame
	await press(A)
	if not expect(run_state.blessings.level_of(chosen) == 1 and blessing._closing, "A takes exactly the highlighted blessing"): return
	await press(A)
	if not expect(not blessing.is_open() and level.is_open() and level.selected() == 1 and level._cards[1].is_highlighted(), "A during fall skips only the fall; next upgrade is still open"): return
	await press(LEFT)
	if not expect(level.selected() == 0, "controller selects first upgrade"): return
	chosen = level.offers[0].id
	while Time.get_ticks_usec() - level._opened_usec < 410000: await process_frame
	await press(A)
	if not expect(interactions == [0] and not paused and not level.is_open() and run_state.upgrades.level_of(chosen) == 1 and not game.player.is_swinging() and not game.player.is_carrying() and not game.player.ritual_cast.pending and game.player._dash_left <= 0, "taking upgrade resumes without combat, catch or dash"): return
	# Fixture: actual lethal wound. Reach the recap through Start, leave via
	# B, reopen it, restart using its genuine NEW RUN button (never call restart).
	game.player.health.apply_damage(game.player.health.hp, null)
	await ticks(4)
	var recap: Node = game.get_node("RunRecap")
	await press(START)
	if not expect(recap._card.is_visible_in_tree() and recap._close.has_focus(), "Start opens terminal recap, not the pause menu"): return
	await press(B)
	if not expect(not recap._card.visible, "B returns to terminal reveal"): return
	await press(START)
	if not await reach(recap._new_run): return
	var serial: int = run_state.run_number
	await press(A)
	game = await arrival(MAIN)
	if not await hunt(game): return
	if not expect(run_state.run_number == serial + 1 and not paused and game.player.health.hp == game.player.health.max_hp, "controller-only new run resets HP and pause"): return
	# Real victory staging from a full altar and a lethal test wound on the
	# spawned boss. Only the terminal fixture is accelerated, not GUI timing.
	game.pit.add_energy(game.pit.target_energy - game.pit.energy)
	for i in 2000:
		if game.flow.state_name() == "BOSS_FIGHT": break
		await ticks(1)
	if not expect(game.flow.state_name() == "BOSS_FIGHT" and is_instance_valid(game.flow.boss), "full test altar reaches a real boss encounter"): return
	game.flow.boss.health.apply_damage(game.flow.boss.health.max_hp, game.player)
	recap = game.get_node("RunRecap")
	for i in 1000:
		if recap.visible and game.player.control_enabled: break
		await ticks(1)
	if not expect(recap.visible and game.player.control_enabled and not recap._card.visible, "victory end beat leaves world controllable; only recap link visible"): return
	var catches := [0]
	game.player.catch_started.connect(func(_target: Node3D, _ms: float) -> void: catches[0] += 1)
	game.player.catch_resolved.connect(func(_target: Node3D, _outcome: StringName) -> void: catches[0] += 1)
	await press(A)
	if not expect(catches[0] > 0 and not recap._card.visible, "A still belongs to world interaction before opening victory recap"): return
	await press(START)
	var at: Vector3 = game.player.global_position
	await axis(JOY_AXIS_LEFT_X, 1.0)
	await axis(JOY_AXIS_RIGHT_X, 1.0)
	await ticks(18)
	if not expect(recap._card.visible and not paused and game.player.global_position.distance_to(at) < 0.06 and root.get_node("GamepadControls").aim(0) == Vector3.ZERO, "both menu sticks leave the live victory world at rest"): return
	await press(B)
	await ticks(12)
	if not expect(not recap._card.visible and game.player.global_position.distance_to(at) < 0.06, "closing recap doesn't replay held controller navigation in the world"): return
	await axis(JOY_AXIS_LEFT_X, 0.0)
	await axis(JOY_AXIS_RIGHT_X, 0.0)
	var was: int = catches[0]
	await press(A)
	if not expect(catches[0] > was and not recap._card.visible, "A belongs to the world again after closing the recap"): return
	print("checks: %d    failures: 0\nRESULT: ALL PASS (%s)" % [checks, requested_language])
	quit(0)
