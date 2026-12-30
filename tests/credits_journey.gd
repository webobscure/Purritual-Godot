class_name CreditsJourneyTree
extends "res://tests/gamepad_menu_journey.gd"
## Real F5 / actual Settings and native keyboard/controller/mouse events.
## Fresh disposable profile; neither notices nor copied text include save data.
var access: Node
var menu: Node
var credits: Node
var pause_manager: Node

func _fit_page() -> bool:
	var visible := root.get_visible_rect().grow(1)
	for c: Control in [credits, credits.title, credits.intro, credits.game_button, credits.engine_button, credits.body, credits.page_up, credits.page_down, credits.copy_button, credits.back_button]:
		if not expect(c.is_visible_in_tree() and visible.encloses(c.get_global_rect()),"visible credits control %s at %s large=%s" % [c.name,root.size,access.large_text]):return false
		if c is Button:
			var f:=c.get_theme_font("font");var font:=c.get_theme_font_size("font_size")
			if not expect(f.get_string_size(c.tr(c.text),HORIZONTAL_ALIGNMENT_LEFT,-1,font).x <= c.size.x-12,"localized button has horizontal breathing room: "+String(c.name)):return false
	return expect(credits.body.editable==false and credits.body.selecting_enabled and credits.body.wrap_mode==TextEdit.LINE_WRAPPING_BOUNDARY and credits.body.get_theme_font_size("font_size")==access.type_px(26),"read-only selectable wrapped body obeys text-scale policy")

