class_name FieldUiJourney
extends "res://tests/newcomer_journey.gd"
## Real cold F5 (not --run-seed) through title and gameplay pause. Layout
## checks on live native controls; no screenshot or physical pad claim.

func press_pad(code: JoyButton) -> void:
	for down in [true,false]:
		var e := InputEventJoypadButton.new()
		e.device = 0
		e.button_index = code
		e.pressed = down
		e.pressure = 1.0 if down else 0.0
		Input.parse_input_event(e)
		Input.flush_buffered_events()
		await ticks(2)

func native_shape(b: BaseButton, primary := false) -> bool:
	var normal := b.get_theme_stylebox("normal") as StyleBoxFlat
	var focus := b.get_theme_stylebox("focus") as StyleBoxFlat
	return normal != null and focus != null and not focus.draw_center and focus.border_width_top >= 2 and \
			focus.content_margin_left == normal.content_margin_left and (normal.border_width_left > normal.border_width_right if primary else true)

func fits(panel: Control) -> bool:
	var screen := root.get_visible_rect().grow(1)
	for b: BaseButton in panel.find_children("*","BaseButton",true,false):
		if not b.is_visible_in_tree():continue
		if not screen.encloses(b.get_global_rect()) or b.size.x+1 < b.get_minimum_size().x or b.size.y+1 < b.get_minimum_size().y:
			print("LAYOUT FAIL ",b.name," ",b.get_global_rect()," min ",b.get_minimum_size()," view ",screen)
			return false
	return true

func _journey() -> void:
	if not expect(_isolated(),"disposable profile and true headless F5"):return
	language=root.get_node("Language")
	var access:=root.get_node("Accessibility")
	var title:=await arrival("res://scenes/ui/title_menu.tscn")
	if title==null:return
	await ticks(5)
	if not expect(title._play.has_focus() and native_shape(title._play,true),"Play has the ink/bronze primary accent and hollow focus"):return
	for px in [Vector2i(850,480),Vector2i(1280,720)]:
		root.size=px
		for lang in ["en","ru"]:
			language.choose(lang)
			for large in [false,true]:
				access.choose_large_text(large)
				await ticks(7)
				if not expect(fits(title._home),"title %s %s large=%s fits" % [px,lang,large]):return
				if not await click(title._settings_button):return
				if not expect(fits(title._settings) and native_shape(title._large_text),"title settings %s %s large=%s fits with a separate native focus" % [px,lang,large]):return
				var selected:BaseButton=title._russian if lang=="ru" else title._english
				if not expect(selected.button_pressed and selected.has_focus() and selected.get_theme_stylebox("pressed").border_width_left > 1,"actual language selection has a persistent notch"):return
				await press_pad(JOY_BUTTON_B)
				if not expect(title._home.visible and title._settings_button.has_focus(),"pad Back restores title settings focus"):return
	# Mutating the real preferences through their controls still works.
	access.choose_large_text(false)
	root.size=Vector2i(1280,720)
	await ticks(3)
	if not await click(title._settings_button):return
	if not await click(title._russian):return
	if not expect(language.current=="ru","Russian language can be selected in live title"):return
	var audio:BaseButton=title._settings.find_child("Audio",true,false)
	if not await click(audio):return
	if not expect(title._active_sheet != null and native_shape(title._active_sheet._first) and fits(title._active_sheet),"audio controls inherit field style and fit"):return
	await press_pad(JOY_BUTTON_B)
	if not expect(title._settings.visible and audio.has_focus(),"audio Back returns to invoking focus"):return
	var controls:BaseButton=title._settings.find_child("Controls",true,false)
	if not await click(controls):return
	if not expect(native_shape(title._active_sheet._back) and fits(title._active_sheet),"key-binding sheet remains usable"):return
	await press_pad(JOY_BUTTON_B)
	if not expect(title._settings.visible and controls.has_focus(),"bindings Back restores focus"):return
	await press_pad(JOY_BUTTON_B)
	if not await click(title._play):return
	# Native ResourceLoader is wall-clock asynchronous, even in a fixed-FPS
	# test. Skip only a real running film, not the new cancellation screen.
	var deadline:=Time.get_ticks_msec()+30000
	while is_instance_valid(title) and (not is_instance_valid(title._cinematic) or not title._cinematic.running) and Time.get_ticks_msec()<deadline:
		await process_frame
	if is_instance_valid(title) and is_instance_valid(title._cinematic) and title._cinematic.running:await key(KEY_ESCAPE)
	while is_instance_valid(title) and Time.get_ticks_msec()<deadline:
		await process_frame
	var main:=await arrival(MAIN)
	if main==null:return
	await ticks(5)
	var guide:=main.get_node("FirstRunGuide")
	for _i in range(10):
		if not guide.is_open():break
		await key(KEY_RIGHT)
	if not await hunt(main):return
	if not expect(not paused,"native cold start reaches the playable hunt"):return
	await key(KEY_ESCAPE)
	var menu:=main.get_node("PauseMenu")
	if not expect(menu.is_open() and native_shape(menu._resume,true),"pause uses the same primary hierarchy"):return
	for px in [Vector2i(850,480),Vector2i(1280,720)]:
		root.size=px
		for lang in ["ru","en"]:
			language.choose(lang)
			for large in [false,true]:
				access.choose_large_text(large)
				await ticks(6)
				if not expect(fits(menu._menu),"native pause %s %s large=%s fits" % [px,lang,large]):return
				if not await click(menu._settings):return
				if not expect(fits(menu._settings_page) and native_shape(menu._motion),"pause settings %s %s large=%s fits" % [px,lang,large]):return
				await press_pad(JOY_BUTTON_B)
				if not expect(menu._settings.has_focus() and menu._menu.visible,"pause settings Back restores focus"):return
				if not await click(menu._bestiary):return
				var book:Control=menu._book
				if not expect(book.visible and book.tabs[0].has_focus() and native_shape(book.tabs[0],true) and fits(book),"library %s %s large=%s selected/focus/bounds" % [px,lang,large]):return
				if not await click(book.tabs[1]):return
				if not expect(book.shelf==1 and native_shape(book.tabs[1],true) and book.rows.size()>0 and native_shape(book.rows[0],true),"actual chapter selection paints persistent tab and first-row notch"):return
				await press_pad(JOY_BUTTON_B)
				if not expect(menu._bestiary.has_focus() and not book.visible and paused,"library Back restores focus without unpausing"):return
	await press_pad(JOY_BUTTON_B)
	if not expect(not paused and not menu.is_open(),"final Back resumes play"):return
	print("checks: %d    failures: 0\nRESULT: ALL PASS" % checks)
	quit(0)
