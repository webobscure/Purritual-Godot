extends Node
## Exercises the actual main scene and regular pause input, with a private test-only journal.
const MAIN := preload("res://scenes/world/ritual_clearing.tscn")
const Profile := preload("res://scripts/bestiary/profile.gd")
const Catalog := preload("res://scripts/bestiary/catalog.gd")
var checks := 0
var failures := 0
var path: String
var main: Node
var menu: PauseMenu
var recorder: Node
var p: Profile

func check(msg: String, ok: bool) -> void:
	checks += 1
	if not ok: failures += 1
	print("  [%s] %s" % ["PASS" if ok else "FAIL", msg])

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()

func _run() -> void:
	path = "user://bestiary_test_%d.json" % OS.get_process_id()
	get_window().size = Vector2i(1280,720)
	_store_tests(path + ".storage")
	await _new_main()
	var default_record: bool = recorder._genuine()
	check("real main cannot write a default headless profile", not default_record)
	check("headless override refuses the player's file", not recorder.use_test_profile(Profile.PATH))
	check("isolated path opt-in is accepted", recorder.use_test_profile(path))
	p = recorder.profile
	recorder.prepare()
	# Ignore random seed cats in this isolated sightline fixture.
	recorder.set_process(false)
	check("new game has no pre-discovered entries and makes no file", p.seen_count()==0 and not FileAccess.file_exists(path))
	check("registry parity: seven spawnable cats including Orange and Mushroom, all eight released adversaries, five released gods", p.catalog.shelves[0].size()==CatRegistry.spawnable().size() and p.catalog.shelves[0].size()==7 and p.catalog.pages.has("cat/mushroom_cat") and p.catalog.pages.has("cat/orange_cat") and p.catalog.shelves[1].size()==EnemyRegistry.all().size() and p.catalog.shelves[1].size()==8 and EnemyRegistry.archive_v1().size()==4 and p.catalog.shelves[2]==[Catalog.GOD,Catalog.ORACLE,Catalog.REGENT,Catalog.BENGAL,Catalog.LUNAR] and p.catalog.pages.size()==20 and not p.catalog.pages.has("cat/gregory"))
	recorder._trial_launch = true
	check("experimental route launch in the main scene remains ineligible", not recorder._genuine())
	recorder._trial_launch = false
	DevMode.override = 1
	check("developer mode is ineligible even with a test profile", not recorder._genuine())
	DevMode.override = 0
	RunState.mode = RunState.Mode.SLICE
	check("slice mode remains read-only/off even in an explicit fixture", not recorder._genuine())
	RunState.mode = RunState.Mode.RUN
	while main.flow.state_name() != "HUNT": await get_tree().physics_frame
	main.waves.active = false
	main.spawner.set_enabled(false)
	for c in get_tree().get_nodes_in_group("cats"): c.queue_free()
	await _frames(3)
	var cat: Node3D = main.spawner.spawn_one(CatRegistry.get_species(CatRegistry.NORMAL))
	cat.set_physics_process(false)
	var far: Node3D = main.spawner.spawn_one(CatRegistry.get_species(CatRegistry.FAT))
	far.set_physics_process(false)
	far.global_position = Vector3(800, 0, 800)
	cat.global_position = main.player.global_position + Vector3(1, 0, 0)
	recorder._until_scan = 0.0
	recorder.set_process(true)
	await _frames(3)
	check("in-frustum encounter recorded, off-screen spawn alone is not", p.bits("cat/normal_cat")==1 and p.bits("cat/fat_cat")==0)
	Events.cat_captured.emit(far)
	Events.offering_made.emit({"id": 3333, "run": RunState.run_number, "species": &"fat_cat", "source": &"manual_throw"})
	check("uncaught actor and uncommitted receipt never count", p.bits("cat/fat_cat")==0)
	var enemy: Enemy = main.enemy_spawner.spawn(EnemyRegistry.get_enemy(EnemyRegistry.SHADOW_CREATURE), main.player.global_position + Vector3(3,0,2))
	Events.enemy_died.emit(enemy,1)
	check("a live actor cannot grant a defeat", not p.bits("enemy/shadow_creature") & Catalog.DEFEATED)
	enemy.health.apply_damage(enemy.health.max_hp,main.player)
	check("actual enemy death is recorded", p.bits("enemy/shadow_creature")==9)
	main.player.global_position = main.pit.global_position + Vector3(0,0,6.5)
	main.player.model_root.rotation = Vector3.ZERO
	cat.global_position = main.player.global_position + Vector3(0.7,0,0)
	var serial: int = cat.serial
	await _interact()
	for tick in 80:
		if main.player.is_carrying(): break
		await get_tree().physics_frame
	check("actual E catch, wind-up and player attachment write the species stamp", main.player.is_carrying() and p.bits("cat/normal_cat")==3)
	cat.set_physics_process(true)
	await _interact()
	for tick in 120:
		if RunState.ledger.has_offering(serial): break
		await get_tree().physics_frame
	check("actual E throw through the pit adds offering after the ledger commit", p.bits("cat/normal_cat")==7 and RunState.ledger.has_offering(serial))
	Events.offering_made.emit({"id":serial, "run":RunState.run_number, "species":&"fat_cat", "source":&"manual_throw"})
	check("replayed receipt cannot classify a different cat", p.bits("cat/fat_cat")==0)
	far.serial = serial
	far.consume()
	recorder._sacrificed(far,6)
	recorder._offered({"id":serial,"run":RunState.run_number,"species":&"fat_cat","source":&"manual_throw"})
	check("even paired signals with a historical ID cannot issue new marks outside the pit transaction", p.bits("cat/fat_cat")==0)
	far.queue_free()
	await _spectral()
	await _frames(3)
	var loaded := Profile.new(path)
	loaded.load_local()
	check("new reader sees the acquired marks on disk", loaded.bits("cat/normal_cat")==7 and loaded.bits("enemy/shadow_creature")==9 and loaded.bits("cat/black_cat")==5)
	await _tap(KEY_ESCAPE)
	check("ESC opens the actual pause menu", menu.is_open())
	_click(menu._bestiary)
	await _frames(2)
	var book: Control = menu._book
	check("mouse opens the field bestiary with only the original pause reason", book.visible and Pause.reasons()==[PauseMenu.REASON])
	check("discovered page has useful field notes and actual stamps", book.title.text=="Normal Cat" and "Yes" in book.stats.text and not book.caution.text.is_empty())
	book.rows[1].grab_focus()
	await _tap(KEY_ENTER)
	check("keyboard can select a sealed entry without spoiling name, action or art", book.title.text=="A sealed folio" and book.art.key=="" and "Fat" not in book.rows[1].text)
	_click(book.tabs[1])
	await _frames(2)
	check("chapter click updates index and current creature",book.shelf==1 and book.title.text=="Shadow Creature")
	await _tap(KEY_TAB)
	check("keyboard focus remains inside the book",book.is_ancestor_of(get_viewport().gui_get_focus_owner()))
	var rn := RunState.run_number
	var t: float = main.waves.run_time
	for code in [KEY_R, KEY_F10, KEY_SPACE, KEY_E, KEY_SHIFT]: await _tap(code)
	check("run keys, attack and debug polling cannot escape the book",RunState.run_number==rn and not RunState.is_slice() and t==main.waves.run_time and book.visible and not main.player.is_swinging())
	DevMode.override = 1
	var before_lighting := ViewModes.lighting
	await _tap(KEY_F6)
	check("book captures developer view hotkeys too", ViewModes.lighting==before_lighting)
	DevMode.override = 0
	await _layout(book)
	await _tap(KEY_ESCAPE)
	check("one ESC returns to BESTIARY button; gameplay is still paused",not book.visible and menu.is_open() and get_tree().paused and menu._bestiary.has_focus())
	await _tap(KEY_ESCAPE)
	check("second ESC resumes normally",not menu.is_open() and not get_tree().paused)
	var prior_boss := p.bits(Catalog.GOD)
	Events.boss_defeated.emit()
	check("no boss instance means no defeat",p.bits(Catalog.GOD)==prior_boss)
	# Exercise the actual summon and fight, with clocks accelerated only in this test fixture.
	main.flow.debug_force_summon()
	main.flow._physics_process(60.0)
	main.flow._physics_process(60.0)
	var deity: String = recorder._boss_id()
	check("real boss fight introduces its actual divinity", main.flow.state_name()=="BOSS_FIGHT" and deity in [Catalog.GOD,Catalog.ORACLE,Catalog.REGENT,Catalog.BENGAL,Catalog.LUNAR] and p.bits(deity)==1)
	if main.flow.state_name()=="BOSS_FIGHT":
		main.flow.boss.health.apply_damage(main.flow.boss.health.max_hp,main.player)
		check("accepted zero-HP victory stamps the right boss; v1 Godfall conditional on Fold",p.bits(deity)==9 and p.milestones().has("FIELD_GODFALL_V1")==(deity==Catalog.GOD))
	await _frames(2)
	get_tree().current_scene = self
	main.queue_free()
	await _frames(3)
	await _new_main()
	check("fresh main opts in to the same isolated archive",recorder.use_test_profile(path))
	recorder.prepare()
	check("new run preserves archive without counting old encounters twice",recorder.profile.bits("cat/normal_cat")==7 and recorder.profile.bits(deity)==9 and recorder.profile.bits("cat/black_cat")==5)
	get_tree().current_scene = self
	main.queue_free()
	await _frames(2)
	_clean(path)
	RunState.requested_seed = -1
	DevMode.override = -1
	print("checks: %d    failures: %d\nRESULT: %s" % [checks,failures,"ALL PASS" if failures == 0 else "FAILURES PRESENT"])
	TestExit.quit(get_tree(),0 if failures == 0 else 1)

