class_name PilgrimWaypointJourneyTree
extends "res://tests/gamepad_menu_journey.gd"
## F5 + real input: no world teleport, forced discovery, invulnerability or fake cat.
## The layout is read only to steer a simulated keyboard along the actual protected trail.
var swings := 0

func _walk_path(p: Node3D, points: PackedVector2Array) -> bool:
	if points.is_empty(): return false
	if not await walk_to(p, Vector3(points[0].x,0,points[0].y), .74, 780): return false
	# The long pilgrimage has much longer diagonal road legs. The eight-way
	# keyboard can follow each real corridor by steering toward short samples
	# on its centreline, rather than a distant target across nearby scenery.
	for leg in range(1, points.size()):
		var a := points[leg-1]
		var b := points[leg]
		var chunks := maxi(1, ceili(a.distance_to(b)/2.0))
		for k in range(1, chunks+1):
			var at := a.lerp(b, float(k)/chunks)
			if not await walk_to(p, Vector3(at.x,0,at.y), .65, 180):
				print("Walk stopped at ", p.global_position, " bound for ", at, " leg ", leg)
				return false
	return true

func _rng_states() -> Dictionary:
	var states := {}
	for id in run_state._streams:
		states[id] = run_state._streams[id].state
	return states

## Invert the drawn bearing back onto the ground. A distant destination may be
## behind the camera: directly unprojecting that destination would reverse it.
func _points_toward(c: Node, p: Node3D, target: Vector3) -> bool:
	var cam := root.get_camera_3d()
	var floor_plane := Plane(Vector3.UP, p.global_position.y)
	var origin: Vector2 = c._anchor
	var ahead: Vector2 = origin + c._dir * 22.0
	var a: Vector3 = floor_plane.intersects_ray(cam.project_ray_origin(origin), cam.project_ray_normal(origin))
	var b: Vector3 = floor_plane.intersects_ray(cam.project_ray_origin(ahead), cam.project_ray_normal(ahead))
	var to := target - p.global_position
	to.y = 0.0
	return (b - a).normalized().dot(to.normalized()) > .995

func _open_map(menu: Node) -> bool:
	await key(KEY_ESCAPE)
	return await click(menu.find_child("PilgrimMapButton", true, false))

func _fold() -> void:
	await key(KEY_ESCAPE)
	await key(KEY_ESCAPE)

