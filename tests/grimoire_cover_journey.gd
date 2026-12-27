class_name GrimoireCoverJourneyTree
extends "res://tests/optional_challenges_journey.gd"
## Actual ordinary F5, challenge toggle, E capture/throw receipts, accepted
## terminal Health and real replay button. Tired safe cats and lethal Health
## are inherited focused fixtures; no simulated receipt/trial completion.
const COVER_PATH:="user://grimoire_cover_test_journey.json"
const TRIAL_PATH:="user://personal_trials_test_cover.json"
const Cover:=preload("res://scripts/ui/grimoire_cover_profile.gd")
var guide: Node
func _bind_run()->bool:
	game=await arrival(MAIN)
	if game==null:return false
	await ticks(3)
	p=game.player;menu=game.get_node("PauseMenu");trials=game.get_node("ChallengeTracker");world=root.get_node("World")
	cats=load("res://scripts/cat/cat_registry.gd")
	guide=get_first_node_in_group("first_run_guide")
	if not expect(is_instance_valid(guide) and guide.use_test_cover_profile(COVER_PATH) and trials.use_test_profile(TRIAL_PATH) and trials.prepare(),"isolated ordinary tracker and cover bind before HUNT; no owner files"):return false
	var records:Node=game.get_node_or_null("RunHistoryRecorder")
	if is_instance_valid(records):records.use_test_profile("user://run_history_test_cover.json");records.prepare()
	if guide.is_open():
		if not expect(not guide._cover_button.visible and not guide._cover_art.visible,"first-launch page never automatically equips or introduces reward controls"):return false
		if language.current!=requested_language:
			if not await click(guide._language):return false
		if not await click(guide._skip):return false
	return await hunt(game)
func _quiet()->void:
	game.waves.active=false;game.enemy_spawner.clear();game.spawner.set_enabled(false);p.auto_attack=false
	for c in get_nodes_in_group("cats"):c.queue_free()
	await ticks(4)
func _open_book()->bool:
	await key(KEY_ESCAPE)
	if not expect(menu.is_open() and paused and menu._guide.is_visible_in_tree(),"ordinary pause offers How to Play"):return false
	if not await click(menu._guide):return false
	return expect(guide.is_open() and guide._replay and guide._cover_button.is_visible_in_tree() and root.get_node("Pause").reasons().has(&"player_pause") and root.get_node("Pause").reasons().has(&"first_run_guide"),"actual replay opens optional cover control inside original Guide pause")
func _close_book()->bool:
	await key(KEY_ESCAPE)
	if not expect(not guide.is_open() and menu._guide.has_focus() and menu.is_open() and paused and root.get_node("Pause").reasons()==[&"player_pause"],"Escape returns invoking pause button and keeps original token"):return false
	await key(KEY_ESCAPE)
	return expect(not paused and not menu.is_open(),"normal pause resumes")
func _read_cover()->Dictionary:
	var data:Variant=JSON.parse_string(FileAccess.get_file_as_string(COVER_PATH))
	return data if data is Dictionary else {}
func _cover_file_is(style:String)->bool:
	var data:=_read_cover()
	return data.size()==3 and data.get("version")==1 and data.get("unlocked")==true and data.get("selected")==style
func _stat_rng()->Dictionary:
	var data:=_snapshot_stats()
	data.health=p.health.hp;data.pos=p.global_position;data.run=run_state.run_number
	var rng:Dictionary={}
	for tag in run_state._streams:rng[tag]=run_state._streams[tag].state
	data.rng=rng;data.serials=run_state._serials.duplicate()
	return data
func _content()->Array:
	var out:Array=[]
	for ctl in [guide._book,guide._chapter,guide._title,guide._body,guide._key,guide._action,guide._note,guide._caption,guide._counter,guide._help,guide._previous,guide._next,guide._language,guide._skip,guide._art]:
		out.append([ctl.get_global_rect(),ctl.visible,ctl.text if ctl is Label or ctl is Button else ""])
	return out