func _spectral() -> void:
	# Charge stock is fixture setup. Binding, token ownership, flight and pit scoring use
	# the shipping controllers. This species has never been in the player's hands.
	var c: Node3D = main.spawner.spawn_one(CatRegistry.get_species(CatRegistry.BLACK))
	c.global_position = main.player.global_position + Vector3(0.75,0,0)
	c.state = c.State.TIRED
	c._tired_ms = 100000.0
	c.set_physics_process(false)
	RunState.leash.unlocked = true
	RunState.leash.charges = 2
	Input.action_press("spectral_leash")
	var launched: bool = main.leash.begin_binding(c)
	for i in 90:
		if not launched or not main.leash.flights.is_empty(): break
		await get_tree().physics_frame
	Input.action_release("spectral_leash")
	if main.leash.flights.is_empty():
		check("live spectral flight launched", false)
		return
	var token: Dictionary = main.leash.flights[0].token.duplicate()
	check("premature spectral arrival does not add offered", not main.pit.accept_spectral_delivery(c,token) and not p.bits("cat/black_cat") & Catalog.OFFERED)
	for i in 220:
		if main.leash.flights.is_empty(): break
		await get_tree().physics_frame
	check("real spectral arrival adds offered+encountered, never hand-caught",p.bits("cat/black_cat")==5)

