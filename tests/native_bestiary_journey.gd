class_name NativeBestiaryJourneyTree
extends "res://tests/native_specialist_journey.gd"
## Real F5, native director births and normal pause navigation. Keep this archive
## fixture focused on sightings, not survival or balancing: discard unrelated
## off-screen births, freeze the selected actor until the initial sealed check,
## restore its real AI, walk toward it, and send a real lethal Health hit.
## Never write or assign an encounter/defeat stamp in the live test profile.
# MainLoop scripts are loaded before autoloads; load the journal only after F5.
const SEEN := 1
const DEFEATED := 8
const PLAYER_ARCHIVE := "user://field_bestiary.json"
var wanted_id := &""
var selected: Node3D
var born_hidden := false
var observe_native := false
var native_births := 0
var archive: RefCounted
var journal: Script
var menu: Node
var recorder: Node
var book: Control

func _select_birth(actor: Node3D) -> void:
	if not observe_native: return
	var e := actor
	var visible := root.get_camera_3d().is_position_in_frustum(e.global_position+Vector3.UP*.5)
	if selected == null and e.definition.id == wanted_id and w.zone_at(e.global_position) == ZONES[IDS.find(wanted_id)] \
			and not visible and w.segment_clear(walker.global_position,e.global_position,.5):
		selected = e
		born_hidden = true
		native_births += 1
		# Stop the candidate only until the initial sighting check has run.
		e.set_physics_process(false)
	else:
		e.set_active(false)
		e.set_physics_process(false)
		e.queue_free()

func _open_book() -> bool:
	await key(KEY_ESCAPE)
	if not expect(menu.is_open(),"actual pause menu opened"): return false
	if not await click(menu._bestiary): return false
	book = menu._book
	return expect(book.visible and book.profile == archive and root.get_node("Pause").reasons()==[&"player_pause"],"actual pause bestiary uses the same isolated archive")

func _close_book() -> bool:
	await key(KEY_ESCAPE)
	await key(KEY_ESCAPE)
	return expect(not paused and not menu.is_open(),"book closes through regular pause lifecycle")

func _sealed(row: int) -> bool:
	if not await click(book.rows[row]): return false
	return expect(book.title.text == "A sealed folio" and book.tag.text == "Unrecorded" and book.art.key.is_empty() \
		and book.legend.text == "Pressed between these leaves is a blank slip. There is room for a name." \
		and book.caution.text == "Encounter this creature during a regular run to make its entry legible." \
		and book.stats.text == "No field marks yet" and tr("Sealed folio") in book.rows[row].text,"folio %d has no name, hint, art or stamp spoiler" % (row+1))

func _geometry() -> bool:
	# Measure the opened shipping book with the real live archive in both
	# text modes, not a second preview Control or a fabricated stamp list.
	var access: Node = root.get_node("Accessibility")
	var ok := true
	for large in [false,true]:
		access.choose_large_text(large)
		for size in [Vector2i(800,600),Vector2i(850,480),Vector2i(1280,720)]:
			root.size = size
			await ticks(3)
			var bounds: Rect2 = book.panel.get_global_rect()
			ok = ok and root.get_visible_rect().encloses(bounds)
			for ctl in [book.mast,book.title,book.tag,book.legend,book.caution,book.stats,book.art,book.back,book.hint]+book.tabs+book.rows:
				if ctl.visible: ok = ok and bounds.encloses(ctl.get_global_rect())
			for pair in [[book.title,book.tag],[book.tag,book.legend],[book.legend,book.caution],[book.caution,book.stats]]:
				ok = ok and pair[0].position.y+pair[0].size.y <= pair[1].position.y+.1
			for row in range(book.rows.size()-1):
				if row+1 < book.rows.size() and book.rows[row+1].visible:
					ok = ok and book.rows[row].position.y+book.rows[row].size.y <= book.rows[row+1].position.y+.1
	access.choose_large_text(false)
	root.size = Vector2i(850,480)
	await ticks(3)
	return expect(ok,"actual folio fits at 800/850/1280 in both text sizes")

func _stamp_exact(j: int, expected: int) -> bool:
	for k in IDS.size():
		var state := (SEEN|DEFEATED) if k<j else (expected if k==j else 0)
		if archive.bits("enemy/"+String(IDS[k])) != state: return false
	return true

