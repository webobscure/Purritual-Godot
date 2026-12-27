class_name StagedEnemyJourneyTree
extends "res://tests/newcomer_journey.gd"
## Integrated 031–034 regression. Actual configured F5, production EnemySpawner,
## four simultaneous natural AI windups, real pause input, damage and same-seed replay.
## Explicit scene-local test fixture selects safe ground, initial actor placements,
## stage definitions, zero initial cooldown and Sentinel's initial bearing. It
## freezes normal wave ticks at an eligible run time (but not the director's ticket
## admission), so the genuine summon competes with the normal target/budget. The
## direct Health probes isolate guard/echo accounting; separate per-kind journeys
## exercise each weapon. No actual player profile or production scene is edited.
## After replay: real physical-only wall ray, then actual keyboard dodge.
var main:Node
var p:CharacterBody3D
var world:Node
var reg:Script
var waves:Node
var root_snare:Node
var roots:Node3D
var lamp:Node3D
var bell:Node3D
var sentinel:Node3D
var marsh:Node
var events_deaths:Array=[]
var received:Array=[]
var site:Vector3
var axis:Vector3
var side:Vector3
func _setup_position() -> bool:
	for radius:float in [8.8,9.5,10.5,11.0,12.0,14.0,15.0,18.0,20.0]:
		for i in 64:
			var dir:=Vector3(cos(i*TAU/64.0),0,sin(i*TAU/64.0))
			var lateral:=Vector3(-dir.z,0,dir.x)
			var at:=dir*radius
			# outward lantern has the real 2.65m refuge, other actors stand on clear
			# lane and player has an unobstructed diagonal for actual walking.
			if not world.is_free(at,.85) or not world.is_free(at+dir*3.1,2.9):continue
			if not world.is_free(at+lateral*3.6,.8) or not world.is_free(at-lateral*3.7,.8) or not world.is_free(at-lateral*6.1,.85):continue
			if not world.is_free(at-dir*2.15,.85) or not world.is_free(at-lateral*2.0-dir*2.0,.6):continue
			if not world.segment_clear(at,at+dir*3.1,.4) or not world.segment_clear(at,at+lateral*3.6,.4) or not world.segment_clear(at,at-lateral*3.7,.4):continue
			site=at;axis=dir;side=lateral
			return true
	return false
func _spawn(id:StringName,at:Vector3)->Node3D:
	var e:Node3D=main.enemy_spawner.spawn(reg.get_enemy(id),at)
	e._cooldown=0.0
	return e
func _snapshot()->Array:
	var m:Array=marsh.snapshot()
	return [roots._timer,root_snare.charge,root_snare.center,lamp._timer,m[0].phase,m[0].remaining,bell._timer,waves.bell_pending_count(),sentinel._timer,p.health.hp]