func _layout_cover()->bool:
	# Actual existing instructional controls and localized reward switch at six
	# physical layouts; walk all pages without closing or changing the style.
	for large in [false,true]:
		root.get_node("Accessibility").choose_large_text(large)
		for size in [Vector2i(800,600),Vector2i(850,480),Vector2i(1280,720)]:
			root.size=size;await ticks(4)
			var all_fit:=true
			for pg in range(5):
				var book:Rect2=guide._book.get_global_rect();var reward:Rect2=guide._cover_button.get_global_rect()
				var art:Rect2=guide._cover_art.get_global_rect();var plate:Rect2=guide._cover_art.plate_rect()
				var fs:int=guide._cover_button.get_theme_font_size("font_size")
				var measured:float=guide._cover_button.get_theme_font("font").get_string_size(guide.tr(guide._cover_button.text),HORIZONTAL_ALIGNMENT_LEFT,-1,fs).x
				all_fit=all_fit and root.get_visible_rect().grow(1).encloses(book) and book.grow(1).encloses(reward) and art.is_equal_approx(book)
				all_fit=all_fit and measured<=reward.size.x and fs>1 and not reward.intersects(guide._previous.get_global_rect()) and not reward.intersects(guide._counter.get_global_rect()) and not reward.intersects(guide._next.get_global_rect()) and not reward.intersects(guide._help.get_global_rect())
				all_fit=all_fit and guide._cover_art.is_visible_in_tree() and guide._cover_art.mouse_filter==Control.MOUSE_FILTER_IGNORE and guide._cover_art.get_index()<guide._body.get_index() and guide._art.page==pg
				if plate.has_area():all_fit=all_fit and Rect2(Vector2.ZERO,guide._book.size).encloses(plate) and plate.encloses(Rect2(guide._art.position,guide._art.size))
				if pg<4:await key(KEY_RIGHT)
			for pg in range(4):await key(KEY_LEFT)
			if not all_fit:print("COVER_LAYOUT size=",size," large=",large," book=",guide._book.get_global_rect()," cover=",guide._cover_button.get_global_rect())
			if not expect(all_fit,"actual localized five-page cover and control fit, no footer overlap %s large=%s"%[size,large]):return false
	root.get_node("Accessibility").choose_large_text(false);root.size=Vector2i(850,480);await ticks(4)
	return true
