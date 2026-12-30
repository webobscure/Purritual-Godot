class_name BengalJumpJourneyTree
extends "res://tests/newcomer_journey.gd"
## Real F5, explicit released-boss trial launch and existing summon/flow.
## Focused fixture quiets waves and uses the existing debug-energy boundary
## to reach this encounter. All dodge distances after each committed marker
## are actual player movement input, including a real Fat-cat E capture.
## Position fixtures establish later obstacle and arena-edge scenarios
## BEFORE a commit, never teleport a player out of an already marked hit.
const ID := &"bengal_huntress"
const KIND := &"pounce"
const SCENE := "res://scenes/entities/bosses/bengal_huntress.tscn"
var main: Node
var p: CharacterBody3D
var boss: CharacterBody3D
var world: Node
var registry: Script
var balance: Node
var hit_stop: Node
var wounds: Array = []
var seed := 0
var peak := 0.0
var trajectory_error := 0.0
var airborne_ticks := 0
var fixed := true
var hp_while_air := true
var max_speed := 0.0

func _bind() -> void:
	p = main.player
	p.auto_attack = false
	p.health.wound_accepted.connect(func(id: StringName, kind: StringName, run: int): wounds.append([id,kind,run]))
	main.waves.active = false
	main.enemy_spawner.clear()
	main.spawner.set_enabled(false)
	for c: Node in get_nodes_in_group("cats"): c.queue_free()
	await ticks(3)

func _drive(direction: Vector3) -> void:
	var local := direction.rotated(Vector3.UP, -float(p._camera_yaw))
	for a in ["move_right","move_left","move_up","move_down"]: Input.action_release(a)
	if absf(local.x) > .001: Input.action_press("move_right" if local.x>0 else "move_left",absf(local.x))
	if absf(local.z) > .001: Input.action_press("move_down" if local.z>0 else "move_up",absf(local.z))

func _stop_drive() -> void: _drive(Vector3.ZERO)

func _spawn_boss() -> bool:
	main.pit.add_energy(main.pit.target_energy)
	for i in 650:
		if main.flow.state_name()=="BOSS_FIGHT": break
		await ticks(1)
	boss = main.flow.boss
	return is_instance_valid(boss) and boss.scene_file_path==SCENE and boss.boss_id()==ID and main.flow.selected_boss_id()==ID and boss._fight_active

func _wait_commit(after: int, limit := 500) -> bool:
	for i in limit:
		if boss.current_state_name()=="jump_windup" and boss.jump_commits>after: return true
		await ticks(1)
	print("NO COMMIT ",boss.current_state_name()," boss ",boss.global_position," player ",p.global_position," wait ",boss._attack_wait," cancels ",boss.jump_cancellations)
	return false

func _await_air() -> bool:
	for i in 140:
		if boss.current_state_name()=="jump_air": return true
		if boss.current_state_name()!="jump_windup": break
		await ticks(1)
	return false

func _tell_geometry() -> bool:
	var mark: MeshInstance3D = boss._tell.get_node("LandingClaws")
	var cam := root.get_camera_3d()
	var low := Vector2(INF, INF)
	var high := -low
	var ext := 0.0
	var max_err := 0.0
	var ink := true
	var nested := true
	var cam_front := true
	for surface in mark.mesh.get_surface_count():
		var mat := mark.mesh.surface_get_material(surface) as StandardMaterial3D
		ink = ink and mat != null and not mat.no_depth_test and mat.albedo_color.a > 0.12
		var arr := mark.mesh.surface_get_arrays(surface)
		for point: Vector3 in arr[Mesh.ARRAY_VERTEX]:
			var at := mark.global_transform * point
			var r := Vector2(at.x-boss._landing.x,at.z-boss._landing.z).length()
			ext = maxf(ext,r)
			max_err = maxf(max_err,r-boss._impact_radius)
			nested = nested and r<=boss._impact_radius+.002 and absf(at.y-boss._tell.LIFT)<.04
			cam_front = cam_front and not cam.is_position_behind(at)
			var screen:=root.get_final_transform()*cam.unproject_position(at)
			low = low.min(screen); high = high.max(screen)
	var bounds := Rect2(low,high-low)
	var viewport := root.get_final_transform()*root.get_visible_rect()
	print("LANDING TELL geometry radius=",ext," radius_error=",max_err," px=",bounds.size," visible=",viewport.encloses(bounds))
	return mark.is_visible_in_tree() and nested and ink and cam_front and viewport.encloses(bounds) \
		and bounds.size.x>40.0 and bounds.size.y>20.0 and is_equal_approx(ext,boss._impact_radius) and boss._tell.owns_commit(boss._landing,boss._impact_radius)

