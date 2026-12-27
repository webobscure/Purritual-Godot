class_name RunHistoryJourneyTree
extends "res://tests/newcomer_journey.gd"
## Real F5 ordinary terminal lifecycle and native pause/history controls, plus
## an explicit trial negative control. Actual Health events reach LevelFlow;
## a quiet actor/filled-meter fixture only shortens the test run. All files
## are named disposable sidecars; default player history never writes here.
const ACTUAL_PATH := "user://run_history_test_actual_073.json"
const UI_PATH := "user://run_history_test_ui_073.json"
const TRIAL_PATH := "user://run_history_test_trial_073.json"
var game: Node
var recorder: Node
var menu: Node
var profile_type: Script
var snapshot_type: Script
var catreg: Script
var enemyreg: Script
var access: Node
var world: Node
var defeat: Dictionary
var victory: Dictionary
var trial: bool

func _start(path: String, regular: bool=true) -> bool:
	game=await arrival(MAIN)
	if game==null:return false
	await ticks(3)
	var guide:=get_first_node_in_group("first_run_guide")
	if is_instance_valid(guide) and guide.is_open():
		if not await click(guide._skip):return false
	if not await hunt(game):return false
	recorder=game.get_node("RunHistoryRecorder");menu=game.get_node("PauseMenu")
	if not expect(not recorder.available() and not FileAccess.file_exists("user://run_history.json"),"headless default player file cannot be used") :return false
	if not expect(recorder.use_test_profile(path) and recorder.prepare()==regular,"separate actual scene recorder opts in only for ordinary RUN") :return false
	return true

func _quiet() -> void:
	game.player.auto_attack=false
	game.waves.active=false;game.enemy_spawner.clear();game.spawner.set_enabled(false)
	for c in get_nodes_in_group("cats"):c.queue_free()
	await ticks(4)

func _reopen(path: String, regular: bool=true) -> bool:
	var old:int=run_state.run_number
	await key(KEY_R);await ticks(13)
	if not await _start(path,regular):return false
	return expect(run_state.run_number!=old,"actual physical R loads a new ordinary scene, not duplicate submission")

func _open_page() -> Node:
	await key(KEY_ESCAPE)
	if not expect(menu.is_open() and paused and menu._run_history_button.visible,"ordinary pause exposes discoverable Run History beside Last Offerings"):return null
	if not await click(menu._run_history_button):return null
	var page:Node=menu._run_history
	if not expect(page.visible and page.is_in_group("open_run_history") and not menu._centre.visible and paused,"native mouse opens separate read-only folio under same pause reason"):return null
	return page

func _close_page() -> bool:
	await key(KEY_ESCAPE)
	if not expect(paused and menu.is_open() and not menu._run_history.visible and menu._run_history_button.has_focus(),"Escape returns focus to history menu and keeps original pause") :return false
	await key(KEY_ESCAPE)
	return expect(not paused and not menu.is_open(),"second Escape resumes normally")

func pad(button: JoyButton) -> void:
	for down in [true,false]:
		var e:=InputEventJoypadButton.new();e.button_index=button;e.device=0;e.pressed=down;e.pressure=1.0 if down else 0.0
		Input.parse_input_event(e);Input.flush_buffered_events();await ticks(2)

func _fit(page: Node) -> bool:
	var bounds:Rect2=page.panel.get_global_rect()
	var ok:=root.get_visible_rect().encloses(bounds)
	var controls:Array=[page.mast,page.subtitle,page.status,page.index_cap,page.previous,page.next,page.page_count,page.back,page.empty,page.seed,page.title]+page.rows+page.keys+page.values
	for c:Control in controls:
		if not c.visible:continue
		if not bounds.grow(.5).encloses(c.get_global_rect()):
			print("HISTORY_GEOMETRY_BAD outside ",c.name," ",c.get_global_rect()," panel ",bounds);ok=false
		if c is Label and c.get_minimum_size().y>c.size.y+.5:
			print("HISTORY_GEOMETRY_BAD label ",c.name," min/actual ",c.get_minimum_size(),c.size," ",c.text);ok=false
		if c is Button:
			var font:Font=c.get_theme_font("font");var width:=font.get_string_size(c.text,HORIZONTAL_ALIGNMENT_LEFT,-1,c.get_theme_font_size("font_size")).x
			if width+12.>c.size.x+.5:print("HISTORY_GEOMETRY_BAD button ",c.name," ",width," ",c.size.x);ok=false
		if c.get_theme_font_size("font_size")*root.get_final_transform().get_scale().x<12.5:
			print("HISTORY_GEOMETRY_BAD tiny ",c.name);ok=false
	if not page.selected_record().is_empty():
		for i in page.keys.size():
			var k:Label=page.keys[i];var v:Label=page.values[i]
			if k.get_global_rect().end.x>v.get_global_rect().position.x+.5:ok=false
			if i+1<page.keys.size():
				if maxf(k.get_global_rect().end.y,v.get_global_rect().end.y)>page.keys[i+1].get_global_rect().position.y+.5:ok=false
		if maxf(page.keys[-1].get_global_rect().end.y,page.values[-1].get_global_rect().end.y)>page.back.get_global_rect().position.y+.5:ok=false
	return ok

