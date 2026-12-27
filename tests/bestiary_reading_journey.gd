class_name BestiaryReadingJourneyTree
extends "res://tests/gamepad_menu_journey.gd"
## Real F5, actual camera sighting and enemy/LevelFlow events; fixture places
## ordinary registered actors in visible clear ground. Never invokes a stamp,
## never writes a read marker from the driver. UI input is click, Tab/Enter or
## real joypad press/release, in the ordinary pause-owned book.
const ARCHIVE := "user://bestiary_test_071_live.json"
const SIDE := ARCHIVE+".reading.json"
const REAL := "user://field_bestiary.json"
const NORMAL := "cat/normal_cat"
const FAT := "cat/fat_cat"
const ENEMY := "enemy/shadow_creature"
const SEALED := "cat/orange_cat"
var game:Node
var menu:Node
var book:Control
var recorder:Node
var archive:RefCounted
var world:Node
var p:Node3D
var cat_reg:Script
var enemy_reg:Script
var access:Node
var seed:int
var layout_samples:=0

func _open_book(use_preview:=false) -> bool:
	await key(KEY_ESCAPE)
	if not expect(menu.is_open(),"actual pause menu owns the only pause"):return false
	if not await click(menu._bestiary):return false
	book=menu._book
	return expect(book.visible and root.get_node("Pause").reasons()==[&"player_pause"] and (not book._regular if use_preview else book.profile==archive and book._regular),"actual bestiary opened in %s"%("non-recording preview" if use_preview else "ordinary recording book"))

func _close_book() -> bool:
	await key(KEY_ESCAPE);await key(KEY_ESCAPE)
	return expect(not paused and not menu.is_open(),"only ordinary pause closes, then same hunt resumes")

func _geometry() -> bool:
	var ok:=true
	for large in [false,true]:
		access.choose_large_text(large)
		for size in [Vector2i(800,600),Vector2i(850,480),Vector2i(1280,720)]:
			root.size=size;await ticks(4)
			var bounds:Rect2=book.panel.get_global_rect()
			ok=ok and root.get_visible_rect().grow(.1).encloses(bounds)
			for ctl in [book.mast,book.collection,book.chapter,book.title,book.tag,book.legend,book.caution,book.stats,book.back,book.hint,book.art,book.next_new]+book.tabs+book.rows:
				if ctl.visible:ok=ok and bounds.grow(.1).encloses(ctl.get_global_rect())
			if book.next_new.visible:
				var font:Font=book.next_new.get_theme_font("font")
				var width:float=font.get_string_size(book.next_new.text,HORIZONTAL_ALIGNMENT_LEFT,-1,book.next_new.get_theme_font_size("font_size")).x
				ok=ok and width+16<=book.next_new.size.x+.1 and not book.next_new.get_global_rect().intersects(book.rows[0].get_global_rect()) and book.next_new.get_global_rect().size.y*root.get_final_transform().get_scale().y>=22
			for i in book.profile.catalog.shelves[book.shelf].size():
				var row:Button=book.rows[i]
				var width:float=row.get_theme_font("font").get_string_size(row.text,HORIZONTAL_ALIGNMENT_LEFT,-1,row.get_theme_font_size("font_size")).x
				ok=ok and width+16<=row.size.x+.1
				if i+1<book.profile.catalog.shelves[book.shelf].size():ok=ok and not row.get_global_rect().intersects(book.rows[i+1].get_global_rect())
			layout_samples+=1
	access.choose_large_text(false);root.size=Vector2i(850,480);await ticks(4)
	return expect(ok,"actual shortcut/rows and full book fit 800/850/1280, both text sizes")

func _hover(ctl:Control) -> void:
	var at:=root.get_final_transform()*ctl.get_global_rect().get_center()
	var m:=InputEventMouseMotion.new();m.position=at;m.global_position=at
	Input.parse_input_event(m);Input.flush_buffered_events();await ticks(5)

func _keyboard_focus(ctl:Control) -> bool:
	for i in 20:
		if ctl.has_focus():break
		await key(KEY_TAB)
	return expect(ctl.has_focus(),"actual native Tab reaches "+String(ctl.name))

func _cat(id:StringName) -> Node3D:
	var c:Node3D=game.spawner.spawn_one(cat_reg.get_species(id))
	c.global_position=p.global_position+Vector3.RIGHT*.85;c.set_physics_process(false)
	return c