func _journey() -> void:
	if not expect(_isolated(), "disposable F5 profile only"): return
	requested_language = OS.get_environment("PURRITUAL_JOURNEY_LANGUAGE")
	language = root.get_node("Language")
	run_state = root.get_node("RunState")
	root.size = Vector2i(800,600) if requested_language == "ru" else Vector2i(1280,720)
	var game := await arrival(MAIN)
	await ticks(5)
	var guide: Node = game.get_node("FirstRunGuide")
	if language.current != requested_language:
		if not await click(guide._language): return
	for i in guide.PAGES.size(): await key(KEY_RIGHT)
	if not await hunt(game): return
	var menu: Node = game.get_node("PauseMenu")
	var page: Control = menu.get_map_page()
	var state: Node = game.get_node("PilgrimMapState")
	var text_settings := root.get_node("Accessibility")
	if not expect(text_settings.large_text == (requested_language == "ru"), "F5 restored the intended fresh-profile text size before creating the map"): return
	var row: Node = page.waypoint_host().get_node("PilgrimWaypoint")
	var compass: Node = game.get_node("HUD/PitCompass")
	var flag: Node2D = compass.get_node("WaypointFlag")
	var home: Node2D = compass.get_node("AltarPin")
	var p: Node3D = game.player
	p.attack_started.connect(func(_yaw: float,_n: Node3D) -> void: swings += 1)
	if not await _open_map(menu): return
	if not expect(state.discovered_junctions().is_empty() and not row.is_visible_in_tree() and row.marked_id == &"" and not compass.is_pointing_to_waypoint(), "no destinations before physically discovering a junction"): return
	await key(KEY_ESCAPE)
	if not await click(menu._settings): return
	if not text_settings.large_text and not await click(menu._large_text): return
	await key(KEY_ESCAPE)
	await key(KEY_ESCAPE)
	var layout: WorldLayout = root.get_node("World").layout
	var trail: Dictionary = layout.paths[0]
	var first: StringName = trail.zone
	if not expect(await _walk_path(p, trail.points) and state.discovered_junctions().has(first), "walk the authored road; the journal discovers its actual junction"): return
	if not await _open_map(menu): return
	var unused := &"never_a_visited_fork"
	if not expect(not row.set_mark(unused) and row.marked_id == &"", "journal refuses an unknown ID"): return
	var set_btn: Button = row.get_node("JourneyMark")
	var select: Button = row.get_node("JourneyChoice")
	var frozen := p.global_position
	var n := swings
	var before := _rng_states()
	if not expect(select.disabled and select.text == state.junction_label(first) and set_btn.text == tr("Place flag"), "there is one localized actionable destination"): return
	# Target keyboard from the safe Fold Map focus; Enter commits the actual button.
	await key(KEY_UP)
	if not expect(set_btn.has_focus(), "keyboard reaches the only actionable flag control"): return
	await key(KEY_ENTER)
	if not expect(row.marked_id == first and set_btn.text == tr("Remove flag") and page._chart.marked == first, "Enter marks one visited fork and updates its actual map glyph"): return
	if not expect(root.get_visible_rect().encloses(set_btn.get_global_rect()) and root.get_visible_rect().encloses(select.get_global_rect()) and
			not set_btn.get_global_rect().intersects(select.get_global_rect()) and page._caption.get_line_count() == page._caption.get_visible_line_count(),
			"both buttons and complete carrying explanation fit with Large text"): return
	if not expect(set_btn.get_theme_font_size("font_size") == text_settings.type_px(20), "Large text scales from authored size exactly once"): return
	if not expect(swings == n and p.global_position.is_equal_approx(frozen) and _rng_states() == before and not p.is_carrying(), "flag UI consumes no combat input, movement, cat or randomness"): return
	# Switch size from the real settings menu and reopen the same marked page.
	await key(KEY_ESCAPE)
	if not await click(menu._settings): return
	if not await click(menu._large_text): return
	await key(KEY_ESCAPE)
	if not await click(menu.find_child("PilgrimMapButton", true, false)): return
	if not expect(not text_settings.large_text and set_btn.get_theme_font_size("font_size") == 20 and row.marked_id == first, "returning to normal text restores authored size without losing the flag"): return
	await key(KEY_ESCAPE)
	if not await click(menu._settings): return
	if not await click(menu._large_text): return
	await key(KEY_ESCAPE)
	if not await click(menu.find_child("PilgrimMapButton", true, false)): return
	if not expect(text_settings.large_text and set_btn.get_theme_font_size("font_size") == text_settings.type_px(20), "second Large text toggle does not compound scaling"): return
	await _fold()
	var link: Dictionary = {}
	for leg in layout.links:
		if leg.from == first: link = leg; break
	if not expect(not link.is_empty() and await _walk_path(p, link.points), "physical walk around the outer loop, no teleport"): return
	var second: StringName = link.to
	if not expect(state.discovered_junctions().has(second) and compass.is_pointing_to_waypoint() and flag.is_visible_in_tree() and not home.is_visible_in_tree(), "empty-handed compass shows only the flag for the first junction"): return
	if not expect(_points_toward(compass, p, row.marker_position) and absf(flag.global_rotation) < .001, "directional nib points at stored world position; the flag remains upright"): return
	if not await _open_map(menu): return
	if not await click(select): return
	if not expect(row.marked_id == first and row._selected != first and set_btn.text == tr("Move flag"), "browsing never moves the active mark"): return
	if not await click(set_btn): return
	var moved: StringName = row.marked_id
	if not expect(moved != first and state.discovered_junctions().has(moved) and page._chart.marked == moved, "mouse moves the single marker to the selected discovered fork"): return
	await press(LEFT)
	if not expect(select.has_focus(), "D-pad left reaches the visited-junction selector"): return
	await press(RIGHT)
	if not expect(set_btn.has_focus(), "D-pad right returns to the flag action"): return
	await press(A)
	if not expect(row.marked_id == &"" and page._chart.marked == &"", "controller A releases the focused Remove flag button"): return
	await press(A)
	if not expect(row.marked_id == moved, "controller A can place a flag without changing the route"): return
	await press(B)
	await press(B)
	if not expect(await _pursue_cat(game), "catch a naturally spawned cat with real movement and E"): return
	# While carrying, the compass goes back to the real pit, not the retained flag.
	await ticks(4)
	if not expect(not compass.is_pointing_to_waypoint() and not flag.visible and home.visible and row.marked_id == moved, "cat in hand gives unconditional priority to the altar without erasing the flag"): return
	if not expect(_points_toward(compass, p, game.pit.global_position), "the native compass nib really points home"): return
	await key(KEY_E)
	await ticks(12)
	if not expect(not p.is_carrying() and compass.is_pointing_to_waypoint(), "after the actual throw the already marked route resumes"): return
	await key(KEY_ESCAPE)
	if not await click(menu._replay): return
	game = await arrival(MAIN)
	if not await hunt(game): return
	menu = game.get_node("PauseMenu")
	row = menu.get_map_page().waypoint_host().get_node("PilgrimWaypoint")
	if not expect(run_state.is_clearing_replay and row.marked_id == &"" and game.get_node("PilgrimMapState").discovered_junctions().is_empty(), "same-seed replay has a fresh personal map and no flag"): return
	if not await _open_map(menu): return
	if not expect((row.get_node("JourneyMark") as Button).get_theme_font_size("font_size") == text_settings.type_px(20), "fresh scene opens map at saved Large text, scaled once even before its first mark"): return
	await _fold()
	p = game.player
	layout = root.get_node("World").layout
	if not expect(await _walk_path(p, layout.paths[0].points), "personally re-discover the fork in the replay"): return
	if not await _open_map(menu): return
	if not await click(row.get_node("JourneyMark")): return
	if not expect(row.marked_id != &"", "replay can independently mark its own fork"): return
	await _fold()
	await key(KEY_R)
	game = await arrival(MAIN)
	if not await hunt(game): return
	menu = game.get_node("PauseMenu")
	row = menu.get_map_page().waypoint_host().get_node("PilgrimWaypoint")
	if not expect(not run_state.is_clearing_replay and row.marked_id == &"" and game.get_node("PilgrimMapState").discovered_junctions().is_empty(), "ordinary R restart also clears both the flag and discoveries"): return
	await key(KEY_ESCAPE)
	if not await click(menu._practice): return
	if not await click(menu.find_child("PracticeStart", true, false)): return
	var yard := await arrival(YARD)
	if not expect(yard != null and not yard.find_child("PilgrimWaypoint", true, false) and not yard.find_child("WaypointFlag", true, false), "practice never inherits a personal flag or waypoint UI"): return
	print("checks: %d    failures: 0\nRESULT: ALL PASS (%s)" % [checks, requested_language])
	quit(0)