func _journey() -> void:
	if not expect(_isolated(),"real F5 with disposable profile"): return
	root.size = Vector2i(850,480)
	await ticks(3)
	main = await arrival(MAIN)
	if not is_instance_valid(main): return
	var seed := 42 if OS.get_cmdline_user_args().has("--run-seed=42") else 83
	var wanted := "en" if seed==42 else "ru"
	var lang: Node = root.get_node("Language")
	var guide := get_first_node_in_group("first_run_guide")
	if lang.current != wanted:
		if not await click(guide._language): return
	if not await click(guide._skip): return
	if not await hunt(main): return
	w = root.get_node("World"); waves = main.waves; walker = main.player
	menu = main.get_node("PauseMenu"); recorder = main.get_node("BestiaryRecorder")
	if not expect(recorder.use_test_profile("user://bestiary_test_native.json") and recorder.prepare(),"explicit test-only recording path"): return
	archive = recorder.profile
	journal = load("res://scripts/bestiary/profile.gd")
	main.waves.active = false
	main.spawner.set_enabled(false)
	main.enemy_spawner.clear()
	walker.auto_attack = false
	# Defeat events still produce normal XP drops; don't collect them in this
	# focused archive fixture (the level-up modal has its own integration tests).
	main.xp_field.set_physics_process(false)
	walker.health.grant_invulnerability(999999.)
	for c in get_nodes_in_group("cats"): c.queue_free()
	await ticks(3)
	if not expect(w.layout.expanded_run and lang.current==wanted and archive.catalog.pages.size()==20 and archive.catalog.shelves[1].size()==8 and _stamp_exact(0,0),"20 field folios / 8 adversaries / four new pages still sealed"): return
	if not await _open_book(): return
	if not await click(book.tabs[1]): return
	for j in IDS.size():
		if not await _sealed(4+j): return
	if not await _geometry(): return
	if not await _close_book(): return
	root.get_node("Events").enemy_spawned.connect(_select_birth)
	for j in IDS.size():
		var road:=PackedVector2Array()
		for route: Dictionary in w.layout.paths:
			if route.zone==ZONES[j]: road = route.points.duplicate(); break
		if not expect(road.size()>=3 and await _hub(road[0]) and await _walk(walker,road,false),"physical approach to "+String(ZONES[j])): return
		var home := walker.global_position
		wanted_id = IDS[j]
		selected = null; born_hidden = false; observe_native = true
		waves.run_time = WINDOWS[j]
		waves.active = true
		for n in 3600:
			await ticks(1)
			if is_instance_valid(selected): break
		waves.active = false
		observe_native = false
		if not expect(is_instance_valid(selected) and born_hidden and waves.spawned_by_kind.get(wanted_id,0)>0 and waves.allowed_kinds.is_empty(),"actual off-screen native director birth: "+String(wanted_id)): return
		await ticks(30) # ordinary recorder cadence (~.35s); not a forced scan
		recorder._defeated(selected,0) # live actor must be rejected even by erroneous callback
		if not expect(_stamp_exact(j,0),"off-screen birth and live defeat callback cannot reveal page"): return
		selected.set_physics_process(true)
		for tick in 160:
			if archive.bits("enemy/"+String(wanted_id))&SEEN: break
			var gap := selected.global_position-walker.global_position
			movement(gap if gap.length()>2.5 else Vector3.ZERO)
			await ticks(1)
		_stop_moving()
		if not expect(is_instance_valid(selected) and selected.health.is_alive() and _stamp_exact(j,SEEN),"actual visible live encounter reveals only this page"): return
		if not await _open_book(): return
		if not await click(book.tabs[1]): return
		if not await click(book.rows[4+j]): return
		var entry: Dictionary = archive.catalog.pages["enemy/"+String(wanted_id)]
		if not expect(book.title.text==entry.title and book.art.key==entry.raw and book.legend.text==entry.lore and book.caution.text==entry.hint \
			and book.stats.text==tr("Defeated: %s")%tr("No") and (wanted=="en" or (tr(entry.hint)!=entry.hint and tr(entry.lore)!=entry.lore)),"specific localized lore, hint, distinct engraving key and not-defeated stamp"): return
		if not await _geometry(): return
		if j<IDS.size()-1:
			if not await _sealed(5+j): return
		if not await _close_book(): return
		# The real damage/death event, not a call to Profile.stamp. Extra damage
		# overcomes the last native's genuine front shield if it faces us.
		selected.health.apply_damage(selected.health.max_hp*4,walker)
		if not expect(_stamp_exact(j,SEEN|DEFEATED),"real death stamps exactly this native adversary"): return
		await ticks(30)
		var again: RefCounted = journal.new("user://bestiary_test_native.json")
		again.load_local()
		if not expect(again.bits("enemy/"+String(wanted_id))==9 and not again.milestones().has("FIELD_FOUR_ADVERSARIES_V1"),"native mark durable; not a substitute for any v1 adversary achievement"): return
		if not await _open_book(): return
		if not await click(book.tabs[1]): return
		if not await click(book.rows[4+j]): return
		if not expect(book.stats.text==tr("Defeated: %s")%tr("Yes"),"real defeat visible in pause folio"): return
		if not await _close_book(): return
		main.enemy_spawner.clear()
		await ticks(4)
		if j<IDS.size()-1:
			# Return through the physical approach rather than teleporting.
			if not expect(await walk_to(walker,home,.18,500),"physically return near native road"):return
			road.reverse()
			if not expect(await _walk(walker,road,false),"physical return from "+String(ZONES[j])):return
	if not expect(native_births==4 and not FileAccess.file_exists(PLAYER_ARCHIVE),"all four actual native encounters; no player's archive writes"):return
	print("checks: %d    failures: 0\nRESULT: ALL PASS (%d)"%[checks,seed])
	quit(0)