func _enemy() -> Node3D:
	var e:Node3D=game.enemy_spawner.spawn(enemy_reg.get_enemy(&"shadow_creature"),p.global_position+Vector3.RIGHT*1.5)
	e.set_physics_process(false);return e

func _observe(actor:Node3D,id:String) -> bool:
	for i in 100:
		if archive.bits(id)&1:break
		await ticks(1)
	var camera:=root.get_camera_3d()
	return (archive.bits(id)&1)>0 and actor.is_visible_in_tree() and camera.is_position_in_frustum(actor.global_position+Vector3.UP*.5)

func _label_key() -> String:
	return book.profile.catalog.shelves[book.shelf][book.folio]

func _journey() -> void:
	if not expect(_isolated(),"real F5 with isolated disposable profile"):return
	root.size=Vector2i(850,480);await ticks(4);game=await arrival(MAIN)
	if game==null:return
	await ticks(4)
	run_state=root.get_node("RunState");language=root.get_node("Language");world=root.get_node("World");access=root.get_node("Accessibility");seed=run_state.run_seed
	requested_language="en" if seed==42 else "ru";cat_reg=load("res://scripts/cat/cat_registry.gd");enemy_reg=load("res://scripts/enemy/enemy_registry.gd")
	var guide:=get_first_node_in_group("first_run_guide")
	if language.current!=requested_language and not await click(guide._language):return
	if not await click(guide._skip) or not await hunt(game):return
	menu=game.get_node("PauseMenu");recorder=game.get_node("BestiaryRecorder");p=game.player
	game.waves.active=false;game.spawner.set_enabled(false);game.enemy_spawner.clear();game.xp_field.set_physics_process(false)
	p.auto_attack=false;p.health.grant_invulnerability(999999.)
	for c in get_nodes_in_group("cats"):c.queue_free()
	await ticks(4)
	# Headless ordinary default is a non-recording preview until explicit test opt-in.
	if not await _open_book(true):return
	if not expect(not book.next_new.visible and not book.profile.reading_available() and not FileAccess.file_exists(REAL+".reading.json"),"preview has no reading controls or persisted flags"):return
	if not await click(book.rows[0]):return
	if not await _close_book():return
	if not expect(recorder.use_test_profile(ARCHIVE) and recorder.prepare(),"explicit test-only genuine recorder enabled"):return
	archive=recorder.profile
	if not expect(archive.seen_count()==0 and archive.unread_ids().is_empty() and not FileAccess.file_exists(SIDE),"initial real empty journal has no invented unread or sidecar"):return
	if not await _open_book():return
	if not expect(book.next_new.visible and book.next_new.disabled and book.next_new.text==tr("✓ No new entries"),"empty actual book has disabled no-new shortcut"):return
	# Select actual sealed Orange row; no discovery/read or spoiler.
	if not await click(book.rows[archive.catalog.shelves[0].find(SEALED)]):return
	if not expect(book.title.text=="A sealed folio" and book.art.key.is_empty() and "✦" not in book.rows[book.folio].text and "✓" not in book.rows[book.folio].text and not FileAccess.file_exists(SIDE),"explicit sealed page never adds a read mark"):return
	if not await _close_book():return
	var where:=Vector3.INF
	for v in [Vector3(0,0,9),Vector3(0,0,-9),Vector3(9,0,0),Vector3(-9,0,0)]:
		if world.is_free(v,1.8):where=v;break
	if not expect(where.is_finite(),"actual clear ground for encounter fixture"):return
	p.global_position=where;p.velocity=Vector3.ZERO;await ticks(60)
	var cat:=_cat(cat_reg.NORMAL)
	if not expect(await _observe(cat,NORMAL) and archive.unread_ids()==[NORMAL] and not FileAccess.file_exists(SIDE) and archive.bits(NORMAL)==1,"ordinary recorder sees live normal cat; new unread is a real seen bit, not a read write"):return
	cat.queue_free();await ticks(3)
	cat=_cat(cat_reg.FAT)
	if not expect(await _observe(cat,FAT) and archive.unread_ids()==[NORMAL,FAT] and archive.bits(FAT)==1,"actual second visible species produces another unique new folio"):return
	cat.queue_free();await ticks(3)
	var foe:=_enemy()
	if not expect(await _observe(foe,ENEMY) and archive.unread_ids()==[NORMAL,FAT,ENEMY] and archive.bits(ENEMY)==1,"actual visible adversary extends unread across shelves, no fabricated fact"):return
	await ticks(3)
	var frozen_facts:=FileAccess.get_file_as_string(ARCHIVE)
	var frozen_achievements:PackedStringArray=archive.milestones();var total:int=archive.catalog.pages.size()
	var stats_before:Dictionary=run_state.stats.snapshot();var rng_before:int=run_state.rng(run_state.STREAM_CATS_SPAWN).state
	if not await _open_book():return
	if not expect(_label_key()==NORMAL and archive.unread_ids().size()==3 and not FileAccess.file_exists(SIDE) and book.next_new.text==tr("✦ Next new (%d)")%3,"automatic visible default does not silently consume three new pages"):return
	if not await _geometry():return
	if not await click(book.tabs[1]):return
	if not expect(_label_key()==ENEMY and archive.unread_ids().size()==3 and not FileAccess.file_exists(SIDE),"chapter selection only shows default known folio, does not implicitly consume it"):return
	if not await click(book.tabs[0]):return
	var row0:Button=book.rows[archive.catalog.shelves[0].find(NORMAL)]
	await _hover(row0)
	if not await _keyboard_focus(row0):return
	if not expect(archive.unread_ids().size()==3 and not FileAccess.file_exists(SIDE) and "✦" in row0.text and row0.tooltip_text==tr("New entry"),"hover and keyboard focus never mark an unread visible entry"):return
	# Switch open book language via its real Language.changed observer: no reflow
	# side effect on the reading queue. The real settings button is used below too.
	language._apply("ru" if requested_language=="en" else "en");await ticks(3)
	if not expect(archive.unread_ids().size()==3 and not FileAccess.file_exists(SIDE) and book.next_new.text==tr("✦ Next new (%d)")%3 and row0.tooltip_text==tr("New entry"),"live language reflow changes words only, no read or duplicate page"):return
	language._apply(requested_language);await ticks(3)
	if not await _keyboard_focus(book.next_new):return
	await key(KEY_ENTER)
	if not expect(_label_key()==NORMAL and archive.is_read(NORMAL) and archive.unread_ids()==[FAT,ENEMY] and "✓" in row0.text and row0.tooltip_text==tr("Read entry") and FileAccess.file_exists(SIDE) and FileAccess.get_file_as_string(ARCHIVE)==frozen_facts,"native Enter on Next opens and durably reads exactly one actual known page; V1 file unchanged"):return
	var first_side:=FileAccess.get_file_as_string(SIDE)
	# Actual mouse explicitly chooses another row; no hidden shelf/hover effects.
	if not await click(book.rows[archive.catalog.shelves[0].find(FAT)]):return
	if not expect(_label_key()==FAT and archive.is_read(FAT) and archive.unread_ids()==[ENEMY] and FileAccess.get_file_as_string(SIDE)!=first_side,"mouse row opens a second discovered folio and marks read once"):return
	# Pad directional focus + native release jumps across chapter, not a direct callback.
	if not await reach(book.next_new,UP,12):return
	if not expect(archive.unread_ids()==[ENEMY],"controller focus alone leaves the cross-shelf entry unread"):return
	raw(A,true);await ticks(4)
	if not expect(archive.unread_ids()==[ENEMY],"held controller accept does not read before matching release"):return
	raw(A,false);await ticks(4)
	if not expect(book.shelf==1 and _label_key()==ENEMY and archive.is_read(ENEMY) and archive.unread_ids().is_empty() and book.next_new.disabled and book.rows[book.folio].has_focus(),"real controller A release opens cross-shelf new adversary; last-new shortcut disables safely"):return
	if not await _geometry():return
	var all_read_side:=FileAccess.get_file_as_string(SIDE)
	if not await click(book.tabs[0]):return
	if not expect(_label_key()==NORMAL and archive.is_read(NORMAL) and archive.unread_ids().is_empty() and FileAccess.get_file_as_string(SIDE)==all_read_side,"tab/default page and repeated page browsing do not rewrite markers"):return
	if not await click(book.rows[archive.catalog.shelves[0].find(NORMAL)]):return
	if not expect(FileAccess.get_file_as_string(SIDE)==all_read_side and FileAccess.get_file_as_string(ARCHIVE)==frozen_facts and archive.catalog.pages.size()==total and archive.milestones()==frozen_achievements and run_state.stats.snapshot()==stats_before and run_state.rng(run_state.STREAM_CATS_SPAWN).state==rng_before,"read UI never mutates facts, V1 achievements, page count, RNG or game stats"):return
	# Real Settings action (both languages), then normal book reopening, no new flags.
	await key(KEY_ESCAPE)
	if not await click(menu._settings):return
	if not await click(menu._russian if requested_language=="en" else menu._english):return
	await key(KEY_ESCAPE)
	if not await click(menu._bestiary):return
	if not expect(book.visible and language.current!=requested_language and archive.unread_ids().is_empty() and FileAccess.get_file_as_string(SIDE)==all_read_side and book.next_new.text==tr("✓ No new entries"),"real pause settings language switch and reopen do not re-add pages"):return
	await key(KEY_ESCAPE)
	if not await click(menu._settings):return
	if not await click(menu._english if requested_language=="en" else menu._russian):return
	await key(KEY_ESCAPE);await key(KEY_ESCAPE)
	if not expect(not paused,"back to hunt after real language choice"):return
	# Real re-encounter and accepted defeat stamp are distinct from reading;
	# they never turn the already-read adversary into a new page.
	foe.queue_free();await ticks(3);foe=_enemy();await ticks(40)
	if not expect(foe.is_visible_in_tree() and root.get_camera_3d().is_position_in_frustum(foe.global_position+Vector3.UP*.5) and archive.bits(ENEMY)==1 and archive.unread_ids().is_empty(),"real repeated visible enemy never becomes unread again"):return
	if not expect(foe.health.apply_damage(foe.health.max_hp*4,p),"real accepted enemy Health defeat"):return
	await ticks(8)
	if not expect(archive.bits(ENEMY)==9 and archive.is_read(ENEMY) and archive.unread_ids().is_empty() and FileAccess.get_file_as_string(SIDE)==all_read_side,"later real different fact does not recreate unread or duplicate page"):return
	# Real LevelFlow ordinary boss reveal, debug-energy fixture solely accelerates
	# prerequisite ritual; no forced boss ID or manual archive stamp.
	game.pit.add_energy(game.pit.target_energy)
	for i in 700:
		if game.flow.state_name()=="BOSS_FIGHT":break
		await ticks(1)
	var id:String="boss/"+String(game.flow.selected_boss_id())
	if not expect(game.flow.state_name()=="BOSS_FIGHT" and archive.bits(id)==1 and archive.unread_ids()==[id],"actual ordinary summon produces one new deity page on the third shelf"):return
	game.flow.boss.set_fight_active(false);await ticks(3)
	if not await _open_book():return
	if not await _keyboard_focus(book.next_new):return
	await key(KEY_ENTER)
	if not expect(_label_key()==id and book.shelf==2 and archive.is_read(id) and archive.unread_ids().is_empty(),"real next-new keyboard crosses into actual seen deity and reads once"):return
	if not await _geometry():return
	var read_ids:Array=archive.reading.read_ids()
	var read_bytes:=FileAccess.get_file_as_string(SIDE)
	if not await _close_book():return
	var old_run:int=run_state.run_number
	await key(KEY_R);await ticks(100);game=await arrival(MAIN)
	if game==null or not await hunt(game):return
	menu=game.get_node("PauseMenu");recorder=game.get_node("BestiaryRecorder")
	game.waves.active=false;game.spawner.set_enabled(false);game.enemy_spawner.clear()
	for c in get_nodes_in_group("cats"):c.queue_free()
	await ticks(3)
	if not expect(run_state.run_number>old_run and recorder.use_test_profile(ARCHIVE) and recorder.prepare(),"ordinary R starts fresh run loading same isolated journal"):return
	archive=recorder.profile
	if not expect(archive.reading.read_ids()==read_ids and archive.unread_ids().is_empty() and archive.is_read(id) and archive.is_read(NORMAL) and archive.bits(ENEMY)==9 and archive.catalog.pages.size()==total and FileAccess.get_file_as_string(SIDE)==read_bytes and not FileAccess.file_exists(REAL) and not FileAccess.file_exists(REAL+".reading.json"),"durable reading flags/facts survive actual restart; player archive never touched"):return
	if not await _open_book():return
	if not expect(book.next_new.disabled and book.next_new.text==tr("✓ No new entries") and layout_samples==18,"fresh ordinary book shows zero unread after reload, 18 actual layout samples"):return
	print("checks: %d    failures: 0\nRESULT: ALL PASS (%d)"%[checks,seed]);quit()
