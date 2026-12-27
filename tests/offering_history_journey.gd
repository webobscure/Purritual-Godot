class_name OfferingHistoryJourneyTree
extends "res://tests/gamepad_menu_journey.gd"
## Actual ordinary F5, physical mouse, keyboard and SDL pad; manual pickup/throw
## and genuine spectral flight. Quiet tired cats and the near-full debug meter
## gain are fixtures, not synthetic offerings, rewards or history records.
var game: Node
var p: CharacterBody3D
var menu: Node
var cats: Script
var world: Node
var observed: Array[Dictionary] = []
var misses := 0

func _new_cat(id: StringName) -> Node3D:
	var d: Resource = cats.get_species(id)
	if d == null:return null
	# Stay on the clear starting approach. The cat is free and tired, not
	# captured, thrown, attached or leashed by the fixture.
	var at := p.global_position+Vector3.BACK*.48
	if not world.is_free(at,.40):return null
	var cat:Node3D=game.spawner._spawn_at(at,d)
	cat.state=cat.State.TIRED
	cat._tired_ms=20000
	return cat

func _catch(id: StringName) -> Node3D:
	var cat := _new_cat(id)
	if not expect(is_instance_valid(cat),"registered tired cat on real free ground: "+String(id)):return null
	await key(KEY_E)
	for i in 100:
		if p.is_carrying():break
		await ticks(1)
	if not expect(p.is_carrying() and cat.get_parent()==p.carry_anchor,"real E captured same "+String(id)):return null
	return cat

func _deliver(id: StringName, near: float) -> bool:
	var cat := await _catch(id)
	if cat==null:return false
	var before: int = game.pit.energy
	var count: int = run_state.ledger.offerings
	# On the actual cardinal approach, walk farther away if the previous
	# heavier cat left us too near. Then turn and walk toward the real pit.
	if p.global_position.distance_to(game.pit.global_position)<near+.55:
		if not await walk_to(p,Vector3(0,0,9.3),.25):return expect(false,"move back to release lane")
	if not await walk_to(p,game.pit.global_position,near):return expect(false,"real walk toward pit")
	await ticks(12)
	if not expect(p._offering_aim.state==&"lined_up","actual offering prediction lines up for "+String(id)):return false
	await key(KEY_E)
	for i in 130:
		if run_state.ledger.offerings>count:break
		await ticks(1)
	if not expect(run_state.ledger.offerings==count+1 and not observed.is_empty() and observed[-1].species==id and observed[-1].source==&"manual_throw" and observed[-1].before==before and observed[-1].after==game.pit.energy,"real accepted hand delivery, exactly once: "+String(id)):return false
	return true

func _spectral() -> bool:
	if not expect(run_state.leash.unlocked and run_state.leash.charges>0,"third real hand offering and chosen blessing unlock real leash"):return false
	# Movement aimed toward pit clears mouse selection; spawn the eligible
	# tired cat directly in front, in the real target range/LOS.
	var d:Resource=cats.get_species(&"black_cat")
	var target:Node3D=game.spawner._spawn_at(p.global_position+Vector3.FORWARD*.9,d)
	target.state=target.State.TIRED
	target._tired_ms=20000
	movement(Vector3.FORWARD)
	await ticks(3)
	_stop_moving()
	await ticks(8)
	var n:int=run_state.ledger.offerings
	var energy:int=game.pit.energy
	key_state(KEY_Q,true)
	for i in 100:
		if not game.leash.flights.is_empty():break
		await ticks(1)
	key_state(KEY_Q,false)
	if not expect(not game.leash.flights.is_empty(),"held physical Q creates actual reserved spectral flight"):return false
	for i in 200:
		if run_state.ledger.offerings>n:break
		await ticks(1)
	return expect(run_state.ledger.offerings==n+1 and observed[-1].source==&"spectral_leash" and observed[-1].species==&"black_cat" and observed[-1].before==energy and observed[-1].after==game.pit.energy,"real spectral arrival creates exactly one receipt")

