class_name OptionalChallengesJourneyTree
extends "res://tests/offering_history_journey.gd"
## Ordinary F5, native mouse/keyboard/pad controls and real receipt acceptance.
## Cat placement/tiredness isolates the actual existing manual/spectral actions;
## lethal Health and full meter are disclosed focused terminal fixtures.
const PATH:="user://personal_trials_test_journey.json"
const IDS:=["no_dash","three_hand_offerings","no_wounds"]
var trials:Node
var page:Node
var profile_type:Script
var health_before:int
var run_before:int
var old_result:Dictionary={}
func _bind_run()->bool:
	game=await arrival(MAIN)
	if game==null:return false
	await ticks(3)
	p=game.player;menu=game.get_node("PauseMenu");trials=game.get_node("ChallengeTracker");world=root.get_node("World")
	cats=load("res://scripts/cat/cat_registry.gd")
	if not expect(is_instance_valid(trials) and trials.use_test_profile(PATH) and trials.prepare(),"isolated ordinary tracker binds before HUNT; no owner file"):return false
	var records:Node=game.get_node_or_null("RunHistoryRecorder")
	if is_instance_valid(records):records.use_test_profile("user://run_history_test_trials.json");records.prepare()
	var guide:=get_first_node_in_group("first_run_guide")
	if is_instance_valid(guide) and guide.is_open():
		if language.current!=requested_language:
			if not await click(guide._language):return false
		if not await click(guide._skip):return false
	return await hunt(game)
func _open_trials()->bool:
	await key(KEY_ESCAPE)
	if not expect(menu.is_open() and menu._trials_button.is_visible_in_tree() and menu._run_history_button.is_visible_in_tree(),"regular pause has trials plus history, not a new vertical menu line"):return false
	if not await click(menu._trials_button):return false
	page=menu._trials
	return expect(page.visible and page.tracker==trials and root.get_node("Pause").reasons()==[&"player_pause"],"real optional goal page, only original pause reason")
func _close_trials()->bool:
	await key(KEY_ESCAPE)
	if not expect(not page.visible and menu._trials_button.has_focus() and paused,"Escape returns to invoking button, keeps original pause"):return false
	await key(KEY_ESCAPE)
	return expect(not paused and not menu.is_open(),"normal Escape resumes")
func _layout_trials()->bool:
	for large in [false,true]:
		root.get_node("Accessibility").choose_large_text(large)
		for size in [Vector2i(800,600),Vector2i(850,480),Vector2i(1280,720)]:
			root.size=size;await ticks(4)
			var box:Rect2=page.panel.get_global_rect()
			var ok:=root.get_visible_rect().grow(1).encloses(box)
			for l in [page.title,page.note,page.previous,page.status,page.back]:
				ok=ok and box.grow(1).encloses(l.get_global_rect())
				if l is Label:ok=ok and l.get_visible_line_count()>=l.get_line_count()
			for row in page.rows:
				var plate:Rect2=row.plate.get_global_rect()
				ok=ok and box.grow(1).encloses(plate)
				for ctl in [row.heading,row.desc,row.detail,row.toggle]:
					ok=ok and plate.grow(1).encloses(ctl.get_global_rect())
					if ctl is Label:ok=ok and ctl.get_visible_line_count()>=ctl.get_line_count()
				ok=ok and row.heading.position.y+row.heading.size.y<=row.desc.position.y+.1 and row.desc.position.y+row.desc.size.y<=row.detail.position.y+.1
				if not ok:print("TRIAL_LAYOUT ",size," large=",large," row=",row.id," panel=",box," plate=",plate," heading=",row.heading.get_global_rect()," desc=",row.desc.get_global_rect()," progress=",row.detail.get_global_rect()," header=",page.note.get_global_rect()," status=",page.status.get_global_rect())
			if not expect(ok,"actual localized personal-trials page fits %s large=%s"%[size,large]):return false
	root.get_node("Accessibility").choose_large_text(false);root.size=Vector2i(850,480);await ticks(3)
	return true
