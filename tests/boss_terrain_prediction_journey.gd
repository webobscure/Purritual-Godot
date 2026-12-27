class_name BossTerrainPredictionJourneyTree
extends "res://tests/newcomer_journey.gd"
## Real unforced ordinary F5. Existing V1 archive fixture represents old
## encounters; both new boss pages start sealed. Only the actual chosen
## physical gate and shipped ritual summon can reveal one new page. The
## meter-only completion fixture avoids replaying 155 energy of unrelated hunts.
const PATH := "user://bestiary_test_terrain_omens.json"
const BOSS_IDS := [&"great_one",&"veiled_oracle",&"briar_regent",&"bengal_huntress",&"lunar_guardian"]
const TERRAIN := {&"great_one": ["FOREST","SWAMP"], &"veiled_oracle": ["GRAVEYARD","RUINS"],
	&"briar_regent": ["FOREST"], &"bengal_huntress": ["FOREST"], &"lunar_guardian": ["RUINS"]}
const RU := {"FOREST":"ЛЕС","SWAMP":"БОЛОТО","GRAVEYARD":"КЛАДБИЩЕ","RUINS":"РУИНЫ"}
var game: Node
var p: CharacterBody3D
var world: Node
var menu: Node
var book: Control
var recorder: Node
var profile: RefCounted
var roster: Script
var archive_script: Script
var selected_id := &""
var other_new := &""
var route_index := 0
var zone := &""
var route := &""
var seed_id := 0

func _new_profile() -> bool:
	var file:=FileAccess.open(PATH,FileAccess.WRITE)
	if file==null:return expect(false,"isolated V1 archive fixture writable")
	# Old three genuine historical encounter marks in the prior save format;
	# unknown key verifies compatibility. No new boss stamp is assigned here.
	file.store_string('{"version":1,"stamps":{"cat/fat_cat":7,"cat/future":1,"enemy/shadow_creature":9,"boss/great_one":9,"boss/veiled_oracle":1,"boss/briar_regent":1}}')
	file.close()
	return true

func _bind_archive() -> bool:
	recorder=game.get_node("BestiaryRecorder")
	if not expect(recorder.use_test_profile(PATH) and recorder.prepare(),"ordinary recorder uses existing isolated V1 archive"):return false
	profile=recorder.profile
	menu=game.get_node("PauseMenu")
	return expect(profile.catalog.shelves[2].size()==5 and profile.bits("cat/fat_cat")==7 and profile.bits("cat/future")==1 and profile.bits("enemy/shadow_creature")==9 and profile.bits("boss/great_one")==9 and profile.bits("boss/veiled_oracle")==1 and profile.bits("boss/briar_regent")==1,"all five folios, historical V1 and unknown compatibility key retained")

func _open_book() -> bool:
	await key(KEY_ESCAPE)
	if not expect(paused and menu.is_open(),"actual Escape pause before inspecting archive"):return false
	if not await click(menu._bestiary):return false
	book=menu._book
	return expect(book.visible and book.profile==profile and book._regular,"genuine pause book on recording profile, not a preview")

func _close_book() -> bool:
	await key(KEY_ESCAPE)
	await key(KEY_ESCAPE)
	return expect(not paused and not menu.is_open(),"actual Escape closes book then resumes")

func _row(id: String) -> bool:
	var shelf:=0 if id.begins_with("cat/") else (1 if id.begins_with("enemy/") else 2)
	if book.shelf!=shelf and not await click(book.tabs[shelf]):return false
	var index:int=profile.catalog.shelves[shelf].find(id)
	if index<0:return expect(false,"actual folio exists "+id)
	return await click(book.rows[index])

func _hidden() -> bool:
	return not book.boss_preference.visible and not book.boss_prediction.visible and book.boss_preference.text.is_empty() and book.boss_prediction.text.is_empty()

func _sealed(id: StringName) -> bool:
	if not await _row("boss/"+String(id)):return false
	return expect(profile.bits("boss/"+String(id))==0 and book.title.text=="A sealed folio" and book.tag.text=="Unrecorded" and book.art.key.is_empty() and _hidden() and book.stats.text=="No field marks yet","unencountered folio seals name/art/lore and clears both preference fields")

