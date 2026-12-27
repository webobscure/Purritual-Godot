class_name BengalReleaseJourneyTree
extends "res://tests/normal_ritual_journey.gd"
## 064: ordinary configured F5 without trial/forced boss. Genuine selected
## omen, ordinary timer Normal, real closing E throw, actual boss/fight.
## Only explicit progress checkpoint (152) and accepted Health damage
## fixtures shorten the ritual/HP economy; no positioning or actor changes.
const ID := &"bengal_huntress"
const SCENE := "res://scenes/entities/bosses/bengal_huntress.tscn"
const FOLIO := "boss/bengal_huntress"
const PRIMARY := &"pounce"
const COUNTER := &"counter_pounce"
var boss:Node3D
var journal:Node
var balance:Node
var profile_path:String
var wounds:Array=[]
var defeated:=0
var boss_births:Array=[]

func _walk_gate(goal:Vector2)->bool:
	for i in 1500:
		var diff:=goal-_xy(p.global_position)
		if diff.length()<.22:
			_drive(Vector2.ZERO);await ticks(45);return true
		_drive(_steer(diff)*clampf(diff.length(),.27,1.))
		await ticks(1)
	_drive(Vector2.ZERO)
	return false

func _show_folio()->bool:
	await key(KEY_ESCAPE)
	var menu:Node=game.get_node("PauseMenu")
	if not await click(menu._bestiary):return false
	var book:Control=menu._book
	if not await click(book.tabs[2]):return false
	if not await click(book.rows[3]):return false
	var title:="Бенгальская охотница" if requested_language=="ru" else "The Bengal Huntress"
	var hint:="Покинь метку приземления. Во второй фазе жди повторного прыжка." if requested_language=="ru" else "Leave the landing mark. In phase two, watch for the second pounce."
	if not expect(book.art.key==ID and book.title.tr(book.title.text)==title and book.caution.tr(book.caution.text)==hint \
		and book.stats.text.contains(book.stats.tr("No")) and root.get_visible_rect().encloses(book.panel.get_global_rect()) \
		and book.panel.get_global_rect().encloses(book.caution.get_global_rect()) and book.panel.get_global_rect().encloses(book.art.get_global_rect()),
		"actual discovered localized Bengal folio, original engraving and not-yet-defeated stamp; compact viewport fits"):return false
	await key(KEY_ESCAPE);await key(KEY_ESCAPE)
	return not paused

func _wait_mark(after:int,kind:StringName,limit:=600)->bool:
	for i in limit:
		if boss.current_state_name()=="jump_windup" and boss.jump_commits>after:
			return boss._jump_kind==kind
		await ticks(1)
	print("BENGAL RELEASE no mark ",kind," state ",boss.current_state_name()," commits ",boss.jump_commits," position ",p.global_position," boss ",boss.global_position)
	return false

func _evade(kind:StringName)->bool:
	var land:Vector3=boss._landing
	var r:float=boss._impact_radius
	var pattern:int=boss._mark_pattern
	var count:int=boss.jump_landings
	var hits:int=boss.jump_accepted_hits
	var hp:int=p.health.hp
	var desired:=r+float(balance.player_radius())+.48
	var d:=_xy(p.global_position-land)
	var preferred:=d.normalized() if d.length()>.12 else _xy(p.global_position-boss.global_position).normalized()
	if preferred.length()<.1:preferred=Vector2.RIGHT
	var chosen:=Vector2.ZERO
	for angle in [0.,.65,-.65,1.25,-1.25,1.8,-1.8,PI]:
		var aim:=preferred.rotated(angle)
		var endpoint:=_xyz(_xy(land)+aim*desired)
		if w.is_inside(endpoint,.5) and w.segment_clear(p.global_position,endpoint,.46):
			chosen=aim
			break
	if chosen==Vector2.ZERO:return false
	var end:=_xy(land)+chosen*desired
	var fixed:=true
	var flew:=false
	for i in 170:
		if boss.jump_landings>count:break
		if not boss.current_state_name() in ["jump_windup","jump_air"]:break
		fixed=fixed and boss._landing==land and boss._jump_kind==kind and boss._tell.owns_commit(land,r,pattern)
		flew=flew or boss.current_state_name()=="jump_air"
		var delta:=end-_xy(p.global_position)
		_drive(delta.normalized()*clampf(delta.length(),.25,1.) if delta.length()>.14 else Vector2.ZERO)
		await ticks(1)
	_drive(Vector2.ZERO)
	var distance:=_xy(p.global_position-land).length()
	print("BENGAL RELEASE dodge kind=",kind," distance=",distance," radius=",r," fixed=",fixed," flight=",flew," count=",boss.jump_landings)
	return fixed and flew and boss.jump_landings==count+1 and boss.jump_accepted_hits==hits and p.health.hp==hp and distance>r+float(balance.player_radius())+.12

