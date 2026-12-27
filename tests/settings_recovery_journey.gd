class_name SettingsRecoveryJourneyTree
extends "res://tests/newcomer_journey.gd"
## Real F5 boot in independent disposable processes: existing settings files,
## genuine pause controls, exact previous-good recovery and untouched future
## files. Never read or write a real player profile or change gameplay stats.
const ACCESS := "user://accessibility_v1.json"
const CONTROLS := "user://controls_v1.json"
const LANGUAGE := "user://language.cfg"
const GUIDE := "user://first_run_guide.cfg"
const ARCHIVE := "user://field_bestiary.json"
const PATHS := [ACCESS,CONTROLS,LANGUAGE,GUIDE]
const OLD_ARCHIVE := '{"version":1,"stamps":{"cat/fat_cat":7,"cat/future":1}}'
var game: Node
var menu: Node
var p: CharacterBody3D
var acc: Node
var setup: Node
var mix: Node
var guide: Node
var stage := ""

func _levels() -> Array:
	return [&"master",&"environment",&"effects"].map(func(id:StringName)->int:return mix.volume(id))

func _buses() -> bool:
	var ids := ["Master","Ritual Environment","Ritual Effects"]
	var levels:=_levels()
	for i in ids.size():
		var bus:=AudioServer.get_bus_index(ids[i])
		if bus<0 or AudioServer.is_bus_mute(bus)!=(levels[i]==0):return false
		if levels[i]>0 and not is_equal_approx(db_to_linear(AudioServer.get_bus_volume_db(bus)),float(levels[i])/100.):return false
	return true

func _physical(action: StringName, code: Key) -> bool:
	for e in InputMap.action_get_events(action):
		if e is InputEventKey and e.physical_keycode==code:return true
	return false

func _cfg(path: String)->ConfigFile:
	var cfg:=ConfigFile.new()
	cfg.load(path)
	return cfg

func _sha_all()->Array[String]:
	var out:Array[String]=[]
	for path in PATHS:out.append(FileAccess.get_sha256(path))
	return out

func _disk_supported(migrated: bool, restored: bool = false) -> bool:
	var a=JSON.parse_string(FileAccess.get_file_as_string(ACCESS))
	var c=JSON.parse_string(FileAccess.get_file_as_string(CONTROLS))
	var l:=_cfg(LANGUAGE)
	var g:=_cfg(GUIDE)
	if not a is Dictionary or not c is Dictionary:return false
	var legacy_cfg:bool=not l.has_section_key("profile","version") and not g.has_section_key("profile","version")
	var versioned:bool=l.get_value("profile","version",0)==1 and g.get_value("profile","version",0)==1
	return a.version==1 and c.version==1 and a.opaque.keep==[true,7.] and c.opaque=="retain controls extension" and l.get_value("opaque","keep","")=="retain language section" and g.get_value("opaque","keep","")=="retain guide section" and (versioned if migrated else legacy_cfg) and g.get_value("guide","seen",false)==true and FileAccess.get_file_as_string(ARCHIVE)==OLD_ARCHIVE and (not restored or PATHS.all(func(path:String)->bool:return FileAccess.get_sha256(path)==FileAccess.get_sha256(path+".bak") and FileAccess.get_file_as_bytes(path+".corrupt")==PackedByteArray([255,0,254,1])))

func _settings() -> bool:
	await key(KEY_ESCAPE)
	if not expect(paused and menu.is_open(),"actual Escape pause"):return false
	return await click(menu._settings)

func _sound_change() -> bool:
	if not await click(menu._sound):return false
	var panel:Node=menu._sound_page
	var lower:=panel.find_child("Master",true,false).get_node("Lower") as Button
	if not await click(lower):return false
	await key(KEY_ESCAPE)
	return expect(menu._settings_page.visible,"actual sound minus and return to existing settings")

func _guide_replay() -> bool:
	# Settings -> pause menu first. The replay's own pause reason closes
	# only itself, and explicit Return to Pause is the actual preference action.
	await key(KEY_ESCAPE)
	if not await click(menu._guide):return false
	if not expect(guide.is_open(),"actual How to Play guide replay opened"):return false
	await key(KEY_ESCAPE)
	return expect(not guide.is_open() and paused and menu.is_open(),"actual guide replay finished, still original pause")

