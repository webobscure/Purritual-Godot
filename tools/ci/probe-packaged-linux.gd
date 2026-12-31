extends SceneTree
## External QA only. The official same-version Godot host mounts the exact
## extracted PCK in an empty directory; no project/source/test is mounted.
## This is packed gameplay/UI input, not a claim of native GUI on the
## release executable (that binary is separately booted by export-desktop).
const TITLE := "res://scenes/ui/title_menu.tscn"
const MAIN := "res://scenes/world/ritual_clearing.tscn"
var checks:=0
var committed:=0
var game:Node
var player:Node3D
var state:Node
var language:Node
var revision:=""
var stage:=""
var failed:=false

func _initialize() -> void:call_deferred("_journey")

func expect(ok:bool,label:String)->bool:
	checks+=1
	print("%s %s"%["[PASS]" if ok else "[FAIL]",label])
	if not ok:
		failed=true
		quit(1)
	return ok

func ticks(n:int)->void:
	for i in n:await physics_frame

func key_state(code:Key,down:bool)->void:
	var e:=InputEventKey.new()
	e.physical_keycode=code;e.keycode=code;e.pressed=down
	Input.parse_input_event(e);Input.flush_buffered_events()

func key(code:Key)->void:
	key_state(code,true);await ticks(2)
	key_state(code,false);await ticks(2)

func click(target:BaseButton)->bool:
	if not expect(is_instance_valid(target) and target.is_visible_in_tree() and not target.disabled and root.get_visible_rect().grow(1).encloses(target.get_global_rect()),"actual packed reachable control: "+str(target.name if is_instance_valid(target) else "missing")):return false
	var at:=root.get_final_transform()*target.get_global_rect().get_center()
	var motion:=InputEventMouseMotion.new();motion.position=at;motion.global_position=at
	Input.parse_input_event(motion);Input.flush_buffered_events()
	for down in [true,false]:
		var e:=InputEventMouseButton.new()
		e.position=at;e.global_position=at;e.button_index=MOUSE_BUTTON_LEFT;e.pressed=down
		Input.parse_input_event(e);Input.flush_buffered_events()
		await ticks(2)
	return true

func _isolated()->bool:
	var marker:=OS.get_environment("PURRITUAL_PACK_USER").simplify_path()
	var empty:=OS.get_environment("PURRITUAL_PACK_EMPTY").simplify_path()
	return DisplayServer.get_name()=="headless" and not marker.is_empty() and marker!="." and OS.get_user_data_dir().simplify_path()==marker and FileAccess.file_exists("user://.disposable-pack-probe") \
		and not empty.is_empty() and empty!="." and ProjectSettings.globalize_path("res://").is_empty() \
		and not FileAccess.file_exists("res://project.godot") and FileAccess.file_exists("res://project.binary") \
		and not FileAccess.file_exists("res://tests/newcomer_journey.gd") and not FileAccess.file_exists("res://tools/ci/probe-packaged-linux.gd")

func _pause_settings()->Node:
	await key(KEY_ESCAPE)
	var menu:Node=game.get_node("PauseMenu")
	if not expect(paused and menu.is_open(),"actual packed Escape opens pause"):return null
	if not await click(menu._settings):return null
	return menu

func _report(menu:Node)->bool:
	var card:Node=menu._settings_page.get_node_or_null("RunReport")
	if not expect(is_instance_valid(card),"actual packed report control exists"):return false
	if not await click(card._button):return false
	var line:String=card._line.text
	var prefix:="PURRITUAL version="+revision+" seed=42 mode=RUN district="
	print("PACKAGED_REPORT ",line)
	return expect(card._line.is_visible_in_tree() and card._line.get_selected_text()==line and line==game.flow.report_line() and line.begins_with(prefix) and line.ends_with(" phase=HUNT"),"actual packed copy-report fallback exposes exact build/seed/RUN/HUNT")