func _read(expected: Array) -> bool:
	var page:Node=menu._history
	var shown:Array=page.displayed_receipts()
	if not expect(page.visible and shown.size()==expected.size(),"visible folio contains exactly %d newest actual rows"%expected.size()):return false
	for i in expected.size():
		var r:Dictionary=expected[i]
		var row:Dictionary=page._rows[i]
		var species:Resource=cats.get_species(r.species)
		var source_text: String = "Бросок из рук" if requested_language=="ru" else "Hand throw"
		if r.source==&"spectral_leash":source_text="Призрачный поводок" if requested_language=="ru" else "Spectral leash"
		var energy_text := ("Энергия %d → %d / %d" if requested_language=="ru" else "Energy %d → %d / %d") % [r.before,r.after,game.pit.target_energy]
		var cap:bool=r.after==game.pit.target_energy and r.energy>r.after-r.before
		if not expect(shown[i].id==r.id and shown[i].species==r.species and shown[i].source==r.source and shown[i].before==r.before and shown[i].after==r.after and shown[i].credit==r.after-r.before and shown[i].clipped==cap and row.panel.visible and row.species.text==row.species.tr(species.display_name) and row.source.text==source_text and row.range.text==energy_text and row.credit.text=="+%d"%(r.after-r.before) and row.cap.visible==cap,"row %d translated species/source and exact actual meter +%d cap %s"%[i+1,r.after-r.before,cap]):return false
	for i in range(expected.size(),3):
		if not expect(not page._rows[i].panel.visible,"unused receipt row hidden"):return false
	return expect(page._empty.visible==expected.is_empty(),"empty state agrees with accepted ledger count")

func _fit() -> bool:
	var page:Node=menu._history
	for dimensions in [Vector2i(800,600),Vector2i(850,480),Vector2i(1280,720)]:
		root.size=dimensions
		await ticks(4)
		var box:Rect2=page.get_global_rect()
		var ok:=root.get_visible_rect().grow(1).encloses(box) and box.grow(1).encloses(page._back.get_global_rect())
		for row in page._rows:
			if not row.panel.visible:continue
			var plate:Rect2=row.panel.get_global_rect()
			ok=ok and box.grow(1).encloses(plate)
			for key in [&"species",&"source",&"credit",&"range",&"cap"]:
				var l:Label=row[key]
				if l.visible:ok=ok and plate.grow(1).encloses(l.get_global_rect()) and l.get_visible_line_count()>=l.get_line_count()
		if not expect(ok,"all visible receipt text and back button fit %s, large=%s"%[dimensions,root.get_node("Accessibility").large_text]):return false
	return true

func _open_pause_history() -> bool:
	await key(KEY_ESCAPE)
	if not expect(menu.is_open() and paused and menu._history_button.visible,"real pause entry for current run"):return false
	return await click(menu._history_button)