func _reset_samples() -> void:
	peak = 0.0
	trajectory_error = 0.0
	airborne_ticks = 0
	fixed = true
	hp_while_air = true
	max_speed = 0.0

func _sample(landing: Vector3, before_hp: int) -> void:
	if boss.current_state_name()!="jump_air": return
	airborne_ticks += 1
	var u: float = boss._jump_elapsed / boss._flight_total
	var intended: Vector3 = boss.arc_point(boss._jump_from,landing,boss._peak,u)
	trajectory_error = maxf(trajectory_error,boss.global_position.distance_to(intended))
	peak = maxf(peak,boss.global_position.y)
	fixed = fixed and boss._landing==landing and boss._tell.owns_commit(landing,boss._impact_radius)
	hp_while_air = hp_while_air and p.health.hp==before_hp

func _await_land(before: int, landing: Vector3, before_hp: int, direction := Vector3.ZERO) -> bool:
	for i in 180:
		if boss.jump_landings>before:
			_stop_drive()
			return true
		if not boss.current_state_name() in ["jump_windup","jump_air"]: break
		_drive(direction)
		_sample(landing,before_hp)
		max_speed = maxf(max_speed,Vector2(p.velocity.x,p.velocity.z).length())
		await ticks(1)
	_stop_drive()
	print("NO LAND ",boss.current_state_name()," pos=",boss.global_position," land=",landing," cancels=",boss.jump_cancellations)
	return false

func _distance(at: Vector3) -> float:
	return Vector2(p.global_position.x-at.x,p.global_position.z-at.z).length()

func _clear_direction(at: Vector3) -> Vector3:
	for d: Vector3 in [Vector3.RIGHT,Vector3.LEFT,Vector3.BACK,Vector3.FORWARD]:
		if world.is_inside(at+d*4.8,.5) and world.segment_clear(at,at+d*4.8,.5): return d
	return Vector3.ZERO

func _hold_fat() -> bool:
	var c: Node3D = main.spawner._spawn_at(p.global_position+Vector3.RIGHT*.65,registry.get_species(&"fat_cat"))
	if not c.begin_ability_rest(4.0): return false
	await ticks(2)
	if p.catch_candidate()!=c: return false
	await key(KEY_E)
	for i in 140:
		if p.is_carrying(): break
		await ticks(1)
	return p.is_carrying() and p._carried_cat==c and c.get_parent()==p.carry_anchor

func _recovery_clear() -> bool:
	for i in 160:
		if boss.current_state_name()!="recovery": return true
		await ticks(1)
	return false

## Later wall/edge tests establish actual colliders and locations BEFORE
## commit. No teleport or position assignment in any marked dodge window.
func _fixture(from: Vector3, target: Vector3) -> void:
	boss.set_fight_active(false)
	_stop_drive()
	boss.global_position=from
	p.global_position=target
	p.velocity=Vector3.ZERO
	p._knockback=Vector3.ZERO
	await ticks(5)
	hit_stop.reset()

func _start_fixture() -> void:
	boss.set_fight_active(true)
	boss._attack_wait=0.0 # explicit timing fixture, real normal physics commit

func _wall(at: Vector3) -> StaticBody3D:
	var wall := StaticBody3D.new()
	wall.name="PhysicalTrialWall"
	wall.collision_layer=1
	wall.collision_mask=0
	var collision:=CollisionShape3D.new()
	var shape:=BoxShape3D.new()
	shape.size=Vector3(.45,4.0,5.0)
	collision.shape=shape
	wall.add_child(collision)
	main.add_child(wall)
	wall.global_position=at+Vector3.UP*2.0
	return wall