func _preferred(id: StringName, locale: String) -> bool:
	var names := PackedStringArray()
	for name: String in TERRAIN[id]:names.append(RU[name] if locale=="ru" else name)
	var text := ("Предпочтения по местности знамения: %s" if locale=="ru" else "Favoured omen terrain: %s") % " · ".join(names)
	var note := "Шанс выше, но встреча не гарантирована." if locale=="ru" else "More likely, never guaranteed."
	var entry:Dictionary=profile.catalog.pages["boss/"+String(id)]
	return expect(bool(profile.bits(entry.id)&1) and book.boss_preference.visible and book.boss_prediction.visible and book.boss_preference.text==text and book.boss_prediction.text==note and book.tag.text=="Ritual encounter" and book.title.text==entry.title and book.art.key==entry.raw and book.legend.text==entry.lore and book.caution.text==entry.hint,"actual encountered "+String(id)+" shows only declared terrain and honest chance; lore, tactic and identity retained ("+locale+")")

func _fit(detail: bool) -> bool:
	var access:Node=root.get_node("Accessibility")
	for large in [false,true]:
		access.choose_large_text(large)
		for size in [Vector2i(800,600),Vector2i(850,480),Vector2i(1280,720)]:
			root.size=size
			await ticks(4)
			var bounds:Rect2=book.panel.get_global_rect()
			var ok:=root.get_visible_rect().grow(1).encloses(bounds)
			var all_controls:Array=[book.mast,book.collection,book.chapter,book.title,book.tag,book.cat_handling,book.cat_gift,
				book.boss_preference,book.boss_prediction,book.legend,book.caution,book.stats,book.art,book.back,book.hint]+book.tabs+book.rows
			for ctl in all_controls:
				if not ctl.visible:continue
				var fit_ctl:bool=bounds.grow(1).encloses(ctl.get_global_rect())
				if ctl is Label:
					fit_ctl=fit_ctl and ctl.get_visible_line_count()>=ctl.get_line_count() and ctl.get_minimum_size().y<=ctl.size.y+1.
				if not fit_ctl:print("LAYOUT ",ctl.name," ",ctl.get_global_rect()," panel ",bounds," min ",ctl.get_minimum_size()," size ",size," large ",large)
				ok=ok and fit_ctl
			var detail_controls:Array=[book.title,book.tag]
			if detail:detail_controls.append_array([book.boss_preference,book.boss_prediction])
			elif book.cat_handling.visible:detail_controls.append_array([book.cat_handling,book.cat_gift])
			detail_controls.append_array([book.legend,book.caution,book.stats])
			for i in detail_controls.size()-1:
				var previous:Control=detail_controls[i]
				var following:Control=detail_controls[i+1]
				var separated:bool=previous.position.y+previous.size.y<=following.position.y+.1
				if not separated:print("OVERLAP ",previous.name," / ",following.name," ",previous.position,previous.size," -> ",following.position,following.size," size ",size," large ",large)
				ok=ok and separated
			if detail:
				for label in [book.boss_preference,book.boss_prediction]:
					ok=ok and not label.get_global_rect().grow(-.1).intersects(book.art.get_global_rect().grow(-.1))
			for i in book.rows.size()-1:
				if book.rows[i].visible and book.rows[i+1].visible:
					ok=ok and book.rows[i].position.y+book.rows[i].size.y<=book.rows[i+1].position.y+.1
			if not expect(ok,"actual folio text and all controls fit %s, large=%s"%[size,large]):return false
	access.choose_large_text(false)
	root.size=Vector2i(850,480)
	await ticks(3)
	return true

func _seen(id: StringName, fit: bool = true) -> bool:
	if not await _row("boss/"+String(id)):return false
	if not _preferred(id,requested_language):return false
	if fit and not await _fit(true):return false
	return true