func _credits(menu:Node)->bool:
	if not await click(menu._credits_button):return false
	var page:Node=menu._credits_page
	var text:String=page.body.text
	if not expect(page.visible and paused and "Rigged and animated Cat" in text and "Jonas Dichelle (JonasDichelle)" in text and "http://www.blendswap.com/blends/view/86110" in text and "https://blendswap.com/blend/18519" in text and "https://creativecommons.org/licenses/by/3.0/" in text,"actual packed asset credit, author and source/CC BY deed"):return false
	var fold_change := "Исходные текстуры и материалы удалены." if language.current == "ru" else "Original source textures and materials were removed."
	var fold_retopology := "ретопология сетки" if language.current == "ru" else "mesh retopology"
	if not expect("Cat Model — Lova Dahn (lovadahn)" in text and "https://sketchfab.com/3d-models/cat-model-f79fccece2d2403586ac7407c4fe582b" in text and "CC BY 4.0" in text and "https://creativecommons.org/licenses/by/4.0/" in text and fold_change in text and fold_retopology in text,"actual packed Great One author, source, CC BY 4.0 and localized modification notice"):return false
	var lunar_title := "Модель Лунного хранителя — источник и изменения" if language.current=="ru" else "Lunar Guardian model — source and modification"
	var lunar_change := "Адаптация для PURRITUAL: низкополигональная геометрия переработана в модель взрослой русской голубой, привязана к 12 опорам анимации; оригинальные короткая дымчато-синяя шерсть, нефритовые глаза, усы и серебристый полумесяц на шерсти." if language.current=="ru" else "Adapted for PURRITUAL: reduced geometry reshaped into an adult Russian Blue, re-skinned to the 12 visual drives, original short blue coat, jade eyes, whiskers and a silver crescent fur marking."
	var lunar_images := "Исходные текстуры и материалы не использовались." if language.current=="ru" else "Original source textures and materials were not used."
	var lunar_block := text.get_slice("\n"+lunar_title+"\n",1).get_slice("\n\n",0)
	if not expect(lunar_title in text and "Cat Model — Lova Dahn (lovadahn)" in lunar_block and "https://sketchfab.com/3d-models/cat-model-f79fccece2d2403586ac7407c4fe582b" in lunar_block and "CC BY 4.0" in lunar_block and "https://creativecommons.org/licenses/by/4.0/" in lunar_block and lunar_change in lunar_block and lunar_images in lunar_block,"actual packed separate Lunar author, source, CC BY 4.0 and localized modification notice"):return false
	var oracle_title := "Модель Сокрытого Оракула — источник и изменения" if language.current=="ru" else "Veiled Oracle model — source and modification"
	var oracle_change := "Адаптация для PURRITUAL: производная геометрия переработана в модель взрослого сфинкса, стоячие уши и бесшёрстный хвост, геометрические складки кожи, оригинальные угольно-сланцевые карты кожи и пор, тёмно-оливковые радужки с узкими зрачками, скелет из 35 костей с сохранением девяти прежних опор анимации." if language.current=="ru" else "Adapted for PURRITUAL: approved derived geometry reshaped into an adult Sphynx, upright ears and bare tail, geometric skin folds, original charcoal-slate skin and pore maps, dark olive irises with slit pupils, and a 35-bone rig preserving nine legacy visual drives."
	var oracle_images := "Исходные текстуры и материалы не использовались." if language.current=="ru" else "Original source textures and materials were not used."
	var oracle_block := text.get_slice("\n"+oracle_title+"\n",1).get_slice("\n\n",0)
	if not expect(oracle_title in text and "Cat Model — Lova Dahn (lovadahn)" in oracle_block and "https://sketchfab.com/3d-models/cat-model-f79fccece2d2403586ac7407c4fe582b" in oracle_block and "CC BY 4.0" in oracle_block and "https://creativecommons.org/licenses/by/4.0/" in oracle_block and oracle_change in oracle_block and oracle_images in oracle_block,"actual packed separate Oracle author, source, CC BY 4.0 and localized modification notice"):return false
	var bengal_title := "Модель Бенгальской охотницы — источник и изменения" if language.current=="ru" else "Bengal Huntress model — source and modification"
	var bengal_change := "Адаптация для PURRITUAL: разрешённая производная геометрия переработана в модель взрослой бенгальской кошки, оригинальный дымчатый окрас с розетками, янтарные глаза и усы, скелет из 35 костей и новая визуальная анимация." if language.current=="ru" else "Adapted for PURRITUAL: authorized derivative geometry reshaped into an adult Bengal, original smoke rosette coat, amber eyes and whiskers, 35-bone articulated rig and newly authored visual motion."
	var bengal_images := "Исходные текстуры и материалы не использовались." if language.current=="ru" else "Original source textures and materials were not used."
	var bengal_notice := "Материал изменён; одобрение исходным автором не подразумевается." if language.current=="ru" else "The asset is modified; no endorsement by the original author is implied."
	var bengal_block := text.get_slice("\n"+bengal_title+"\n",1).get_slice("\n\n",0)
	if not expect(bengal_title in text and "Cat Model — Lova Dahn (lovadahn)" in bengal_block and "https://sketchfab.com/3d-models/cat-model-f79fccece2d2403586ac7407c4fe582b" in bengal_block and "CC BY 4.0" in bengal_block and "https://creativecommons.org/licenses/by/4.0/" in bengal_block and bengal_change in bengal_block and bengal_images in bengal_block and bengal_notice in bengal_block,"actual packed separate Bengal author, source, CC BY 4.0 and localized modification notice"):return false
	if not await click(page.engine_button):return false
	text=page.body.text
	var notices_ok:=Engine.get_license_text() in text
	for item in Engine.get_copyright_info():
		notices_ok=notices_ok and String(item.name) in text
	for license in Engine.get_license_info().values():notices_ok=notices_ok and String(license) in text
	if not expect(notices_ok and page.body.editable==false and page.body.selecting_enabled,"actual packed complete engine and bundled license notices"):return false
	if not await click(page.copy_button):return false
	if not expect(page.body.get_selected_text()==text,"actual packed explicit select-all copy fallback"):return false
	await key(KEY_ESCAPE)
	return expect(menu._settings_page.visible and menu._credits_button.has_focus() and not page.visible and paused,"actual packed Escape closes credits only and restores Settings focus")