func _new_main() -> void:
	RunState.requested_mode = RunState.Mode.RUN
	RunState.requested_seed = 2077
	main = MAIN.instantiate()
	main.process_mode = Node.PROCESS_MODE_PAUSABLE
	get_tree().root.add_child(main)
	get_tree().current_scene = main
	menu = main.get_node("PauseMenu")
	recorder = main.get_node("BestiaryRecorder")
	await _frames(1)

func _store_tests(filename: String) -> void:
	var a := Profile.new(filename)
	a.load_local()
	var durable_events: Array = []
	a.checkpoint_saved.connect(func(keys: PackedStringArray) -> void: durable_events.append(keys))
	check("prototypes and inappropriate category actions never enter the archive",not a.stamp("cat/gregory",Catalog.SEEN) and not a.stamp("enemy/tiny_demon",Catalog.OFFERED))
	check("a species fact is idempotent and implies encounter",a.stamp("cat/fat_cat",Catalog.OFFERED) and not a.stamp("cat/fat_cat",Catalog.OFFERED) and a.bits("cat/fat_cat")==5)
	check("first checkpoint writes successfully",a.flush()==OK)
	check("checkpoint event waits for durable changes; clean flush does not replay", durable_events.size()==1 and a.flush()==OK and durable_events.size()==1)
	a.stamp("enemy/tiny_demon",Catalog.DEFEATED)
	check("second checkpoint retains a previous valid copy",a.flush()==OK and FileAccess.file_exists(filename+".bak"))
	_write(filename,"not a journal")
	var b := Profile.new(filename)
	b.load_local()
	check("malformed primary recovers backup",b.bits("cat/fat_cat")==5)
	b.stamp("cat/ghost_cat", Catalog.CAUGHT)
	check("recovery preserves corrupt original and last good backup",b.flush()==OK and FileAccess.file_exists(filename+".corrupt") and FileAccess.file_exists(filename+".bak"))
	_write(filename,'{"version":2,"stamps":{}}')
	var c := Profile.new(filename)
	c.load_local()
	check("future schema is read-only and never downgraded",c.read_only and not c.stamp(Catalog.GOD,Catalog.DEFEATED) and c.flush()==OK and FileAccess.get_file_as_string(filename)=='{"version":2,"stamps":{}}')
	_clean(filename)
	_write(filename,'{"version":1,"stamps":{"cat/fat_cat":"seven"}}')
	c.load_local()
	check("malformed facts do not award any discoveries",c.seen_count()==0)
	for id in Profile.ARCHIVIST_V1:
		c.stamp(id,Catalog.OFFERED if id.begins_with("cat/") else Catalog.DEFEATED)
	check("original ten still earn all v1 achievements without seeing the Oracle, Regent or Bengal", Profile.ARCHIVIST_V1.size()==10 and c.bits(Catalog.ORACLE)==0 and c.bits(Catalog.REGENT)==0 and c.bits(Catalog.BENGAL)==0 and c.milestones()==PackedStringArray(["FIELD_ARCHIVIST_V1","FIELD_FIVE_OFFERINGS_V1","FIELD_FOUR_ADVERSARIES_V1","FIELD_GODFALL_V1"]))
	_clean(filename)

	# v1 journals from before 039 are still the same schema; old achievement
	# credit and just-seen marks survive, but the four appended pages start sealed.
	var old_stamps := {}
	for id in Profile.ARCHIVIST_V1:
		old_stamps[id] = 5 if id.begins_with("cat/") else 9
	old_stamps[Catalog.ORACLE] = 1
	old_stamps["enemy/future_kind"] = 9 # a newer edition's opaque, well-formed bits
	_write(filename,JSON.stringify({"version":1,"stamps":old_stamps}))
	c.load_local()
	var natives := ["enemy/forest_rootsnarer","enemy/marsh_lantern","enemy/graveyard_bellringer","enemy/ruins_sentinel"]
	var original_achievements := PackedStringArray(["FIELD_ARCHIVIST_V1","FIELD_FIVE_OFFERINGS_V1","FIELD_FOUR_ADVERSARIES_V1","FIELD_GODFALL_V1"])
	check("old v1 save preserves facts and all four earned achievements, new pages sealed", c.seen_count()==11 and c.bits(Catalog.ORACLE)==1 and natives.all(func(id:String)->bool:return c.bits(id)==0) and c.milestones()==original_achievements)
	check("unknown keys and invalid native actions cannot create discoveries",not c.stamp("enemy/future_kind",Catalog.SEEN) and not c.stamp(natives[0],Catalog.OFFERED) and not c.stamp(natives[1],Catalog.CAUGHT) and not c.stamp(natives[2],16))
	check("accepted native defeat changes exactly its own page and persists",c.stamp(natives[0],Catalog.DEFEATED) and c.flush()==OK and c.bits(natives[0])==9 and natives.slice(1).all(func(id:String)->bool:return c.bits(id)==0))
	var migrated := Profile.new(filename)
	migrated.load_local()
	check("reload retains old journal, new native and opaque future key, v1 achievements frozen",migrated.seen_count()==12 and migrated.bits(natives[0])==9 and migrated.bits(Catalog.ORACLE)==1 and migrated.bits("enemy/future_kind")==9 and migrated.milestones()==original_achievements)
	# Malformed known/future bits cannot spoil a folio or overwrite a good backup.
	var invalid := old_stamps.duplicate()
	invalid[natives[1]] = 7 # cat-only actions on an adversary
	_write(filename,JSON.stringify({"version":1,"stamps":invalid}))
	migrated.load_local()
	check("invalid known native bits recover previous good archive, never reveal native",migrated.seen_count()==11 and migrated.bits(natives[1])==0 and migrated.milestones()==original_achievements)
	invalid.erase(natives[1])
	invalid["enemy/future_kind"] = 16
	_write(filename,JSON.stringify({"version":1,"stamps":invalid}))
	migrated.load_local()
	check("out-of-range unknown facts never reveal or erase valid backup",migrated.seen_count()==11 and migrated.bits("enemy/future_kind")==9 and migrated.milestones()==original_achievements)
	_clean(filename)

	# A missing parent makes writes fail without filesystem permissions or permanent
	# damage. Retrying once the directory exists commits the same in-memory data.
	var dir := filename + ".missing_dir"
	var retry := Profile.new(dir + "/archive.json")
	var retried: Array = []
	retry.checkpoint_saved.connect(func(keys: PackedStringArray) -> void: retried.append(keys))
	retry.stamp(Catalog.GOD, Catalog.DEFEATED)
	check("I/O failure retains facts without emitting durable achievement checkpoint",
		retry.flush()!=OK and retry.bits(Catalog.GOD)==9 and retried.is_empty())
	DirAccess.make_dir_absolute(dir)
	check("I/O recovery retries dirty snapshot once",retry.flush()==OK and retried.size()==1)
	_clean(dir + "/archive.json")
	DirAccess.remove_absolute(dir)

