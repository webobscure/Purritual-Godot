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
	if not expect(journal.discovered_junctions().is_empty() and journal.visited_segments().is_empty() and journal.surveyed_points().is_empty(), "fresh journal has no personal discoveries"): return
	var layout: WorldLayout = root.get_node("World").layout
	var overview: Array[PackedVector2Array] = journal.overview_roads()
	if not expect(is_equal_approx(journal.overview_radius(), layout.world_radius) and overview.size() == layout.paths.size() + layout.links.size(), "ordinary world boundary and real major roads are visible on first open"): return
	for i in overview.size():
		if not expect(overview[i] == (layout.paths + layout.links)[i]["points"], "whitelisted road polyline matches actual seeded geometry"): return
	for path in layout.walkways():
		if path.has("id"):
			if not expect(not overview.has(path["points"]), "unvisited special routes are not preprinted"): return
	var districts: Array = journal.overview_districts()
	if not expect(districts.size() == 4 and districts.all(func(d: Dictionary) -> bool: return not d.name.is_empty() and d.at == layout.zone(d.id).centre and d.keys().size() == 4), "four named district positions without spawn or boss metadata"): return
	if not expect(journal.overview_terrain().get_surface_count() == 1, "geography has a cached terrain mesh"): return
	if not expect(journal.pit_position() == main.pit.global_position and journal.player_position() == main.player.global_position, "marks use real pit and cultist positions"): return
	await press(START)
	if not await reach(menu._bestiary): return
	await press(RIGHT)
	if not expect(menu._map_button.has_focus(), "map shares the library row without a hidden key binding"): return
	await press(A)
	var page: Control = menu.get_map_page()
	var back: Button = page.find_child("MapBack", true, false)
	if not expect(page.is_visible_in_tree() and back.has_focus() and paused and root.get_node("Pause").reasons().size() == 1, "map shares the pause, opening safely on Fold"): return
	if not expect(page._chart.north_caption() == ("Север" if requested_language == "ru" else "North"), "north marker uses the map-specific localized compass key"): return
	for dimensions in [Vector2i(800,600), Vector2i(1280,720)]:
		root.size = dimensions
		await ticks(3)
		for large in [false, true]:
			root.get_node("Accessibility").choose_large_text(large)
			await ticks(5)
			var fits := _map_fits(page)
			if not expect(fits and back.tr(back.text) == ("СВЕРНУТЬ КАРТУ" if requested_language == "ru" else "FOLD MAP"), "full localized folio and fold button fit %s, large=%s" % [dimensions,large]): return
			if not expect(page._chart.radius_px() * root.get_final_transform().get_scale().x * 2.0 >= 260.0, "map disc diameter stays legible at %s, large=%s" % [dimensions,large]): return
	root.size = Vector2i(800,600)
	await ticks(5)
	# Combat buttons must neither dismiss the page nor move the paused character.
	var pos: Vector3 = main.player.global_position
	await press(JOY_BUTTON_RIGHT_SHOULDER)
	await press(JOY_BUTTON_X)
	if not expect(page.is_visible_in_tree() and main.player.global_position == pos and not main.player.is_swinging(), "combat buttons do not leak through the folio"): return
	await press(B)
	if not expect(menu.is_open() and not page.visible and menu._map_button.has_focus(), "B folds only the folio and restores focus"): return
	await press(START)
	if not expect(not menu.is_open() and not paused, "Start returns to hunt"): return
	# Survey a real off-road walk entirely inside the central open hub. It
	# should leave a dotted trace even though no road or fork was reached.
	var local: Vector3 = main.player.global_position
	for target in [local + Vector3(4,0,-2), local + Vector3(4,0,-6), local]:
		if not expect(await walk_to(main.player, target, 0.6), "real excursion inside the roadless clearing"): return
	if not expect(journal.surveyed_points().size() >= 3 and journal.visited_segments().is_empty() and journal.discovered_junctions().is_empty(), "walking off road leaves measured dots, without falsely discovering roads or forks"): return
	for dot: Vector2 in journal.surveyed_points():
		if not expect(layout.path_distance_xz(dot) > 1.0 and dot.length() <= layout.world_radius, "survey points record their actual off-road location"): return
	await key(KEY_ESCAPE)
	if not await click(menu._map_button): return
	await ticks(3)
	var before := _projection(page, layout)
	if not expect(before.x > 300.0 and before.y > 0.0, "full-sized north-up chart fits the world and rim padding"): return
	await key(KEY_ESCAPE)
	await key(KEY_ESCAPE)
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
	# A new optional junction may now lie right on the chosen primary road.
	# Require all of those physically reached sites, but not any distant fork.
	var reached: Dictionary = journal.discovered_junctions()
	var nearby: Array[StringName] = []
	var on_road: Array[StringName] = []
	for site in layout.map_junctions():
		var site_id: StringName = site.get("id", site["zone"])
		var site_at: Vector2 = site["at"]
		var distance := INF
		for leg in range(1, trail.size()):
			distance = minf(distance, Geometry2D.get_closest_point_to_segment(site_at, trail[leg-1], trail[leg]).distance_to(site_at))
		if distance < 4.0: nearby.append(site_id)
		if distance < 0.1: on_road.append(site_id)
	if not expect(reached.has(id) and on_road.all(func(k: StringName) -> bool: return reached.has(k)) and reached.keys().all(func(k: StringName) -> bool: return nearby.has(k) and not journal.junction_label(k).is_empty()) and journal.junction_label(&"not_discovered") == "", "exactly the reached primary and local junctions are named; distant or unknown sites remain hidden"): return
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
	# The viewport/chart size may change on resize, but walking is not a
	# zoom or pan operation. Compare normalized radius/center coordinates.
	var after := _projection(page, layout)
	if not expect(after.is_equal_approx(before), "full-world projection remains centred and at the same scale after traversal"): return
	for dimensions in [Vector2i(800,600),Vector2i(1280,720)]:
		root.size = dimensions
		await ticks(3)
		for large in [false,true]:
			root.get_node("Accessibility").choose_large_text(large)
			await ticks(5)
			if not expect(_map_fits(page) and page._chart.radius_px() * root.get_final_transform().get_scale().x * 2.0 >= 260.0, "populated folio, legend and marker controls fit %s, large=%s" % [dimensions,large]): return
	root.size = Vector2i(800,600)
	await ticks(3)
	await press(START)
	if not expect(menu.is_open() and paused and not page.visible and menu._map_button.has_focus(), "Start folds the folio without resuming the hunt"): return
	await key(KEY_ENTER)
	await key(KEY_ESCAPE)
	if not expect(menu.is_open() and not page.visible and menu._map_button.has_focus(), "Escape folds the map without unpausing"): return
	var seed: int = run_state.run_seed
	if not await click(menu._replay): return
	main = await arrival(MAIN)
	await ticks(8)
	if not expect(run_state.run_seed == seed and main.get_node("PilgrimMapState").discovered_junctions().is_empty() and main.get_node("PilgrimMapState").visited_segments().is_empty() and main.get_node("PilgrimMapState").surveyed_points().is_empty() and main.get_node("PilgrimMapState").overview_roads() == overview, "same-seed replay preserves atlas but clears all personal discoveries"): return
	if not await hunt(main): return
	await key(KEY_ESCAPE)
	menu = main.get_node("PauseMenu")
	if not await click(menu._restart): return
	main = await arrival(MAIN)
	await ticks(8)
	if not expect(main.get_node("PilgrimMapState").discovered_junctions().is_empty() and main.get_node("PilgrimMapState").visited_segments().is_empty() and main.get_node("PilgrimMapState").surveyed_points().is_empty() and main.get_node("PilgrimMapState").overview_roads().size() == overview.size(), "new run starts with a fresh atlas and blank personal journal"): return
	if not await hunt(main): return
	await key(KEY_ESCAPE)
	menu = main.get_node("PauseMenu")
	if not await click(menu._practice): return
	if not await click(menu.find_child("PracticeStart", true, false)): return
	var yard := await arrival(YARD)
	if not expect(not yard.has_node("PilgrimMapState"), "practice has no live run journal"): return
	print("checks: %d    failures: 0\nRESULT: ALL PASS (%s)" % [checks, requested_language])
	quit(0)

