extends "res://tests/ritual_receipt_test.gd"
## Main scene + original physical inputs. The harness stays a sibling of the current
## scene so production R actually reloads the level while these assertions survive.
const RecapSnapshot := preload("res://scripts/level/run_recap_snapshot.gd")
const Signs := preload("res://scripts/world/district_waymarks.gd")
const Roster := preload("res://scripts/bosses/boss_roster.gd")
var observed_start_ms := -1
var observed_finish_ms := -1

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_test_recap.call_deferred()

func _test_recap() -> void:
	print("=== OPTIONAL END-OF-RUN RECAP ===")
	var old_language := Language.current
	var old_path := Language.config_path
	Language.config_path = "user://test_run_recap_%d.cfg" % OS.get_process_id()
	Language._apply("en")
	Events.offering_made.connect(func(o: Dictionary) -> void: made.append(o.duplicate(true)))
	RunState.requested_mode = RunState.Mode.RUN
	RunState.requested_seed = 317
	Events.level_state_changed.connect(func(phase: String) -> void:
		if phase == "INTRO": observed_start_ms = Time.get_ticks_msec()
		if phase in ["DEFEAT", "VICTORY"]: observed_finish_ms = Time.get_ticks_msec())
	main = MAIN.instantiate()
	main.process_mode = Node.PROCESS_MODE_PAUSABLE
	get_tree().root.add_child(main)
	get_tree().current_scene = main
	await _until_phase("HUNT")
	var ui: CanvasLayer = main.get_node("RunRecap")
	check("nothing in the HUD or input path before an outcome", not ui.visible and not ui.is_processing_input() and main.flow.terminal_snapshot() == null)
	await _tap(KEY_TAB)
	check("ordinary Tab cannot reveal or pause an active run", not ui.visible and not get_tree().paused)
	var held_before := Time.get_ticks_msec()
	Pause.request(&"recap_test_pause")
	Pause.request(&"recap_test_second_owner")
	Pause.release(&"recap_test_pause")
	check("the overlapping owner still holds the real pause", get_tree().paused)
	OS.delay_msec(40)
	Pause.release(&"recap_test_second_owner")
	var resumed := Time.get_ticks_msec()
	main.pit.add_energy(4)
	var damage_start := Time.get_ticks_msec()
	main.player.health.apply_damage(main.player.health.max_hp)
	var snap: RecapSnapshot = main.flow.terminal_snapshot()
	check("real hunting death snapshots once; no imaginary seal, boss, or debug energy offerings",
		snap != null and snap.outcome == &"DEFEAT" and snap.district_id == &"" and snap.boss_id == &""
		and snap.offerings == 0 and snap.manual_deliveries == 0 and snap.run_seed == 317)
	if snap != null:
		check("active monotonic time includes the hunt and excludes the held pause",
			observed_start_ms >= 0 and observed_finish_ms > observed_start_ms and resumed - held_before >= 40
			and snap.elapsed_ms >= damage_start - observed_start_ms - (resumed - held_before) - 4
			and snap.elapsed_ms <= observed_finish_ms - observed_start_ms - (resumed - held_before) + 4)
	check("initial defeat stays collapsed and keeps the normal restart prompt", ui.visible and not ui._card.visible and "R — restart" in main.get_node("HUD").banner_text())
	await _tap(KEY_TAB)
	check("physical Tab opens actual controls, not another pause", ui._card.visible and ui._close.has_focus() and not get_tree().paused)
	await _click_recap(ui._language)
	check("terminal language button re-renders snapshot, placeholders and defeat banner", Language.current == "ru"
		and ui._values[1].text == "Печать не выбрана" and ui._values[4].text == "Не призван"
		and not "HUNGRY" in main.get_node("HUD").banner_text())
	await _geometry(ui)
	await _click_recap(ui._close)
	await _click_recap(ui._open)
	check("mouse opens and closes the same compact card", ui._card.visible)
	check("an already-dead health component cannot replace the terminal record",
		not main.player.health.apply_damage(1) and snap == main.flow.terminal_snapshot())
	var old_number := RunState.run_number
	RunState.requested_seed = 24 # Same Hearth/Forest/Fat seal; five released bosses now select Briar Regent at 24.
	await _tap(KEY_R)
	for i in 120:
		if RunState.run_number > old_number: break
		await _frames(1)
	if RunState.run_number != old_number + 1:
		check("physical R reloads the shipped current scene", false)
	else:
		main = get_tree().current_scene
		ui = main.get_node("RunRecap")
		await _until_phase("HUNT")
		check("physical R replaced the actual scene, full HP, no carried-over recap",
			main.flow.terminal_snapshot() == null and not ui.visible and main.player.health.hp == main.player.health.max_hp and RunState.ledger.offerings == 0 and RunState.run_seed == 24)
		await _victory_case(ui)
	get_tree().current_scene = self
	await _end()
	Language._apply(old_language)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Language.config_path))
	Language.config_path = old_path
	print("checks: %d    failures: %d\nRESULT: %s" % [checks, failures, "ALL PASS" if failures == 0 else "FAILURES PRESENT"])
	TestExit.quit(get_tree(), 0 if failures == 0 else 1)

