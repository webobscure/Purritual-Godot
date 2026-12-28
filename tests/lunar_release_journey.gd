class_name LunarReleaseJourneyTree
extends "res://tests/newcomer_journey.gd"
## Ordinary F5 with no boss override: real gate walk, boss summon, stock RMB,
## physical gaps, archive/UI and kitten reward. ONLY hunt isolation and meter,
## phase-threshold and terminal accepted Health chips are deterministic fixtures.
const PAGE:="boss/lunar_guardian"
const FILE:="user://bestiary_test_lunar_release.json"
const OLD:=["boss/great_one","boss/veiled_oracle","boss/briar_regent","boss/bengal_huntress"]
var game:Node
var p:Node3D
var b:Node3D
var menu:Node
var book:Node
var journal:Node
var profile:RefCounted
var profile_type:Script
var roster:Script
var mech:Script
var bal:Node
var before_facts:Dictionary
var before_milestones:PackedStringArray
var beats:Array[String]=[]
var move_m:=0.
func _prior_save()->bool:
	before_facts={"boss/future_variant":1,"boss/great_one":9 if requested_language=="en" else 1,"boss/veiled_oracle":9,"boss/briar_regent":9 if requested_language=="en" else 1,"boss/bengal_huntress":9}
	for id in profile_type.ARCHIVIST_V1:
		if id.begins_with("cat/"):before_facts[id]=7
		elif id.begins_with("enemy/"):before_facts[id]=9
	var f:=FileAccess.open(FILE,FileAccess.WRITE)
	if not expect(f!=null,"disposable older V1 profile fixture"):return false
	f.store_string(JSON.stringify({"version":1,"stamps":before_facts}));f.close()
	if not expect(journal.use_test_profile(FILE) and journal.prepare(),"ordinary observer loads older archive with frozen achievements"):return false
	profile=journal.profile
	before_milestones=profile.milestones()
	return expect(profile.bits(PAGE)==0 and profile.catalog.shelves[2]==OLD+[PAGE] and before_milestones.has("FIELD_GODFALL_V1")== (requested_language=="en") and before_milestones.size()==(4 if requested_language=="en" else 3),"old four folios and legacy earned cohort preserved; Lunar initially sealed")
func _open_book()->bool:
	await key(KEY_ESCAPE)
	if not expect(menu.is_open(),"actual Escape pause opens menu"):return false
	if not await click(menu._bestiary):return false
	book=menu._book
	if not expect(book.visible and book.profile==profile,"actual Bestiary reads same live isolated profile"):return false
	if not await click(book.tabs[2]) or not await click(book.rows[4]):return false
	return true
func _close_book()->bool:
	await key(KEY_ESCAPE);await key(KEY_ESCAPE)
	return expect(not paused and not menu.is_open(),"actual book and pause close")