func _journey()->void:
	if not expect(_isolated(),"mixed real F5 in disposable profile"):return
	root.size=Vector2i(850,480)
	await ticks(3)
	main=await arrival(MAIN)
	if main==null:return
	var guide:=get_first_node_in_group("first_run_guide")
	var lng:=root.get_node("Language")
	var locale:=OS.get_environment("PURRITUAL_JOURNEY_LANGUAGE")
	if not expect(locale in ["en","ru"],"explicit disposable locale"):return
	print("Staged enemy mixed lifecycle F5 ",locale," at ",root.size)
	if lng.current!=locale:
		if not await click(guide._language):return
	if not await click(guide._skip):return
	if not await hunt(main):return
	world=root.get_node("World")
	reg=load("res://scripts/enemy/enemy_registry.gd")
	waves=main.waves
	p=main.player
	waves.active=false
	main.enemy_spawner.clear()
	main.spawner.set_enabled(false)
	for c:Node in get_nodes_in_group("cats"):c.queue_free()
	p.auto_attack=false
	if not expect(_setup_position(),"found actual safe cross-feature fixture with real annulus and lines"):return
	p.global_position=site
	p.velocity=Vector3.ZERO
	await ticks(65)
	if not expect(p.health.hp==p.health.max_hp,"actual player ready at fixture on full health"):return
	# All four enter the stock EnemySpawner; only their initial random cooldown
	# is zeroed for simultaneous natural AI windups.
	roots=_spawn(&"forest_rootsnarer",site+side*3.6)
	lamp=_spawn(&"marsh_lantern",site+axis*3.1)
	bell=_spawn(&"graveyard_bellringer",site-side*3.7)
	sentinel=_spawn(&"ruins_sentinel",site-axis*2.15)
	# Fixture chooses an initial bearing, not a windup or hit result.
	sentinel.model_root.rotation.y=atan2(-axis.x,-axis.z)
	if not expect(is_instance_valid(roots) and is_instance_valid(lamp) and is_instance_valid(bell) and is_instance_valid(sentinel),"all four released native actors enter mixed scene through explicit fixture"):return
	root_snare=roots.get_node("RootSnare")
	waves.run_time=330.0
	waves._budget=2.0
	waves.active=true
	waves.set_physics_process(false)
	var ev:=root.get_node("Events")
	ev.enemy_died.connect(func(e:Node,xp:int):events_deaths.append([e.serial,xp]))
	p.health.wound_accepted.connect(func(id:StringName,kind:StringName,run:int):received.append([id,kind,run]))
	for i in 240:
		marsh=get_first_node_in_group("marsh_islands")
		if is_instance_valid(marsh) and marsh.count()>0 and root_snare.armed and bell.windup_kind()==&"bell_summon" and sentinel.windup_kind()==&"melee":break
		await ticks(1)
	if not expect(is_instance_valid(marsh) and marsh.count()>0 and root_snare.armed and bell.windup_kind()==&"bell_summon" and sentinel.windup_kind()==&"melee","simultaneous real CHASE → WINDUP for all four"):return
	if not expect(root_snare.warning.is_visible_in_tree() and root_snare.warning.global_position.distance_to(root_snare.center+Vector3.UP*.13)<.002,"root fixed mark and actual world mesh ready"):return
	var m:Dictionary=marsh.snapshot()[0]
	if not expect(m.phase==&"warning" and m.view.get_node("Warning").visible and not m.view.get_node("LiveHatching").visible and waves.bell_pending_count()==1 and bell.find_child("CallGlyphs",true,false).visible,"actual marsh warning, bell invocation ticket and glyph coexist"):return
	await key(KEY_ESCAPE)
	if not expect(paused and main.get_node("PauseMenu").is_open(),"normal pause opens over all four actual warnings"):return
	var snap:=_snapshot()
	await ticks(90)
	if not expect(_snapshot()==snap,"no root/lantern/guard clocks, bell ticket or HP change while paused"):return
	await key(KEY_ESCAPE)
	if not expect(not paused,"ordinary resume returns to same encounter"):return
	# No attack fixture changes during release. Player consciously stays in mark;
	# accepted damage comes from real root (or legally competing sentinel), never
	# a fake amount. Lantern becomes active under its own marked patch.
	for i in 150:
		if root_snare.release_count>0 and marsh.released>0 and bell.bell_summons>0:break
		await ticks(1)
	if not expect(root_snare.release_count>0 and marsh.released>0 and bell.bell_summons==1,"all three distinct warned releases execute on normal clocks"):return
	var echo:Node=bell.bell_summon.live_echo()
	if not expect(is_instance_valid(echo) and echo.xp_value_override==0 and main.enemy_spawner.alive_count()==5 and waves.bell_pending_count()==0 and waves.bell_admitted==1 and waves._budget==1.0,"one actual echo occupies normal slot and spends exactly one budget"):return
	if not expect(received.size()>=1 and p.health.hp<p.health.max_hp,"real enemy-to-player Health damage during encounter"):return
	print("MIXED accepted wounds ",received," and player HP ",p.health.hp)
	var before_xp:int=root.get_node("RunState").experience.total_xp
	echo.health.apply_damage(100,p)
	if not expect(echo.is_dead() and events_deaths.size()==1 and events_deaths[0][1]==0 and root.get_node("RunState").experience.total_xp==before_xp,"killing actual summon neither adds XP nor bypasses one normal death"):return
	# Prove unrelated Health modifiers do not leak into other instances.
	var incoming:Vector3=-sentinel.model_root.global_transform.basis.z
	var front:Vector3=sentinel.global_position+incoming*1.25
	var back:Vector3=sentinel.global_position-incoming*1.25
	if not expect(sentinel.health.apply_damage_amount(12,p,front)==5 and sentinel.health.apply_damage_amount(12,p,back)==12 and lamp.health.apply_damage_amount(12,p,front)==12 and roots.health.apply_damage_amount(12,p,front)==12,"same Health amount front/rear sentinel 5/12, lantern/root full 12"):return
	# Terminal event while island is truly damaging must synchronously hide
	# its world nodes and clear all pending attack states before next tick.
	if not expect(marsh.count()>0 and marsh.snapshot()[0].phase==&"active","active real island present before terminal transition"):return
	# Explicit terminal fixture; remove only prior accepted-wound i-frames.
	p.health._invuln_left=0.0
	p.health.apply_damage(1000)
	if not expect(main.flow.state_name()=="DEFEAT" and not root_snare.armed and not root_snare.warning.visible and not root_snare.impact.visible and marsh.count()==0 and waves.bell_pending_count()==0 and not waves.active,"terminal defeat cancels all scene-owned marks, slots and hazards immediately"):return
	await ticks(35)
	if not expect(get_nodes_in_group("marsh_island").is_empty() and not p.health.is_alive(),"no lingering damage nodes after terminal cleanup"):return
	var old_run:int=root.get_node("RunState").run_number
	var seed:int=root.get_node("RunState").run_seed
	# Actual replay action used by the terminal panel, not reset of component fields.
	if not expect(root.get_node("RunState").replay_clearing(seed),"same clearing replay accepted by normal run command"):return
	await ticks(10)
	var fresh:=await arrival(MAIN)
	if fresh==null:return
	if not await hunt(fresh):return
	if not expect(root.get_node("RunState").run_number!=old_run and root.get_node("RunState").run_seed==seed and fresh.player.health.hp==fresh.player.health.max_hp and fresh.waves.bell_pending_count()==0 and not is_instance_valid(marsh) and not is_instance_valid(root_snare) and not is_instance_valid(bell),"same seed fresh scene has no prior owner, island, marked roots or ticket"):return
	# Separate independent physical-wall and true movement-dodge cases on
	# the replayed world. Actor state is never set to WINDUP by test.
	main=fresh
	waves=main.waves
	p=main.player
	waves.active=false
	main.enemy_spawner.clear()
	main.spawner.set_enabled(false)
	for c:Node in get_nodes_in_group("cats"): c.queue_free()
	p.auto_attack=false
	if not expect(_setup_position(),"replayed actual geometry supports isolated trap tests"):return
	p.global_position=site
	p.velocity=Vector3.ZERO
	await ticks(55)
	roots=_spawn(&"forest_rootsnarer",site+side*3.6)
	root_snare=roots.get_node("RootSnare")
	for i in 200:
		if root_snare.armed:break
		await ticks(1)
	if not expect(root_snare.armed and root_snare.warning.visible,"new trap commits an actual marker in replay"):return
	# Physical-only blocker: not registered in procedural footprint index.
	# Proves root uses the engine's collision ray at release, not only layout.
	var cover:=StaticBody3D.new()
	cover.collision_layer=1
	cover.collision_mask=0
	var collider:=CollisionShape3D.new()
	var solid:=BoxShape3D.new()
	solid.size=Vector3(.25,1.4,1.7)
	collider.shape=solid
	cover.add_child(collider)
	main.add_child(cover)
	cover.global_position=(roots.global_position+root_snare.center)*.5+Vector3.UP*.7
	cover.rotation.y=atan2(-axis.x,-axis.z)
	var sampled_hp:int=p.health.hp
	for i in 130:
		if root_snare.release_count>0:break
		await ticks(1)
	if not expect(roots.last_strike=="blocked_wall" and root_snare.release_count==1 and p.health.hp==sampled_hp and not root_snare.warning.visible,"new physical-only solid between actor/marker prevents release damage"):return
	cover.queue_free()
	await ticks(3)
	main.enemy_spawner.clear()
	await ticks(3)
	roots=_spawn(&"forest_rootsnarer",p.global_position+side*3.6)
	root_snare=roots.get_node("RootSnare")
	for i in 200:
		if root_snare.armed:break
		await ticks(1)
	if not expect(root_snare.armed,"second actual root warning for step-out test"):return
	var mark:Vector3=root_snare.center
	movement(-side)
	for i in 70:
		if p.global_position.distance_to(mark)>1.85:break
		await ticks(1)
	_stop_moving()
	for i in 120:
		if root_snare.release_count>0:break
		await ticks(1)
	if not expect(p.global_position.distance_to(mark)>1.55 and root_snare.release_count==1 and roots.last_strike=="out_of_reach" and p.health.hp==sampled_hp,"physical keyboard step beyond fixed 1.55 metre disk safely dodges actual release"):return
	print("checks: %d    failures: 0\nRESULT: ALL PASS"%checks)
	quit()