func _asset_notices()->bool:
	var shown:String=credits.body.text
	if not expect("JonasDichelle" in shown and "http://www.blendswap.com/blends/view/86110" in shown and "Rigged and animated Cat" in shown and "https://blendswap.com/blend/18519" in shown and "https://creativecommons.org/licenses/by/3.0/" in shown and "CC BY 3.0" in shown and ("Адаптация для PURRITUAL" in shown if requested_language=="ru" else "Adapted for PURRITUAL" in shown),"ordinary cat source, stable links, license and modification notice preserved"):return false
	var fold_change := "Исходные текстуры и материалы удалены." if requested_language=="ru" else "Original source textures and materials were removed."
	var fold_retopology := "ретопология сетки" if requested_language=="ru" else "mesh retopology"
	if not expect("Cat Model — Lova Dahn (lovadahn)" in shown and "https://sketchfab.com/3d-models/cat-model-f79fccece2d2403586ac7407c4fe582b" in shown and "CC BY 4.0" in shown and "https://creativecommons.org/licenses/by/4.0/" in shown and fold_change in shown and fold_retopology in shown,"Great One source attribution and exact license links with localized modification notice"):return false
	var lunar_title := "Модель Лунного хранителя — источник и изменения" if requested_language=="ru" else "Lunar Guardian model — source and modification"
	var lunar_change := "Адаптация для PURRITUAL: низкополигональная геометрия переработана в модель взрослой русской голубой, привязана к 12 опорам анимации; оригинальные короткая дымчато-синяя шерсть, нефритовые глаза, усы и серебристый полумесяц на шерсти." if requested_language=="ru" else "Adapted for PURRITUAL: reduced geometry reshaped into an adult Russian Blue, re-skinned to the 12 visual drives, original short blue coat, jade eyes, whiskers and a silver crescent fur marking."
	var lunar_images := "Исходные текстуры и материалы не использовались." if requested_language=="ru" else "Original source textures and materials were not used."
	var lunar_block := shown.get_slice("\n"+lunar_title+"\n",1).get_slice("\n\n",0)
	if not expect(lunar_title in shown and "Cat Model — Lova Dahn (lovadahn)" in lunar_block and "https://sketchfab.com/3d-models/cat-model-f79fccece2d2403586ac7407c4fe582b" in lunar_block and "CC BY 4.0" in lunar_block and "https://creativecommons.org/licenses/by/4.0/" in lunar_block and lunar_change in lunar_block and lunar_images in lunar_block,"separate Lunar Guardian source attribution, license and localized modification notice"):return false
	var oracle_title := "Модель Сокрытого Оракула — источник и изменения" if requested_language=="ru" else "Veiled Oracle model — source and modification"
	var oracle_change := "Адаптация для PURRITUAL: производная геометрия переработана в модель взрослого сфинкса, стоячие уши и бесшёрстный хвост, геометрические складки кожи, оригинальные угольно-сланцевые карты кожи и пор, тёмно-оливковые радужки с узкими зрачками, скелет из 35 костей с сохранением девяти прежних опор анимации." if requested_language=="ru" else "Adapted for PURRITUAL: approved derived geometry reshaped into an adult Sphynx, upright ears and bare tail, geometric skin folds, original charcoal-slate skin and pore maps, dark olive irises with slit pupils, and a 35-bone rig preserving nine legacy visual drives."
	var oracle_images := "Исходные текстуры и материалы не использовались." if requested_language=="ru" else "Original source textures and materials were not used."
	var oracle_block := shown.get_slice("\n"+oracle_title+"\n",1).get_slice("\n\n",0)
	if not expect(oracle_title in shown and "Cat Model — Lova Dahn (lovadahn)" in oracle_block and "https://sketchfab.com/3d-models/cat-model-f79fccece2d2403586ac7407c4fe582b" in oracle_block and "CC BY 4.0" in oracle_block and "https://creativecommons.org/licenses/by/4.0/" in oracle_block and oracle_change in oracle_block and oracle_images in oracle_block,"separate Veiled Oracle source attribution, license and localized modification notice"):return false
	var bengal_title := "Модель Бенгальской охотницы — источник и изменения" if requested_language=="ru" else "Bengal Huntress model — source and modification"
	var bengal_change := "Адаптация для PURRITUAL: разрешённая производная геометрия переработана в модель взрослой бенгальской кошки, оригинальный дымчатый окрас с розетками, янтарные глаза и усы, скелет из 35 костей и новая визуальная анимация." if requested_language=="ru" else "Adapted for PURRITUAL: authorized derivative geometry reshaped into an adult Bengal, original smoke rosette coat, amber eyes and whiskers, 35-bone articulated rig and newly authored visual motion."
	var bengal_images := "Исходные текстуры и материалы не использовались." if requested_language=="ru" else "Original source textures and materials were not used."
	var bengal_notice := "Материал изменён; одобрение исходным автором не подразумевается." if requested_language=="ru" else "The asset is modified; no endorsement by the original author is implied."
	var bengal_block := shown.get_slice("\n"+bengal_title+"\n",1).get_slice("\n\n",0)
	return expect(bengal_title in shown and "Cat Model — Lova Dahn (lovadahn)" in bengal_block and "https://sketchfab.com/3d-models/cat-model-f79fccece2d2403586ac7407c4fe582b" in bengal_block and "CC BY 4.0" in bengal_block and "https://creativecommons.org/licenses/by/4.0/" in bengal_block and bengal_change in bengal_block and bengal_images in bengal_block and bengal_notice in bengal_block,"separate Bengal Huntress source, exact license and localized modification notice")

func _engine_notices()->bool:
	var shown:String=credits.body.text
	var valid:=Engine.get_license_text() in shown
	var count:=0
	for item in Engine.get_copyright_info():
		valid=valid and String(item.name) in shown
		for part in item.parts:
			for author in part.copyright:valid=valid and String(author) in shown
			for file in part.files:valid=valid and String(file) in shown
			valid=valid and String(part.license) in shown
		count+=1
	var info:=Engine.get_license_info()
	for id in info:valid=valid and String(info[id]) in shown
	return expect(valid and count>1 and info.size()>1,"actual engine MIT plus ALL %d copyright groups, file patterns and %d full bundled license texts"%[count,info.size()])