func _legacy_pages() -> bool:
	for id in BOSS_IDS.slice(0,3):
		if not await _seen(id):return false
	if not await _row("cat/fat_cat"):return false
	if not expect(_hidden() and book.cat_handling.visible and book.cat_gift.visible and book.art.key=="fat_cat","historic cat page retains handling, gift and no stale boss prediction"):return false
	if not await _fit(false):return false
	if not await _row("enemy/shadow_creature"):return false
	if not expect(_hidden() and book.art.key=="shadow_creature","historic adversary page retains art and no boss prediction"):return false
	return await _fit(false)

func _walk_gate(at: Vector3) -> bool:
	# The real circular hub is navigable; route around the altar on foot if
	# direct chord is obstructed. Inner 8m waypoints cannot hold another seal.
	if world.segment_clear(p.global_position,at,.5):
		return await walk_to(p,at,.20)
	var q:=p.global_position
	var a:=atan2(q.z,q.x)
	var b:=atan2(at.z,at.x)
	var diff:=wrapf(b-a,-PI,PI)
	var n:=maxi(1,ceili(absf(diff)/deg_to_rad(20.)))
	for i in range(n+1):
		var angle:=a+diff*float(i)/n
		var point:=Vector3(cos(angle)*8.,0.,sin(angle)*8.)
		if not world.is_free(point,.5) or not await walk_to(p,point,.28):return false
	return await walk_to(p,at,.20)

func _journal_file() -> bool:
	var json=JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if not json is Dictionary or not json.get("stamps") is Dictionary:return false
	return int(json.get("version",0))==1 and json.size()==2 and json.stamps.get("cat/fat_cat")==7 and json.stamps.get("cat/future")==1 and json.stamps.get("boss/great_one")==9 and json.stamps.get("boss/veiled_oracle")==1 and json.stamps.get("boss/briar_regent")==1 and json.stamps.get("boss/"+String(selected_id))==1 and int(json.stamps.get("boss/"+String(other_new),0))==0

