extends SceneTree
## External QA, admitted only in an explicitly disposable user directory.
## Drive real focused buttons via Godot input; no menu callbacks called by hand.
const TITLE := "res://scenes/ui/title_menu.tscn"
const GAME := "res://scenes/world/ritual_clearing.tscn"
var menu: Node
var checks:=0
var failed:=false

func _initialize()->void:
	var isolated:=OS.get_environment("PURRITUAL_TITLE_USER")
	if isolated.is_empty() or isolated!=OS.get_user_data_dir() or not FileAccess.file_exists("user://.title-probe"):
		push_error("A disposable title profile is required");quit(2);return
	set_meta(&"disposable_first_launch_display",true)
	call_deferred("_journey")

func test(ok:bool,what:String)->bool:
	checks+=1
	print("[PASS] " if ok else "[FAIL] ",what)
	if not ok:
		failed=true;quit(1)
	return ok

func ticks(n:=3)->void:
	for i in n:await physics_frame

func send(e:InputEvent)->void:
	Input.parse_input_event(e);Input.flush_buffered_events()

func key(k:Key)->void:
	for down:bool in [true,false]:
		var e:=InputEventKey.new()
		e.pressed=down;e.keycode=k;e.physical_keycode=k;send(e);await ticks(2)

func pad(k:JoyButton)->void:
	for down:bool in [true,false]:
		var e:=InputEventJoypadButton.new()
		e.device=0;e.button_index=k;e.pressed=down;send(e);await ticks(2)

func click(target:BaseButton)->bool:
	await ticks(2)
	if not test(is_instance_valid(target) and target.is_visible_in_tree() and root.get_visible_rect().grow(1).encloses(target.get_global_rect()),"reachable native "+str(target.name)):return false
	var at:=root.get_final_transform()*target.get_global_rect().get_center()
	var movement:=InputEventMouseMotion.new();movement.position=at;movement.global_position=at;send(movement)
	for down:bool in [true,false]:
		var e:=InputEventMouseButton.new()
		e.position=at;e.global_position=at;e.button_index=MOUSE_BUTTON_LEFT;e.pressed=down;send(e);await ticks(2)
	return true

func shot(suffix:String)->void:
	var prefix:=OS.get_environment("PURRITUAL_TITLE_CAPTURE")
	if prefix.is_empty() or DisplayServer.get_name()=="headless":return
	await RenderingServer.frame_post_draw
	var actual:=root.get_texture().get_image()
	if not test(actual!=null and actual.save_png(prefix+"-"+suffix+".png")==OK,"wrote actual viewport "+suffix):return

# Loading now spans real process frames; preserve each original native
# assertion, allowing actual staged preparation to finish before checking.
func await_film() -> void:
	var deadline:=Time.get_ticks_msec()+30000
	while is_instance_valid(menu) and (not is_instance_valid(menu._cinematic) or not menu._cinematic.running) and Time.get_ticks_msec()<deadline:
		await process_frame

func await_game() -> void:
	var deadline:=Time.get_ticks_msec()+30000
	while (not is_instance_valid(current_scene) or current_scene.scene_file_path!=GAME) and Time.get_ticks_msec()<deadline:
		await process_frame
	await ticks(3)