func _journey()->void:
	if not expect(_isolated(),"real ordinary F5 isolated credits journey"):return
	requested_language="en" if OS.get_cmdline_user_args().has("--run-seed=42") else "ru"
	root.size=Vector2i(1280,720)
	language=root.get_node("Language");run_state=root.get_node("RunState");access=root.get_node("Accessibility");pause_manager=root.get_node("Pause")
	var game:=await arrival(MAIN)
	if game==null:return
	await ticks(8)
	var guide:Node=game.get_node("FirstRunGuide")
	if language.current!=requested_language and not await click(guide._language):return
	if not await click(guide._skip) or not await hunt(game):return
	menu=game.get_node("PauseMenu");credits=menu._credits_page
	await key(KEY_ESCAPE)
	if not await click(menu._settings):return
	for large in [false,true]:
		if access.large_text!=large:
			if not await click(menu._large_text):return
			await ticks(4)
		for viewport:Vector2i in [Vector2i(850,480),Vector2i(800,600),Vector2i(1280,720)]:
			root.size=viewport;await ticks(5)
			if not await click(menu._credits_button):return
			await ticks(5)
			if not expect(credits.visible and not menu._settings_page.visible and paused and pause_manager.reasons().size()==1 and pause_manager.holds(&"player_pause") and credits.game_button.has_focus(),"credits own page in existing player pause; no extra reason"):return
			if not _fit_page() or not _asset_notices():return
			# Actual A press through selected tab and dpad movement. The long
			# notice loads lazily only on this explicit engine tab action.
			await press(RIGHT)
			if not expect(credits.engine_button.has_focus(),"pad reaches engine notices tab"):return
			await press(A);await ticks(4)
			if not _engine_notices() or not _fit_page():return
			var scroll:float=credits.body.scroll_vertical
			if not await click(credits.page_down):return
			await ticks(3)
			if not expect(credits.body.scroll_vertical>scroll,"actual visible control scrolls long notice content"):return
			if not await click(credits.page_up):return
			await ticks(3)
			if not expect(credits.body.scroll_vertical<1.0,"page-up returns to beginning"):return
			if not await click(credits.copy_button):return
			if not expect((DisplayServer.clipboard_get()==credits.body.text if DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD) else credits.body.get_selected_text()==credits.body.text and credits.copy_button.text==credits.tr("Text selected")),"explicit copy or truthful full-text selection fallback"):return
			if not expect("user://" not in credits.body.text and "--run-seed" not in credits.body.text,"notices omit profile data and run diagnostics"):return
			await key(KEY_ESCAPE)
			if not expect(not credits.visible and menu._settings_page.visible and menu._credits_button.has_focus() and paused,"Escape returns only to Settings and invoking focus after text selection"):return
	# Full native controller-only entry and Back from long text.
	if not expect(menu._credits_button.has_focus(),"credits button restored on Settings"):return
	await press(A);await press(RIGHT);await press(A)
	if not expect(credits.visible and credits.engine_button.has_focus(),"controller enters Settings credits and opens notices"):return
	await press(DOWN)
	if not expect(credits.page_down.has_focus() or credits.page_up.has_focus() or credits.copy_button.has_focus() or credits.back_button.has_focus(),"controller reaches notice navigation footer"):return
	await press(B)
	if not expect(menu._settings_page.visible and menu._credits_button.has_focus() and paused,"controller B returns only to Settings"):return
	await press(A)
	if not await click(credits.back_button):return
	if not expect(menu._settings_page.visible and menu._credits_button.has_focus(),"visible Back button returns invoking control"):return
	await key(KEY_ESCAPE);await key(KEY_ESCAPE)
	if not expect(not menu.is_open() and not paused and game.player.control_enabled,"same real run resumes with no stale credits pause"):return
	print("checks: %d    failures: 0\nRESULT: ALL PASS (%s)"%[checks,requested_language]);quit(0)