func _layout(book: Control) -> void:
	# Render the longest real lore and every discoverable title, not just sealed pages.
	# This preview is in-memory and is never flushed into the gameplay archive.
	var original: Profile = book.profile
	var illustrated := Profile.new(path + ".layout")
	for id in illustrated.catalog.pages: illustrated.stamp(id,Catalog.SEEN)
	book.profile = illustrated
	# Vary session presentation without overwriting a developer/player's saved
	# language or accessibility preferences when this scene suite runs locally.
	var original_locale: String = Language.current
	var original_large: bool = Accessibility.large_text
	for locale in ["en","ru"]:
		Language._apply(locale)
		for large in [false,true]:
			Accessibility.large_text = large
			Accessibility.text_size_changed.emit()
			for res in [Vector2i(800,600),Vector2i(850,480),Vector2i(1280,720),Vector2i(1600,900),Vector2i(1920,1080)]:
				get_window().size = res
				await _frames(3)
				var fits := true
				for group in 3:
					book._chapter_to(group)
					for i in book.profile.catalog.shelves[group].size():
						book._folio_to(i)
						await _frames(3)
						var bounds: Rect2 = book.panel.get_global_rect()
						fits = fits and get_viewport().get_visible_rect().encloses(bounds)
						for ctl in [book.mast,book.collection,book.chapter,book.title,book.tag,book.legend,book.caution,book.stats,book.back,book.hint,book.art]+book.tabs+book.rows:
							if ctl.visible and not bounds.encloses(ctl.get_global_rect()):
								fits = false
								print("OUTSIDE folio ",group,"/",i," ",ctl.name," ",ctl.get_global_rect()," panel ",bounds)
						var labels := [book.legend,book.caution,book.title,book.tag]
						for j in labels.size():
							var l: Label = labels[j]
							var next: Label = [book.caution,book.stats,book.tag,book.legend][j]
							if l.position.y+l.size.y > next.position.y + .1 or l.get_minimum_size().y > l.size.y + .1:
								fits = false
								print("PROSE FOLIO ",group,"/",i," ",l.text," y/h ",l.position.y,"/",l.size.y," min ",l.get_minimum_size().y," next ",next.position.y)
						for j in book.profile.catalog.shelves[group].size():
							var row: Button = book.rows[j]
							var width := row.get_theme_font("font").get_string_size(row.text,HORIZONTAL_ALIGNMENT_LEFT,-1,row.get_theme_font_size("font_size")).x
							if width+16.0 > row.size.x + .1 or (j+1 < book.profile.catalog.shelves[group].size() and row.position.y+row.size.y > book.rows[j+1].position.y+.1):
								fits = false
								print("ROW FOLIO ",group,"/",i," ",row.text," width ",width,"/",row.size.x," height ",row.size.y)
				check("%s %s large=%s: all %d illustrated folios and index rows fit" % [str(res),locale,str(large),book.profile.catalog.pages.size()],fits)
	# Seen-only fixtures cannot reveal the longer post-rescue field notes.
	# Use isolated durable wins at our tightest supported large-type size.
	var rescued := Profile.new(path + ".rescued-layout")
	_clean(rescued._path)
	rescued.load_local()
	for id: String in rescued.catalog.shelves[2]: rescued.stamp(id, Catalog.DEFEATED)
	check("isolated rescued-guardian layout fixture committed", rescued.flush() == OK)
	book.profile = rescued
	Accessibility.large_text = true
	Accessibility.text_size_changed.emit()
	get_window().size = Vector2i(850, 480)
	await _frames(3)
	book._chapter_to(2)
	for i in rescued.catalog.shelves[2].size():
		book._folio_to(i)
		await _frames(3)
		var id: String = rescued.catalog.shelves[2][i]
		check("large RU rescue note, hint and seal fit: " + id, book.legend.text == book.FREED_NOTES[id] and book.legend.get_visible_line_count() >= book.legend.get_line_count() and book.legend.get_rect().end.y + 1 <= book.caution.position.y and book.caution.get_rect().end.y + 1 <= book.stats.position.y and book.panel.get_global_rect().encloses(book.stats.get_global_rect()))
	_clean(rescued._path)
	Accessibility.large_text = original_large
	Accessibility.text_size_changed.emit()
	Language._apply(original_locale)
	book.profile = original
	book._chapter_to(0)
