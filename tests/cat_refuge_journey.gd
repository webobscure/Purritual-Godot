class_name CatRefugeJourneyTree
extends "res://tests/newcomer_journey.gd"
## Real F5, actual timer-born normals and physical shelter/LOS. The focused
## fixture disables unrelated enemy traffic after HUNT and positions already
## born cats once each near the valid mouth; no cat state/personality, serial,
## energy, stamina, damage, capture, or shelter transitions injected.
## One explicitly registered real test obstacle exercises the other exit.
var game:Node
var p:CharacterBody3D
var world:Node
var refuge:Node3D
var births:Dictionary={}
var caught:Array=[]
var offered:Array=[]
var used_cats:Array[int]=[]
var before_energy:int
var previous:Vector3
var max_step:=0.
var walk_m:=0.
var tracks:Array=[]
var actor:Node3D
var blocker:StaticBody3D
var block_at:Vector3
var block_radius:=.43

func _xy(v:Vector3)->Vector2:return Vector2(v.x,v.z)
func _xyz(v:Vector2)->Vector3:return Vector3(v.x,0,v.y)
func _move(v:Vector2)->void:
	for a in ["move_left","move_right","move_up","move_down"]:Input.action_release(a)
	if absf(v.x)>.001:Input.action_press("move_right" if v.x>0 else "move_left",absf(v.x))
	if absf(v.y)>.001:Input.action_press("move_down" if v.y>0 else "move_up",absf(v.y))
func _walk(at:Vector3,limit:=1800,tol:=.17)->bool:
	for i in limit:
		var diff:=_xy(at-p.global_position)
		if diff.length()<tol:_move(Vector2.ZERO);await ticks(2);return true
		_move(diff.normalized()*clampf(diff.length(),.22,1.))
		await ticks(1)
	_move(Vector2.ZERO);print("WALK BLOCK ",p.global_position," → ",at);return false

func _route_to_site()->bool:
	var roads:Array=world.layout.paths
	var pos:Vector2=_xy(refuge.site.road)
	for road:Dictionary in roads:
		if road.zone!=refuge.site.zone:continue
		var pts:PackedVector2Array=road.points
		for i in range(pts.size()-1):
			if Geometry2D.get_closest_point_to_segment(pos,pts[i],pts[i+1]).distance_to(pos)>.12:continue
			for j in range(i+1):
				if not await _walk(_xyz(pts[j])):return false
			return await _walk(refuge.site.road)
	return false

func _record()->void:
	if not is_instance_valid(actor) or refuge.occupant()!=actor:return
	var now:Vector3=actor.global_position
	if previous.is_finite():
		var jump:float=now.distance_to(previous)
		max_step=maxf(max_step,jump);walk_m+=jump
	previous=now
	if tracks.is_empty() or tracks[-1]!=String(refuge.stage):tracks.append(String(refuge.stage))

func _find_normal()->Node3D:
	for c:Node3D in get_nodes_in_group("cats"):
		if c.definition.id==&"normal_cat" and births.has(c.serial) and not used_cats.has(c.serial) and not refuge._used.has(c.serial) and c.is_available():
			used_cats.append(c.serial);return c
	return null

func _site_front()->Vector3:return refuge.site.front-refuge.site.forward*.72

func _place(c:Node3D)->bool:
	if not await _walk(_site_front()):return false
	var at:Vector3=refuge.site.mouth-refuge.site.forward*.47
	if not expect(world.is_free(at,.40) and c.serial in births and births[c.serial]==c.get_instance_id(),"position-only fixture of actual timer-born ordinary cat"):return false
	c.teleport_to(at)
	return true

func _rest(c:Node3D)->bool:
	actor=c;previous=Vector3.INF;max_step=0.;walk_m=0.;tracks.clear()
	var original: int=c.serial
	if not await _place(c):return false
	for i in 420:
		if refuge.occupant()==c and refuge.stage==&"rest":break
		await ticks(1)
	return expect(refuge.occupant()==c and refuge.stage==&"rest" and c.serial==original and c.ownership()==c.Ownership.FREE and c.is_tired() 		and c.global_position.distance_to(refuge.site.hide)<.24 and walk_m>.9 and max_step<.21,"actual approach through mouth into rest, normal FREE ownership, physical movement")

