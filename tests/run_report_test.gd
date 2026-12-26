extends "res://tests/run_recap_test.gd"
## Real F5 scene, physical pause/recap controls; no clipboard read, overwrite or send on open.
const BuildStamp := preload("res://scripts/core/report_build.gd")

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_test_report.call_deferred()

func _test_report() -> void:
	print("=== LOCAL RUN REPORT ===")
	var old_language := Language.current
	Language._apply("en")
	RunState.requested_seed = 19371
	RunState.requested_mode = RunState.Mode.RUN
	main = MAIN.instantiate()
	main.process_mode = Node.PROCESS_MODE_PAUSABLE
	get_tree().root.add_child(main)
	get_tree().current_scene = main
	await _until_phase("HUNT")
	var pause_ui: PauseMenu = main.get_node("PauseMenu")
	var active = pause_ui._settings_page.get_node("RunReport")
	var live := "PURRITUAL version=%s seed=19371 mode=RUN district=clearing phase=HUNT" % BuildStamp.ID
	check("normal starting clearing and five game-only fields", main.flow.report_line() == live)
	await _tap(KEY_ESCAPE)
	await _click_recap(pause_ui._settings)
	check("settings reachable without producing or sending a report", get_tree().paused and active.is_visible_in_tree()
		and not active._line.visible and active._line.text.is_empty() and active._button.text == "Copy run report")
	await _click_recap(active._button)
	check("click exposes exact pasteable line; it cannot edit the report", active._line.visible
		and active._line.text == live and not active._line.editable)
	if not DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD):
		check("no false success without a system clipboard: complete line selected", active._line.get_selected_text() == live
			and active._button.text == "Select and copy the report below")
	await _geometry_report(active)
	Language._apply("ru")
	check("privacy explanation is translated, payload remains byte-identical", "Ничего не отправляется" in active._button.tooltip_text and active._line.text == live)
	await _geometry_report(active)
	await _tap(KEY_ESCAPE)
	await _tap(KEY_ESCAPE)
	check("leaving the subpage clears stale text and returns to play", not get_tree().paused and active._line.text.is_empty())
	var point: Vector2 = World.layout.zone(WorldLayout.SWAMP)["centre"]
	main.player.global_position = Vector3(point.x, 0, point.y)
	check("physical district is not the last chosen seal", "district=swamp phase=HUNT" in main.flow.report_line()
		and main.get_node("World/ForkedOmens").last_chosen_omen().is_empty())
	main.player.health.apply_damage(main.player.health.max_hp)
	var report := live.replace("clearing phase=HUNT", "swamp phase=DEFEAT")
	main.player.global_position = Vector3.ZERO
	check("end captures actual location and terminal phase before any epilogue movement", main.flow.terminal_snapshot().report_line == report and main.flow.report_line() == report)
	await _tap(KEY_TAB)
	var ui = main.get_node("RunRecap")
	var finished = ui._card.find_child("RunReport", true, false)
	check("terminal card starts in Russian and never auto-copies", finished.is_visible_in_tree()
		and finished._line.text.is_empty() and not finished._line.visible and finished._button.text == "Скопировать отчёт о забеге")
	await _click_recap(finished._button)
	check("recap copies the frozen five fields, not player info or subsequent location", finished._line.text == report and not get_tree().paused)
	await _geometry_report(finished)
	Language._apply("en")
	await _geometry_report(finished)
	await _tap(KEY_TAB)
	check("closing the recap discards its temporary display", finished._line.text.is_empty() and not ui._card.visible)
	get_tree().current_scene = self
	await _end()
	Language._apply(old_language)
	print("checks: %d    failures: %d\nRESULT: %s" % [checks, failures, "ALL PASS" if failures == 0 else "FAILURES PRESENT"])
	TestExit.quit(get_tree(), 0 if failures == 0 else 1)

func _geometry_report(view: VBoxContainer) -> void:
	for size in [Vector2i(800, 600), Vector2i(1280, 720)]:
		get_window().size = size
		await _frames(3)
		var clip := get_viewport().get_visible_rect()
		var button: Rect2 = view._button.get_global_rect()
		var edit: Rect2 = view._line.get_global_rect()
		check("%s %s: report and selectable line stay on screen" % [Language.current, size],
			clip.encloses(button) and clip.encloses(edit) and not button.intersects(edit))
