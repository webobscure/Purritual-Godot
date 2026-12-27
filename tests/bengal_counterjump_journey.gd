class_name BengalCounterjumpJourneyTree
extends "res://tests/bengal_jump_journey.gd"
## Explicit released-boss trial F5 entry, real Health threshold/landing, accepted and
## rejected contacts. 062 helpers measure actual fixed geometry and physical
## input; fixture positions occur ONLY before a new primary commitment.
const COUNTER := &"counter_pounce"
var phase_changes:Array=[]
var first_colour:Color
var lane_z:=INF

func _lane() -> float:
	# A wide generated lane for BOTH landings and an actual walk beyond each.
	# The real query and World agree before any tell appears.
	for z:float in [-8.,-10.,8.,10.,-12.,12.,-14.,14.]:
		if world.segment_clear(Vector3(-5.,0,z),Vector3(8.,0,z),2.42) and boss._ground_clear(Vector3(0,0,z),2.30) and boss._ground_clear(Vector3(3.7,0,z),2.05):return z
	return INF

func _snapshot() -> Array:
	return [boss._jump_from,boss._landing,boss._windup_total,boss._flight_total,boss._peak,boss._recovery_total,boss._impact_radius,boss._jump_kind,boss._mark_pattern,boss._counter_owed,boss._tell.global_position,boss._tell._aura]

func _primary() -> bool:
	return boss._jump_kind==KIND and boss._mark_pattern==boss._tell.Pattern.PRIMARY and is_equal_approx(boss._windup_total,.96) and is_equal_approx(boss._flight_total,.52) and is_equal_approx(boss._recovery_total,1.15) and is_equal_approx(boss._peak,1.55) and is_equal_approx(boss._impact_radius,2.30) and boss._tell._primary_draw.is_visible_in_tree() and not boss._tell._counter_draw.is_visible_in_tree() and boss._tell._aura==first_colour

func _counter() -> bool:
	return boss._jump_kind==COUNTER and boss._mark_pattern==boss._tell.Pattern.COUNTER and is_equal_approx(boss._windup_total,1.10) and is_equal_approx(boss._flight_total,.60) and is_equal_approx(boss._recovery_total,1.45) and is_equal_approx(boss._peak,2.0) and is_equal_approx(boss._impact_radius,2.05) and boss._tell._counter_draw.is_visible_in_tree() and not boss._tell._primary_draw.is_visible_in_tree() and boss._tell._aura!=first_colour and not boss._counter_owed

func _counter_geometry() -> bool:
	var mark:MeshInstance3D=boss._tell.get_node("CounterChevrons")
	var cam:=root.get_camera_3d()
	var low:=Vector2(INF,INF);var high:=-low
	var radius:=0.0;var safe:=true
	var mesh:Mesh=mark.mesh
	for s in mesh.get_surface_count():
		var mat:=mesh.surface_get_material(s) as StandardMaterial3D
		safe=safe and mat!=null and not mat.no_depth_test and mat.albedo_color.a>.12
		var arr:=mesh.surface_get_arrays(s)
		for v:Vector3 in arr[Mesh.ARRAY_VERTEX]:
			var at:=mark.global_transform*v
			var r:=Vector2(at.x-boss._landing.x,at.z-boss._landing.z).length()
			radius=maxf(radius,r)
			safe=safe and r<=boss._impact_radius+.002 and absf(at.y-boss._tell.LIFT)<.04 and not cam.is_position_behind(at)
			var screen:=root.get_final_transform()*cam.unproject_position(at)
			low=low.min(screen);high=high.max(screen)
	var bounds:=Rect2(low,high-low)
	var viewport:=root.get_final_transform()*root.get_visible_rect()
	var rim:Color=mesh.surface_get_material(1).albedo_color
	# Disc + rim + six V chevrons + hex centre, not just a recoloured four-claw mark.
	print("COUNTER GEOMETRY radius=",radius," px=",bounds.size," surfaces=",mesh.get_surface_count()," rim=",rim)
	return mark.is_visible_in_tree() and mesh.get_surface_count()==9 and boss._tell._primary_draw.mesh.get_surface_count()==6 and rim.b>rim.r and rim.g>rim.r and safe and viewport.encloses(bounds) and bounds.size.x>40.0 and bounds.size.y>20.0 and is_equal_approx(radius,boss._impact_radius) and boss._tell.owns_commit(boss._landing,boss._impact_radius,boss._mark_pattern)