func _journey()->void:
	if not expect(_isolated(),"real ordinary F5 disposable cover/challenge profile only"):return
	root.size=Vector2i(850,480);await ticks(3)
	requested_language=OS.get_environment("PURRITUAL_JOURNEY_LANGUAGE")
	language=root.get_node("Language");run_state=root.get_node("RunState");events=root.get_node("Events")
	if not await _bind_run():return
	if not expect(guide._cover_profile.loaded and not guide._cover_profile.is_unlocked() and guide._cover_profile.selected()==Cover.ORIGINAL and not FileAccess.file_exists(COVER_PATH),"old/default profile remains original and no sidecar yet"):return
	if not await _open_book():return
	if not expect(guide._cover_button.disabled and not guide._cover_art.visible and guide.tr(guide._cover_button.text)==("Обложка закрыта" if requested_language=="ru" else "Cover locked") and guide.tr(guide._cover_button.tooltip_text).contains("Три дара из рук" if requested_language=="ru" else "Three hand offerings"),"locked reward tooltip correctly teaches opt-in trial in this locale"):return
	if not await _close_book():return
	if not await _open_trials():return
	if not await click(page.rows[1].toggle):return
	if not expect(trials.snapshot().active.is_empty() and trials.snapshot().next[IDS[1]] and not guide._cover_profile.is_unlocked() and not FileAccess.file_exists(COVER_PATH),"real next-run goal choice neither credits nor selects cover"):return
	if not await _close_trials() or not await _restart():return
	if not expect(trials.snapshot().active.keys()==[IDS[1]],"actual R locks only the voluntarily selected Three Hands trial"):return
	await _quiet()
	events.offering_made.connect(func(r:Dictionary):observed.append(r.duplicate(true)))
	if not await walk_to(p,Vector3(0,0,8.5),.22,650):return
	if not await _deliver(&"normal_cat",6.85) or not await _deliver(&"fat_cat",4.80) or not await _deliver(&"ghost_cat",6.85):return
	if not expect(trials.snapshot().hand_deliveries==3 and trials.snapshot().results[IDS[1]]=="completed" and trials.snapshot().last.is_empty() and not guide._cover_profile.is_unlocked() and not FileAccess.file_exists(COVER_PATH),"three accepted hand receipts complete live goal but do not grant reward before terminal"):return
	for i in 100:
		if game.blessing_screen.is_open():break
		await ticks(1)
	if not expect(game.blessing_screen.is_open(),"actual same three offerings open normal earned blessing"):return
	await key(KEY_1);await key(KEY_1)
	for i in 120:
		if not paused:break
		await ticks(1)
	if not await _lost():return
	print("COVER_TERMINAL last=",trials.snapshot().last," error=",trials.snapshot().error," context=",guide._cover_context()," unlocked=",guide._cover_profile.is_unlocked()," style=",guide._cover_profile.selected()," art=",guide._cover_art.visible," file=",_read_cover())
	if not expect(trials.snapshot().last=={"outcome":"DEFEAT","results":{IDS[1]:"completed"}} and guide._cover_profile.is_unlocked() and guide._cover_profile.selected()==Cover.ORIGINAL and not guide._cover_art.visible and _cover_file_is(Cover.ORIGINAL),"genuine finished run saves reward qualification permanently; does not auto-equip"):return
	if not await _restart():return
	if not expect(guide._cover_profile.is_unlocked() and guide._cover_profile.selected()==Cover.ORIGINAL and not guide._cover_art.visible,"next actual run loads reward without changing original style"):return
	if not await _open_book():return
	if not expect(not guide._cover_button.disabled and guide.tr(guide._cover_button.text)==("Обложка: Обычная" if requested_language=="ru" else "Cover: Original"),"unlocked localized explicit replay toggle still original"):return
	var unchanged:=_stat_rng();var old_content:=_content();var reason_before:Array=root.get_node("Pause").reasons()
	if not await click(guide._cover_button):return
	if not expect(guide._cover_art.is_visible_in_tree() and guide._cover_profile.selected()==Cover.MOONBOUND and _read_cover().selected==Cover.MOONBOUND and guide.tr(guide._cover_button.text)==("Обложка: Лунная" if requested_language=="ru" else "Cover: Moonbound"),"real mouse explicitly equips premium original vector binding; durable new style"):return
	if not expect(_content()==old_content and _stat_rng()==unchanged and root.get_node("Pause").reasons()==reason_before,"all original instructional copy/geometry, seed/RNG, stats, HP, ledger and pause unchanged by cover choice"):return
	if not await _layout_cover():return
	if not await _close_book() or not await _restart():return
	if not await _open_book():return
	if not expect(guide._cover_art.is_visible_in_tree() and guide._cover_profile.selected()==Cover.MOONBOUND and _read_cover().unlocked,"fresh scene and actual replay restore only prior explicit premium choice"):return
	if not await _close_book():return
	var premium_sha:=FileAccess.get_sha256(COVER_PATH)
	await _quiet()
	if not await _lost():return
	if not expect(trials.snapshot().last=={"outcome":"DEFEAT","results":{IDS[1]:"failed"}} and guide._cover_profile.is_unlocked() and FileAccess.get_sha256(COVER_PATH)==premium_sha,"later real failed selected challenge writes new last result but cannot erase or rewrite cosmetic unlock"):return
	if not await _restart() or not await _open_book():return
	await press(LEFT)
	if not expect(guide._cover_button.has_focus(),"actual D-pad traverses from Next to the optional cover button"):return
	await press(A)
	if not expect(not guide._cover_art.visible and guide._cover_profile.is_unlocked() and guide._cover_profile.selected()==Cover.ORIGINAL and _read_cover().selected==Cover.ORIGINAL,"actual pad A reverses selected style without losing eligibility"):return
	await press(B)
	if not expect(not guide.is_open() and menu._guide.has_focus() and paused,"actual pad B returns to original pause with invoking focus"):return
	await key(KEY_ESCAPE)
	if not await _restart() or not await _open_book():return
	if not expect(not guide._cover_art.visible and not guide._cover_button.disabled and guide._cover_profile.is_unlocked() and _cover_file_is(Cover.ORIGINAL),"next scene restores explicit original while premium is still selectable"):return
	if not expect(not FileAccess.file_exists("user://grimoire_cover.json") and not FileAccess.file_exists("user://personal_trials.json"),"never touched real owner-profile paths in headless F5"):return
	print("checks: %d    failures: 0\nRESULT: ALL PASS (%s)"%[checks,requested_language]);quit(0)