func _journey() -> void:
	if not expect(_isolated(),"exact disposable ordinary F5 migration profile"):return
	root.size=Vector2i(1280,720)
	stage=OS.get_environment("PURRITUAL_PROFILE_STAGE")
	game=await arrival(MAIN)
	if game==null:return
	await ticks(5)
	acc=root.get_node("Accessibility")
	setup=root.get_node("InputSetup")
	mix=root.get_node("AudioManager")
	language=root.get_node("Language")
	run_state=root.get_node("RunState")
	guide=get_first_node_in_group("first_run_guide")
	if not expect(not guide.is_open(),"known legacy/validated seen guide or protected future is not reopened"):return
	if not await hunt(game):return
	menu=game.get_node("PauseMenu")
	p=game.player
	if stage=="legacy":
		if not expect(language.current=="ru" and acc.large_text and acc.large_cursor and acc.reduced and _levels()==[70,60,80] and _buses() and setup.key_name(&"interact")=="T" and setup.mouse_name(&"ritual_cast")=="MMB" and _physical(&"interact",KEY_T) and not _physical(&"interact",KEY_E) and _disk_supported(false),"actual boot reads old settings, locale, bus levels, options, bindings and guide without rewriting legacy cfg"):return
		if not expect(not FileAccess.file_exists(LANGUAGE+".bak") and not FileAccess.file_exists(GUIDE+".bak"),"legacy read alone writes no migration or backup"):return
		if not await _settings():return
		if not await click(menu._english):return
		if not await click(menu._large_text) or not await click(menu._motion):return
		if not await click(menu._settings_page.find_child("LargeCursor",true,false)):return
		if not expect(language.current=="en" and not acc.large_text and not acc.large_cursor and not acc.reduced,"actual menu changes language, text, cursor and reduced effects"):return
		if not await _sound_change():return
		if not expect(_levels()==[60,60,80] and _buses() and mix.last_volume_save_error==OK,"actual audio bus adjustment persisted after other accessibility choices"):return
		if not await click(menu._controls):return
		var sheet:Node=menu._bindings
		if not await click(sheet.find_child("BindKey_interact",true,false)):return
		await key(KEY_G)
		if not expect(setup.key_name(&"interact")=="G" and _physical(&"interact",KEY_G) and not _physical(&"interact",KEY_T) and setup.mouse_name(&"ritual_cast")=="MMB","actual binding capture changes only selected physical slot"):return
		await key(KEY_ESCAPE)
		if not await _guide_replay():return
		if not expect(guide.last_save_error==OK and _disk_supported(true),"explicit real writes migrate only metadata, keep unknown JSON/cfg values and old bestiary byte-for-byte"):return
		var l:=_cfg(LANGUAGE+".bak")
		var g:=_cfg(GUIDE+".bak")
		var backup_a=JSON.parse_string(FileAccess.get_file_as_string(ACCESS+".bak"))
		var backup_c=JSON.parse_string(FileAccess.get_file_as_string(CONTROLS+".bak"))
		if not expect(not l.has_section_key("profile","version") and l.get_value("interface","language")=="ru" and not g.has_section_key("profile","version") and g.get_value("guide","seen") and int(backup_a.volume_master)==70 and int(backup_c.keys.interact)==KEY_T and PATHS.all(func(path:String)->bool:return FileAccess.file_exists(path+".bak") and not FileAccess.file_exists(path+".new")),"every previous supported copy remains exact and staging installs complete"):return
		var old_run:int=run_state.run_number
		await key(KEY_R);await ticks(15)
		game=await arrival(MAIN)
		if game==null or not await hunt(game):return
		if not expect(run_state.run_number!=old_run and language.current=="en" and _levels()==[60,60,80] and setup.key_name(&"interact")=="G" and not acc.large_text and _disk_supported(true),"actual R new run preserves saved user options"):return
	elif stage=="reload":
		if not expect(language.current=="en" and not acc.large_text and not acc.large_cursor and not acc.reduced and _levels()==[60,60,80] and _buses() and setup.key_name(&"interact")=="G" and setup.mouse_name(&"ritual_cast")=="MMB" and _disk_supported(true),"fresh independent F5 process reads complete migrated profile and buses"):return
	elif stage=="recover":
		if not expect(language.current=="ru" and not acc.large_text and not acc.large_cursor and not acc.reduced and _levels()==[70,60,80] and _buses() and setup.key_name(&"interact")=="T" and setup.mouse_name(&"ritual_cast")=="MMB" and _disk_supported(false,true),"actual F5 recovers all four damaged current files from exact previous backups, retains all damaged bytes and old archive"):return
		if not await _settings():return
		if not await click(menu._english):return
		if not await _sound_change():return
		if not expect(language.current=="en" and _levels()==[60,60,80] and _buses() and mix.last_volume_save_error==OK and language.last_save_error==OK and _cfg(LANGUAGE).get_value("opaque","keep")=="retain language section","recovered profile remains usable and durable through actual menu"):return
	elif stage=="future":
		var before:=_sha_all()
		var backup_before:Array[String]=[]
		for path in PATHS:backup_before.append(FileAccess.get_sha256(path+".bak"))
		if not expect(not acc.large_text and not acc.large_cursor and not acc.reduced and _levels()==[100,100,100] and setup.key_name(&"interact")=="E" and _buses() and guide.has_seen_guide()==false,"future primary is not interpreted/downgraded even with good backups"):return
		if not await _settings():return
		if not await click(menu._russian if language.current=="en" else menu._english):return
		if not await click(menu._motion):return
		if not expect(language.last_save_error!=OK and menu._storage_hint.visible and acc.reduced and acc.last_save_error!=OK,"future language/display preferences safely change for session only"):return
		if not await _sound_change():return
		if not expect(_levels()==[90,100,100] and _buses() and mix.last_volume_save_error!=OK and setup.rebind_key(&"interact",KEY_G)!=OK and _physical(&"interact",KEY_E) and not _physical(&"interact",KEY_G),"future audio changes session-only; failed control transaction keeps real InputMap"):return
		if not await _guide_replay():return
		var backups_unchanged:=true
		for i in PATHS.size():backups_unchanged=backups_unchanged and FileAccess.get_sha256(PATHS[i]+".bak")==backup_before[i]
		if not expect(guide.last_save_error!=OK and _sha_all()==before and backups_unchanged and PATHS.all(func(path:String)->bool:return FileAccess.file_exists(path+".bak") and not FileAccess.file_exists(path+".new")) and FileAccess.get_file_as_string(ARCHIVE)==OLD_ARCHIVE,"all four unknown future primaries and previous backups unchanged byte-for-byte after real actions"):return
	else:
		expect(false,"known migration stage")
		return
	print("checks: %d    failures: 0\nRESULT: ALL PASS (%s)"%[checks,stage])
	quit(0)