func _pair_fixture() -> bool:
	await _fixture(Vector3(-5,0,lane_z),Vector3(0,0,lane_z))
	var prior:int=boss.jump_commits
	_start_fixture()
	return await _wait_commit(prior)

## Real stationary reaction interval, actual walk only, then brake outside the
## shown boundary and remain within follow-up range. No dash, movement upgrade,
## teleport, forced target, or Health mutation during the marked opportunity.
func _dodge_marked(react_ticks:int,dir:Vector3,stop_at:=3.30) -> bool:
	var landing:Vector3=boss._landing
	var before_hp:int=p.health.hp;var before_land:int=boss.jump_landings
	var attempts:int=boss.jump_attempts
	var commit:=_snapshot()
	_reset_samples()
	for i in 200:
		if boss.jump_landings>before_land:
			_stop_drive()
			print("DODGE ",commit[7]," react=",react_ticks," distance=",_distance(landing)," max_speed=",max_speed," air=",airborne_ticks," arc_error=",trajectory_error)
			return fixed and hp_while_air and _snapshot()==commit and _distance(landing)>boss._impact_radius+balance.player_radius()+.15 and p.health.hp==before_hp and boss.jump_attempts==attempts and trajectory_error<.025 and max_speed>p.move_speed()*.9 and max_speed<=p.move_speed()+.06 and not p.is_carrying() and not boss._tell.visible
		if not boss.current_state_name() in ["jump_windup","jump_air"]:break
		_drive(dir if i>=react_ticks and _distance(landing)<stop_at else Vector3.ZERO)
		_sample(landing,before_hp)
		max_speed=maxf(max_speed,Vector2(p.velocity.x,p.velocity.z).length())
		await ticks(1)
	_stop_drive();return false

## Observe EVERY game tick of the old grounded recovery. New commit must be a
## separately displayed fresh target, not a phase-driven shortened old tell.
func _wait_counter(first:int,first_landing:Vector3) -> bool:
	var hidden:=true;var t:=0
	while boss.current_state_name()=="recovery" and t<200:
		hidden=hidden and not boss._tell.visible and not boss._tell._primary_draw.visible and not boss._tell._counter_draw.visible and boss.jump_commits==first and boss._landing==first_landing
		await ticks(1);t+=1
	print("RECOVERY BEFORE COUNTER ticks=",t," hidden=",hidden," target=",boss._landing," player=",p.global_position)
	return hidden and t>=68 and t<=125 and boss.current_state_name()=="jump_windup" and boss.jump_commits==first+1 and _counter() and is_equal_approx(boss._left,1.10) and boss._landing.distance_to(Vector3(p.global_position.x,0,p.global_position.z))<.035

func _no_extra(first:int,before_hp:int,attempts:int,hits:int) -> bool:
	return await _recovery_clear() and boss.current_state_name()=="idle" and boss.jump_commits==first and boss.jump_attempts==attempts and boss.jump_accepted_hits==hits and p.health.hp==before_hp and not boss._counter_owed and not boss._tell.visible