func _write(file: String, data: String) -> void:
	var f := FileAccess.open(file,FileAccess.WRITE)
	f.store_string(data)
	f.close()
func _clean(file: String) -> void:
	for ext in ["",".bak",".tmp",".next",".corrupt"]:
		if FileAccess.file_exists(file+ext): DirAccess.remove_absolute(file+ext)
		if FileAccess.file_exists(file+".reading.json"+ext): DirAccess.remove_absolute(file+".reading.json"+ext)
func _frames(n: int) -> void:
	for i in n: await get_tree().process_frame
func _interact() -> void:
	for down in [true,false]:
		var e := InputEventKey.new()
		e.pressed = down
		e.keycode = KEY_E
		e.physical_keycode = KEY_E
		Input.parse_input_event(e)
		for tick in 2: await get_tree().physics_frame
func _tap(code: Key) -> void:
	for pressed in [true,false]:
		var e := InputEventKey.new()
		e.pressed=pressed
		e.keycode=code
		e.physical_keycode=code
		Input.parse_input_event(e)
		await _frames(2)
func _click(control: Control) -> void:
	var at := get_viewport().get_final_transform() * control.get_global_rect().get_center()
	var m := InputEventMouseMotion.new()
	m.position=at
	m.global_position=at
	get_viewport().push_input(m)
	for pressed in [true,false]:
		var e := InputEventMouseButton.new()
		e.position=at
		e.global_position=at
		e.button_index=MOUSE_BUTTON_LEFT
		e.pressed=pressed
		get_viewport().push_input(e)