func _journey() -> void:
	if not expect(_isolated(),"real ordinary F5 with isolated archive profile"):return
	root.size=Vector2i(850,480)
	await ticks(3)
	seed_id=2 if OS.get_cmdline_user_args().has("--run-seed=2") else 6
	requested_language="en" if seed_id==2 else "ru"
	selected_id=&"lunar_guardian" if seed_id==2 else &"bengal_huntress"
	other_new=&"bengal_huntress" if seed_id==2 else &"lunar_guardian"
	route_index=1 if seed_id==2 else 0
	zone=&"ruins" if seed_id==2 else &"swamp"
	route=&"whisper" if seed_id==2 else &"hearth"
	game=await arrival(MAIN)
	if game==null:return
	var guide:=get_first_node_in_group("first_run_guide")
	language=root.get_node("Language")
	run_state=root.get_node("RunState")
	world=root.get_node("World")
	roster=load("res://scripts/bosses/boss_roster.gd")
	archive_script=load("res://scripts/bestiary/profile.gd")
	if language.current!=requested_language and not await click(guide._language):return
	if not await click(guide._skip) or not await hunt(game):return
	p=game.player
	p.auto_attack=false
	game.waves.active=false
	game.enemy_spawner.clear()
	if not _new_profile() or not _bind_archive():return
	if not expect(profile.bits("boss/"+String(selected_id))==0 and profile.bits("boss/"+String(other_new))==0,"both newly released bosses truly sealed before encounter"):return
	if not await _open_book():return
	# Exercise existing historical pages, then seal both future encounters.
	var prior_sha:=FileAccess.get_sha256(PATH)
	var cats_rng:RandomNumberGenerator=run_state.rng(run_state.STREAM_CATS_SPAWN)
	var boss_rng:RandomNumberGenerator=run_state.rng(&"boss_roster")
	var cstate:=cats_rng.state
	var bstate:=boss_rng.state
	if not await _legacy_pages():return
	if not await _sealed(selected_id) or not await _sealed(other_new):return
	if not expect(prior_sha==FileAccess.get_sha256(PATH) and cats_rng.state==cstate and boss_rng.state==bstate,"reading/fitting old and sealed pages writes no archive and consumes no RNG"):return
	if not await _close_book():return
	var omens:Node=game.get_node("World/ForkedOmens")
	if not expect(omens.options[route_index].id==route and omens.options[route_index].zone==zone and omens.selection==-1 and omens.last_chosen_omen().is_empty(),"actual offered gate context matches deterministic seed, unchosen gate not recorded"):return
	var at:Vector3=omens.options[route_index].gate
	var origin:Vector3=p.global_position
	if not await _walk_gate(at):
		expect(false,"physical route to genuine first omen gate")
		return
	for i in 100:
		if omens.selection==route_index:break
		await ticks(1)
	var chosen:Dictionary=omens.last_chosen_omen()
	if not expect(p.global_position.distance_to(origin)>1. and p._dash_left<=0. and omens.selection==route_index and chosen.id==route and chosen.zone==zone and omens.route_state in [&"reserved",&"tracking"] and game.pit.energy==0,"stock WASD holds actual gate; accepted context without synthetic reward or override"):return
	var neutral:StringName=roster.select(false)
	var expected:StringName=roster.select(false,chosen.id,chosen.zone)
	if not expect(neutral==&"great_one" and expected==selected_id and expected!=neutral,"same seed actual chosen context differs from neutral while remaining one weighted draw"):return
	game.pit.add_energy(game.pit.target_energy)
	for i in 600:
		if game.flow.state_name()=="BOSS_FIGHT":break
		await ticks(1)
	var boss:Node=game.flow.boss
	if not expect(is_instance_valid(boss) and game.flow.state_name()=="BOSS_FIGHT" and boss.boss_id()==selected_id and game.flow.selected_boss_id()==expected and boss.scene_file_path==roster.definition(expected).scene and game.flow._boss_route==route and game.flow._boss_zone==zone and not game.flow.boss_roster_trial,"ordinary ritual summons actual expected released boss from the accepted route context"):return
	await ticks(3)
	if not expect(profile.bits("boss/"+String(selected_id))==1 and profile.bits("boss/"+String(other_new))==0 and _journal_file(),"real encounter records only actual new boss in unchanged V1 format, preserving old and unknown stamps"):return
	# Actual unexpected context: Bengal still favours FOREST after a SWAMP
	# summon, demonstrating that the label is not an invented last cause.
	if not await _open_book():return
	prior_sha=FileAccess.get_sha256(PATH)
	cstate=cats_rng.state
	bstate=boss_rng.state
	if not await _seen(selected_id):return
	if not expect((zone in roster.definition(selected_id).zones)==(seed_id==2),"actual favoured Lunar / unexpected Bengal case distinguished without claiming causation"):return
	var original:String=language.current
	var alternate: String="ru" if original=="en" else "en"
	language.choose(alternate)
	await ticks(4)
	if not _preferred(selected_id,alternate):return
	language.choose(original)
	await ticks(4)
	if not _preferred(selected_id,original):return
	if not await _sealed(other_new):return
	if not expect(prior_sha==FileAccess.get_sha256(PATH) and cats_rng.state==cstate and boss_rng.state==bstate,"real post-summon affinity fields, locale change and sealed page consume no RNG or writes"):return
	# The actual book public preview mode must not surface a boss affinity
	# despite the known historical profile. Regular pause book above is genuine.
	book.close()
	book.open(profile,false)
	if not await _row("boss/"+String(selected_id)):return
	if not expect(_hidden() and not book._regular,"non-recording preview cannot reveal declared terrain fields"):return
	book.close()
	var old_run:int=run_state.run_number
	await key(KEY_R)
	await ticks(14)
	game=await arrival(MAIN)
	if game==null or not await hunt(game):return
	if not expect(run_state.run_number!=old_run and game.get_node("World/ForkedOmens").last_chosen_omen().is_empty(),"actual R restarts with no chosen route in the new run"):return
	if not _bind_archive():return
	if not expect(_journal_file(),"new run reloads same V1 archive, no new schema or stored causal terrain claim"):return
	if not await _open_book():return
	if not await _seen(selected_id,false) or not await _sealed(other_new):return
	print("checks: %d    failures: 0\nRESULT: ALL PASS (%d)"%[checks,seed_id])
	quit(0)
