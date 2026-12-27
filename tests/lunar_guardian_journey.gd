class_name LunarGuardianJourneyTree
extends "res://tests/newcomer_journey.gd"
## Real F5 explicitly staged boss, actual wall/capsule queries, physical WASD
## dodging and Health wounds. The initial filled meter and lethal HP chip are
## deterministic fixtures; no fake wave, synthetic hit, speed or dash assist.
# Custom SceneTree drivers are parsed before autoload symbols exist. Load
# the actual scripts at _journey time, after the autoloads are in this tree.
var boss_script: Script
var roster: Script
var staged: Script
var bal: Node
var game: Node
var p: CharacterBody3D
var b: CharacterBody3D
var world: Node
var wounds: Array[Dictionary] = []
var fixture_walls: Array[StaticBody3D] = []

func _geometry() -> bool:
	var r := .4
	var half := deg_to_rad(43.)
	var origin := Vector3.ZERO
	var at := func(a: float,d: float)->Vector3:return Vector3(cos(a)*d,0.,sin(a)*d)
	if not expect(not boss_script.circle_overlaps_arc(at.call(0.,4.),r,origin,3.5,4.5,0.,half) and boss_script.circle_overlaps_arc(at.call(PI,4.),r,origin,3.5,4.5,0.,half),"same annulus has a real open gap and a real danger sector"):return false
	var tangent := asin(r/4.)
	if not expect(not boss_script.circle_overlaps_arc(at.call(half-tangent-.015,4.),r,origin,3.5,4.5,0.,half) and boss_script.circle_overlaps_arc(at.call(half-tangent+.015,4.),r,origin,3.5,4.5,0.,half) and not boss_script.circle_overlaps_arc(at.call(-half+tangent+.015,4.),r,origin,3.5,4.5,0.,half) and boss_script.circle_overlaps_arc(at.call(-half+tangent-.015,4.),r,origin,3.5,4.5,0.,half),"both exact gap lips respect the player's .4m capsule radius"):return false
	return expect(not boss_script.circle_overlaps_arc(at.call(PI,3.09),r,origin,3.5,4.5,0.,half) and boss_script.circle_overlaps_arc(at.call(PI,3.11),r,origin,3.5,4.5,0.,half) and not boss_script.circle_overlaps_arc(at.call(PI,4.91),r,origin,3.5,4.5,0.,half) and boss_script.circle_overlaps_arc(at.call(PI,4.89),r,origin,3.5,4.5,0.,half),"inside/outside radial swept capsule endpoints are exact")

func _wait_state(name: String, limit := 800) -> bool:
	for i in limit:
		if is_instance_valid(b) and b.current_state_name()==name:return true
		await ticks(1)
	return expect(false,"boss reaches "+name)

func _start() -> bool:
	game=await arrival(MAIN)
	if game==null:return false
	await ticks(3)
	var guide:=get_first_node_in_group("first_run_guide")
	if is_instance_valid(guide):
		if not await click(guide._skip):return false
	if not await hunt(game):return false
	p=game.player
	p.auto_attack=false
	game.waves.active=false
	game.enemy_spawner.clear()
	game.spawner.set_enabled(false)
	for cat in get_nodes_in_group("cats"):cat.queue_free()
	p.health.wound_accepted.connect(func(id: StringName, kind: StringName, run: int)->void:wounds.append({"id":id,"kind":kind,"run":run}))
	# Meter-only fixture invokes the shipped complete/summon/rise mechanics.
	game.pit.add_energy(game.pit.target_energy)
	for i in 550:
		if game.flow.state_name()=="BOSS_FIGHT":break
		await ticks(1)
	b=game.flow.boss
	return expect(game.flow.state_name()=="BOSS_FIGHT" and is_instance_valid(b) and b.boss_id()==&"lunar_guardian" and b.health.max_hp==bal.LUNAR_GUARDIAN_HP and game.get_node("HUD").boss_bar.value==b.health.hp and p.control_enabled,"actual F5 trial meter summons Lunar Guardian and initializes real HUD/Health")