func _equal_row(row: Dictionary, result: RefCounted, ordinal: int) -> bool:
	return row=={"ordinal":ordinal,"outcome":String(result.outcome),"elapsed_ms":result.elapsed_ms,"district_id":String(result.district_id),"offerings":result.offerings,"manual_deliveries":result.manual_deliveries,"boss_id":String(result.boss_id),"run_seed":str(result.run_seed),"run_mode":result.run_mode,"last_attacker":String(result.last_attacker),"last_wound":String(result.last_wound),"report_line":result.report_line}

func _offer_one() -> bool:
	# Clear controlled placement fixture near pit; actual physical E catch,
	# attach, ballistic release and accepted stock pit/ledger receipt.
	await _quiet()
	var p:Node3D=game.player
	p.global_position=game.pit.global_position+Vector3(0,0,6.5);p.velocity=Vector3.ZERO;p._knockback=Vector3.ZERO;p.model_root.rotation=Vector3.ZERO
	var cat:Node3D=game.spawner.spawn_one(catreg.get_species(&"normal_cat"))
	cat.global_position=p.global_position+Vector3(.64,0,0);cat.begin_ability_rest(8.);await ticks(2)
	await key(KEY_E)
	for i in 120:
		if p.is_carrying():break
		await ticks(1)
	if not expect(p.is_carrying() and p._carried_cat==cat,"actual physical E caught genuine cat, deterministic close placement") :return false
	p.model_root.rotation=Vector3.ZERO
	await key(KEY_E)
	for i in 120:
		if run_state.ledger.offerings>0:break
		await ticks(1)
	return expect(run_state.ledger.offerings==1 and run_state.ledger.deliveries==1 and game.pit.energy==3,"real physical E ballistic offering wrote actual one hand-delivery ledger")

func _terminal_death() -> bool:
	# Accepted lethal Health damage from an actual released enemy instance,
	# not a synthetic LevelFlow terminal or history submission.
	var p:Node3D=game.player
	var enemy:Node3D=game.enemy_spawner.spawn(enemyreg.get_enemy(&"shadow_creature"),p.global_position+Vector3.RIGHT*1.5)
	if not expect(is_instance_valid(enemy) and p.health.apply_described_damage(p.health.hp,enemy,&"shadow_creature",&"melee",run_state.run_number),"real accepted lethal player Health wound from actual ordinary enemy") :return false
	for i in 60:
		if game.flow.state_name()=="DEFEAT":break
		await ticks(1)
	return expect(game.flow.state_name()=="DEFEAT" and p.health.hp==0 and game.flow.terminal_snapshot()!=null,"actual LevelFlow DEFEAT with frozen immutable-value recap")

func _terminal_win() -> bool:
	await _quiet()
	# Meter-only fixture invokes normal seeded ordinary summon/rise/fight;
	# real accepted boss Health death invokes the existing victory flow.
	game.pit.add_energy(game.pit.target_energy-game.pit.energy)
	for i in 800:
		if game.flow.state_name()=="BOSS_FIGHT":break
		await ticks(1)
	var boss:Node3D=game.flow.boss
	if not expect(game.flow.state_name()=="BOSS_FIGHT" and is_instance_valid(boss) and boss.health.is_alive(),"genuine ordinary seeded boss summon reaches actual fight") :return false
	if not expect(boss.health.apply_damage(boss.health.hp,game.player),"accepted lethal actual Health hit on the actual seeded boss") :return false
	for i in 700:
		if game.flow.state_name()=="VICTORY":break
		await ticks(1)
	return expect(game.flow.state_name()=="VICTORY" and boss.health.hp==0 and game.flow.terminal_snapshot()!=null,"actual LevelFlow VICTORY before choreography, real boss id")