func _victory_case(ui: CanvasLayer) -> void:
	main.player.health.grant_invulnerability(1e12)
	main.player.auto_attack = false
	main.waves.active = false
	main.enemy_spawner.clear()
	main.modals.process_mode = Node.PROCESS_MODE_DISABLED
	main.blessing_screen.process_mode = Node.PROCESS_MODE_DISABLED
	main.level_up.process_mode = Node.PROCESS_MODE_DISABLED
	var routes: RitualRoutes = main.get_node("World/ForkedOmens")
	var zone: StringName = routes.options[0]["zone"]
	main.player.global_position = routes.options[0]["gate"]
	for i in 90:
		if not routes.last_chosen_omen().is_empty(): break
		await _ticks(1)
	check("standing on a real seal commits a district", routes.last_chosen_omen().get("zone") == zone)
	main.spawner.set_enabled(false)
	for c in get_tree().get_nodes_in_group("cats"): c.queue_free()
	await _ticks(2)
	var cat := await _catch_e(true)
	var serial: int = cat.serial
	check("physical E catches but does not score a cat", main.player.is_carrying() and RunState.ledger.offerings == 0)
	await _throw_e()
	for i in 150:
		if not made.is_empty(): break
		await _ticks(1)
	check("physical E's ballistic delivery counts once in the actual ledger", made.size() == 1
		and made[0]["id"] == serial and RunState.ledger.offerings == 1 and RunState.ledger.deliveries == 1)
	_unlock() # Three real pit receipts as prerequisites for the spectral blessing.
	var ghost := _cat(CatRegistry.BLACK, Vector3(0, 0, 20))
	check("a real spectral launch carries a different cat", await _launch(ghost))
	await _arrive()
	check("spectral arrival is an offering but not a manual delivery", made.size() == 5 and not made[-1]["manual"]
		and RunState.ledger.offerings == 5 and RunState.ledger.deliveries == 4)
	Input.action_release("spectral_leash")
	# Skip grinding remaining energy. This must not invent another delivery.
	main.pit.add_energy(main.pit.target_energy - main.pit.energy)
	await _until_phase("BOSS_FIGHT")
	if main.flow.state_name() != "BOSS_FIGHT": return
	var id: StringName = main.flow.selected_boss_id()
	var boss: Node = main.flow.boss
	check("seed 24 selects the released Briar Regent without a debug override", id == &"briar_regent"
		and boss.boss_id() == id)
	check("the real spawned boss accepts lethal damage", boss.health.apply_damage(boss.health.max_hp, main.player))
	await _until_phase("VICTORY")
	var result: RecapSnapshot = main.flow.terminal_snapshot()
	check("real victory freezes committed seal, summoned boss and differentiated offering totals", result != null
		and result.outcome == &"VICTORY" and result.district_id == zone and result.boss_id == id
		and result.offerings == 5 and result.manual_deliveries == 4)
	check("the reveal does not cover the victory sequence", not ui.visible and not get_tree().paused)
	for i in 800:
		if ui.visible: break
		await _ticks(1)
	if not ui.visible:
		check("winning card becomes available after kitten end beat", false)
		return
	await _tap(KEY_TAB)
	check("winning panel names the real district and boss in Russian", ui._card.visible
		and ui._values[1].text == tr(Signs.SHORT[zone]) and ui._values[4].text == tr(Roster.definition(id)["name"]))
	await _click_recap(ui._language)
	check("switches back to English live; no new run or mutable result", Language.current == "en"
		and ui._values[2].text == "5" and ui._values[3].text == "4"
		and ui._values[4].text == Roster.definition(id)["name"] and main.flow.terminal_snapshot() == result)
	await _geometry(ui)
	await _tap(KEY_TAB)
	check("closed victory returns to the original end banner", not ui._card.visible and main.get_node("HUD").banner_text() == main.get_node("HUD").victory_end_line())

func _until_phase(want: String) -> void:
	for i in 1000:
		if main.flow.state_name() == want: break
		await _ticks(1)
	check("real level enters " + want, main.flow.state_name() == want)

func _geometry(ui: CanvasLayer) -> void:
	for size in [Vector2i(800, 600), Vector2i(1280, 720)]:
		get_window().size = size
		await _frames(4)
		var clip := get_viewport().get_visible_rect()
		var card: Rect2 = ui._card.get_global_rect()
		var ok := clip.encloses(card)
		for child in ui._rows.get_children():
			var label := child as Label
			ok = ok and card.encloses(label.get_global_rect()) and label.size.x >= label.get_minimum_size().x
		check("%s %s: all rows and actions fit the card and viewport" % [Language.current, size],
			ok and card.encloses(ui._close.get_global_rect()) and card.encloses(ui._language.get_global_rect())
			and not ui._close.get_global_rect().intersects(ui._language.get_global_rect()))

func _tap(code: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = pressed
		Input.parse_input_event(event)
		Input.flush_buffered_events()
		await _frames(3)

func _click_recap(control: Control) -> void:
	var at := get_viewport().get_final_transform() * control.get_global_rect().get_center()
	var m := InputEventMouseMotion.new()
	m.position = at
	m.global_position = at
	get_viewport().push_input(m)
	for pressed in [true, false]:
		var e := InputEventMouseButton.new()
		e.position = at
		e.global_position = at
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = pressed
		get_viewport().push_input(e)
	await _frames(2)