func _sign_fits()->bool:
	for size in [Vector2i(800,600),Vector2i(1280,720)]:
		root.size=size
		await ticks(3)
		var cam:=root.get_camera_3d()
		var lab:Label3D=refuge.label
		var b:=lab.get_aabb()
		var half:=b.size*.5
		var at:=lab.global_position
		var bx:=cam.global_transform.basis.x.normalized()*half.x
		var by:=cam.global_transform.basis.y.normalized()*half.y
		var ok:=lab.visible and half.x>0. and half.y>0. and cam.is_position_in_frustum(at)
		for point in [at-bx-by,at-bx+by,at+bx-by,at+bx+by]:
			ok=ok and root.get_visible_rect().grow(1).has_point(cam.unproject_position(point))
		if not expect(ok,"actual localized 3D label fits camera at "+str(size)):return false
	return true

func _raw_stall(c:Node3D)->bool:
	actor=c;previous=Vector3.INF;max_step=0.;walk_m=0.;tracks.clear()
	if not await _place(c):return false
	for i in 420:
		if refuge.occupant()==c:break
		await ticks(1)
	if not expect(refuge.occupant()==c,"ordinary cat commits before unexpected obstruction"):return false
	var stalls_before:int=refuge.stalls
	# Deliberate test-only unregistered static collider across the near
	# interior. Its actual body blocks movement, so only the progress timer
	# (not a fake nav circle) can diagnose this failure.
	var raw:=StaticBody3D.new();raw.collision_layer=1;raw.collision_mask=0;game.add_child(raw)
	raw.global_position=refuge.site.base+refuge.site.forward*.42
	var side:Vector3=refuge.site.side
	raw.rotation.y=atan2(-side.z,side.x)
	var col:=CollisionShape3D.new();var shape:=BoxShape3D.new();shape.size=Vector3(3.0,1.2,.30)
	col.shape=shape;raw.add_child(col);col.position=Vector3.UP*.6
	await ticks(2)
	if not expect(world.segment_clear(refuge.site.mouth,refuge.site.hide,.35),"unexpected test collider not hidden in navigational registry"):return false
	for i in 520:
		if refuge.occupant()==null:break
		await ticks(1)
	raw.queue_free();await ticks(2)
	return expect(refuge.occupant()==null and refuge.stalls>stalls_before and c.is_available() and c.serial in births and not c.has_scored() and max_step<.21,"actual blocked motion triggers bounded progress bailout, same free cat, no warp")

func _block_front()->bool:
	block_at=refuge.site.mouth
	blocker=StaticBody3D.new();blocker.collision_layer=1;blocker.collision_mask=0
	game.add_child(blocker);blocker.global_position=block_at
	var collider:=CollisionShape3D.new();var cyl:=CylinderShape3D.new()
	cyl.radius=block_radius;cyl.height=1.2;collider.shape=cyl;blocker.add_child(collider);collider.position=Vector3.UP*.6
	world.add_obstacle(block_at,block_radius)
	await ticks(2)
	return expect(not world.segment_clear(refuge.site.hide,refuge.site.mouth,.36) and world.segment_clear(refuge.site.hide,refuge.site.flank,.36),"real registered/colliding blocked front, genuine open flank")
func _unblock()->void:
	world.remove_obstacle(block_at,block_radius);blocker.queue_free()
	await ticks(2)

func _catch(c:Node3D)->bool:
	for i in 850:
		if p.is_carrying():return p._carried_cat==c
		if not is_instance_valid(c):return false
		var gap:=_xy(c.global_position-p.global_position)
		var heading:=gap.normalized()*clampf(gap.length()-.55,0.,1.)
		# Diagnostic follows the real legal lane rather than hoping through
		# the thick wall. Cat remains normal, actual E resolves the windup.
		if not world.segment_clear(p.global_position,c.global_position,.42):
			heading=_xy(refuge.site.front-p.global_position).normalized()
		_move(heading)
		if p.catch_candidate()==c and p.catch_target()==null:await key(KEY_E)
		await ticks(1)
	_move(Vector2.ZERO)
	return false