func _check_menu()->bool:
	for large in [false,true]:
		root.get_node("Accessibility").choose_large_text(large)
		for size in [Vector2i(800,600),Vector2i(850,480),Vector2i(1280,720)]:
			root.size=size;await ticks(3)
			var fit:=true
			for btn in [menu._resume,menu._guide,menu._practice,menu._bestiary,menu._map_button,menu._trials_button,menu._equipment,menu._history_button,menu._run_history_button,menu._settings,menu._restart,menu._replay]:
				if btn.is_visible_in_tree():fit=fit and root.get_visible_rect().grow(1).encloses(btn.get_global_rect())
			fit=fit and menu._trials_button.get_parent()==menu._bestiary.get_parent() and menu._trials_button.get_parent()==menu._map_button.get_parent()
			fit=fit and menu._trials_button.get_global_rect().position.y==menu._bestiary.get_global_rect().position.y
			if not expect(fit,"old plus new horizontal menu buttons fit %s large=%s"%[size,large]):return false
	root.get_node("Accessibility").choose_large_text(false);root.size=Vector2i(850,480);await ticks(3)
	return true
func _lost()->bool:
	# Explicit real terminal Health fixture, not a fake event/snapshot.
	for i in 200:
		if not p.health.is_invulnerable():break
		await ticks(1)
	return expect(p.health.apply_damage(p.health.hp,p) and game.flow.state_name()=="DEFEAT","accepted fatal player Health fixture enters actual ordinary defeat")
func _restart()->bool:
	var old:int=run_state.run_number
	await key(KEY_R);await ticks(8)
	if not await _bind_run():return false
	return expect(run_state.run_number!=old and trials.snapshot().outcome=="" and trials.snapshot().dashes==0 and trials.snapshot().wounds==0 and trials.snapshot().hand_deliveries==0,"ordinary R creates fresh locked challenge run, no stale counters")
func _snapshot_stats()->Dictionary:
	return {"seed":run_state.run_seed,"stats":run_state.stats.snapshot(),"upgrades":run_state.upgrades.owned(),"energy":game.pit.energy,"offerings":run_state.ledger.offerings}
