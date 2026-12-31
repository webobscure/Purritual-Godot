class_name BossDiagramsJourneyTree
extends "res://tests/newcomer_journey.gd"
## Real ordinary F5 and pause/menu. One actual naturally selected summoned
## encounter is recorded by original recorder (explicit progress fixture
## shortens the hunt). Remaining SEEN bits are DECLARED disposable-profile
## preview fixtures solely to inspect all five pages; no fake victory.
const IDS: Array[String] = ["boss/great_one","boss/veiled_oracle","boss/briar_regent","boss/bengal_huntress","boss/lunar_guardian"]
var game:Node
var recorder:Node
var book:Control
var menu:Node
var seed:int

func _open_book()->bool:
	if not paused:await key(KEY_ESCAPE)
	if not await click(menu._bestiary):return false
	book=menu._book
	return await click(book.tabs[2]) and book.visible

func _hide_cleared()->bool:
	var d:Control=book.movement_diagram
	return not d.visible and d.boss_key==&"" and d.cards.is_empty() and d.picture_rects.is_empty() \
		and d.header.text=="" and d.captions.all(func(l:Label):return l.text=="")

func _font_px(label:Label)->float:
	return label.get_theme_font_size("font_size")*root.get_final_transform().get_scale().x

func _measured(id:String,large:bool,res:Vector2i)->bool:
	var diagram:Control=book.movement_diagram
	var panel:Rect2=book.panel.get_global_rect()
	var rect:Rect2=diagram.get_global_rect()
	var scale_factor:=root.get_final_transform().get_scale().x
	var expected_count:=1 if id in ["boss/great_one","boss/briar_regent"] else 2
	var valid:bool=diagram.visible and diagram.boss_key==StringName(id.trim_prefix("boss/")) and diagram.cards.size()==expected_count \
		and diagram.picture_rects.size()==expected_count and root.get_visible_rect().encloses(panel) and panel.encloses(rect) \
		and rect.size.y*scale_factor>=90. and rect.size.x*scale_factor>=190.
	# Diagrams occupy only the unused portion below the fifth real index row.
	for row:Button in book.rows:
		if row.visible:valid=valid and not row.get_global_rect().intersects(rect)
	for ctl:Control in [book.index_cap,book.title,book.tag,book.legend,book.caution,book.stats,book.art,book.back,book.hint]:
		if ctl.visible:valid=valid and panel.encloses(ctl.get_global_rect()) and not ctl.get_global_rect().intersects(rect)
	for extra in ["BossTerrainPreference","BossTerrainPrediction","NextUnreadFolio"]:
		var ctl:Control=book.find_child(extra,true,false)
		if is_instance_valid(ctl) and ctl.visible:valid=valid and panel.encloses(ctl.get_global_rect()) and not ctl.get_global_rect().intersects(rect)
	var labels:Array=[diagram.header]
	labels.append_array(diagram.captions)
	var min_font:=INF
	for l:Label in labels:
		if not l.visible:continue
		min_font=minf(min_font,_font_px(l))
		var b:=l.get_global_rect()
		var needed:=l.get_minimum_size()
		valid=valid and rect.grow(.5).encloses(b) and needed.x<=l.size.x+.5 and needed.y<=l.size.y+.5
	var min_picture:=INF
	for i in expected_count:
		var picture:Rect2=diagram.picture_rects[i]
		var points:PackedVector2Array=diagram.projected_points(i)
		min_picture=minf(min_picture,picture.size.y*scale_factor)
		valid=valid and points.size()>8 and Array(points).all(func(point:Vector2):return picture.grow(.1).has_point(point))
		for l:Label in labels:
			if l.visible:valid=valid and not Rect2(l.position,l.size).intersects(picture)
	var heading:="Пример пути · следи за меткой" if requested_language=="ru" else "Example arrows · follow live marks"
	var expected:Dictionary={
		"boss/great_one":["Удар молотом" if requested_language=="ru" else "Hammer strike"],
		"boss/veiled_oracle":["Диск" if requested_language=="ru" else "Disc","Кольцо" if requested_language=="ru" else "Ring"],
		"boss/briar_regent":["Полоса" if requested_language=="ru" else "Lane"],
		"boss/bengal_huntress":["Прыжок" if requested_language=="ru" else "Leap","Ответ" if requested_language=="ru" else "Counter"],
		"boss/lunar_guardian":["Широкая" if requested_language=="ru" else "Wide gap","Узкая" if requested_language=="ru" else "Narrow gap"]}
	valid=valid and diagram.header.text==heading
	for i in expected_count:valid=valid and diagram.captions[i].text.begins_with(expected[id][i])
	if id=="boss/lunar_guardian":valid=valid and diagram.captions[0].text.ends_with("86°") and diagram.captions[1].text.ends_with("68°")
	return expect(valid and min_font>=(12.0 if large else 11.0) and min_picture>=36.,
		"%s %s large=%s: %s cards%d, min font %.1fpx, picture %.1fpx; all measured bounds fit"%[requested_language,str(res),large,id,expected_count,min_font,min_picture])