func _dash_and_pause()->bool:
	var world:=root.get_node("World")
	var code:Key=KEY_D
	var found:=false
	for entry in [[KEY_D,Vector3.RIGHT],[KEY_A,Vector3.LEFT],[KEY_W,Vector3.FORWARD],[KEY_S,Vector3.BACK]]:
		if world.segment_clear(player.global_position,player.global_position+entry[1]*3.0,.48):
			code=entry[0];found=true;break
	if not expect(found,"actual packed free movement lane"):return false
	player.dash_committed.connect(func(run_id:int,sequence:int)->void:
		if run_id==state.run_number and sequence>0:committed+=1)
	key_state(code,true);await ticks(3)
	var before:Vector3=player.global_position
	key_state(KEY_SHIFT,true)
	await ticks(5)
	key_state(KEY_SHIFT,false);key_state(code,false)
	var displaced:float=player.global_position.distance_to(before)
	if not expect(committed==1 and displaced>.25 and player._dash_cooldown>0.0,"actual packed Shift dash committed once and physically moved %.2fm"%displaced):return false
	await key(KEY_ESCAPE)
	var menu:Node=game.get_node("PauseMenu")
	var cooldown:float=player._dash_cooldown
	var at:Vector3=player.global_position
	if not expect(paused and menu.is_open() and cooldown>0.0,"actual pause holds nonzero committed dash cooldown"):return false
	key_state(code,true);await ticks(35);key_state(code,false)
	if not expect(is_equal_approx(cooldown,player._dash_cooldown) and player.global_position.distance_to(at)<.0001 and committed==1,"actual pause stops movement and spends no cooldown"):return false
	if not await click(menu._settings):return false
	if not await _report(menu) or not await _credits(menu):return false
	# Switch via real visible UI, not direct Language.choose call.
	if not await click(menu._russian):return false
	await ticks(4)
	var cfg:=ConfigFile.new()
	if not expect(language.current=="ru" and String(TranslationServer.get_locale()).begins_with("ru") and String(TranslationServer.translate(&"SETTINGS"))=="НАСТРОЙКИ" and cfg.load("user://language.cfg")==OK and cfg.get_value("interface","language")=="ru","actual packed Settings Russian button localizes and saves supported preference"):return false
	await key(KEY_ESCAPE);await key(KEY_ESCAPE);await ticks(12)
	return expect(not paused and not menu.is_open() and player._dash_cooldown<cooldown,"actual ESC resumes original packed run and dash clock advances")