func _journey() -> void:
	if not expect(_isolated() and OS.get_cmdline_user_args().has("--route-trial") and OS.get_cmdline_user_args().has("--boss=bengal_huntress"),"real F5 explicit Bengal phase trial, disposable profile"):return
	root.size=Vector2i(850,480);await ticks(4)
	main=await arrival(MAIN)
	if main==null:return
	run_state=root.get_node("RunState");events=root.get_node("Events");language=root.get_node("Language");world=root.get_node("World");balance=root.get_node("Balance");hit_stop=root.get_node("HitStop")
	registry=load("res://scripts/cat/cat_registry.gd");seed=run_state.run_seed;requested_language="en" if seed==42 else "ru"
	await ticks(4)
	var guide:=get_first_node_in_group("first_run_guide")
	if guide.is_open():
		if language.current!=requested_language and not await click(guide._language):return
		if not await click(guide._skip):return
	elif language.current!=requested_language:language.choose(requested_language)
	if not await hunt(main):return
	await _bind()
	var roster:Script=load("res://scripts/bosses/boss_roster.gd")
	var staged:Script=load("res://scripts/bosses/staged_bosses.gd")
	if not expect(roster.definition(ID).scene==SCENE and roster.eligible(false).size()==5 and staged.definition(ID).is_empty() and not run_state.is_ordinary_clearing(),"released Bengal present, explicit phase trial remains nonordinary"):return
	if not expect(await _spawn_boss() and boss.health.hp==balance.BENGAL_HP and boss.phase_index==0 and is_equal_approx(p.move_speed(),balance.player_speed()) and not p.is_carrying(),"actual summoning reaches same original Bengal actor and base unladen stats"):return
	boss.phase_changed.connect(func(i:int,n:String):phase_changes.append([i,n]))
	first_colour=balance.BENGAL_PHASES[0].aura;lane_z=_lane()
	if not expect(is_finite(lane_z),"real generated arena clear two-mark walking lane"):return
	# Threshold while a pre-phase primary is already marked; genuine Health gate.
	if not expect(await _pair_fixture() and _primary() and not boss._counter_owed and _tell_geometry(),"phase-I primary retains actual 062 amber mark and timings"):return
	var previous:int=boss.jump_commits;var before_hp:int=p.health.hp;var first_landing:Vector3=boss._landing
	boss.health.grant_invulnerability(17.0)
	var threshold:int=boss.health.hp-floori(boss.health.max_hp*.55)
	if not expect(not boss.health.apply_damage(threshold,p) and boss.phase_index==0 and phase_changes.is_empty(),"rejected boss Health damage cannot advance phase"):return
	await ticks(3)
	var plan:=_snapshot();var left:float=boss._left;var mark:Color=boss._tell._inks[1].albedo_color
	if not expect(boss.health.apply_damage(threshold,p) and boss.health.hp==floori(boss.health.max_hp*.55) and boss.phase_index==1 and phase_changes==[[1,"THE SECOND POUNCE"]] and _snapshot()==plan and boss._left==left and boss._tell._inks[1].albedo_color==mark and not boss._counter_owed,"accepted real threshold changes phase only, active primary sample/clock/mark/chain unchanged"):return
	var hud:Node=main.get_node("HUD")
	if not expect(hud.boss_name.tr(hud.boss_name.text)==("ВТОРОЙ ПРЫЖОК" if requested_language=="ru" else "THE SECOND POUNCE"),"actual localized phase plate follows genuine Health"):return
	if not expect(await _dodge_marked(18,Vector3.RIGHT) and await _no_extra(previous,before_hp,0,0),"pre-threshold primary finishes normally after reaction, no surprise chain"):return
	# Newly committed phase-II pair, exact same primary then distinct new mark.
	if not expect(await _pair_fixture() and _primary() and boss._counter_owed,"new phase-II primary still original .96s/.52s/2.30m, owes at most one next attack"):return
	previous=boss.jump_commits;before_hp=p.health.hp;first_landing=boss._landing
	if not expect(await _dodge_marked(20,Vector3.RIGHT),"base input clears primary after .33s reaction, remains close enough for optional follow-up"):return
	if not expect(await _wait_counter(previous,first_landing) and boss._landing.distance_to(first_landing)>3.0 and _counter_geometry(),"full original recovery hidden, new cold chevron mark fixes new actual point"):return
	var access:=root.get_node("Accessibility");access.choose_reduced(true)
	if not expect(_counter_geometry(),"reduced effects still show exact bright boundary and six independent chevrons"):return
	plan=_snapshot();await key(KEY_ESCAPE);left=boss._left;var at:Vector3=boss.global_position
	await ticks(50)
	if not expect(paused and boss.current_state_name()=="jump_windup" and boss._left==left and boss.global_position==at and _snapshot()==plan and p.health.hp==before_hp,"Escape freezes second tell, pattern, trajectory and no wound"):return
	await key(KEY_ESCAPE)
	if not expect(await _dodge_marked(20,Vector3.RIGHT) and await _no_extra(previous+1,before_hp,0,0),"base walking after .33s reaction evades independent counter at stock speed, no third landing or damage"):return
	access.choose_reduced(false)
	# A player who keeps walking outside the follow-up range breaks the pair.
	if not expect(await _pair_fixture() and _primary() and boss._counter_owed,"outrange fixture starts genuine phase-II primary"):return
	previous=boss.jump_commits;first_landing=boss._landing;before_hp=p.health.hp
	if not expect(await _dodge_marked(0,Vector3.RIGHT,7.0) and _distance(first_landing)>balance.BENGAL_MAX_JUMP and await _no_extra(previous,before_hp,0,0),"continuing stock walk beyond six metres breaks pending counter, no delayed re-aim or mark"):return
	# Two separately accepted real contacts, both original/secondary wound IDs;
	# stay still, actual first knockback may move p before second fresh target.
	if not expect(await _pair_fixture() and _primary(),"stationary overlapping primary fixture pre-commit only"):return
	previous=boss.jump_commits;first_landing=boss._landing;before_hp=p.health.hp
	var before_land:int=boss.jump_landings;var attempts:int=boss.jump_attempts;var hits:int=boss.jump_accepted_hits
	_reset_samples()
	if not expect(await _await_land(before_land,first_landing,before_hp) and p.health.hp==before_hp-1 and boss.jump_attempts==attempts+1 and boss.jump_accepted_hits==hits+1 and wounds[-1]==[ID,KIND,run_state.run_number] and hp_while_air,"primary accepts one real Health contact only on touchdown"):return
	if not expect(await _wait_counter(previous,first_landing),"first hit's full recovery and knockback precede the fresh second plan"):return
	var second_landing:Vector3=boss._landing;before_land=boss.jump_landings;before_hp=p.health.hp
	if not expect(await _await_air(),"actual counter lifts from its own warning after full interval"):return
	await ticks(8);plan=_snapshot();await key(KEY_ESCAPE);var elapsed:float=boss._jump_elapsed;at=boss.global_position
	await ticks(45)
	if not expect(paused and boss.current_state_name()=="jump_air" and boss._jump_elapsed==elapsed and boss.global_position==at and _snapshot()==plan and p.health.hp==before_hp,"Escape freezes secondary airborne path, mark and Health"):return
	await key(KEY_ESCAPE);_reset_samples()
	if not expect(await _await_land(before_land,second_landing,before_hp) and p.health.hp==before_hp-1 and boss.jump_attempts==attempts+2 and boss.jump_accepted_hits==hits+2 and wounds[-1]==[ID,COUNTER,run_state.run_number] and main.flow._last_wound==COUNTER and hp_while_air and fixed and boss.global_position.distance_to(second_landing)<.018,"counter accepts exactly one distinct wound on its own physical landing"):return
	if not expect(await _no_extra(previous+1,before_hp-1,attempts+2,hits+2),"counter recovery never delivers another wound even after Health i-frames end"):return
	# Both real overlapping attempts are refused by Health once. No fabricated
	# damage, no third attack, no residual during recovery after expiry.
	if not expect(await _pair_fixture() and _primary() and await _await_air(),"primary rejection fixture has actual first lift"):return
	previous=boss.jump_commits;first_landing=boss._landing;before_hp=p.health.hp;before_land=boss.jump_landings;attempts=boss.jump_attempts;hits=boss.jump_accepted_hits
	p.health.grant_invulnerability(900.0);_reset_samples()
	if not expect(await _await_land(before_land,first_landing,before_hp) and _distance(first_landing)<=boss._impact_radius+balance.player_radius() and p.health.hp==before_hp and boss.jump_attempts==attempts+1 and boss.jump_accepted_hits==hits,"primary overlapping touchdown rejected by real Health once"):return
	if not expect(await _wait_counter(previous,first_landing) and await _await_air(),"counter still an independent marked plan after rejected primary"):return
	second_landing=boss._landing;before_land=boss.jump_landings;p.health.grant_invulnerability(900.0);_reset_samples()
	if not expect(await _await_land(before_land,second_landing,before_hp) and _distance(second_landing)<=boss._impact_radius+balance.player_radius() and p.health.hp==before_hp and boss.jump_attempts==attempts+2 and boss.jump_accepted_hits==hits and await _no_extra(previous+1,before_hp,attempts+2,hits) and not p.health.is_invulnerable(),"secondary overlapping rejection is single, never becomes damage when i-frames expire"):return
	# Cancel a genuinely committed secondary by a newly introduced real solid
	# (before lift), after a primary whose actual dodge placed the next mark apart.
	if not expect(await _pair_fixture() and _primary(),"counter physical cancellation scenario first primary"):return
	previous=boss.jump_commits;first_landing=boss._landing;before_hp=p.health.hp;hits=boss.jump_accepted_hits
	if not expect(await _dodge_marked(18,Vector3.RIGHT) and await _wait_counter(previous,first_landing),"clear independent secondary committed before blocker appears"):return
	var cancelled:int=boss.jump_cancellations;before_land=boss.jump_landings;second_landing=boss._landing
	var wall:=_wall(second_landing)
	for i in 160:
		if boss.jump_cancellations>cancelled:break
		await ticks(1)
	if not expect(boss.jump_cancellations==cancelled+1 and boss.jump_landings==before_land and boss.jump_accepted_hits==hits and p.health.hp==before_hp and boss._landing==second_landing and not boss._tell.visible and not boss._counter_owed and boss.current_state_name()=="idle","new solid invalidates actual counter before lift, no retarget, hit or third chain"):return
	wall.queue_free();await ticks(4)
	# Final real secondary lethal Health wound reaches frozen terminal recap.
	# Establish one HP only after a primary dodge (before the independent mark)
	# using real health in the already-paused test preparation instead of a
	# fabricated terminal event. Primary is avoided by live input as before.
	await _fixture(Vector3(-5,0,lane_z),Vector3(0,0,lane_z))
	if p.health.is_invulnerable():await ticks(75)
	if not expect(p.health.apply_damage(p.health.hp-1),"real setup Health accepted, one HP before pair"):return
	await ticks(75);hit_stop.reset();p._knockback=Vector3.ZERO
	p.global_position=Vector3(0,0,lane_z);p.velocity=Vector3.ZERO
	previous=boss.jump_commits;_start_fixture()
	if not expect(await _wait_commit(previous) and _primary(),"real last primary with one remaining HP"):return
	previous=boss.jump_commits;first_landing=boss._landing
	if not expect(await _dodge_marked(18,Vector3.RIGHT) and await _wait_counter(previous,first_landing),"actual primary avoided; final genuine independent counter begins"):return
	second_landing=boss._landing;before_land=boss.jump_landings;_reset_samples()
	if not expect(await _await_land(before_land,second_landing,1) and main.flow.state_name()=="DEFEAT" and not boss._fight_active and not boss._tell.visible and not boss._counter_owed and wounds[-1]==[ID,COUNTER,run_state.run_number],"real lethal counter closes fight without lingering cue or another commitment"):return
	var snapshot:RefCounted=main.flow.terminal_snapshot();var recap:Node=main.get_node("RunRecap")
	if not expect(snapshot.boss_id==ID and snapshot.last_attacker==ID and snapshot.last_wound==COUNTER and snapshot.outcome==&"DEFEAT","terminal snapshot stores the correct accepted counterwound and stable ID"):return
	if not await click(recap._open):return
	var display:="Бенгальская охотница" if requested_language=="ru" else "The Bengal Huntress"
	var move_name:="Приземление повторного прыжка" if requested_language=="ru" else "Counterpounce landing"
	if not expect(recap._values[5].text==display+"\n"+move_name,"actual localized terminal recap names the distinct second strike"):return
	var old_id:int=boss.get_instance_id();await key(KEY_R);await ticks(100);main=await arrival(MAIN)
	if main==null or not await hunt(main):return
	await _bind()
	if not expect(not is_instance_id_valid(old_id) and main.flow.boss==null and p.health.hp==p.health.max_hp,"actual restart clears phase-II actor, pending plan, wound and cue"):return
	# Reload specifically in phase II's SECOND physical flight, not merely
	# after a terminal wound. Only the original scene reset may clear this.
	if not expect(await _spawn_boss() and boss.phase_index==0 and boss.health.apply_damage(boss.health.hp-floori(boss.health.max_hp*.55),p),"fresh actual trial crosses phase by real Health after R"):return
	lane_z=_lane()
	if not expect(is_finite(lane_z) and await _pair_fixture() and _primary(),"fresh phase-II primary commits on real clear lane"):return
	previous=boss.jump_commits;first_landing=boss._landing
	if not expect(await _dodge_marked(18,Vector3.RIGHT) and await _wait_counter(previous,first_landing) and await _await_air(),"fresh secondary truly airborne before R"):return
	old_id=boss.get_instance_id();await key(KEY_R);await ticks(100);main=await arrival(MAIN)
	if main==null or not await hunt(main):return
	await _bind()
	if not expect(not is_instance_id_valid(old_id) and main.flow.boss==null and p.health.hp==p.health.max_hp and run_state.ledger.offerings==0,"ordinary R during second flight frees old actor and no stale delayed hit"):return
	print("checks: %d    failures: 0\nRESULT: ALL PASS (%d)"%[checks,seed]);quit()