func _actual_hit()->bool:
	# Leave auto-attack in its original on state; physically close to the
	# recovered real actor, do not manufacture a player damage event.
	var before:int=boss.health.hp
	for i in 100:
		if boss.health.hp<before:
			_drive(Vector2.ZERO);return true
		var d:=_xy(boss.global_position-p.global_position)
		_drive(d.normalized() if d.length()>2.7 else Vector2.ZERO)
		await ticks(1)
	_drive(Vector2.ZERO)
	return boss.health.hp<before

func _damage_fixture(h:Node,amount:int,source:Node)->bool:
	# A declared accepted existing Health path, never a direct HP assignment.
	for i in 100:
		if not h.is_invulnerable():
			return h.apply_damage(amount,source)
		await ticks(1)
	return false

func _disk_bits(wanted:int)->bool:
	await ticks(4)
	var profile:Script=load("res://scripts/bestiary/profile.gd")
	var disk=profile.new(profile_path);disk.load_local()
	return FileAccess.file_exists(profile_path) and disk.bits(FOLIO)==wanted and disk.bits("boss/great_one")==0 \
		and disk.bits("boss/veiled_oracle")==0 and disk.bits("boss/briar_regent")==0 and disk.bits("boss/lunar_guardian")==0 and not disk.milestones().has("FIELD_GODFALL_V1") \
		and not FOLIO in disk.ARCHIVIST_V1

