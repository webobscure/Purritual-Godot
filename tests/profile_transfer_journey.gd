class_name ProfileTransferJourneyTree
extends "res://tests/newcomer_journey.gd"
const Schema := preload("res://scripts/profile_transfer/bundle_schema.gd")
const Tx := preload("res://scripts/profile_transfer/profile_transaction.gd")
const SafeFile := preload("res://scripts/core/safe_profile_file.gd")
var transfer: Node
var menu: Node
var page: Node
var stage: String
var port: String
var prior: Dictionary={}

func snapshot() -> Dictionary:
	var result:={}
	for id in Schema.IDS:
		for suffix in Schema.MUTABLE_SUFFIXES+Schema.PROTECTED_SUFFIXES:
			var p:=Schema.path_for(id,suffix)
			if FileAccess.file_exists(p):result[p]=FileAccess.get_sha256(p)
	return result

func pad(button:JoyButton) -> void:
	for down in [true,false]:
		var e:=InputEventJoypadButton.new();e.button_index=button;e.device=0;e.pressed=down;e.pressure=1.0 if down else 0.0
		Input.parse_input_event(e);Input.flush_buffered_events();await ticks(2)

func fit() -> bool:
	var b:Rect2=page.get_global_rect()
	var ok:=root.get_visible_rect().grow(.5).encloses(b)
	if not ok:print("PROFILE GEOMETRY page bounds ",b," viewport ",root.get_visible_rect())
	for node:Control in [page.heading,page.detail,page.status,page.export_button,page.import_button,page.back_button,page.cancel_button,page.confirm_button]:
		if not node.is_visible_in_tree():continue
		if not b.grow(.5).encloses(node.get_global_rect()):print("PROFILE GEOMETRY ",node.name," outside ",node.get_global_rect()," panel ",b);ok=false
		if node is Label and node.get_minimum_size().y>node.size.y+.5:print("PROFILE GEOMETRY clipped ",node.name);ok=false
		if node is Button:
			var w:float=node.get_theme_font("font").get_string_size(node.text,HORIZONTAL_ALIGNMENT_LEFT,-1,node.get_theme_font_size("font_size")).x
			if w+12>node.size.x:print("PROFILE GEOMETRY button ",node.name);ok=false
	return ok

func select_file(b:BaseButton,path:String)->bool:
	if not await click(b):return false
	if not expect(page.picker_open() and page.picker.visible,"actual button opens local filesystem FileDialog"):return false
	# Headless has no OS picker UI; emulate chosen local filename only via
	# actual FileDialog signal. All settings, buttons and preview are native.
	page.picker.file_selected.emit(path)
	await ticks(6)
	return expect(not page.picker_open(),"selected local filename returns to profile page")