func _map_fits(page: Control) -> bool:
	var bounds := page.get_global_rect().grow(1)
	if not root.get_visible_rect().grow(1).encloses(bounds):
		print("map bounds ", bounds," outside ",root.get_visible_rect())
		return false
	for child in page.find_children("*", "Control", true, false):
		if not child.is_visible_in_tree() or child.size.x <= 0 or child.size.y <= 0: continue
		if not bounds.encloses(child.get_global_rect()):
			print("child ", child.name," outside folio ",child.get_global_rect()," / ",bounds)
			return false
		if child is Label and child.get_visible_line_count() < child.get_line_count(): return false
	return page._chart.size.y >= 420

func _projection(page: Control, layout: WorldLayout) -> Vector2:
	var chart: Control = page._chart
	var center: Vector2 = chart.map_point(Vector2.ZERO)
	var north: Vector2 = chart.map_point(Vector2.UP * layout.world_radius)
	var east: Vector2 = chart.map_point(Vector2.RIGHT * layout.world_radius)
	var r: float = chart.radius_px()
	return Vector2(r, 1.0 if center.is_equal_approx(chart.size / 2.0) and (north-center).is_equal_approx(Vector2.UP * r) and (east-center).is_equal_approx(Vector2.RIGHT*r) else 0.0)
