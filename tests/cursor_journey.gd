class_name CursorJourneyTree
extends "res://tests/newcomer_journey.gd"
## Ordinary F5, exact disposable profiles. Verify native cursor *inputs* (bitmap,
## hotspot and event coordinates), never pretend to capture a platform cursor in headless.
const Pointer := preload("res://scripts/ui/ritual_cursor.gd")
const Glyph := preload("res://scripts/presentation/wayfinding_glyphs.gd")
var stage: String

func _initialize() -> void:
	call_deferred("_exercise")

func _contrast(a: Color, b: Color) -> float:
	var x := a.srgb_to_linear().get_luminance()
	var y := b.srgb_to_linear().get_luminance()
	return (maxf(x,y)+.05) / (minf(x,y)+.05)

func _raster() -> bool:
	for k in [1,2,4]:
		var img := Pointer.large_image(k)
		var hs := Pointer.large_hotspot(k)
		var px := mini(48*k,128)
		if not expect(img.get_size() == Vector2i(px,px) and img.get_pixelv(hs).a > .95,
				"%dx bitmap is enlarged and bounded, exact tip is opaque" % k): return false
		var field := 0
		var seal := 0
		var first := img.get_size()
		for y in px:
			for x in px:
				var c := img.get_pixel(x,y)
				if c.a < .9: continue
				first = Vector2i(mini(first.x,x),mini(first.y,y))
				if c.r > .9 and _contrast(c, Palette.GRASS) >= 4.5: field += 1
				if c.r < .12 and _contrast(c, Glyph.PAPER) >= 4.5: seal += 1
		var area := (px/48.0)*(px/48.0)
		if not expect(first == hs and field >= 120*area and seal >= 90*area,
				"%dx opaque tip %s, contrasting pixels on grass %d and light seal %d" % [k,hs,field,seal]): return false
		var beam := Pointer.large_image(k,true)
		var centre := Pointer.large_hotspot(k,true)
		if not expect(centre == beam.get_size()/2 and beam.get_pixelv(centre).a > .95,
				"%dx I-beam uses its insertion-point center" % k): return false
	return true

func _mouse_at(view: Vector2, button: MouseButton) -> void:
	var pixel := root.get_final_transform() * view
	for down in [true,false]:
		var e := InputEventMouseButton.new()
		e.position = pixel
		e.global_position = pixel
		e.button_index = button
		e.pressed = down
		Input.parse_input_event(e)
		Input.flush_buffered_events()

