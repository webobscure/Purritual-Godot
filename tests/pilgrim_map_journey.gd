class_name PilgrimMapJourneyTree
extends GamepadMenuJourneyTree
## F5, normal physics/input, no reveal or progress mutation hooks. Walk only
## the first primary trail and inspect the rendered page's redacted source.
func _journey() -> void:
	if not expect(_isolated(), "disposable map profile"): return
	root.size = Vector2i(800, 600)
	requested_language = OS.get_environment("PURRITUAL_JOURNEY_LANGUAGE")
	language = root.get_node("Language")
	run_state = root.get_node("RunState")
	var main := await arrival(MAIN)
	await ticks(6)
	language.choose(requested_language)
	if not expect(main.get_node("FirstRunGuide").is_open(), "ordinary F5 begins with guide"): return
	for i in 5: await key(KEY_RIGHT)
	if not await hunt(main): return
	await ticks(120)
	if not expect(main.fade.color.a < 0.01 and is_instance_valid(main.player) and main.player.is_inside_tree(), "startup fade clears and the real cultist exists"): return
	var journal: Node = main.get_node("PilgrimMapState")
	var menu: Node = main.get_node("PauseMenu")
	if not expect(journal.discovered_junctions().is_empty() and journal.visited_segments().is_empty(), "new parchment has no trails, unseen sites or targets"): return
	if not expect(journal.pit_position() == main.pit.global_position and journal.player_position() == main.player.global_position, "marks use real pit and cultist positions"): return
	await press(START)
	if not await reach(menu._bestiary): return
	await press(RIGHT)
	if not expect(menu._map_button.has_focus(), "map shares the library row without a hidden key binding"): return
	await press(A)
	var page: Control = menu.get_map_page()
	var back: Button = page.find_child("MapBack", true, false)
	if not expect(page.is_visible_in_tree() and back.has_focus() and paused and root.get_node("Pause").reasons().size() == 1, "map shares the pause, opening safely on Fold"): return
	for large in [false, true]:
		root.get_node("Accessibility").choose_large_text(large)
		await ticks(5)
		var fits := root.get_visible_rect().grow(1).encloses(page.get_global_rect()) and page.get_global_rect().encloses(back.get_global_rect())
		for label: Label in page.find_children("*", "Label", true, false):
			fits = fits and page.get_global_rect().encloses(label.get_global_rect()) and label.get_visible_line_count() >= label.get_line_count()
		if not expect(fits and back.tr(back.text) == ("СВЕРНУТЬ КАРТУ" if requested_language == "ru" else "FOLD MAP"), "800x600 complete localized folio and fold button, large=%s" % large): return
	# Combat buttons must neither dismiss the page nor move the paused character.
	var pos: Vector3 = main.player.global_position
	await press(JOY_BUTTON_RIGHT_SHOULDER)
	await press(JOY_BUTTON_X)
	if not expect(page.is_visible_in_tree() and main.player.global_position == pos and not main.player.is_swinging(), "combat buttons do not leak through the folio"): return
	await press(B)
	if not expect(menu.is_open() and not page.visible and menu._map_button.has_focus(), "B folds only the folio and restores focus"): return
	await press(START)
	if not expect(not menu.is_open() and not paused, "Start returns to hunt"): return
	var layout: WorldLayout = root.get_node("World").layout
	var chosen: Dictionary = {}
	var nearest := INF
	var at := Vector2(pos.x, pos.z)
	for path in layout.paths:
		var pts: PackedVector2Array = path["points"]
		if pts[0].distance_to(at) < nearest:
			nearest = pts[0].distance_to(at)
			chosen = path
	var trail: PackedVector2Array = chosen["points"]
	for i in trail.size():
		var p := trail[i]
		if not expect(await walk_to(main.player, Vector3(p.x, 0, p.y), 1.15), "walked real seed 42 primary path point %d" % i): return
		if i == 0:
			if not expect(not journal.visited_segments().is_empty() and journal.discovered_junctions().is_empty(), "only stepped-on ink appears at the mouth, not the unseen fork"): return
			for v: Vector2 in journal.visited_segments():
				if not expect(v.distance_to(trail[-1]) > 4.0, "unvisited end stays blank"): return
	var id: StringName = chosen["zone"]
	if not expect(journal.discovered_junctions().keys() == [id] and not journal.junction_label(id).is_empty() and journal.junction_label(&"not_discovered") == "", "exactly the physically reached fork is named; unknowns have no labels"): return
	var copy: Dictionary = journal.discovered_junctions()
	copy.clear()
	if not expect(journal.discovered_junctions().has(id), "waypoint caller cannot mutate exploration"): return
	# Take the shorter adjacent loop; the actual floor line includes all bends.
	var next_leg := PackedVector2Array()
	var next_id: StringName
	var shortest := INF
	for link in layout.links:
		if link["from"] != id and link["to"] != id: continue
		var points: PackedVector2Array = link["points"].duplicate()
		if link["to"] == id: points.reverse()
		var metres := 0.0
		for i in range(1, points.size()): metres += points[i-1].distance_to(points[i])
		if metres >= shortest: continue
		shortest = metres
		next_leg = points
		next_id = link["to"] if link["from"] == id else link["from"]
	for p in next_leg:
		if not expect(await walk_to(main.player, Vector3(p.x, 0, p.y), 1.15), "followed a bend of the worn outer trail"): return
	if not expect(journal.discovered_junctions().has(next_id), "two distinct reached forks appear together"): return
	await key(KEY_ESCAPE)
	if not await click(menu._map_button): return
	if not expect(page.visible and page._chart.state == journal, "mouse opens the rendered chart with live scene ink"): return
	for large in [false, true]:
		root.get_node("Accessibility").choose_large_text(large)
		await ticks(3)
		var fits := root.get_visible_rect().grow(1).encloses(page.get_global_rect())
		for child in page.find_children("*", "Control", true, false):
			if child.is_visible_in_tree() and child.size.x > 0 and child.size.y > 0:
				fits = fits and page.get_global_rect().grow(1).encloses(child.get_global_rect())
		if not expect(fits and page._chart.size.y >= 260, "populated folio, legend and any marker controls fit, large=%s" % large): return
	await press(START)
	if not expect(menu.is_open() and paused and not page.visible and menu._map_button.has_focus(), "Start folds the folio without resuming the hunt"): return
	await key(KEY_ENTER)
	await key(KEY_ESCAPE)
	if not expect(menu.is_open() and not page.visible and menu._map_button.has_focus(), "Escape folds the map without unpausing"): return
	var seed: int = run_state.run_seed
	if not await click(menu._replay): return
	main = await arrival(MAIN)
	await ticks(8)
	if not expect(run_state.run_seed == seed and main.get_node("PilgrimMapState").discovered_junctions().is_empty() and main.get_node("PilgrimMapState").visited_segments().is_empty(), "same-seed replay never inherits ink or waypoints"): return
	if not await hunt(main): return
	await key(KEY_ESCAPE)
	menu = main.get_node("PauseMenu")
	if not await click(menu._restart): return
	main = await arrival(MAIN)
	await ticks(8)
	if not expect(main.get_node("PilgrimMapState").discovered_junctions().is_empty() and main.get_node("PilgrimMapState").visited_segments().is_empty(), "new run starts with a clean journal"): return
	if not await hunt(main): return
	await key(KEY_ESCAPE)
	menu = main.get_node("PauseMenu")
	if not await click(menu._practice): return
	if not await click(menu.find_child("PracticeStart", true, false)): return
	var yard := await arrival(YARD)
	if not expect(not yard.has_node("PilgrimMapState"), "practice has no live run journal"): return
	print("checks: %d    failures: 0\nRESULT: ALL PASS (%s)" % [checks, requested_language])
	quit(0)