func _fixture_sample(i:int) -> RefCounted:
	var s:RefCounted=snapshot_type.new();s.outcome=&"VICTORY" if i%2==0 else &"DEFEAT";s.elapsed_ms=i*6150;s.district_id=&"graveyard" if i%2==0 else &"forest";s.offerings=i;s.manual_deliveries=i-1;s.boss_id=&"bengal_huntress" if i%2==0 else &"lunar_guardian";s.run_seed=9007199254740993 if i==2 else 42;s.run_mode=run_state.Mode.RUN;s.last_attacker=&"bengal_huntress" if i%2==0 else &"lunar_guardian";s.last_wound=&"counter_pounce" if i%2==0 else &"lunar_arc";s.report_line="PURRITUAL version=source-unversioned seed=%d mode=RUN district=%s phase=%s"%[s.run_seed,s.district_id,s.outcome];return s

func _journey() -> void:
	if not expect(_isolated(),"real F5 history disposable profile") :return
	requested_language=OS.get_environment("PURRITUAL_JOURNEY_LANGUAGE");language=root.get_node("Language");language.choose(requested_language)
	run_state=root.get_node("RunState");access=root.get_node("Accessibility");world=root.get_node("World");events=root.get_node("Events")
	profile_type=load("res://scripts/history/run_history_profile.gd");snapshot_type=load("res://scripts/level/run_recap_snapshot.gd");catreg=load("res://scripts/cat/cat_registry.gd");enemyreg=load("res://scripts/enemy/enemy_registry.gd")
	root.size=Vector2i(850,480);trial=OS.get_cmdline_user_args().has("--route-trial")
	if trial:
		if not await _start(TRIAL_PATH,false):return
		await key(KEY_ESCAPE)
		if not expect(menu.is_open() and not menu._run_history_button.visible,"trial cannot open regular-history recorder or menu") :return
		await key(KEY_ESCAPE);await _quiet()
		if not await _terminal_death():return
		if not expect(recorder.saved==0 and recorder.profile.rows().is_empty() and not FileAccess.file_exists(TRIAL_PATH) and not FileAccess.file_exists("user://run_history.json"),"actual trial terminal result never added to history") :return
		print("checks: %d    failures: 0\nRESULT: ALL PASS (trial)"%checks);quit(0);return
	if not await _start(ACTUAL_PATH):return
	var page:=await _open_page()
	if page==null:return
	if not expect(page.displayed_records().is_empty() and page.empty.visible and _fit(page) and not FileAccess.file_exists(ACTUAL_PATH),"fresh actual empty page fully fits, browsing does not save") :return
	var old_run:int=run_state.run_number
	await key(KEY_R)
	if not expect(run_state.run_number==old_run and page.visible and paused,"R while browsing readonly archive cannot poll a live restart") :return
	if not await _close_page():return
	if not await _reopen(ACTUAL_PATH):return
	if not expect(recorder.profile.rows().is_empty() and not FileAccess.file_exists(ACTUAL_PATH),"abandoning an active run never writes a terminal result") :return
	if not await _offer_one():return
	if not await _terminal_death():return
	var result:RefCounted=game.flow.terminal_snapshot()
	var accepted: Array=recorder.profile.rows()
	if not expect(recorder.saved==1 and accepted.size()==1 and _equal_row(accepted[0],result,1) and accepted[0].offerings==1 and accepted[0].manual_deliveries==1 and accepted[0].last_wound=="melee" and FileAccess.file_exists(ACTUAL_PATH),"actual defeat exactly persisted all recap fields incl true hand delivery before restart") :return
	defeat=accepted[0].duplicate(true)
	var digest:=FileAccess.get_sha256(ACTUAL_PATH)
	game.flow.run_finished.emit(result);game.flow.run_finished.emit(result)
	root.get_node("Pause").request(&"history_test_duplicate")
	game.flow.run_finished.emit(result);root.get_node("Pause").release(&"history_test_duplicate")
	if not expect(recorder.saved==1 and recorder.profile.rows()==accepted and FileAccess.get_sha256(ACTUAL_PATH)==digest,"replayed same genuine terminal signal and pause cannot submit twice") :return
	if not await _reopen(ACTUAL_PATH):return
	if not expect(recorder.profile.rows()==[defeat] and recorder.saved==0,"ordinary restart reloads prior snapshot without submitting it again") :return
	if not await _terminal_win():return
	result=game.flow.terminal_snapshot();accepted=recorder.profile.rows()
	if not expect(recorder.saved==1 and accepted.size()==2 and _equal_row(accepted[0],result,2) and accepted[1]==defeat and accepted[0].run_seed==defeat.run_seed and not accepted[0].boss_id.is_empty(),"actual victory stores separate same-seed run with exact actual boss alongside prior defeat") :return
	victory=accepted[0].duplicate(true);digest=FileAccess.get_sha256(ACTUAL_PATH)
	for i in 1300:
		if game.get_node("RunRecap").visible:break
		await ticks(1)
	if not expect(game.get_node("RunRecap").visible and FileAccess.get_sha256(ACTUAL_PATH)==digest and recorder.saved==1,"victory choreography never resubmits terminal values") :return
	if not await _reopen(ACTUAL_PATH):return
	page=await _open_page()
	if page==null:return
	if not expect(page.displayed_records()==[victory,defeat] and page.selected_record()==victory and page.title.text==page.tr("Ritual fulfilled"),"history shows exact latest actual victory first") :return
	if not await click(page.rows[1]):return
	if not expect(page.selected_record()==defeat and page.title.text==page.tr("Ritual broken") and page.values[2].text=="1" and page.values[3].text=="1" and page.values[5].text.contains(page.tr("Melee strike")),"native mouse selects previous true defeat including actual wound detail") :return
	await pad(JOY_BUTTON_DPAD_UP);await pad(JOY_BUTTON_A)
	if not expect(page.selected_record()==victory,"native D-pad/A reaches genuine visible history row") :return
	var old_lang:String=language.current;language.choose("ru" if old_lang=="en" else "en");await ticks(3)
	if not expect(page.selected_record()==victory and page.title.text==page.tr("Ritual fulfilled") and FileAccess.get_sha256(ACTUAL_PATH)==digest,"live language switch keeps same frozen result and no file writes") :return
	language.choose(old_lang)
	if not await _close_page():return
	# Dedicated fixture path for maximum-size native UI. Never add fake runs
	# to the separately verified actual defeat/victory sidecar.
	var fixture:RefCounted=profile_type.new(UI_PATH);fixture.load_local()
	for i in range(1,12):
		if not fixture.append_snapshot(_fixture_sample(i)):expect(false,"fixture rows appended");return
	if not expect(fixture.flush()==OK and fixture.rows().size()==10,"separate isolated maximum-ten UI fixture from deterministic storage") :return
	if not await _reopen(UI_PATH):return
	page=await _open_page()
	if page==null:return
	var ui_digest:=FileAccess.get_sha256(UI_PATH)
	if not expect(page.displayed_records().size()==10 and page.selected_record().ordinal==11 and not page.next.disabled and page.previous.disabled,"max-ten native history first page, newest #11") :return
	var saved_large:bool=access.large_text
	for large in [false,true]:
		access.large_text=large;access.text_size_changed.emit()
		for size in [Vector2i(800,600),Vector2i(850,480),Vector2i(1280,720)]:
			root.size=size;await ticks(3)
			if not expect(_fit(page),"actual history detail/index fit %s large=%s %s"%[requested_language,large,size]) :return
	access.large_text=saved_large;access.text_size_changed.emit();root.size=Vector2i(850,480);await ticks(3)
	if not await click(page.next):return
	if not expect(page.page==1 and page.selected_record().ordinal==6 and page.next.disabled and not page.previous.disabled,"native Next reaches actual older page") :return
	if not await click(page.rows[4]):return
	if not expect(page.selected_record().ordinal==2 and page.selected_record().run_seed=="9007199254740993" and _fit(page),"all ten available; exact oldest retained ordinal2 and large decimal seed visible") :return
	for large in [false,true]:
		access.large_text=large;access.text_size_changed.emit()
		for size in [Vector2i(800,600),Vector2i(850,480),Vector2i(1280,720)]:
			root.size=size;await ticks(3)
			if not expect(_fit(page),"actual older history long seed/wound fits %s large=%s %s"%[requested_language,large,size]):return
	access.large_text=saved_large;access.text_size_changed.emit();root.size=Vector2i(850,480);await ticks(3)
	await key(KEY_PAGEUP)
	if not expect(page.page==0 and page.selected_record().ordinal==11,"physical keyboard PageUp returns to newest") :return
	if not expect(FileAccess.get_sha256(UI_PATH)==ui_digest and FileAccess.get_sha256(ACTUAL_PATH)==digest and not FileAccess.file_exists("user://run_history.json"),"every native history browse leaves both actual and fixture storage byte-for-byte unchanged") :return
	if not await _close_page():return
	print("checks: %d    failures: 0\nRESULT: ALL PASS (%s)"%[checks,requested_language]);quit(0)