func _show_page(expected:int)->bool:
	if not await _open_book():return false
	if expected==0:
		if not expect(book.title.text=="A sealed folio" and book.art.key.is_empty() and book.stats.text=="No field marks yet","untouched fifth page has no name, art, hint or defeat spoiler"):return false
	else:
		var title:String=book.title.tr(book.title.text)
		var hint:String=book.caution.tr(book.caution.text)
		var legend:String=book.legend.tr(book.legend.text)
		var label:String="Лунный страж" if requested_language=="ru" else "The Lunar Guardian"
		var expected_hint:String="Уходи в разрыв каждого серпа. Во второй фазе у быстрой волны проход уже; следи за новой меткой." if requested_language=="ru" else "Move into the open gap of each crescent. In phase two, the faster wave has a narrower gap; read the next mark."
		if not expect(title==label and hint==expected_hint and legend!="" and (requested_language=="en" or legend!=book.legend.text) and book.art.key=="lunar_guardian" and book.stats.text==tr("Seal broken: %s")%tr("Yes" if expected==9 else "No"),"real localized silver wedge-face folio shows correct narrow/quick safe-gap hint and independent defeat stamp"):return false
		if expected == 9:
			if not expect(profile.guardian_freed(PAGE) and book.tag.text == tr("Freed guardian · %s") % tr("Russian Blue") and book.legend.text == book.FREED_NOTES[PAGE], "durably freed breed unlocks its living-cat portrait note"): return false
			if not expect((book.collection.text == tr("Dawn restored · Hunt the echoes")) == (requested_language == "en"), "only the completed collection reframes future runs as echoes"): return false
		else:
			if not expect(not profile.guardian_freed(PAGE) and book.legend.text != book.FREED_NOTES[PAGE], "mere sighting does not reveal the rescued cat"): return false
		for large in [false,true]:
			root.get_node("Accessibility").choose_large_text(large)
			for dimensions in [Vector2i(800,600),Vector2i(850,480),Vector2i(1280,720)]:
				root.size=dimensions;await ticks(3)
				var box:Rect2=book.panel.get_global_rect()
				var ok:=root.get_visible_rect().grow(1).encloses(box)
				for ctrl in [book.title,book.tag,book.legend,book.caution,book.stats,book.art,book.back,book.rows[4]]:
					ok=ok and box.grow(1).encloses(ctrl.get_global_rect())
				for pair in [[book.title,book.tag],[book.tag,book.legend],[book.legend,book.caution],[book.caution,book.stats]]:
					ok=ok and pair[0].position.y+pair[0].size.y<=pair[1].position.y+.2
				ok=ok and book.caution.get_visible_line_count()>=book.caution.get_line_count() and book.legend.get_visible_line_count()>=book.legend.get_line_count()
				if not expect(ok,"live folio fits physical %s, large=%s"%[dimensions,large]):return false
		root.get_node("Accessibility").choose_large_text(false);root.size=Vector2i(850,480);await ticks(3)
	return await _close_book()
func _disk(expected:int)->bool:
	var reread:RefCounted=profile_type.new(FILE);reread.load_local()
	var unchanged:=true
	for id in before_facts:unchanged=unchanged and reread.bits(id)==before_facts[id]
	return expect(reread.bits(PAGE)==expected and unchanged and reread.milestones()==before_milestones and not FileAccess.file_exists("user://field_bestiary.json"),"on-disk new stamp %d, old four/unknown facts and V1 milestones unchanged, no player archive"%expected)
func _wait_state(state:String,limit:=700)->bool:
	for i in limit:
		if is_instance_valid(b) and b.current_state_name()==state:return true
		await ticks(1)
	return expect(false,"boss reaches actual "+state)
func _safe_wave(kind:StringName)->bool:
	if not await _wait_state("arc_windup"):return false
	var c:Dictionary=b.committed_wave()
	var hp:int=p.health.hp
	var prior:int=b.wave_attempts
	var at:Vector3=p.global_position
	var d:=clampf(Vector2(at.x-c.origin.x,at.z-c.origin.z).length(),3.22,7.8)
	var goal:Vector3=c.origin+Vector3(cos(c.heading),0.,sin(c.heading))*d
	if not expect(c.kind==kind and b._tell.is_visible_in_tree() and c.start==2.35 and c.limit==9. and c.gap_half<PI/2.,"actual committed %s expanding crescent + open gap"%kind):return false
	if not await walk_to(p,goal,.18,ceili(float(c.windup)*60.)):return expect(false,"walked physical safe route during committed warning")
	move_m+=at.distance_to(p.global_position)
	if not expect(not mech.circle_overlaps_arc(p.global_position,bal.player_radius(),c.origin,c.start,c.limit,c.heading,c.gap_half) and p._dash_left<=0. and not p.health.is_invulnerable(),"physical stock-body path ends in unpainted safe corridor; no dash/immunity"):return false
	if not await _wait_state("arc_active",130):return false
	if not await _wait_state("recovery",150):return false
	return expect(p.health.hp==hp and b.wave_attempts==prior and not b._wave_live and not b._tell.visible,"full actual %s wave passes safely and is cleared"%kind)