func _journey()->void:
	if not expect(_isolated() and not OS.get_cmdline_user_args().has("--route-trial") and not Array(OS.get_cmdline_user_args()).any(func(a):return a.begins_with("--boss=")),"actual ordinary configured F5, no trial or forced boss"):return
	root.size=Vector2i(850,480);await ticks(3)
	game=await arrival(MAIN)
	if game==null:return
	w=root.get_node("World");p=game.player;run_state=root.get_node("RunState");language=root.get_node("Language");events=root.get_node("Events");balance=root.get_node("Balance")
	seed=run_state.run_seed
	var forest_case:=OS.get_cmdline_user_args().has("--release-case=forest")
	requested_language="en" if forest_case else "ru"
	journal=game.get_node("BestiaryRecorder")
	profile_path="user://bestiary_test_bengal_release_%d.json"%seed
	if not expect(journal.use_test_profile(profile_path) and journal.prepare() and journal.profile.catalog.shelves[2]==["boss/great_one","boss/veiled_oracle","boss/briar_regent",FOLIO,"boss/lunar_guardian"] and journal.profile.bits(FOLIO)==0,"ordinary recorder sees preserved fourth sealed folio, old positions unchanged"):return
	var guide:=get_first_node_in_group("first_run_guide")
	if language.current!=requested_language and not await click(guide._language):return
	events.cat_spawned.connect(_birth)
	events.cat_captured.connect(func(c:Node3D):caught.append(c.get_instance_id()))
	events.cat_thrown.connect(func(c:Node3D):thrown.append(c.get_instance_id()))
	events.cat_sacrificed.connect(func(c:Node3D,_amount:int):accepted.append(c.get_instance_id()))
	events.offering_made.connect(func(r:Dictionary):receipts.append(r.duplicate(true)))
	events.boss_spawned.connect(func(b:Node3D):boss_births.append(b.get_instance_id()))
	events.boss_defeated.connect(func():defeated+=1)
	p.health.wound_accepted.connect(func(a:StringName,k:StringName,r:int):wounds.append([a,k,r]))
	if not await click(guide._skip) or not await hunt(game):return
	game.waves.active=false;game.enemy_spawner.clear()
	var route:=get_first_node_in_group("ordinary_omen_route")
	var index:=0 if forest_case else 1
	var chosen:Dictionary=route.options[index]
	var roster:Script=load("res://scripts/bosses/boss_roster.gd")
	if not expect(run_state.is_ordinary_clearing() and not game.flow.boss_roster_trial and roster.select(false,chosen.id,chosen.zone)==ID and (chosen.zone==&"forest" if forest_case else chosen.zone in [&"graveyard",&"ruins"]),"actual seed %d: Bengal possible on %s / %s (forest affinity %s)"%[seed,chosen.id,chosen.zone,forest_case]):return
	if not expect(await _walk_gate(_xy(chosen.gate)) and route.selection==index and route.last_chosen_omen().id==chosen.id and route.last_chosen_omen().zone==chosen.zone,"physically walked into authentic omen gate and selected real district"):return
	if not expect(await _hunt_normal(),"ordinary timer-born unmarked Normal caught with stock E"):return
	var cat_serial:int=target.serial
	var obj:=target.get_instance_id()
	if not expect(await _return_to_pit() and game.pit.energy==0 and caught==[obj] and target.definition.id==NORMAL,"same real Normal carried physically to pit; no award from route choice or movement"):return
	if not _checkpoint(152):return
	await key(KEY_E)
	for i in 150:
		if not receipts.is_empty():break
		await ticks(1)
	if not expect(receipts.size()==1 and receipts[0].id==cat_serial and receipts[0].species==NORMAL and receipts[0].source==&"manual_throw" \
		and receipts[0].before==152 and receipts[0].after==155 and receipts[0].energy==3 and accepted==[obj] and thrown==[obj] \
		and run_state.ledger.deliveries==1 and journal.profile.bits(FOLIO)==0,"one genuine final hand receipt closes actual pit; prior explicit progress checkpoint never a ledger entry"):return
	for i in 650:
		if game.flow.state_name()=="BOSS_FIGHT":break
		await ticks(1)
	boss=game.flow.boss
	if not expect(is_instance_valid(boss) and boss.scene_file_path==SCENE and boss.boss_id()==ID and game.flow.selected_boss_id()==ID and game.flow._boss_route==chosen.id \
		and game.flow._boss_zone==chosen.zone and not game.flow.boss_roster_trial and boss_births==[boss.get_instance_id()] \
		and get_nodes_in_group("boss").size()==1 and boss.health.hp==balance.BENGAL_HP and game.flow.state_name()=="BOSS_FIGHT","ordinary seeded summon chooses exact Bengal scene, committed real route and full boss health"):return
	await ticks(3)
	var hud:Node=game.get_node("HUD")
	if not expect(journal.profile.bits(FOLIO)==1 and defeated==0 and hud.boss_name.tr(hud.boss_name.text)==("THE BENGAL HUNTRESS" if forest_case else "БЕНГАЛЬСКАЯ ОХОТНИЦА") and hud.boss_bar.value==balance.BENGAL_HP \
		and p.health.hp==p.health.max_hp and p.auto_attack,"actual encounter marks SEEN only, correct localized HUD, stock player"):return
	if not await _show_folio():return
	if not expect(await _wait_mark(0,PRIMARY) and await _evade(PRIMARY),"natural real primary mark and stock walking evasion"):return
	if not expect(await _actual_hit() or boss.health.hp<balance.BENGAL_HP,"actual ordinary auto-attack deals accepted damage to physical boss"):return
	if forest_case:
		var threshold:=int(boss.health.max_hp*.55)
		if not expect(await _damage_fixture(boss.health,boss.health.hp-threshold,p) and boss.phase_index==1,"TEST-ONLY accepted Health damage crosses real phase threshold (not HP assignment)"):return
		var old:int=boss.jump_commits
		if not expect(await _wait_mark(old,PRIMARY) and await _evade(PRIMARY),"released phase-two primary remains independently walkable"):return
		old=boss.jump_commits
		if not expect(await _wait_mark(old,COUNTER) and await _evade(COUNTER),"released phase-two separate counter mark and stock physical evasion"):return
		if not expect(await _damage_fixture(boss.health,boss.health.hp,p),"TEST-ONLY final accepted Health damage ends real ordinary boss fight"):return
		await ticks(4)
		var snap=game.flow.terminal_snapshot()
		if not expect(game.flow.state_name()=="VICTORY" and defeated==1 and boss.health.hp==0 and snap.outcome==&"VICTORY" and snap.boss_id==ID and snap.district_id==chosen.zone and snap.offerings==1 and snap.manual_deliveries==1 \
			and await _disk_bits(9),"actual victory accepted once; Bengal alone persists as SEEN+DEFEATED, frozen V1 Godfall unaffected"):return
	else:
		if not expect(await _damage_fixture(p.health,p.health.hp-1,null) and p.health.hp==1,"TEST-ONLY accepted wound leaves player at one HP; no HP assignment or bypass"):return
		for i in 100:
			if not p.health.is_invulnerable():break
			await ticks(1)
		var old:int=boss.jump_commits
		if boss.current_state_name()=="jump_windup":old-=1
		if not expect(await _wait_mark(old,PRIMARY),"real primary mark targets the wounded player"):return
		_drive(Vector2.ZERO)
		for i in 160:
			if game.flow.state_name()=="DEFEAT":break
			await ticks(1)
		var snap=game.flow.terminal_snapshot()
		if not expect(game.flow.state_name()=="DEFEAT" and p.health.hp==0 and boss.health.hp>0 and defeated==0 and not wounds.is_empty() and wounds[-1]==[ID,PRIMARY,run_state.run_number] \
			and snap.outcome==&"DEFEAT" and snap.boss_id==ID and snap.last_attacker==ID and snap.last_wound==PRIMARY and snap.district_id==chosen.zone and snap.offerings==1 \
			and await _disk_bits(1),"actual final boss pounce defeats player; Bengal persists SEEN only, localized recap identity, V1 unaffected"):return
	print("BENGAL RELEASE seed=",seed," route=",chosen.id," zone=",chosen.zone," locale=",requested_language," outcome=",game.flow.state_name()," earned=",journal.profile.bits(FOLIO))
	print("checks: %d    failures: 0\nRESULT: ALL PASS (%d)"%[checks,seed]);quit(0)