func _view(c: Dictionary, inner: float, outer: float, windup: bool) -> bool:
	var t:Node3D=b._tell
	var band_ok:bool=t.visible and t.mode==(t.Mode.WINDUP if windup else t.Mode.ACTIVE) and is_equal_approx(t.inner_radius,inner) and is_equal_approx(t.outer_radius,outer) and is_equal_approx(t.gap_heading,c.heading) and is_equal_approx(t.gap_half,c.gap_half) and Vector2(t.global_position.x,t.global_position.z).is_equal_approx(Vector2(c.origin.x,c.origin.z))
	if not band_ok:return false
	var mesh:Mesh=t._draw.mesh
	return mesh.get_surface_count()>=5 and mesh.get_aabb().size.x>0. and mesh.get_aabb().size.z>0.

# Read actual vertex arrays returned by the ImmediateMesh that is sent to
# the renderer, not merely the controller's radius fields. Every painted
# vertex must lie on the committed sector (never in the safe corridor).
func _mesh_footprint(c: Dictionary, inner: float, outer: float) -> bool:
	var mesh:Mesh=b._tell._draw.mesh
	var lo:=INF
	var hi:=0.
	var left_lip:=false
	var right_lip:=false
	var seen:=0
	for surface in mesh.get_surface_count():
		var arrays:=mesh.surface_get_arrays(surface)
		var vertices:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
		var colours:PackedColorArray=arrays[Mesh.ARRAY_COLOR]
		if vertices.is_empty() or colours.size()!=vertices.size():return false
		for i in vertices.size():
			var v:=vertices[i]
			var radial:=Vector2(v.x,v.z).length()
			var angle:=wrapf(atan2(v.z,v.x)-float(c.heading),-PI,PI)
			if not v.is_finite() or radial<inner-.001 or radial>outer+.001 or absf(angle)<float(c.gap_half)-.0001 or colours[i].a<.10:return false
			lo=minf(lo,radial)
			hi=maxf(hi,radial)
			left_lip=left_lip or absf(angle-float(c.gap_half))<.0001
			right_lip=right_lip or absf(angle+float(c.gap_half))<.0001
			seen+=1
	return seen>100 and absf(lo-inner)<.001 and absf(hi-outer)<.001 and left_lip and right_lip

func _gap_at(c:Dictionary,angle:float) -> Vector3:
	var pos:Vector3=p.global_position
	var d := Vector2(pos.x-c.origin.x,pos.z-c.origin.z).length()
	return c.origin+Vector3(cos(angle),0.,sin(angle))*maxf(d,3.25)

func _walk_into_gap(c: Dictionary) -> bool:
	var before:Vector3=p.global_position
	var at:=_gap_at(c,c.heading)
	if not expect(world.is_free(at,bal.player_radius()) and b._walkable_gap(p,c.origin,c.heading,c.windup),"committed gap route is physically free for the stock walking capsule"):return false
	if not expect(before.distance_to(at)>.9,"committed gap requires genuine walking instead of standing in initial bearing"):return false
	if not await walk_to(p,at,.20,72):return expect(false,"walked to crescent gap before deadline")
	return expect(p.global_position.distance_to(before)>.85 and p._dash_left<=0. and not p.health.is_invulnerable() and not boss_script.circle_overlaps_arc(p.global_position,bal.player_radius(),c.origin,c.start,c.limit,c.heading,c.gap_half) and not boss_script.circle_overlaps_arc(p.global_position,bal.player_radius(),c.origin,c.start,c.start+c.thickness,c.heading,c.gap_half),"physical WASD enters entire safe corridor, stock speed, no dash or immunity")

func _walk_danger(c: Dictionary) -> bool:
	var at:=_gap_at(c,c.heading+deg_to_rad(61.))
	if not await walk_to(p,at,.20,72):return expect(false,"walked into lit sector")
	return expect(boss_script.circle_overlaps_arc(p.global_position,bal.player_radius(),c.origin,c.start,c.limit,c.heading,c.gap_half),"standing deliberately in lit angular sector before release")