func _change_large(wanted:bool)->bool:
	await key(KEY_ESCAPE)
	if not await click(menu._settings):return false
	var access:=root.get_node("Accessibility")
	if access.large_text!=wanted:
		if not await click(menu._large_text):return false
	if not expect(access.large_text==wanted,"actual Settings switches requested text size"):return false
	await key(KEY_ESCAPE)
	return await _open_book()

func _journey()->void:
	if not expect(_isolated(),"actual ordinary F5 disposable diagram profile"):return
	root.size=Vector2i(850,480);await ticks(3)
	game=await arrival(MAIN)
	if game==null:return
	run_state=root.get_node("RunState");language=root.get_node("Language");events=root.get_node("Events")
	seed=run_state.run_seed
	requested_language="en" if seed==42 else "ru"
	recorder=game.get_node("BestiaryRecorder")
	var guide:=get_first_node_in_group("first_run_guide")
	if not expect(recorder.use_test_profile("user://bestiary_test_diagrams_%d.json"%seed) and recorder.prepare(),"ordinary archive recorder with isolated test profile"):return
	if language.current!=requested_language and not await click(guide._language):return
	if not await click(guide._skip) or not await hunt(game):return
	game.waves.active=false;game.enemy_spawner.clear();game.spawner.set_enabled(false)
	menu=game.get_node("PauseMenu")
	if not await _open_book():return
	for i in IDS.size():
		if not await click(book.rows[i]):return
		if not expect(_hide_cleared() and book.art.key=="" and recorder.profile.bits(IDS[i])==0,"sealed boss reveals neither diagram nor art/data"):return
	await key(KEY_ESCAPE);await key(KEY_ESCAPE)
	# Test-only progress fixture; no fabricated offering, archive or boss id.
	game.pit.add_energy(game.pit.target_energy)
	for i in 650:
		if game.flow.state_name()=="BOSS_FIGHT":break
		await ticks(1)
	var boss:Node=game.flow.boss
	if not expect(is_instance_valid(boss) and game.flow.state_name()=="BOSS_FIGHT" and not game.flow.boss_roster_trial,"actual seeded ordinary summon after declared progress-only fixture"):return
	var actual:="boss/"+String(boss.boss_id())
	await ticks(3)
	if not expect(actual in IDS and recorder.profile.bits(actual)==1 and run_state.ledger.offerings==0,"real encounter records original SEEN only, no test offering ledger"):return
	if not await _open_book():return
	if not await click(book.rows[IDS.find(actual)]):return
	if not expect(book.movement_diagram.visible and book.movement_diagram.boss_key==boss.boss_id() and book.art.key==boss.boss_id(),"actual encountered page opens its own diagram and existing engraving"):return
	var sealed:=(IDS.find(actual)+1)%IDS.size()
	if not await click(book.rows[sealed]):return
	if not expect(_hide_cleared() and recorder.profile.bits(IDS[sealed])==0,"switch from a real revealed diagram to sealed clears all stale data"):return
	# Explicit in-memory fixture for the other four pages of this UI sweep.
	# Never write or consult the player's profile; no fake defeated marks.
	for id in IDS:
		if id!=actual:recorder.profile.stamp(id,1)
	var stamps:Dictionary=recorder.profile._facts.duplicate(true)
	if not expect(IDS.all(func(id):return recorder.profile.bits(id)==1),"disposable preview fixture reveals all five, none defeated"):return
	await key(KEY_ESCAPE)
	if not await _open_book():return
	for large in [false,true]:
		if not await _change_large(large):return
		for res in [Vector2i(800,600),Vector2i(850,480),Vector2i(1280,720)]:
			root.size=res;await ticks(4)
			for i in IDS.size():
				if not await click(book.rows[i]):return
				if not _measured(IDS[i],large,res):return
	if not expect(recorder.profile._facts==stamps and paused and run_state.ledger.offerings==0 and boss.health.hp==boss.health.max_hp,"diagram reading changes no archive stamps, HP, result or ledger"):return
	if not await click(book.tabs[0]):return
	if not expect(_hide_cleared(),"other chapter removes all boss movement content"):return
	print("BOSS DIAGRAM F5 locale=",requested_language," actual_seen=",actual," all_layouts=30")
	print("checks: %d    failures: 0\nRESULT: ALL PASS (%d)"%[checks,seed]);quit(0)