func _exercise() -> void:
	stage = OS.get_environment("PURRITUAL_CURSOR_STAGE")
	if not expect(DisplayServer.get_name() == "headless" and
			OS.get_environment("PURRITUAL_CURSOR_USER").simplify_path() == OS.get_user_data_dir().simplify_path()
			and FileAccess.file_exists("user://.cursor-test"), "separate disposable profile"): return
	root.size = Vector2i(1280,720) if stage == "reload" else Vector2i(800,600)
	run_state = root.get_node("RunState")
	events = root.get_node("Events")
	var pref := root.get_node("Accessibility")
	var main := await arrival(MAIN)
	if main == null or not await hunt(main): return
	if not expect(pref.large_cursor == (stage == "reload") and Pointer.uses_large_cursor() == pref.large_cursor,
			"saved cursor installed for gameplay before opening settings"): return
	if stage == "set" and not _raster(): return

	var p: Node3D = main.player
	# Keep this small fixture free from unrelated auto-attack or enemy interruption.
	p.set("auto_attack", false)
	await key(KEY_ESCAPE)
	var menu: Node = main.get_node("PauseMenu")
	if not await click(menu._settings): return
	var choice := menu.find_child("LargeCursor",true,false) as CheckButton
	if not expect(is_instance_valid(choice) and choice.is_visible_in_tree() and choice.button_pressed == pref.large_cursor,
			"visible setting matches the actual installed mode"): return
	if not await click(menu._russian): return
	if not expect(choice.tr(choice.text) == "Крупный контрастный курсор" and root.get_visible_rect().encloses(menu._settings_page.get_global_rect()),
			"Russian cursor option and all settings fit"): return
	if not await click(menu._english): return
	if not expect(choice.tr(choice.text) == "Larger, high-contrast cursor" and root.get_visible_rect().encloses(menu._settings_page.get_global_rect()),
			"English cursor option and all settings fit"): return

	# Probe the very same viewport pixel while world/camera are frozen by the real
	# pause. Neither a bitmap size nor a hotspot offset belongs in this calculation.
	var camera := root.get_camera_3d()
	var target := p.global_position + Vector3(3.0,0,-1.2)
	var screen := camera.unproject_position(target)
	var original: Vector3 = p.call("cursor_aim_direction",screen)
	var old_mode := Input.mouse_mode
	var saved := FileAccess.get_file_as_string(pref.FILE)
	if not await click(choice): return
	if not expect(pref.large_cursor == (stage != "reload") and Pointer.uses_large_cursor() == pref.large_cursor and
			Input.mouse_mode == old_mode and p.call("cursor_aim_direction",screen).is_equal_approx(original),
			"only bitmap changes: same mouse mode, same game ray at the same pixel"): return
	if stage in ["future","oversize"]:
		if not expect(pref.cursor_save_error != OK and pref.last_save_error == OK and menu._motion_note.is_visible_in_tree() and
				FileAccess.get_file_as_string(pref.FILE) == saved, "newer file untouched; changed for this session only"): return
		_finish()
		return
	if stage == "off":
		# This launch started with the user's explicit opt-out. Revert our test click.
		if not await click(choice): return
		if not expect(not pref.large_cursor and not Pointer.uses_large_cursor(), "regular pointer restored"): return
		_finish()
		return
	if stage == "reload":
		if not expect(not choice.button_pressed and not Pointer.uses_large_cursor(), "can go back to the system appearance"): return
		# Confirm rotation/coordinates on the real normal system-pointer path too.
	if not expect(pref.cursor_save_error == OK and JSON.parse_string(FileAccess.get_file_as_string(pref.FILE)).get("keep_extra") == "v1",
			"write preserved unknown preference fields"): return
	await key(KEY_ESCAPE)
	await key(KEY_ESCAPE)
	if not expect(not paused and main == current_scene, "back to ordinary hunt without grabbing a cursor"): return
	# Use real mouse button events, not direct combat calls. The game must commit
	# both weapons to the intended point in normal as well as large cursor mode.
	var expected := Vector3(2.8,0,-1.9).normalized()
	screen = camera.unproject_position(p.global_position + expected*4.0)
	_mouse_at(screen,MOUSE_BUTTON_LEFT)
	await ticks(2)
	var locked: Vector3 = Vector3.FORWARD.rotated(Vector3.UP,float(p.get("attack_yaw")))
	if not expect(p.call("is_swinging") and locked.dot(expected) > .99999, "real LMB commits directly to tip"): return
	var cast_dir := Vector3(-1.3,0,-3.0).normalized()
	screen = camera.unproject_position(p.global_position + cast_dir*4.0)
	_mouse_at(screen,MOUSE_BUTTON_RIGHT)
	await ticks(2)
	var cast: Node = p.get("ritual_cast")
	if not expect(cast.remaining > 0.0 and cast.direction.dot(cast_dir) > .99999, "real RMB commits to a different projected tip"): return
	var wanted: bool = pref.large_cursor
	# Trigger a real choice, let all three cards settle, aim near an inside edge,
	# and record the actual upgrade. A large bitmap does not expand the click area.
	run_state.experience.add_xp(run_state.experience.to_next())
	for i in 200:
		if main.level_up.is_open(): break
		await ticks(1)
	await ticks(60)
	if not expect(main.level_up.is_open() and Pointer.is_active() and Pointer.uses_large_cursor() == wanted,
			"card modal retains its own pointer mode and saved large option"): return
	var card: Control = main.level_up._cards[1]
	var id: StringName = main.level_up.offers[1].id
	var box: Rect2 = card.get_global_rect()
	# On the left of the first card: the large bitmap would cover several
	# pixels of paper but its hotspot remains outside; a click must not choose.
	var first_card: Control = main.level_up._cards[0]
	var outside := first_card.get_global_rect()
	_mouse_at(Vector2(outside.position.x-3.0,outside.get_center().y),MOUSE_BUTTON_LEFT)
	await ticks(3)
	if not expect(main.level_up.is_open() and run_state.upgrades.level_of(id) == 0,
			"pointer body overlapping paper is not a click on the card"): return
	_mouse_at(Vector2(box.position.x + box.size.x*.85,box.get_center().y),MOUSE_BUTTON_LEFT)
	await ticks(8)
	if not expect(not main.level_up.is_open() and run_state.upgrades.level_of(id) == 1 and not Pointer.is_active() and Pointer.uses_large_cursor() == wanted,
			"actual card click selects only the card under the tip; world preference restored"): return
	var count := int(run_state.run_number)
	await key(KEY_R)
	for i in 240:
		if run_state.run_number > count and current_scene != main: break
		await ticks(1)
	if not expect(run_state.run_number > count and not paused and Pointer.uses_large_cursor() == wanted,
			"new scene does not lose the saved world pointer"): return
	if stage == "set":
		var fresh := await arrival(MAIN)
		if fresh == null or not await hunt(fresh): return
		await key(KEY_ESCAPE)
		menu = fresh.get_node("PauseMenu")
		if not await click(menu._practice): return
		if not await click(menu.find_child("PracticeStart",true,false)): return
		var yard := await arrival(YARD)
		if not expect(is_instance_valid(yard) and Pointer.uses_large_cursor() and not Pointer.is_active(),
				"practice has no card director; the large world pointer still belongs to the player"): return
		await key(KEY_ESCAPE)
		var exit_button: Button = yard.find_child("PracticeExit",true,false)
		if not await click(exit_button): return
		fresh = await arrival(MAIN)
		if not expect(is_instance_valid(fresh) and Pointer.uses_large_cursor() and not paused,
				"return from training restores play without dropping large cursor"): return
	_finish()

func _finish() -> void:
	print("checks: %d    failures: 0\nRESULT: ALL PASS (%s)" % [checks,stage])
	quit(0)