func _journey()->void:
	if not expect(_isolated(),"real ordinary F5 disposable profile only"):return
	root.size=Vector2i(850,480);await ticks(3)
	requested_language=OS.get_environment("PURRITUAL_JOURNEY_LANGUAGE")
	language=root.get_node("Language");run_state=root.get_node("RunState");events=root.get_node("Events")
	if OS.get_cmdline_user_args().has("--route-trial"):
		game=await arrival(MAIN);await ticks(3);menu=game.get_node("PauseMenu");trials=game.get_node("ChallengeTracker")
		var guide:=get_first_node_in_group("first_run_guide")
		if is_instance_valid(guide) and guide.is_open():
			if not await click(guide._skip):return
		if not await hunt(game):return
		await key(KEY_ESCAPE)
		if not expect(not trials.available() and not menu._trials_button.visible and not FileAccess.file_exists("user://personal_trials.json"),"actual explicit trial has no optional goal menu, profile or progress"):return
		print("checks: %d    failures: 0\nRESULT: ALL PASS (trial)"%checks);quit(0);return
	if OS.get_cmdline_user_args().has("--trial-future-profile"):
		requested_language="en"
		var future_file:=FileAccess.open(PATH,FileAccess.WRITE)
		future_file.store_string('{"version":2,"selected":{},"last":{},"unknown":true}');future_file.close()
		var before:=FileAccess.get_sha256(PATH)
		if not await _bind_run() or not await _open_trials():return
		if not expect(trials.snapshot().read_only and trials.snapshot().active.is_empty() and page.rows.all(func(r):return r.toggle.disabled) and page.status.text=="Read-only file · choices kept","actual future profile page is readable but all switches disabled and no retroactive participation"):return
		if not expect(not trials.choose_next(IDS[0],true) and FileAccess.get_sha256(PATH)==before,"future version stays byte untouched even if stale UI tries choosing"):return
		if not await _layout_trials() or not await _close_trials():return
		print("checks: %d    failures: 0\nRESULT: ALL PASS (future)"%checks);quit(0);return
	if not await _bind_run():return
	if not expect(trials.snapshot().active.is_empty() and trials.snapshot().next.values().all(func(v):return not v) and not FileAccess.file_exists(PATH),"all goals OFF by default, no preference file until user action"):return
	if not await _open_trials():return
	if not expect(page.title.text==("Личные испытания" if requested_language=="ru" else "Personal trials") and page.rows.size()==3 and page.rows[0].toggle.text==("Следующий: ВЫКЛ" if requested_language=="ru" else "Next run: OFF"),"actual localized three optional goals and explicit next-run label"):return
	var unchanged:=_snapshot_stats()
	# Mouse toggles first; native pad DOWN/A toggles two more without extra pause.
	if not await click(page.rows[0].toggle):return
	await press(DOWN)
	if not expect(page.rows[1].toggle.has_focus(),"actual D-pad traverses optional switches"):return
	await press(A);await press(DOWN);await press(A)
	if not expect(trials.snapshot().next.values().all(func(v):return v) and trials.snapshot().active.is_empty() and _snapshot_stats()==unchanged,"three voluntarily chosen next-run goals only; no stats, rewards, energy, seed or current activation"):return
	if not await _layout_trials() or not await _close_trials():return
	await key(KEY_ESCAPE)
	if not await _check_menu():return
	if not await reach(menu._map_button):return # three-button row descends naturally to its central Map
	await press(LEFT)
	if not expect(menu._bestiary.has_focus(),"actual D-pad traverses from central map to Bestiary"):return
	await press(RIGHT);await press(RIGHT)
	if not expect(menu._trials_button.has_focus(),"actual D-pad traverses Bestiary / map / personal trials in the same row"):return
	await press(A)
	if not expect(page.visible and page.rows[0].toggle.has_focus(),"actual pad A opens optional page with safe first focus"):return
	await press(B)
	if not expect(not page.visible and menu._trials_button.has_focus() and paused,"actual pad B returns to original focus and retains pause"):return
	await key(KEY_ESCAPE)
	game.waves.active=false;game.enemy_spawner.clear();game.spawner.set_enabled(false)
	if not await _lost():return
	if not expect(trials.snapshot().last.is_empty(),"all-off actual terminal does not write a trial result even if next enabled"):return
	if not await _restart():return
	if not expect(trials.snapshot().active.size()==3 and trials.snapshot().next.values().all(func(v):return v),"actual restart locks all three saved voluntary goals"):return
	game.waves.active=false;game.enemy_spawner.clear();game.spawner.set_enabled(false);p.auto_attack=false
	for c in get_nodes_in_group("cats"):c.queue_free()
	await ticks(4)
	events.offering_made.connect(func(r:Dictionary):observed.append(r.duplicate(true)))
	# Real stock accepted dash; second press during cooldown is rejected.
	await key(KEY_SHIFT)
	if not expect(trials.snapshot().dashes==1 and trials.snapshot().results[IDS[0]]=="failed","actual accepted key dash invalidates only no-dash goal"):return
	await key(KEY_SHIFT)
	p.dash_committed.emit(run_state.run_number,p.accepted_dash_sequence())
	if not expect(trials.snapshot().dashes==1,"rejected cooldown input and repeated same commit signal never double count"):return
	for i in 180:
		if not p.health.is_invulnerable():break
		await ticks(1)
	# Explicit genuine accepted Health wound fixture; rejected i-frame hit and healing cannot undo it.
	if not expect(p.health.apply_damage(1,p) and not p.health.apply_damage(1,p) and trials.snapshot().wounds==1 and trials.snapshot().results[IDS[2]]=="failed","real accepted wound alone invalidates no-wound goal; rejected i-frame hit not counted"):return
	p.health.heal(1)
	if not expect(trials.snapshot().wounds==1 and trials.snapshot().results[IDS[2]]=="failed","healing is not erasure of a wound"):return
	# Return to the ordinary central throw lane by physical movement. Quiet spawn
	# fixtures in inherited helpers create real catchable cats, never receipts.
	if not await walk_to(p,Vector3(0,0,8.5),.22,650):return
	if not await _deliver(&"normal_cat",6.85):return
	if not expect(trials.snapshot().hand_deliveries==1 and trials.snapshot().results[IDS[1]]=="active","first actual E throw increments only hand-delivery goal"):return
	events.offering_made.emit(observed[-1]);var fake:=observed[-1].duplicate(true);fake.id+=9999;events.offering_made.emit(fake)
	if not expect(trials.snapshot().hand_deliveries==1,"replayed and forged offering signals outside the real pit transaction ignored"):return
	if not await _deliver(&"fat_cat",4.80) or not await _deliver(&"ghost_cat",6.85):return
	if not expect(trials.snapshot().hand_deliveries==3 and trials.snapshot().results[IDS[1]]=="completed","three actual accepted hand receipts complete Three Hands; no reward granted"):return
	for i in 100:
		if game.blessing_screen.is_open():break
		await ticks(1)
	if not expect(game.blessing_screen.is_open(),"ordinary third hand delivery opens actual earned blessing, not challenge reward"):return
	await key(KEY_1);await key(KEY_1)
	for i in 120:
		if not paused:break
		await ticks(1)
	if not await _spectral():return
	if not expect(trials.snapshot().hand_deliveries==3 and run_state.ledger.offerings==4,"actual spectral Q receipt never increments hand-delivery challenge"):return
	if not await _open_trials():return
	if not expect(page.rows[1].detail.text.contains("3/3") and page.rows[1].detail.text.contains("Выполнено" if requested_language=="ru" else "Completed"),"actual progress UI shows hand goal complete"):return
	if not await click(page.rows[1].toggle):return
	if not expect(not trials.snapshot().next[IDS[1]] and trials.snapshot().active.has(IDS[1]) and trials.snapshot().results[IDS[1]]=="completed","deactivating next-run wish cannot erase current completed goal"):return
	if not await _layout_trials() or not await _close_trials():return
	if not await _lost():return
	old_result=trials.snapshot().last
	if not expect(old_result=={"outcome":"DEFEAT","results":{IDS[0]:"failed",IDS[1]:"completed",IDS[2]:"failed"}},"actual terminal stores only selected three results, independent statuses"):return
	if not await _restart():return
	if not expect(trials.snapshot().active.size()==2 and not trials.snapshot().active.has(IDS[1]) and trials.snapshot().last==old_result,"next ordinary run only two newly selected goals; previous result restored from disk"):return
	if not await _open_trials():return
	if not expect(page.previous.text.contains("1/3") and page.rows[1].detail.text.contains("Выполнено" if requested_language=="ru" else "Completed"),"compact previous completed-run result shows actual last status inside pause, no HUD row"):return
	if not await _close_trials():return
	game.waves.active=false;game.spawner.set_enabled(false);game.enemy_spawner.clear();p.auto_attack=false
	for c in get_nodes_in_group("cats"):c.queue_free()
	game.pit.add_energy(game.pit.target_energy)
	for i in 650:
		if game.flow.state_name()=="BOSS_FIGHT":break
		await ticks(1)
	var boss:Node3D=game.flow.boss
	if not expect(is_instance_valid(boss) and game.flow.state_name()=="BOSS_FIGHT" and p.health.hp==10 and trials.snapshot().dashes==0 and trials.snapshot().wounds==0,"real ordinary summon with no accepted dash/wound; explicit meter fixture"):return
	if not expect(boss.health.apply_damage(boss.health.hp,p) and game.flow.state_name()=="VICTORY","explicit accepted boss Health chip enters real ordinary victory"):return
	var won:Dictionary=trials.snapshot().last
	if not expect(won=={"outcome":"VICTORY","results":{IDS[0]:"completed",IDS[2]:"completed"}},"actual victory proves both no-dash and no-wound trials, unselected goal absent"):return
	if not await _restart():return
	if not expect(trials.snapshot().last==won and trials.snapshot().active.size()==2,"R rereads outcome exactly once and resets active progress"):return
	if not await _open_trials():return
	if not await click(page.rows[0].toggle) or not await click(page.rows[2].toggle):return
	if not await _close_trials():return
	var prior_sha:=FileAccess.get_sha256(PATH)
	if not await _restart():return
	if not expect(trials.snapshot().active.is_empty() and trials.snapshot().last==won and FileAccess.get_sha256(PATH)==prior_sha,"abandoned run and R cannot replace the genuine last terminal result"):return
	if not await _lost():return
	if not expect(trials.snapshot().last==won and FileAccess.get_sha256(PATH)==prior_sha and not FileAccess.file_exists("user://personal_trials.json"),"all-off ordinary defeat leaves previous genuine terminal record byte unchanged, no owner file"):return
	print("checks: %d    failures: 0\nRESULT: ALL PASS (%s)"%[checks,requested_language]);quit(0)