func _finish_wave(c: Dictionary, check_no_damage: bool, hp: int, n: int) -> bool:
	if not await _wait_state("arc_active",150):return false
	var prev := Vector2(c.start,minf(c.limit,c.start+c.thickness))
	var seen:=0
	var monotonic:=true
	var previous_age:=0.
	var audited:=0
	var real_mesh:=true
	for i in 150:
		if b.current_state_name()!="arc_active":break
		var band:Vector2=b.active_band()
		var age:float=b._wave_age
		var expected_back:=minf(float(c.limit),float(c.start)+previous_age*float(c.speed))
		var expected_front:=minf(float(c.limit),float(c.start)+age*float(c.speed)+float(c.thickness))
		monotonic=monotonic and band.x>=prev.x-.001 and band.y>=prev.y-.001 and absf(band.x-expected_back)<.001 and absf(band.y-expected_front)<.001 and _view(c,band.x,band.y,false)
		if seen%25==0 or expected_front==float(c.limit):
			real_mesh=real_mesh and _mesh_footprint(c,band.x,band.y)
			audited+=1
		previous_age=age
		prev=band
		seen+=1
		await ticks(1)
	var duration:float=(float(c.limit)-float(c.start))/float(c.speed)
	if not expect(seen>10 and monotonic and absf(previous_age-duration)<.001 and is_equal_approx(prev.y,float(c.limit)) and prev.x>float(c.limit)-.20 and b.current_state_name()=="recovery" and not b._tell.visible and not b._wave_live and b.active_band()==Vector2.ZERO,"actual 5.2m/s swept band equation and exact travel lifetime, then vanishes at 9m"):return false
	if not expect(audited>=3 and real_mesh,"actual ImmediateMesh vertex arrays stay within swept interval and outside fixed safe gap"):return false
	if check_no_damage:
		return expect(p.health.hp==hp and b.wave_attempts==n and wounds.is_empty(),"entire expanding wave passed player in gap without any attempt or wound")
	return true

func _wall(from: Vector3, to: Vector3)->StaticBody3D:
	var body:=StaticBody3D.new()
	body.collision_layer=1
	body.collision_mask=0
	var shape:=BoxShape3D.new()
	shape.size=Vector3(1.40,2.,.28)
	var col:=CollisionShape3D.new()
	col.shape=shape
	col.position.y=1.
	body.add_child(col)
	game.add_child(body)
	body.global_position=from.lerp(to,.54)
	body.rotation.y=atan2(-(to.x-from.x),-(to.z-from.z))
	fixture_walls.append(body)
	return body

func _block_lateral() -> bool:
	var origin:=Vector3(b.global_position.x,0.,b.global_position.z)
	var from:=Vector3(p.global_position.x,0.,p.global_position.z)
	var angle:=atan2(from.z-origin.z,from.x-origin.x)
	var d:=maxf(from.distance_to(origin),3.25)
	var before:=0
	for side in [-1.,1.]:
		var a:float=angle+boss_script.GAP_OFFSET*side
		if b._walkable_gap(p,origin,a,float(bal.LUNAR_GUARDIAN_WAVE.windup)):before+=1
		_wall(from,origin+Vector3(cos(a),0.,sin(a))*d)
	await ticks(4)
	if not expect(before>0 and not b._walkable_gap(p,origin,angle+boss_script.GAP_OFFSET,float(bal.LUNAR_GUARDIAN_WAVE.windup)) and not b._walkable_gap(p,origin,angle-boss_script.GAP_OFFSET,float(bal.LUNAR_GUARDIAN_WAVE.windup)),"real inserted static-wall colliders reject both formerly possible side paths"):return false
	if not await _wait_state("arc_windup"):return false
	var c:Dictionary=b.committed_wave()
	var now:Vector3=p.global_position-c.origin
	if not expect(absf(wrapf(float(c.heading)-atan2(now.z,now.x),-PI,PI))<.03,"real next commit falls back to safe current bearing when both sides blocked"):return false
	for wall in fixture_walls:wall.queue_free()
	fixture_walls.clear()
	await ticks(3)
	return true