func _journey() -> void:
	if not expect(_isolated(),"isolated personal-data-free fixture"):return
	transfer=root.get_node("ProfileTransfer")
	run_state=root.get_node("RunState");language=root.get_node("Language")
	var access:=root.get_node("Accessibility")
	stage=OS.get_environment("PURRITUAL_TRANSFER_STAGE");port=OS.get_environment("PURRITUAL_TRANSFER_PORT")
	requested_language=OS.get_environment("PURRITUAL_JOURNEY_LANGUAGE")
	root.size=Vector2i(850,480)
	if not expect(transfer.startup_status.status==StringName(OS.get_environment("PURRITUAL_TRANSFER_EXPECT")),"early autoload status "+str(transfer.startup_status)):return
	if stage=="applied":
		if not expect(language.current==("ru" if requested_language=="en" else "en") and access.reduced and access.large_text and access.stored_volume(&"master")==37,"imported actual locale, motion, large text and volume loaded before F5"):return
		if not expect(Schema.inspect_profile("archive").data.stamps.has("future/opaque") and Schema.inspect_profile("history").data.results.size()==1,"old V1 archive opaque stamp and immutable history preserved"):return
		if requested_language=="ru":
			if not expect(root.get_node("InputSetup").key_name(&"interact")=="T" and Schema.inspect_profile("trials").data.selected.no_dash and Schema.inspect_profile("cover").data.selected=="moonbound" and Schema.inspect_profile("regions").data.visited.size()==2 and Schema.inspect_profile("reading").data.read.size()==2 and Schema.inspect_profile("local_sink").data.accepted.size()==2,"all twelve owner schemas imported, actual T control loaded before play and offline receipts remain local"):return
	elif not expect(language.current==requested_language and not access.reduced and access.stored_volume(&"master")==72,"actual original settings loaded with no partial import"):return
	var game:=await arrival(MAIN)
	if game==null:return
	if not await hunt(game):return
	var catalog:RefCounted=load("res://scripts/bestiary/catalog.gd").new()
	var known:Array=Schema.CAT_STAMP_IDS+Schema.OTHER_STAMP_IDS
	print("PROFILE ARCHIVE IDS ",catalog.pages.keys())
	if not expect(catalog.pages.size()==known.size() and known.all(func(id):return catalog.pages.has(id) and catalog.allowed(id)==Schema.archive_allowed(id)),"early archive identity schema exactly matches actual released runtime registry"):return
	menu=game.get_node("PauseMenu")
	await key(KEY_ESCAPE)
	if not expect(paused and menu.is_open(),"actual Escape opens play pause"):return
	if not await click(menu._settings):return
	if not await click(menu._profile_button):return
	page=menu._profile_page
	if not expect(page.visible and page.is_in_group("open_profile_transfer") and page.back_button.has_focus() and (page.heading.text=="Локальный профиль" if language.current=="ru" else page.heading.text=="Local profile"),"Settings opens distinct Local Profile with safe Back focus"):return
	if stage in ["applied","rolled_back","not_applied","blocked"]:
		if not expect(page.status.visible and fit(),"startup result is localized and visible in real Settings page"):return
		print("checks: %d    failures: 0\nRESULT: ALL PASS"%checks);TestExit.quit(self,0);return
	prior=snapshot()
	if port.get_base_dir().get_file() in ["force","interrupted"]:
		if not await select_file(page.import_button,port+"/import.json"):return
		if not expect(page.cancel_button.has_focus() and transfer.has_preview() and snapshot()==prior and not Tx.pending(),"fault scenario same actual preview/explicit confirmation, no live bytes changed"):return
		print("checks: %d    failures: 0\nRESULT: READY TO CONFIRM"%checks)
		await click(page.confirm_button);await ticks(40)
		expect(false,"explicit confirm must close game");return
	var malformed_stamp:Dictionary=Schema.decode("archive",'{"version":1,"stamps":{"cat/normal_cat":8}}')
	var duplicate_version:Dictionary=Schema.decode_bundle('{"version":2,"version":1,"format":"purritual-local-profile","files":[]}')
	var duplicate_cfg:Dictionary=Schema.decode("language",'[profile]\nversion=9\nversion=1\n[interface]\nlanguage="en"\n')
	if not expect(malformed_stamp.state==SafeFile.CORRUPT and duplicate_version.state==SafeFile.CORRUPT and duplicate_cfg.state==SafeFile.CORRUPT,"known impossible stamp and duplicate version are refused"):return
	# A future recovery copy is never silently selected, overwritten or
	# removed even if primary is valid. Restore only our synthetic injection.
	var future_path:=Schema.path_for("archive",".bak")
	var f:=FileAccess.open(future_path,FileAccess.WRITE);f.store_string('{"version":9,"future":true}');f.close()
	var future_hash:=FileAccess.get_sha256(future_path)
	var blocked:Dictionary=transfer.preview_from(port+"/import.json")
	var rejected_export:Dictionary=transfer.export_to(port+"/future-export.json")
	if not expect(blocked.error!=OK and rejected_export.error!=OK and FileAccess.get_sha256(future_path)==future_hash and not Tx.pending() and not FileAccess.file_exists(port+"/future-export.json"),"future destination backup blocks preview/export; exact bytes retained"):return
	DirAccess.remove_absolute(future_path)
	if not expect(snapshot()==prior and not Schema.allowed_selection(ProjectSettings.globalize_path(Schema.path_for("archive")),true),"restored synthetic fixture; managed path forbidden even after explicit save selection"):return
	if not await select_file(page.export_button,port+"/export.json"):return
	var exported:=Schema.inspect_bundle(port+"/export.json")
	if not expect(exported.state==SafeFile.VALID and exported.data.size()==12 and snapshot()==prior and not Tx.pending(),"all 12 saved primary files exported; live bytes and journal unchanged"):return
	for id in Schema.IDS:
		if not expect(exported.data[id].to_utf8_buffer()==FileAccess.get_file_as_bytes(Schema.path_for(id)),"export exact original UTF-8 bytes "+id):return
	if not await select_file(page.import_button,port+"/import.json"):return
	if not expect(transfer.has_preview() and page.cancel_button.has_focus() and page.confirm_button.visible and not page.confirm_button.disabled and page._review.counts.history==1 and page._review.counts.settings==(4 if requested_language=="ru" else 2) and page._review.counts.archive_stamps==2 and page._review.included.size()==(12 if requested_language=="ru" else 4) and snapshot()==prior and not Tx.pending(),"actual preview counts, safe default Cancel, no writes"):return
	for size in [Vector2i(800,600),Vector2i(850,480),Vector2i(1280,720)]:
		for large in [false,true]:
			root.size=size
			# Test-only in-memory accessibility change: no persistence.
			access.large_text=large;access.text_size_changed.emit();await ticks(5)
			if not expect(fit(),"preview and explicit confirmation geometry %s large=%s"%[size,large]):return
	access.large_text=false;access.text_size_changed.emit();await ticks(4)
	var run_before:int=run_state.run_number
	await key(KEY_R);await key(KEY_F10)
	if not expect(run_state.run_number==run_before and paused and transfer.has_preview(),"R/F10 cannot restart or change mode over import preview"):return
	await pad(JOY_BUTTON_B)
	if not expect(not transfer.has_preview() and page.visible and page.import_button.has_focus() and snapshot()==prior and not Tx.pending(),"gamepad Back cancels preview with all bytes unchanged"):return
	for name in ["malformed","future","unknown","duplicate","pair"]:
		if not await select_file(page.import_button,port+"/"+name+".json"):return
		if not expect(not transfer.has_preview() and page.status.visible and snapshot()==prior and not Tx.pending(),"rejected "+name+" without any write"):return
	if not await select_file(page.import_button,port+"/import.json"):return
	await key(KEY_ESCAPE)
	if not expect(not transfer.has_preview() and page.visible and snapshot()==prior,"keyboard Escape cancels only preview"):return
	if not await select_file(page.import_button,port+"/import.json"):return
	if not expect(page.cancel_button.has_focus(),"confirmation requires changing default Cancel focus"):return
	print("checks: %d    failures: 0\nRESULT: READY TO CONFIRM"%checks)
	await click(page.confirm_button)
	# If actual button didn't quit as authorized, fail (runner also checks).
	await ticks(40)
	print("CONFIRM STATUS ",page.status.text)
	expect(false,"explicit confirm must close game")