func _journey()->void:
	if not expect(_isolated(),"ordinary F5 from isolated profile"):return
	root.size=Vector2i(1280,720)
	await ticks(3)
	game=await arrival(MAIN)
	if game==null:return
	var guide:=get_first_node_in_group("first_run_guide")
	run_state=root.get_node("RunState");language=root.get_node("Language");events=root.get_node("Events")
	p=game.player;world=root.get_node("World")
	var seed:int=world.layout.seed
	if language.current!=("en" if seed==83 else "ru"):
		if not await click(guide._language):return
	events.cat_spawned.connect(func(c:Node3D):births[c.serial]=c.get_instance_id())
	events.cat_captured.connect(func(c:Node3D):caught.append(c.serial))
	events.offering_made.connect(func(r:Dictionary):offered.append(r.duplicate(true)))
	events.cat_throw_missed.connect(func(_r:int):pass)
	if not await click(guide._skip) or not await hunt(game):return
	refuge=get_first_node_in_group("cat_refuge")
	if not expect(is_instance_valid(refuge) and world.layout.cat_refuge==refuge.site and refuge.site.zone in [&"forest",&"swamp"],"real generated and registered optional niche in "+str(refuge.site.zone if is_instance_valid(refuge) else "none")):return
	# A focused behavior/physical fixture, not survival or natural cat-route
	# discovery. Ordinary timer births still run until real specimens exist.
	game.waves.active=false;game.enemy_spawner.clear()
	before_energy=game.pit.energy
	if not expect(await _route_to_site() and await _walk(_site_front()),"player physically walked actual district road and niche entrance"):return
	if not expect(refuge.label.visible and refuge.label.text==tr("CAT REFUGE") and (language.current!="ru" or refuge.label.text!="CAT REFUGE"),"real nearby localized sign and visible stone landmark"):return
	if not await _sign_fits():return
	for i in 2400:
		var normals:=0
		for c:Node3D in get_nodes_in_group("cats"):
			if c.definition.id==&"normal_cat" and births.has(c.serial) and c.is_available():normals+=1
		if normals>=(4 if seed==80 else 3):break
		await ticks(1)
	game.spawner.set_enabled(false)
	for i in 500:
		if refuge.occupant()==null:break
		await ticks(1)
	var initial_count:int=game.spawner.alive_count()
	var marked:=_find_normal()
	var normal:=_find_normal()
	var last:=_find_normal()
	var jam:=_find_normal() if seed==80 else null
	if not expect(is_instance_valid(marked) and is_instance_valid(normal) and is_instance_valid(last) and (seed!=80 or is_instance_valid(jam)),"ordinary timer-born specimens, no new actor injection"):return
	# Marked quarry fixture: same real cat, explicit omen identity as used by
	# the shipping migration/capture system. Ordinary AI must remain available.
	marked.set_meta(&"omen_target",true)
	if not await _place(marked):return
	await ticks(110)
	if not expect(refuge.occupant()!=marked and marked.is_available() and not refuge._used.has(marked.serial) and marked.has_meta(&"omen_target") and marked.serial in births,"marked cat never claimed; ordinary fallback and same serial"):return
	# Move only this fixture aside to keep later E target unambiguous. Its
	# ordinary lifetime/availability and identity are not changed.
	marked.teleport_to(refuge.site.road)
	# Real normal rank picks only extend grab reach for a meaningful
	# across-wall test; not needed by shelter logic or physical movement.
	var registry:Script=load("res://scripts/progression/upgrade_registry.gd")
	for i in 2:
		if not expect(run_state.upgrades.take(registry.get_upgrade(&"cat_whisperer")),"legal catch reach choice for LOS fixture"):return
	physics_frame.connect(_record)
	if seed==80 and not await _raw_stall(jam):return
	var exit_baseline:int=refuge.exited
	var entered_baseline:int=refuge.entered
	if not await _rest(normal):return
	if not expect(refuge.label.visible and refuge.label.text==tr("CAT REFUGE · WAIT OR GO AROUND"),"actual occupied sign in selected locale"):return
	if not await _sign_fits():return
	# Thick side wall must prevent a catch even though reach is sufficient.
	if not expect(await _walk(refuge.site.around[0]) and await _walk(refuge.site.around[1]) and await _walk(refuge.site.around[2]),"player physically walked round actual stone wall"):return
	var gap:float=p.global_position.distance_to(normal.global_position)
	var ray:=PhysicsRayQueryParameters3D.create(p.global_position+Vector3.UP*.4,normal.global_position+Vector3.UP*.4,1)
	var hit:=p.get_world_3d().direct_space_state.intersect_ray(ray)
	if not expect(refuge.occupant()==normal and refuge.stage==&"rest" and gap<=run_state.value(run_state.CATCH_RANGE) and hit.get("collider")==refuge.solids and not world.segment_clear(p.global_position,normal.global_position,.05) and not refuge.catch_clear(p.global_position,normal.global_position),"measurable in-range LOS blocked by actual registered stone body"):return
	await key(KEY_E)
	if not expect(not p.is_carrying() and p.catch_target()==null and not caught.has(normal.serial),"real E cannot grab through refuge wall"):return
	if not await _block_front():return
	for i in 500:
		if refuge.occupant()==null:break
		await ticks(1)
	if not expect(refuge.occupant()==null and refuge.exited==exit_baseline+1 and refuge.last_reason==&"flank" and normal.is_available() and normal.serial in births and not normal.has_scored() and max_step<.21 and "exit_flank" in tracks,"bounded timeout walks true alternate exit, no teleport/stale claim"):return
	print("REFUGE MOVEMENT ",walk_m," m max physics step ",max_step," stages ",tracks)
	await _unblock()
	if not expect(game.spawner.alive_count()==initial_count and game.pit.energy==before_energy and offered.is_empty() and run_state.ledger.offerings==0,"refuge created/spawned/scored nothing; original population and ritual unchanged"):return
	# Follow the legal perimeter back to the open side, then ordinary catch;
	# the same escaped instance remains eligible.
	for j in [3,4,5]:
		if not expect(await _walk(refuge.site.around[j]),"walk actual remaining outside perimeter"):return
	if not expect(await _catch(normal) and caught==[normal.serial] and normal.get_parent()==p.carry_anchor,"same escaped cat genuinely caught and carried"):return
	_move(Vector2.ZERO)
	# Ordinary throw away from pit, wait for the real ballistic landing;
	# there is no reward. Once used, this cat cannot reserve shelter again.
	await key(KEY_E)
	for i in 180:
		if normal.is_available():break
		await ticks(1)
	if not expect(normal.is_available() and not normal.has_scored() and refuge._used.has(normal.serial) and game.pit.energy==before_energy and offered.is_empty(),"ordinary failed throw restores same eligible cat; refuge attempt remains spent"):return
	# Another real cat can use the now-vacant niche. The original slot never
	# sticks to the escaped cat. Then test HUNT context teardown while occupied.
	if not await _rest(last):return

	if not expect(refuge.entered==entered_baseline+2 and refuge.occupant()==last,"single reservation released and available to a second real cat"):return
	if seed==83:
		game.flow.debug_force_summon()
		await ticks(3)
		if not expect(refuge.occupant()==null and refuge.stage==&"" and not refuge.label.visible and game.flow.state_name()!="HUNT","actual phase change releases shelter and sign; no stale hidden ownership"):return
		print("REFUGE_SUMMARY seed=",seed," zone=",refuge.site.zone," original serials=",used_cats," entered=",refuge.entered," exited=",refuge.exited," aborted=",refuge.aborted," stalls=",refuge.stalls," cap=",initial_count," energy=",game.pit.energy)
	else:
		# The open mouth is catchable: a real grab takes precedence over the
		# refuge's intent. No permanent unavailable/hidden cat state.
		if not expect(await _walk(refuge.site.mouth) and refuge.catch_clear(p.global_position,last.global_position) and p.catch_candidate()==last,"same live resting cat reachable from genuine open front"):return
		await key(KEY_E)
		for i in 120:
			if p.is_carrying():break
			await ticks(1)
		if not p.is_carrying():
			if not await _catch(last):return
		if not expect(p.is_carrying() and p._carried_cat==last and last.get_parent()==p.carry_anchor and refuge.occupant()==null and refuge.stage==&"" and game.pit.energy==before_energy,"real open-mouth capture/hold releases active refuge without scoring"):return
		var old_site:Dictionary=refuge.site.duplicate(true)
		var old_run:int=run_state.run_number
		var old_count:int=world.obstacle_count()
		print("REFUGE_SUMMARY seed=",seed," zone=",refuge.site.zone," original serials=",used_cats," entered=",refuge.entered," exited=",refuge.exited," aborted=",refuge.aborted," stalls=",refuge.stalls," cap=",initial_count," energy=",game.pit.energy)
		await key(KEY_R)
		for i in 360:
			if run_state.run_number!=old_run and is_instance_valid(current_scene) and current_scene!=game:break
			await ticks(1)
		var next:=get_first_node_in_group("cat_refuge")
		if not expect(run_state.run_number!=old_run and is_instance_valid(next) and next.site==old_site and next.occupant()==null and next._used.is_empty() and next.entered==0 and world.obstacle_count()==old_count and run_state.ledger.offerings==0,"actual restart replays same physical site, clears owner/use counters and ritual state"):return
	print("checks: %d    failures: 0\nRESULT: ALL PASS (%d)"%[checks,seed]);quit(0)