func _journey()->void:
	var phase:=OS.get_environment("PURRITUAL_TITLE_PHASE")
	if not test(phase in ["first","return","quit","dev-env"] and ProjectSettings.get_setting("application/run/main_scene")==TITLE,"actual configured title"):return
	# --script has no startup scene of its own. Never load a fabricated fixture.
	if current_scene==null:
		if not test(change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))==OK,"load configured project scene"):return
	if phase=="dev-env":
		await ticks(20)
		if not test(OS.get_environment("PURRITUAL_DEV")=="1" and OS.get_cmdline_user_args().is_empty() and is_instance_valid(current_scene) and current_scene.scene_file_path==GAME and not paused,"documented developer environment opens ordinary clearing directly without CLI flags"):return
		print("checks: %d    failures: 0\nRESULT: ALL PASS (title dev-env)"%checks);quit(0);return
	await ticks(8);menu=current_scene
	if not test(menu!=null and menu.scene_file_path==TITLE and root.gui_get_focus_owner()==menu._play and get_nodes_in_group("player").is_empty() and not paused,"idle title focuses Play without an active clearing or pause"):return
	if phase=="quit":
		if not test(menu._quit.tr(menu._quit.text)=="Выйти из игры" and root.get_visible_rect().encloses(menu._quit.get_global_rect()),"RU quit reachable at large text"):return
		# The real pressed signal (including a native accept release) plus a
		# clean process exit is the success condition; a dead button times out.
		menu._quit.pressed.connect(func()->void:print("RESULT: ALL PASS (title quit)"),CONNECT_ONE_SHOT)
		menu._quit.grab_focus()
		await key(KEY_ENTER)
		await ticks(30)
		test(false,"Quit failed to close process")
		return
	var access:=root.get_node("Accessibility")
	var lang:=root.get_node("Language")
	var audio:=root.get_node("AudioManager")
	if phase=="return":
		if not test(lang.current=="ru" and access.reduced and access.large_text and access.large_cursor and not access.graphics_enabled(&"graphics_shadows") and audio.volume(&"master")==90 and menu._seen(),"fresh process restores five preference types and film completion"):return
		await key(KEY_ENTER)
		await await_game()
		if not test(is_instance_valid(current_scene) and current_scene.scene_file_path==GAME and not is_instance_valid(menu),"second Play enters clearing directly"):return
	else:
		await shot("title")
		await pad(JOY_BUTTON_DPAD_DOWN)
		if not test(root.gui_get_focus_owner()==menu._settings_button,"controller moves focus from Play to settings"):return
		await pad(JOY_BUTTON_A)
		if not test(menu._settings.visible and root.gui_get_focus_owner()==menu._english,"controller confirm opens settings at active language"):return
		if not await click(menu._russian):return
		if not test(lang.current=="ru" and menu._play.tr(menu._play.text)=="Начать ритуал","RU immediately translates actual title button"):return
		if not await click(menu._motion) or not await click(menu._large_text) or not await click(menu._cursor):return
		if not test(access.reduced and access.large_text and access.large_cursor,"real saved accessibility switches"):return
		await shot("settings-ru")
		for id in ["Audio","Graphics","Controls","Profile","Credits"]:
			var entry:BaseButton=menu._settings.find_child(id,true,false)
			if not await click(entry):return
			var sheet:Node=menu._active_sheet
			if not test(is_instance_valid(sheet) and sheet.is_visible_in_tree() and sheet.is_ancestor_of(root.gui_get_focus_owner()),"native "+id+" page has focused input"):return
			if id=="Audio":
				if not await click(sheet._first) or not test(audio.volume(&"master")==90,"real master output reduced"):return
			elif id=="Graphics":
				if not await click(sheet.switches[1]) or not test(not access.graphics_enabled(&"graphics_shadows"),"real shadows preference off"):return
			elif id=="Credits":
				if not test("Jonas Dichelle" in sheet.body.text,"existing ordinary cat source notices preserved"):return
				if not test("Cat Model — Lova Dahn (lovadahn)" in sheet.body.text and "https://sketchfab.com/3d-models/cat-model-f79fccece2d2403586ac7407c4fe582b" in sheet.body.text and "CC BY 4.0" in sheet.body.text and "https://creativecommons.org/licenses/by/4.0/" in sheet.body.text and "Исходные текстуры и материалы удалены." in sheet.body.text and "ретопология сетки" in sheet.body.text,"actual Russian title credits preserve Great One source, license and modification notice"):return
				var lunar_block: String=sheet.body.text.get_slice("\nМодель Лунного хранителя — источник и изменения\n",1).get_slice("\n\n",0)
				if not test("Cat Model — Lova Dahn (lovadahn)" in lunar_block and "https://sketchfab.com/3d-models/cat-model-f79fccece2d2403586ac7407c4fe582b" in lunar_block and "CC BY 4.0" in lunar_block and "https://creativecommons.org/licenses/by/4.0/" in lunar_block and "Адаптация для PURRITUAL: низкополигональная геометрия переработана в модель взрослой русской голубой, привязана к 12 опорам анимации; оригинальные короткая дымчато-синяя шерсть, нефритовые глаза, усы и серебристый полумесяц на шерсти." in lunar_block and "Исходные текстуры и материалы не использовались." in lunar_block,"actual Russian title credits preserve separate Lunar source, license and modification notice"):return
				var oracle_block: String=sheet.body.text.get_slice("\nМодель Сокрытого Оракула — источник и изменения\n",1).get_slice("\n\n",0)
				if not test("Cat Model — Lova Dahn (lovadahn)" in oracle_block and "https://sketchfab.com/3d-models/cat-model-f79fccece2d2403586ac7407c4fe582b" in oracle_block and "CC BY 4.0" in oracle_block and "https://creativecommons.org/licenses/by/4.0/" in oracle_block and "Адаптация для PURRITUAL: производная геометрия переработана в модель взрослого сфинкса, стоячие уши и бесшёрстный хвост, геометрические складки кожи, оригинальные угольно-сланцевые карты кожи и пор, тёмно-оливковые радужки с узкими зрачками, скелет из 35 костей с сохранением девяти прежних опор анимации." in oracle_block and "Исходные текстуры и материалы не использовались." in oracle_block,"actual Russian title credits preserve separate Oracle source, license and modification notice"):return
				var bengal_block: String=sheet.body.text.get_slice("\nМодель Бенгальской охотницы — источник и изменения\n",1).get_slice("\n\n",0)
				if not test("Cat Model — Lova Dahn (lovadahn)" in bengal_block and "https://sketchfab.com/3d-models/cat-model-f79fccece2d2403586ac7407c4fe582b" in bengal_block and "CC BY 4.0" in bengal_block and "https://creativecommons.org/licenses/by/4.0/" in bengal_block and "Адаптация для PURRITUAL: разрешённая производная геометрия переработана в модель взрослой бенгальской кошки, оригинальный дымчатый окрас с розетками, янтарные глаза и усы, скелет из 35 костей и новая визуальная анимация." in bengal_block and "Исходные текстуры и материалы не использовались." in bengal_block and "Материал изменён; одобрение исходным автором не подразумевается." in bengal_block,"actual Russian title credits preserve separate Bengal source, license and modification notice"):return
			await key(KEY_ESCAPE)
			if not test(menu._settings.visible and root.gui_get_focus_owner()==entry,"Back restores "+id+" focus"):return
		await pad(JOY_BUTTON_B)
		if not test(menu._home.visible and root.gui_get_focus_owner()==menu._settings_button,"controller back restores title focus"):return
		await shot("title-ru")
		if not await click(menu._replay):return
		await await_film()
		if not test(is_instance_valid(menu._cinematic) and menu._cinematic.running and menu._cinematic.reduced_motion,"Replay opens real reduced-motion cinematic"):return
		var replay_fold:Node3D=menu._cinematic.stage.boss
		if not test(is_instance_valid(replay_fold) and replay_fold._using_standing and replay_fold._skeleton.get_bone_count()==35 and absf(replay_fold.position.y-.03188)<.00001,"actual source prologue uses reviewed standing Fold and corrected floor mount"):return
		await pad(JOY_BUTTON_B)
		if not test(menu._home.visible and root.gui_get_focus_owner()==menu._replay and not menu._seen() and not FileAccess.file_exists(menu.SEEN_FILE),"skip replay returns to same title without consuming first Play"):return
		if not await click(menu._play):return
		await await_film()
		if not test(is_instance_valid(menu._cinematic) and menu._cinematic.running and not menu._home.visible,"first Play owns actual intro"):return
		await key(KEY_ESCAPE)
		await await_game()
		if not test(is_instance_valid(current_scene) and current_scene.scene_file_path==GAME and FileAccess.file_exists("user://procession_intro_v1.json"),"skip Play starts actual clearing and persists first view"):return
		var guide:=get_first_node_in_group("first_run_guide")
		if not test(is_instance_valid(guide) and guide.is_open() and paused,"first-run game grimoire remains in place after prologue"):return
	if not failed:
		print("checks: %d    failures: 0\nRESULT: ALL PASS (title %s)"%[checks,phase])
		quit(0)