func _journey() -> void:
	if not expect(_isolated(),"isolated ordinary F5 receipt history"):return
	var seed_id:=42 if OS.get_cmdline_user_args().has("--run-seed=42") else 83
	requested_language="ru" if seed_id==42 else "en"
	root.size=Vector2i(850,480) if seed_id==42 else Vector2i(1280,720)
	await ticks(3)
	game=await arrival(MAIN)
	if game==null:return
	var guide:=get_first_node_in_group("first_run_guide")
	language=root.get_node("Language")
	run_state=root.get_node("RunState")
	world=root.get_node("World")
	cats=load("res://scripts/cat/cat_registry.gd")
	if language.current!=requested_language and not await click(guide._language):return
	if not await click(guide._skip) or not await hunt(game):return
	p=game.player
	menu=game.get_node("PauseMenu")
	game.waves.active=false
	game.enemy_spawner.clear()
	game.spawner.set_enabled(false)
	for c:Node in get_nodes_in_group("cats"):c.queue_free()
	p.auto_attack=false
	events=root.get_node("Events")
	events.offering_made.connect(func(r:Dictionary)->void:observed.append(r.duplicate(true)))
	events.cat_throw_missed.connect(func(_r:int)->void:misses+=1)
	# Empty folio, real mouse, keyboard and pad navigation. All belongs to
	# the existing pause reason, never another token or combat input.
	if not await _open_pause_history():return
	if not _read([]):return
	var original_pos:Vector3=p.global_position
	var reason_count:int=root.get_node("Pause").reasons().size()
	await key(KEY_E)
	await key(KEY_SHIFT)
	await key(KEY_C)
	await press(JOY_BUTTON_RIGHT_SHOULDER)
	await press(JOY_BUTTON_LEFT_SHOULDER)
	if not expect(paused and root.get_node("Pause").reasons().size()==reason_count and p.global_position==original_pos and not p.is_carrying() and not p.is_swinging() and not p.ritual_cast.pending and p._dash_left<=0.0,"history consumes input without combat or extra pause"):return
	await key(KEY_ESCAPE)
	if not expect(menu.is_open() and paused and not menu._history.visible and menu._history_button.has_focus(),"ESC returns to pause and invoking focus"):return
	await key(KEY_ENTER)
	if not expect(menu._history.visible and menu._history._back.has_focus(),"native keyboard Enter opens folio on back button"):return
	await press(B)
	if not expect(menu.is_open() and not menu._history.visible and menu._history_button.has_focus(),"B returns only to pause"):return
	await press(LEFT)
	if not expect(menu._equipment.has_focus(),"D-pad left reaches equipment next to history"):return
	await press(RIGHT)
	await press(A)
	if not expect(menu._history.visible and menu._history._back.has_focus(),"D-pad right/A opens history without a mouse"):return
	await press(B)
	if not await click(menu._settings):return
	if not await click(menu._large_text):return
	if not expect(root.get_node("Accessibility").large_text,"actual Settings toggled large type"):return
	await key(KEY_ESCAPE)
	if not await click(menu._history_button):return
	if not await _fit():return
	await key(KEY_ESCAPE)
	await key(KEY_ESCAPE)
	if not expect(not paused,"resume after closing history"):return
	# A true outward missed throw produces no accepted transaction.
	var misscat:=await _catch(&"normal_cat")
	if misscat==null:return
	movement(Vector3.BACK)
	await ticks(24)
	_stop_moving()
	await ticks(12)
	await key(KEY_E)
	for i in 130:
		if misses>0:break
		await ticks(1)
	if not expect(misses==1 and is_instance_valid(misscat) and misscat.is_available() and run_state.ledger.recent_offerings().is_empty() and observed.is_empty() and game.pit.energy==0,"actual miss returns same cat, no receipt or energy"):return
	misscat.queue_free()
	await ticks(4)
	# Three actual hand deliveries; enough energy to earn a first blessing.
	if not await _deliver(&"normal_cat",6.85):return
	if not await _deliver(&"fat_cat",4.80):return
	if not await _deliver(&"ghost_cat",6.85):return
	for i in 100:
		if game.blessing_screen.is_open():break
		await ticks(1)
	if not expect(game.blessing_screen.is_open() and paused,"actual threshold earned mandatory blessing on third hand delivery"):return
	await key(KEY_1)
	await key(KEY_1)
	for i in 120:
		if not paused:break
		await ticks(1)
	if not await _spectral():return
	if not expect(observed.size()==4 and run_state.ledger.offerings==4,"four real accepted transactions, maximum history three"):return
	var latest:Array=run_state.ledger.recent_offerings()
	var untouched:Array=latest.duplicate(true)
	if not latest[0].is_read_only():latest[0].credit=999
	latest.clear()
	# Test-only replay of already-published receipt and exact duplicate record.
	events.offering_made.emit(observed[-1].duplicate(true))
	observed.pop_back()
	if not expect(run_state.ledger.record(observed[-1])["duplicate"] and run_state.ledger.offerings==4 and run_state.ledger.recent_offerings()==untouched,"copy mutation, repeated public event and duplicate ledger record cannot alter history"):return
	if not await _open_pause_history():return
	if not _read([observed[3],observed[2],observed[1]]):return
	if not await _fit():return
	await key(KEY_ESCAPE)
	await key(KEY_ESCAPE)
	# Meter-only fixture leaves 2 available; must not itself create receipt.
	game.pit.add_energy(game.pit.target_energy-game.pit.energy-2)
	if not expect(run_state.ledger.recent_offerings()==untouched and game.pit.energy==game.pit.target_energy-2,"energy debug fixture changes scale only, not accepted history"):return
	if not await _deliver(&"mushroom_cat",6.85):return
	if not expect(game.pit.energy==game.pit.target_energy and observed[-1].energy>2 and observed[-1].after-observed[-1].before==2 and run_state.ledger.offerings==5,"actual final accepted offering clips at full meter +2"):return
	if not await _open_pause_history():return
	if not _read([observed[4],observed[3],observed[2]]):return
	if not await _fit():return
	# Same full three-row history at normal size, not only the empty folio.
	await key(KEY_ESCAPE)
	if not await click(menu._settings):return
	if not await click(menu._large_text):return
	if not expect(not root.get_node("Accessibility").large_text,"real Settings restored standard type"):return
	await key(KEY_ESCAPE)
	if not await click(menu._history_button):return
	if not _read([observed[4],observed[3],observed[2]]):return
	if not await _fit():return
	var old_run:int=run_state.run_number
	await key(KEY_R)
	await ticks(15)
	game=await arrival(MAIN)
	if game==null or not await hunt(game):return
	p=game.player
	menu=game.get_node("PauseMenu")
	if not expect(run_state.run_number!=old_run and run_state.ledger.recent_offerings().is_empty() and run_state.ledger.offerings==0,"actual R restarts with a fresh empty ledger"):return
	if not await _open_pause_history():return
	if not _read([]):return
	print("checks: %d    failures: 0\nRESULT: ALL PASS (%d)"%[checks,seed_id])
	quit(0)