func _journey() -> void:
	if not expect(_isolated(),"disposable real F5 Lunar Guardian trial"):return
	root.size=Vector2i(850,480)
	requested_language=OS.get_environment("PURRITUAL_JOURNEY_LANGUAGE")
	language=root.get_node("Language")
	language.choose(requested_language)
	run_state=root.get_node("RunState")
	world=root.get_node("World")
	bal=root.get_node("Balance")
	boss_script=load("res://scripts/bosses/lunar_guardian.gd")
	roster=load("res://scripts/bosses/boss_roster.gd")
	staged=load("res://scripts/bosses/staged_bosses.gd")
	if not _geometry():return
	if not expect(roster.definition(&"lunar_guardian").scene=="res://scenes/entities/bosses/lunar_guardian.tscn" and roster.eligible(false).size()==5 and roster.eligible(true).size()==5 and staged.definition(&"lunar_guardian").is_empty(),"released Lunar in ordinary catalog exactly once; explicit trial remains isolated"):return
	if not await _start():return
	var shape:CylinderShape3D=b.get_node("Collision").shape
	if not expect(is_equal_approx(shape.radius,bal.LUNAR_GUARDIAN_RADIUS) and is_equal_approx(shape.height,bal.LUNAR_GUARDIAN_HEIGHT),"actual collider matches authored Russian Blue model"):return
	if not await _wait_state("arc_windup"):return
	var c:Dictionary=b.committed_wave()
	var hp:int=p.health.hp
	if not expect(c.windup==1.20 and c.start==2.35 and c.thickness==.85 and c.limit==9. and is_equal_approx(c.speed,5.2) and is_equal_approx(c.gap_half,deg_to_rad(43.)) and _view(c,c.start,c.limit,true) and b.wave_attempts==0 and b.wave_releases==0 and wounds.is_empty(),"committed 1.20s warning displays full actual sweep + 86° fixed gap before any hit"):return
	if not expect(_mesh_footprint(c,c.start,c.limit),"warning's actual ImmediateMesh vertices expose both gap lips and exact radial limits"):return
	var copy:Dictionary=b.committed_wave()
	copy.speed=99.
	copy.heading=99.
	if not expect(b.committed_wave()==c,"commit copy cannot retarget or accelerate live wave"):return
	# Real Escape pause during warning. Toggle actual Reduced effects and
	# confirm same geometry after resuming, not an accessibility hit exemption.
	await key(KEY_ESCAPE)
	var menu:Node=game.get_node("PauseMenu")
	if not expect(paused and menu.is_open(),"actual Escape pauses Lunar warning"):return
	var left:float=b._left
	if not await click(menu._settings):return
	if not await click(menu._motion):return
	await ticks(30)
	if not expect(root.get_node("Accessibility").reduced and b._left==left and _view(c,c.start,c.limit,true) and p.health.hp==hp and _mesh_footprint(c,c.start,c.limit),"paused Reduced effects retains full stationary geometry/countdown"):return
	await key(KEY_ESCAPE)
	await key(KEY_ESCAPE)
	if not await _walk_into_gap(c):return
	if not expect(b.current_state_name()=="arc_windup" and p.health.hp==hp and b.wave_attempts==0,"ordinary walk enters gap during warning, before release"):return
	if not await _finish_wave(c,true,hp,0):return
	# Physical fixture walls only, no teleport or changed actor speed. The
	# next actual warning must choose the current bearing instead of blocked sides.
	if not await _block_lateral():return
	c=b.committed_wave()
	if not await _walk_danger(c):return
	if not expect(b.current_state_name()=="arc_windup" and p.health.hp==hp,"no damage in lit warning before actual release"):return
	if not await _wait_state("arc_active"):return
	for i in 150:
		if b.wave_accepted_hits>0:break
		await ticks(1)
	if not expect(b.wave_accepted_hits==1 and b.wave_attempts==1 and p.health.hp==hp-1 and wounds.size()==1 and wounds[0]=={"id":&"lunar_guardian","kind":&"lunar_arc","run":run_state.run_number} and game.flow._last_attacker==&"lunar_guardian" and game.flow._last_wound==&"lunar_arc","actual accepted hit is precisely one Lunar crescent wound via Health and live recap"):return
	# Active wave actually freezes on Pause, retaining its exact visible band.
	await key(KEY_ESCAPE)
	var age:float=b._wave_age
	var band:Vector2=b.active_band()
	await ticks(24)
	if not expect(paused and b._wave_age==age and b.active_band()==band and _view(c,band.x,band.y,false) and p.health.hp==hp-1,"pause freezes actual expanding band and no further damage"):return
	await key(KEY_ESCAPE)
	# Continue from the current real band rather than replay the wave.
	for i in 180:
		if b.current_state_name()=="recovery":break
		await ticks(1)
	if not expect(not b._tell.visible and b.wave_attempts==1 and b.wave_accepted_hits==1 and p.health.hp==hp-1,"whole second sweep can hit at most once"):return
	for i in 18:await ticks(1)
	if not expect(not p.health.is_invulnerable() and b.current_state_name()=="recovery" and p.health.hp==hp-1 and b.wave_attempts==1,"vanished crescent does not hurt player still in its old swept ground after immunity ends"):return
	# Third real warning: an externally cancelled wave cannot release or hurt.
	if not await _wait_state("arc_windup"):return
	var releases:int=b.wave_releases
	b.show_telegraph(false)
	await ticks(7)
	if not expect(b.current_state_name()=="recovery" and not b._tell.visible and not b._wave_live and b.wave_releases==releases and b.wave_attempts==1,"actual cancel API clears committed warning before release"):return
	# Terminal branch per fresh locale: a real accepted fatal wave, or boss
	# Health death during a live wave, exercises both LevelFlow cancellation paths.
	if not await _wait_state("arc_windup"):return
	c=b.committed_wave()
	if requested_language=="en":
		p.health.hp=1 # deterministic low-HP terminal fixture
		if not boss_script.circle_overlaps_arc(p.global_position,bal.player_radius(),c.origin,c.start,c.limit,c.heading,c.gap_half):
			if not await _walk_danger(c):return
		for i in 220:
			if game.flow.state_name()=="DEFEAT":break
			await ticks(1)
		if not expect(game.flow.state_name()=="DEFEAT" and p.health.hp==0 and not b._tell.visible and not b._wave_live,"real fatal Lunar hit enters DEFEAT and cancels all wave authority"):return
	else:
		if not await _wait_state("arc_active"):return
		b.health.apply_damage(b.health.hp,p) # deterministic final HP chip through real Health
		await ticks(2)
		if not expect(game.flow.state_name()=="VICTORY" and b.health.hp==0 and b.current_state_name()=="defeat" and not b._tell.visible and not b._wave_live,"real boss Health death in live wave enters VICTORY and clears it"):return
	var terminal=game.flow.terminal_snapshot()
	if not expect(terminal!=null and terminal.boss_id==&"lunar_guardian" and terminal.last_attacker==&"lunar_guardian" and terminal.last_wound==&"lunar_arc","terminal immutable result keeps actual released trial boss and accepted wound IDs"):return
	var recap:Node=game.get_node("RunRecap")
	for i in 1300:
		if recap.visible:break
		await ticks(1)
	if not expect(recap.visible,"real terminal recap available"):return
	await key(KEY_TAB)
	var who: String="Лунный страж" if requested_language=="ru" else "The Lunar Guardian"
	var move_name: String="Лунный серп" if requested_language=="ru" else "Lunar crescent"
	if not expect(recap._values[4].text==who and recap._values[5].text==who+"\n"+move_name,"actual terminal card localizes released Lunar boss and true attack in "+requested_language):return
	var old_run:int=run_state.run_number
	await key(KEY_R)
	await ticks(12)
	game=await arrival(MAIN)
	if game==null or not await hunt(game):return
	if not expect(run_state.run_number!=old_run and not is_instance_valid(b) and game.flow.terminal_snapshot()==null and get_nodes_in_group("boss").is_empty(),"real R restarts with no old boss, arc, or terminal wound"):return
	print("checks: %d    failures: 0\nRESULT: ALL PASS (%s)"%[checks,requested_language])
	quit(0)