func _journey()->void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--pack-revision="):revision=a.get_slice("=",1)
		elif a.begins_with("--pack-stage="):stage=a.get_slice("=",1)
	if not expect(_isolated() and revision.length()==12 and stage in ["first","relaunch"],"verified isolated packed host with binary project/no source or test resources"):return
	if not expect(ProjectSettings.get_setting("application/run/main_scene")==TITLE,"actual packed project main scene configured"):return
	state=root.get_node("RunState");language=root.get_node("Language")
	var expected:="en" if stage=="first" else "ru"
	if not expect(language.current==expected and state.requested_seed==-1,"actual packed autoload loaded "+expected+" preference, ordinary unseeded launch"):return
	root.size=Vector2i(1280,720)
	# The external same-version host loads the normal configured entry point.
	# Supply a deterministic seed for the *subsequent* game only, not a bypass flag.
	if current_scene==null:
		if not expect(change_scene_to_file(TITLE)==OK,"load configured packed title"):return
	for i in 45:
		if current_scene!=null and current_scene.scene_file_path==TITLE:break
		await ticks(1)
	var title:=current_scene
	if not expect(is_instance_valid(title) and title.scene_file_path==TITLE and title._play.is_visible_in_tree() and root.get_node("World")!=null and get_nodes_in_group("player").is_empty(),"real packed title, Play visible, no running player"):return
	await ticks(4)
	if not await click(title._settings_button):return
	if not expect(title._settings.is_visible_in_tree(),"real title settings open"):return
	if not await click(title._russian if expected=="en" else title._english):return
	if not expect(language.current!=expected,"title language changes immediately"):return
	if not await click(title._english if expected=="en" else title._russian):return
	await key(KEY_ESCAPE)
	if not expect(title._play.is_visible_in_tree() and not title._settings.visible,"return to title with keyboard"):return
	state.requested_seed=42
	if not await click(title._play):return
	# Start now admits the real staged resource loader immediately and yields
	# between PackedScene/film preparation phases. Assert its visible, focused
	# cancellation control before waiting on actual film readiness, never a
	# fixed-tick guess or the half-assembled cinematic object.
	var loader:Node=title.get_node_or_null("ThresholdLoading")
	if not expect(is_instance_valid(loader) and loader.visible and title._busy and loader._cancel.is_visible_in_tree() and not loader._cancel.disabled and root.get_visible_rect().grow(1).encloses(loader._cancel.get_global_rect()),"actual packed Start presents cancellable staged loading"):return
	if stage=="first":
		var deadline:=Time.get_ticks_msec()+30000
		while is_instance_valid(title) and (not is_instance_valid(title._cinematic) or not title._cinematic.running) and Time.get_ticks_msec()<deadline:
			await process_frame
		if not expect(is_instance_valid(title) and is_instance_valid(title._cinematic) and title._cinematic.running and title._cinematic.visible and not loader.visible,"cold Play opens actual packed prologue"):return
		var fold:Node3D=title._cinematic.stage.boss
		if not expect(is_instance_valid(fold) and fold._using_standing and fold._skeleton.get_bone_count()==35 and absf(fold.position.y-.03188)<.00001,"actual packed prologue uses reviewed standing Fold, not legacy fallback, on corrected floor mount"):return
		await key(KEY_ESCAPE)
	for i in 300:
		if current_scene!=null and current_scene.scene_file_path==MAIN:break
		if stage=="relaunch" and is_instance_valid(title) and is_instance_valid(title._cinematic):
			if not expect(false,"seen Play does not instantiate the prologue"):return
		await ticks(1)
	game=current_scene
	if not expect(game!=null and game.scene_file_path==MAIN and state.run_seed==42,"Play entered actual packed clearing with exact seed"):return
	for i in 550:
		if game.flow.state_name()=="HUNT":break
		await ticks(1)
	if not expect(game.flow.state_name()=="HUNT" and game.player.control_enabled and not paused,"real ordinary packed HUNT started with controls enabled"):return
	player=game.player
	if stage=="first":
		if not await _dash_and_pause():return
	else:
		var menu:=await _pause_settings()
		if menu==null:return
		if not await _report(menu) or not await _credits(menu):return
		if not expect(language.current=="ru" and menu._russian.button_pressed,"fresh packed process carries persisted Russian selection"):return
		if not await click(menu._english):return
		await ticks(4)
		var cfg:=ConfigFile.new()
		if not expect(language.current=="en" and cfg.load("user://language.cfg")==OK and cfg.get_value("interface","language")=="en","actual English UI choice survives second launch and saves"):return
		await key(KEY_ESCAPE);await key(KEY_ESCAPE)
		if not expect(not paused,"actual second cold process resumes after settings"):return
	print("checks: %d    failures: 0\nRESULT: ALL PASS (%s), packed input host"%[checks,stage])
	root.get_node("AudioManager").stop_all()
	await create_timer(.12,true,false,true).timeout
	quit(0)