func _edge_fixture() -> Array:
	var radius: float = world.layout.world_radius
	for i in 72:
		var a := TAU*float(i)/72.0
		var d := Vector3(cos(a),0,sin(a))
		var from := d*(radius-6.0)
		var aim := d*(radius-.70)
		var clip: Vector3 = world.contain(aim,balance.BENGAL_LANDING_RADIUS+.055)
		if world.is_free(from,balance.BENGAL_RADIUS+.09) and world.is_free(aim,.44) \
				and world.is_free(clip,balance.BENGAL_LANDING_RADIUS+.05) and world.segment_clear(from,clip,balance.BENGAL_RADIUS+.055):
			return [from,aim]
	return []

func _open_lane() -> float:
	for z: float in [-8.,-10.,8.,10.,-12.,12.]:
		if world.segment_clear(Vector3(-3.2,0,z),Vector3(3.2,0,z),2.42):return z
	return INF

func _journey() -> void:
	if not expect(_isolated() and OS.get_cmdline_user_args().has("--route-trial") and OS.get_cmdline_user_args().has("--boss=bengal_huntress"),"real F5 explicit released-boss trial on disposable profile"):return
	root.size=Vector2i(850,480)
	await ticks(3)
	main=await arrival(MAIN)
	if main==null:return
	run_state=root.get_node("RunState")
	events=root.get_node("Events")
	language=root.get_node("Language")
	world=root.get_node("World")
	balance=root.get_node("Balance")
	hit_stop=root.get_node("HitStop")
	registry=load("res://scripts/cat/cat_registry.gd")
	seed=run_state.run_seed
	requested_language="en" if seed==42 else "ru"
	var guide:=get_first_node_in_group("first_run_guide")
	if guide.is_open():
		if language.current!=requested_language and not await click(guide._language):return
		if not await click(guide._skip):return
	elif language.current!=requested_language:
		language.choose(requested_language) # disposable settings fixture if guide not auto-open in trial
	if not await hunt(main):return
	await _bind()
	var roster:Script=load("res://scripts/bosses/boss_roster.gd")
	var staged:Script=load("res://scripts/bosses/staged_bosses.gd")
	if not expect(roster.definition(ID).scene==SCENE and roster.eligible(false).size()==5 and roster.eligible(true).size()==5 and staged.definition(ID).is_empty() and not run_state.is_ordinary_clearing(), "released Bengal eligible exactly once, explicit trial still disables ordinary discovery"):return
	var base_speed:float=p.move_speed()
	if not expect(await _hold_fat(),"real E catches a Fat Cat with stock carry ownership before trial summon"):return
	var carry_speed:float=p.move_speed()*p._carry_factor()
	if not expect(carry_speed<base_speed and is_equal_approx(base_speed,balance.player_speed()) and await _spawn_boss() and p.is_carrying(),"real normal summon/LevelFlow selects released model by trial override, stock heavy carrying intact (%.2fm/s vs %.2f)"%[carry_speed,base_speed]):return
	var hud:Node=main.get_node("HUD")
	if not expect(boss.health.hp==balance.BENGAL_HP and boss._model!=null and boss._model.get_script().resource_path.ends_with("bengal_huntress_native.gd") and boss._model.native_ok and hud.boss_bar.value==balance.BENGAL_HP and hud.boss_name.tr(hud.boss_name.text)==("БЕНГАЛЬСКАЯ ОХОТНИЦА" if requested_language=="ru" else "THE BENGAL HUNTRESS"),"actual health, signed native Bengal model and localized boss plate"):return
	if not expect(await _wait_commit(0), "natural first approach commits real jump windup"):return
	var landing:Vector3=boss._landing
	var before_hp:int=p.health.hp
	var before_land:int=boss.jump_landings
	var mark_position:Vector3=boss._tell.global_position
	if not expect(landing.distance_to(Vector3(p.global_position.x,0,p.global_position.z))<.015 and boss.global_position==boss._jump_from and boss.jump_releases==0 and _tell_geometry(),"exact fixed target ground centre and full physical circle BEFORE lift"):return
	await key(KEY_ESCAPE)
	var frozen:float=boss._left
	var at:Vector3=boss.global_position
	await ticks(35)
	if not expect(paused and boss.current_state_name()=="jump_windup" and boss._left==frozen and boss.global_position==at and boss._tell.global_position==mark_position and p.health.hp==before_hp,"real Escape freezes committed countdown, actor and mark"):return
	await key(KEY_ESCAPE)
	var direction:=_clear_direction(landing)
	_reset_samples()
	if not expect(direction!=Vector3.ZERO and await _await_land(before_land,landing,before_hp,direction),"physical walk out with real Fat Cat after fixation, actor completes actual arc"):return
	print("CARRY EVASION distance=",_distance(landing)," peak=",peak," arc_error=",trajectory_error," samples=",airborne_ticks," top_speed=",max_speed)
	if not expect(p.is_carrying() and _distance(landing)>boss._impact_radius+balance.player_radius()+.15 and p.health.hp==before_hp and boss.jump_attempts==0 and boss.jump_accepted_hits==0 and boss.jump_landings==1 and boss.jump_releases==1 and boss.global_position.distance_to(landing)<.015 and fixed and hp_while_air and peak>1.5 and trajectory_error<.025 and airborne_ticks>=22 and max_speed>carry_speed*.90 and max_speed<=carry_speed+.05 and not boss._tell.visible,"actual committed trajectory, visible fixed disc, stock loaded speed clears hit without dash"):return
	await key(KEY_E)
	if not expect(not p.is_carrying(),"actual E releases carried cat outside ritual after dodge"):return
	# Stop intentionally inside the next fixed footprint. Pause again, this
	# time in the real airborne state, then allow its one dangerous landing.
	if not expect(await _wait_commit(1),"next natural commit on stationary player"):return
	landing=boss._landing
	before_hp=p.health.hp
	before_land=boss.jump_landings
	_reset_samples()
	if not await _await_air():expect(false,"actual second lift");return
	await ticks(8)
	await key(KEY_ESCAPE)
	var flight_time:float=boss._jump_elapsed
	at=boss.global_position
	await ticks(40)
	if not expect(paused and boss.current_state_name()=="jump_air" and boss._jump_elapsed==flight_time and boss.global_position==at and boss._tell.owns_commit(landing,boss._impact_radius) and p.health.hp==before_hp,"actual airborne Escape freezes real height/path, live marker and damage"):return
	await key(KEY_ESCAPE)
	if not expect(await _await_land(before_land,landing,before_hp),"resumed identical airborne path lands"):return
	if not expect(p.health.hp==before_hp-1 and boss.jump_attempts==1 and boss.jump_accepted_hits==1 and wounds[-1]==[ID,KIND,run_state.run_number] and main.flow._last_attacker==ID and main.flow._last_wound==KIND and boss.global_position.distance_to(landing)<.015 and hp_while_air,"stationary player accepts exactly one real Health wound on touchdown, actual recap provenance"):return
	if not expect(await _recovery_clear() and p.health.hp==before_hp-1 and boss.jump_attempts==1 and boss.jump_accepted_hits==1,"animation/recovery end cannot inflict another hit after i-frames expire"):return
	# Existing Health invulnerability gate, not a bespoke immunity flag.
	if not expect(await _wait_commit(2) and await _await_air(),"third natural lift for i-frame acceptance test"):return
	landing=boss._landing
	before_hp=p.health.hp
	before_land=boss.jump_landings
	var attempts:int=boss.jump_attempts
	var hits:int=boss.jump_accepted_hits
	p.health.grant_invulnerability(850.0)
	_reset_samples()
	if not expect(await _await_land(before_land,landing,before_hp) and _distance(landing)<=boss._impact_radius+balance.player_radius() and p.health.hp==before_hp and boss.jump_attempts==attempts+1 and boss.jump_accepted_hits==hits,"actual Health i-frame refuses the sole genuine overlapping touchdown attempt"):return
	if not expect(await _recovery_clear() and not p.health.is_invulnerable() and p.health.hp==before_hp and boss.jump_attempts==attempts+1,"still inside after invulnerability ends: no renewed wound from this jump"):return
	# Base speed, also a genuine input dodge, and reduced-effect cue geometry.
	if not expect(await _wait_commit(3),"fourth normal commit, base unladen speed"):return
	landing=boss._landing
	before_land=boss.jump_landings
	var access:=root.get_node("Accessibility")
	access.choose_reduced(true)
	if not expect(_tell_geometry(),"reduced effects retain exact bright edge and readable fixed circle"):return
	direction=_clear_direction(landing)
	_reset_samples()
	if not expect(direction!=Vector3.ZERO and await _await_land(before_land,landing,before_hp,direction) and _distance(landing)>boss._impact_radius+balance.player_radius()+.15 and p.health.hp==before_hp and max_speed>base_speed*.90 and max_speed<=base_speed+.06,"base walk clears same footprint at stock speed without dash/perk"):return
	access.choose_reduced(false)
	# Real wall, not registered in World's circles: collision query itself
	# must clip the marked landing before publishing, then land safely.
	var z:=_open_lane()
	if not expect(is_finite(z),"generated arena supplies real open physical wall-probe lane"):return
	await _fixture(Vector3(-3.0,0,z),Vector3(3.0,0,z))
	var wall:=_wall(Vector3(0,0,z))
	await ticks(5)
	var prior:int=boss.jump_commits
	_start_fixture()
	if not expect(await _wait_commit(prior),"actual physics commit with solid between start and target"):return
	landing=boss._landing
	before_land=boss.jump_landings
	if not expect(landing.x<-2.50 and landing.distance_to(p.global_position)>5.0 and boss._ground_clear(landing,boss._impact_radius) and boss._tell.owns_commit(landing,boss._impact_radius),"true cylinder/footprint clips once to wall-safe ground before tell (not a centre ray or retarget)"):return
	_reset_samples()
	if not expect(await _await_land(before_land,landing,before_hp) and boss.global_position.distance_to(landing)<.018 and p.health.hp==before_hp and boss.jump_accepted_hits==hits and fixed,"actual clipped jump stops before real wall at its original shown ground point"):return
	wall.queue_free()
	await ticks(4)
	# New obstruction AFTER actual lift, introduced by a declared physics
	# fixture. The committed jump must cancel; it may never move its circle.
	await _fixture(Vector3(-3.0,0,z),Vector3(3.0,0,z))
	prior=boss.jump_commits
	var cancelled:int=boss.jump_cancellations
	before_land=boss.jump_landings
	_start_fixture()
	if not expect(await _wait_commit(prior) and boss._landing.distance_to(p.global_position)<.02 and await _await_air(),"clear target committed; actual airborne actor before new physical block"):return
	landing=boss._landing
	wall=_wall(Vector3(0,0,z))
	for i in 100:
		if boss.jump_cancellations>cancelled:break
		await ticks(1)
	if not expect(boss.jump_cancellations==cancelled+1 and boss.jump_landings==before_land and boss.jump_accepted_hits==hits and p.health.hp==before_hp and not boss._tell.visible and absf(boss.global_position.y)<.018 and boss.global_position.x<0 and boss._landing==landing,"new physical collision cancels harmless to safe ground; never rewrites committed mark or lands through wall"):return
	wall.queue_free()
	await ticks(5)
	var edge:=_edge_fixture()
	if not expect(edge.size()==2,"actual generated world has available outside-boundary clearance case"):return
	await _fixture(edge[0],edge[1])
	prior=boss.jump_commits
	before_land=boss.jump_landings
	_start_fixture()
	if not expect(await _wait_commit(prior),"arena-edge jump commits through ordinary physics"):return
	landing=boss._landing
	if not expect(world.is_inside(landing,boss._impact_radius+.054) and landing.distance_to(p.global_position)>1.0 and boss._tell.owns_commit(landing,boss._impact_radius),"whole fixed circle is inside actual arena even when target hugs edge"):return
	_reset_samples()
	if not expect(await _await_land(before_land,landing,before_hp) and world.is_inside(boss.global_position,boss.body_radius) and boss.global_position.distance_to(landing)<.018,"edge-clipped jump lands on exactly its valid prepublished centre"):return
	# Return to clear ground for final lethal Health fixture, then let the
	# actual next pounce kill the player (never synthesize terminal events).
	await _fixture(Vector3(-3,0,z),Vector3(2,0,z))
	if p.health.is_invulnerable():await ticks(65)
	if not expect(p.health.apply_damage(p.health.hp-1),"actual accepted setup wound leaves player one HP"):return
	await ticks(75)
	hit_stop.reset()
	prior=boss.jump_commits
	_start_fixture()
	if not expect(await _wait_commit(prior),"real final marked pounce with one remaining HP"):return
	landing=boss._landing
	before_land=boss.jump_landings
	_reset_samples()
	if not expect(await _await_land(before_land,landing,1) and main.flow.state_name()=="DEFEAT" and not p.health.is_alive() and not boss._fight_active and not boss._tell.visible and boss.jump_accepted_hits>=2,"real lethal touchdown synchronously closes LevelFlow, no retained attack"):return
	var recap:Node=main.get_node("RunRecap")
	var snapshot:RefCounted=main.flow.terminal_snapshot()
	if not expect(snapshot.boss_id==ID and snapshot.last_attacker==ID and snapshot.last_wound==KIND and snapshot.outcome==&"DEFEAT","frozen terminal snapshot retains exact staged boss/accepted contact ID"):return
	if not await click(recap._open):return
	var expected_name:="Бенгальская охотница" if requested_language=="ru" else "The Bengal Huntress"
	var expected_move:="Приземление после прыжка" if requested_language=="ru" else "Pounce landing"
	if not expect(recap._values[4].text==expected_name and recap._values[5].text==expected_name+"\n"+expected_move,"actual terminal recap gives correct localized boss and landing wound"):return
	var old_id:int=boss.get_instance_id()
	await key(KEY_R)
	await ticks(100)
	main=await arrival(MAIN)
	if main==null:return
	if not await hunt(main):return
	await _bind()
	if not expect(not is_instance_id_valid(old_id) and main.flow.boss==null and run_state.ledger.offerings==0 and p.health.hp==p.health.max_hp,"real R clears old boss, cue and wounds before new trial"):return
	if not expect(await _spawn_boss() and await _wait_commit(0) and await _await_air(),"same real explicit encounter can start a fresh committed jump after R"):return
	# Now actually reload DURING an unfinished physical flight. Old detached
	# actor must never query the new world's physics or deliver its prior hit.
	old_id=boss.get_instance_id()
	await key(KEY_R)
	await ticks(100)
	main=await arrival(MAIN)
	if main==null:return
	if not await hunt(main):return
	await _bind()
	if not expect(not is_instance_id_valid(old_id) and main.flow.boss==null and p.health.hp==p.health.max_hp and run_state.ledger.offerings==0,"real R while airborne frees committed actor/tell without old-run wound"):return
	if not expect(await _spawn_boss() and await _wait_commit(0) and await _await_air(),"real post-air-restart trial reaches fresh marked flight"):return
	cancelled=boss.jump_cancellations
	before_land=boss.jump_landings
	if not expect(boss.health.apply_damage(boss.health.hp,p),"real lethal damage to airborne boss"):return
	if not expect(main.flow.state_name()=="VICTORY" and boss.current_state_name()=="defeat" and boss.jump_cancellations==cancelled+1 and boss.jump_landings==before_land and not boss._fight_active and not boss._tell.visible and absf(boss.global_position.y)<.018,"airborne boss death cancels safely, lands no hit, existing victory path wins"):return
	for i in 550:
		if is_instance_valid(main._kitten) and p.control_enabled:break
		await ticks(1)
	if not expect(is_instance_valid(main._kitten) and p.control_enabled and boss.jump_landings==before_land and not boss._tell.visible,"existing actual kitten reveal and returned player control, no deferred landing"):return
	print("checks: %d    failures: 0\nRESULT: ALL PASS (%d)"%[checks,seed])
	quit(0)