func _rmb()->void:
	var cam:Camera3D=root.get_camera_3d()
	var dest:=root.get_final_transform()*cam.unproject_position(b.global_position)
	for down in [true,false]:
		var e:=InputEventMouseButton.new();e.position=dest;e.global_position=dest;e.button_index=MOUSE_BUTTON_RIGHT;e.pressed=down
		Input.parse_input_event(e);Input.flush_buffered_events();await ticks(1)
func _journey()->void:
	if not expect(_isolated() and not OS.get_cmdline_user_args().has("--route-trial") and not Array(OS.get_cmdline_user_args()).any(func(a:String):return a.begins_with("--boss=")),"real F5 ordinary RUN, disposable old archive, no trial CLI or override"):return
	requested_language=OS.get_environment("PURRITUAL_JOURNEY_LANGUAGE")
	root.size=Vector2i(850,480);await ticks(3)
	game=await arrival(MAIN)
	if game==null:return
	language=root.get_node("Language");run_state=root.get_node("RunState");events=root.get_node("Events");bal=root.get_node("Balance")
	var guide:=get_first_node_in_group("first_run_guide")
	if not expect(is_instance_valid(guide) and guide.is_open(),"actual ordinary first-run book"):return
	if language.current!=requested_language:
		if not await click(guide._language):return
	if not await click(guide._skip) or not await hunt(game):return
	p=game.player;menu=game.get_node("PauseMenu");journal=game.get_node("BestiaryRecorder")
	profile_type=load("res://scripts/bestiary/profile.gd");roster=load("res://scripts/bosses/boss_roster.gd");mech=load("res://scripts/bosses/lunar_guardian.gd")
	if not _prior_save():return
	# Meter-only focused release fixture, ordinary boss stats and actual play remain.
	game.waves.active=false;game.enemy_spawner.clear();p.auto_attack=false
	await ticks(3)
	if not await _show_page(0):return
	var omens:Node=game.get_node("World/ForkedOmens")
	var ix:=1 if requested_language=="en" else 0
	var option:Dictionary=omens.options[ix]
	if not expect(run_state.is_ordinary_clearing() and not game.flow.boss_roster_trial and game.flow.boss_trial_override==&"" and roster.select(false,option.id,option.zone)==roster.LUNAR and option.zone==(&"ruins" if ix==1 else &"forest"),"real generated route seed %d: %s/%s naturally draws Lunar"%[run_state.run_seed,option.id,option.zone]):return
	var dir:Vector3=option.gate.normalized()
	var at:=p.global_position
	if not await walk_to(p,dir*8.0,.48,650) or not await walk_to(p,option.gate,.42,650):
		expect(false,"walked actual omen seal");return
	await ticks(50)
	print("LUNAR_GATE ",omens.selection," idx ",ix," moved ",p.global_position.distance_to(at)," p ",p.global_position," gate ",option.gate," energy ",game.pit.energy," hold ",omens.hold_left)
	if not expect(omens.selection==ix and p.global_position.distance_to(at)>4. and game.pit.energy==0,"ordinary WASD gate hold, no route injection or free energy"):return
	if not await walk_to(p,dir*5.2,.22,400):
		expect(false,"returned physically to ring-side clearing");return
	game.spawner.set_enabled(false)
	for c in get_nodes_in_group("cats"):c.queue_free()
	var before_serial:int=run_state.run_number
	events.victory_beat.connect(func(beat:String):beats.append(beat))
	game.pit.add_energy(game.pit.target_energy)
	for i in 650:
		if game.flow.state_name()=="BOSS_FIGHT":break
		await ticks(1)
	b=game.flow.boss
	if not expect(game.flow.state_name()=="BOSS_FIGHT" and is_instance_valid(b) and b.boss_id()==roster.LUNAR and b.scene_file_path==roster.definition(roster.LUNAR).scene and game.flow._boss_route==option.id and game.flow._boss_zone==option.zone and game.flow.selected_boss_id()==roster.LUNAR and b.health.max_hp==bal.LUNAR_GUARDIAN_HP and game.get_node("HUD").boss_bar.value==b.health.hp and p.control_enabled and get_nodes_in_group("boss").size()==1,"ordinary committed meter summons exactly one real Lunar with stock boss HP and HUD"):return
	if not expect(profile.bits(PAGE)==1,"genuine BOSS_FIGHT transition records SEEN only"):return
	await ticks(3)
	if not _disk(1) or not await _show_page(1):return
	var full_hp:int=b.health.hp
	# A genuine cursor RMB press with stock projectile/cooldown and target collision.
	await _rmb()
	for i in 130:
		if b.health.hp<full_hp:break
		if b.current_state_name()=="arc_windup":break
		await ticks(1)
	if not expect(b.health.hp<full_hp and b.health.hp>0,"actual stock cursor ritual attack reduces true boss HP (%d -> %d)"%[full_hp,b.health.hp]):return
	if not await _safe_wave(&"wide"):return
	# Explicit accepted Health chip to phase 2, not claim of player DPS victory.
	var phase_hp:int=floori(float(b.health.max_hp)*float(bal.LUNAR_GUARDIAN_RHYTHM_HP))
	if not expect(b.health.apply_damage(b.health.hp-phase_hp,p) and b.phase_index==1 and b.health.hp==phase_hp,"accepted phase-threshold fixture chip opens second rhythm through true Health"):return
	if not await _safe_wave(&"narrow") or not await _safe_wave(&"wide"):return
	if not expect(move_m>.45 and profile.bits(PAGE)==1 and p.health.is_alive(),"genuine physical gap movement %.2fm, both released variants survived; no early defeat credit"%move_m):return
	if not await _wait_state("arc_active",850):return
	var attempts:int=b.wave_attempts
	if not expect(b.health.apply_damage(b.health.hp,p),"accepted lethal Health fixture during real active wave"):return
	await ticks(3)
	if not expect(game.flow.state_name()=="VICTORY" and b.health.hp==0 and b.current_state_name()=="defeat" and not b._wave_live and not b._tell.visible and b.active_band()==Vector2.ZERO and b.wave_attempts==attempts and profile.bits(PAGE)==9,"actual victory, no stale wave, only Lunar earned DEFEATED"):return
	if not _disk(9):return
	var frozen=game.flow.terminal_snapshot()
	if not expect(frozen!=null and frozen.boss_id==roster.LUNAR and frozen.run_seed==run_state.run_seed,"actual immutable terminal snapshot holds selected stable Lunar ID"):return
	for i in 1500:
		if beats.has("end"):break
		await ticks(1)
	if not expect(beats==["fall","summoned","kitten","release","end"] and is_instance_valid(game._kitten) and game._kitten.is_physics_processing() and game._kitten.scene_file_path=="res://scenes/entities/cat.tscn" and p.control_enabled and b.wave_attempts==attempts,"one actual complete kitten reward beat and control restored; no stale wave"):return
	var recap:Node=game.get_node("RunRecap")
	if not expect(recap.visible and recap._values[4].text==("Лунный страж" if requested_language=="ru" else "The Lunar Guardian"),"real terminal recap localized name from released roster"):return
	await key(KEY_TAB)
	var story := (tr("Dawn returns · %d/%d") % [5,5]) if requested_language == "en" else (tr("Guardians freed · %d/%d") % [3,5])
	if not expect(recap._card.visible and recap._title.text == story, "real recap distinguishes the fifth unique liberation from a partial collection"): return
	await key(KEY_TAB)
	await key(KEY_R);await ticks(12)
	game=await arrival(MAIN)
	if game==null or not await hunt(game):return
	if not expect(run_state.run_number!=before_serial and not is_instance_valid(b) and game.flow.terminal_snapshot()==null and get_nodes_in_group("boss").is_empty() and not is_instance_valid(game._kitten) and game.pit.energy==0,"real R restart drops old boss/wave/reward/terminal result"):return
	journal=game.get_node("BestiaryRecorder");menu=game.get_node("PauseMenu")
	if not expect(journal.use_test_profile(FILE) and journal.prepare(),"restarted ordinary scene loads same disposable saved journal"):return
	profile=journal.profile
	if not _disk(9) or not await _show_page(9):return
	print("checks: %d    failures: 0\nRESULT: ALL PASS (%s)"%[checks,requested_language]);quit(0)
