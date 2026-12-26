class_name ConnectivityJourneyTree
extends "res://tests/forest_windfall_journey.gd"
## Four configured F5 expeditions: actual input, ordinary E pickup and throw.
## One existing cat's position is the only carry setup fixture; the player
## never teleports. Other waves are isolated for geometry (guard is recruited
## by the real director first, remains alive and follows its ordinary AI).
var game:Node
var p:CharacterBody3D
var journal:Node
var l:RefCounted
var offered:Array[Dictionary]=[]
var guard:Node3D
var physical_probes:=0
var conservative_radius:=0.0

func _rev(pts:PackedVector2Array)->PackedVector2Array:
	var back:=pts.duplicate();back.reverse();return back

func _walk_actual(pts:PackedVector2Array,with_cat:bool,label:String)->bool:
	var before:=distance;var t:=frames
	if not expect(await _walk(p,pts,with_cat),label+" (real input)"):return false
	print("%s: %.2fm / %.2fs"%[label,distance-before,float(frames-t)/60])
	return expect(game.flow.state_name()=="HUNT" and p.health.is_alive() and game.spawner.alive_count()<=game.spawner.max_alive and game.enemy_spawner.alive_count()<=game.waves.HARD_CAP,"ordinary HUNT and existing population limits respected")

func _hub_to(road_start:Vector2,with_cat:bool)->bool:
	# Ring approach travels around the real pit instead of straight through it.
	const R:=8.0
	var from:=Vector2(p.global_position.x,p.global_position.z).normalized()
	var dest:=road_start.normalized()
	var delta:=wrapf(dest.angle()-from.angle(),-PI,PI)
	var route:=PackedVector2Array([from*R])
	var count:=maxi(1,ceili(absf(delta)/.35))
	for i in range(1,count+1):route.append(Vector2.from_angle(from.angle()+delta*i/count)*R)
	route.append(road_start)
	return await _walk_actual(route,with_cat,"actual connected safe altar approach")

func _carry_fixture()->bool:
	# Only relocate an already spawned ordinary free cat within normal catch
	# reach. No forced species/serial, synthetic capture or offered energy.
	var chosen:Node3D
	for cat:Node3D in get_nodes_in_group("cats"):
		if not cat.is_available() or not cat.can_be_caught():continue
		if not is_instance_valid(chosen) or cat.definition.id==&"normal_cat":chosen=cat
		if cat.definition.id==&"normal_cat":break
	if not expect(is_instance_valid(chosen),"real available ordinary cat for declared position-only fixture"):return false
	carry=chosen
	carry.global_position=p.global_position+Vector3.RIGHT*.40
	carry.set_physics_process(false)
	await ticks(2);await key(KEY_E);await ticks(110)
	if not expect(p.is_carrying() and carry.get_parent()==p.carry_anchor and not carry.get_collision_layer_value(3),"real E windup attaches same cat and disables held cat's normal collision"):return false
	carry.set_physics_process(true)
	return true

func _capsules(pts:PackedVector2Array)->bool:
	# Actual configured scene's collision queries, not just the World
	# steering registry. Conservative envelope .77m is wider than the
	# real movable player's .4m capsule; only actual layer1 solids matter.
	var source:CapsuleShape3D=p.get_node("Collision").shape
	var shape:CapsuleShape3D=source.duplicate()
	shape.radius=conservative_radius
	var params:=PhysicsShapeQueryParameters3D.new()
	params.shape=shape
	params.collision_mask=p.collision_mask
	params.exclude=[p.get_rid()]
	var space:=p.get_world_3d().direct_space_state
	for i in pts.size()-1:
		var a:=xyz(pts[i]);var b:=xyz(pts[i+1])
		if not root.get_node("World").segment_clear(a,b,conservative_radius):
			print("registry blocks actual F5 segment ",pts[i]," → ",pts[i+1]);return false
		var n:=maxi(1,ceili(a.distance_to(b)/.35))
		for j in range(n+1):
			params.transform=Transform3D(Basis.IDENTITY,a.lerp(b,float(j)/n)+Vector3.UP*.89)
			var hits:=space.intersect_shape(params,4)
			if not hits.is_empty():
				print("actual capsule blocked at ",params.transform.origin," by ",hits[0].collider.name);return false
			physical_probes+=1
	return true

func _actual_paths(opened:bool)->bool:
	for road in l.walkways():
		if not opened and road.get("id",&"")==&"ruins_return":continue
		if not _capsules(road.points):return false
	# Actual final arena space, in addition to the pure no-decor guarantee.
	for i in 32:
		var end:Vector2=Vector2.from_angle(TAU*i/32)*(l.clearing_radius-conservative_radius)
		if not _capsules(PackedVector2Array([Vector2.ZERO,end])):return false
	return expect(physical_probes>100,"actual F5 physics capsules on declared paths and final arena radial floor, cumulative %d"%physical_probes)

func _quiet_loop(f:Dictionary)->bool:
	if f.is_empty():return true
	var approach:PackedVector2Array=f.approach
	if not await _hub_to(approach[0],true):return false
	if not await _walk_actual(approach,true,"approach generated quiet turn already carrying"):return false
	if not await _walk_actual(f.path,true,"real optional quiet branch carries same cat outward"):return false
	if not await _walk_actual(_rev(f.main),true,"return via connected original main road"):return false
	if not expect(journal.discovered_junctions().has(&"quiet_entry") and journal.discovered_junctions().has(&"quiet_rejoin") and game.pit.energy==0,"actually visited quiet junctions, no invented energy"):return false
	return await _walk_actual(_rev(approach),true,"bring same cat toward hub along quiet approach")

func _ordinary_branch(f:Dictionary,kind:String)->bool:
	var approach:PackedVector2Array=f.approach
	if not await _hub_to(approach[0],p.is_carrying()):return false
	if not await _walk_actual(approach,p.is_carrying(),"real "+kind+" approach"):return false
	if not p.is_carrying():
		if not await _carry_fixture():return false
	var hp:int=p.health.hp
	if kind=="watch":
		if not await _walk_actual(f.long,true,"living watch's optional bypass outward"):return false
		if not await _walk_actual(_rev(f.long),true,"same cat returns via watch bypass"):return false
		if not expect(is_instance_valid(guard) and guard.health.is_alive() and not guard.watch_alerted and p.health.hp==hp,"real watch bypass never forces combat or wounds held-carry route"):return false
	else:
		if not await _walk_actual(f.short,true,kind+" short physical lane outward"):return false
		if not await _walk_actual(_rev(f.long),true,kind+" alternative physical lane homeward"):return false
	for site:Dictionary in f.junctions:
		if not expect(journal.discovered_junctions().has(site.id),"real feet disclosed "+str(site.id)):return false
	return await _walk_actual(_rev(approach),true,"same captured cat returns through "+kind+" approach")

func _gate_branch(f:Dictionary)->bool:
	var gate:Node=get_first_node_in_group("ruins_return_gate")
	if not expect(is_instance_valid(gate) and not gate.opened,"actual closed ruins gate"):return false
	var approach:=PackedVector2Array()
	for road in l.paths:
		if road.zone==&"ruins":approach=PackedVector2Array([road.points[0],f.short[0]])
	if not await _hub_to(approach[0],p.is_carrying()):return false
	if not await _walk_actual(approach,p.is_carrying(),"actual closed-gate approach"):return false
	if not p.is_carrying():
		if not await _carry_fixture():return false
	var before_energy:int=game.pit.energy
	var serial:int=carry.serial
	# Deliberate real direct input into the closed grille (cannot use this
	# centreline before switching); then choose always-open bent road.
	var forward:Vector3=xyz(f.forward)
	var centre:Vector3=xyz(f.at)
	var goal:=centre+forward*1.6
	var stationary:=0
	for i in 750:
		if p.global_position.distance_to(goal)<.65:break
		var old:=p.global_position
		movement(goal-p.global_position)
		await ticks(1)
		stationary=stationary+1 if old.distance_to(p.global_position)<.015 else 0
		if stationary>22 and p.global_position.distance_to(centre)<2.0:break
	_stop_moving();await ticks(8)
	if not expect((p.global_position-centre).dot(forward)<-.2 and not gate.opened and p.is_carrying(),"closed dynamic doorway physically stops actual carrier"):return false
	if not await _walk_actual(PackedVector2Array([f.short[0]]),true,"return from blocked aperture to fork"):return false
	var before:=distance
	if not await _walk_actual(f.long,true,"always-open long gate approach with cat"):return false
	var long_dist:=distance-before
	if not await _walk_actual(PackedVector2Array([f.switch_at]),true,"local gate switch approached with load"):return false
	await ticks(72)
	if not expect(gate.opened and game.pit.energy==before_energy and carry.serial==serial and p.is_carrying(),"actual local held switch opens once, no energy or dropped cat"):return false
	if not expect(_capsules(f.short),"opened shortcut clear to conservative physical capsule"):return false
	if not await _walk_actual(PackedVector2Array([f.short[-1]]),true,"return to outer fork on open road"):return false
	before=distance
	if not await _walk_actual(_rev(f.short),true,"same cat returns through actual unlocked gate"):return false
	if not expect(distance-before+2.0<long_dist and gate.opened and journal.discovered_junctions().has(&"ruins_gate"),"real gate cuts travel distance, discovered only on reaching switch"):return false
	return await _walk_actual(_rev(approach),true,"same load returns toward actual altar")

func _journey()->void:
	if not expect(_isolated(),"isolated normal configured F5 only"):return
	root.size=Vector2i(850,480) if OS.get_environment("PURRITUAL_JOURNEY_LANGUAGE")=="ru" else Vector2i(1280,720)
	run_state=root.get_node("RunState");language=root.get_node("Language")
	requested_language=OS.get_environment("PURRITUAL_JOURNEY_LANGUAGE")
	await ticks(3)
	game=await arrival(MAIN)
	p=game.player;l=game.get_node("World").layout;journal=game.get_node("PilgrimMapState")
	var guide:Node=game.get_node("FirstRunGuide")
	if language.current!=requested_language:
		if not await click(guide._language):return
	if not await click(guide._skip):return
	if not await hunt(game):return
	var seed_id:int=l.seed
	var mode:=""
	match seed_id:
		42:mode="forest"
		83:mode="swamp"
		3:mode="watch"
		6:mode="gate"
		_:expect(false,"use one of the four QA seeds");return
	if not expect(run_state.is_ordinary_clearing() and l.expanded_run and language.current==requested_language and game.pit.energy==0 and journal.discovered_junctions().is_empty(),"normal run, starting energy and no known junctions"):return
	var roads:=[]
	for road:Dictionary in l.paths+l.links:roads.append(road.points)
	if not expect(journal.overview_roads()==roads,"fresh atlas contains eight base roads only, not optional routes or undiscovered targets"):return
	var source:CapsuleShape3D=p.get_node("Collision").shape
	var cat_scene:Node=load("res://scenes/entities/cat.tscn").instantiate()
	var cat_shape:CapsuleShape3D=cat_scene.get_node("Collision").shape
	var anchor:Vector3=p.carry_anchor.position
	conservative_radius=maxf(source.radius,Vector2(anchor.x,anchor.z).length()+cat_shape.radius)
	cat_scene.free()
	if not expect(is_equal_approx(source.radius,root.get_node("Balance").player_radius()) and conservative_radius>=source.radius,"actual F5 player body and measured conservative carried envelope"):return
	if not await _actual_paths(false):return
	if mode=="watch":
		# A real normal wave-budget patrol, not an injected enemy.
		for i in 1000:
			guard=get_first_node_in_group("graveyard_sentry")
			if is_instance_valid(guard):break
			await ticks(1)
		if not expect(is_instance_valid(guard) and game.waves.spawned>0,"living sentry assigned through ordinary director budget"):return
	game.waves.set_physics_process(false)
	for e in get_nodes_in_group("enemies"):
		if e!=guard:e.queue_free()
	await ticks(4)
	root.get_node("Events").offering_made.connect(func(receipt:Dictionary):offered.append(receipt.duplicate(true)))
	# Capture an ordinary actual cat at the initial hub before ALL movement
	# on the outward expedition. The declared position fixture is cat-only;
	# every approach, both branch walks and homeward journey carry this cat.
	if not await _carry_fixture():return
	# Two reproducible quiet seeds independently traverse both of their
	# generated loops carrying the same cat, before clearing their district.
	if seed_id in [3,6]:
		var quiet:Dictionary=l.get("quiet_branch") if "quiet_branch" in l else {}
		if not expect(not quiet.is_empty(),"known seed has a genuine generated quiet branch"):return
		if not await _quiet_loop(quiet):return
	match mode:
		"forest":
			if not await _ordinary_branch(l.forest_shortcut,mode):return
		"swamp":
			if not await _ordinary_branch(l.swamp_crossing,mode):return
		"watch":
			if not await _ordinary_branch(l.graveyard_watch,mode):return
		"gate":
			if not await _gate_branch(l.ruins_gate):return
	if not expect(p.is_carrying() and is_instance_valid(carry) and offered.is_empty() and game.pit.energy==0 and journal.overview_roads()==roads,"same original load returns to safe altar approach; no hidden map roads/no premature energy"):return
	var serial:int=carry.serial
	var throw_radius:=6.5*float(carry.definition.throw_multiplier)
	var inward:=Vector2(p.global_position.x,p.global_position.z).normalized()*throw_radius
	if not await _walk_actual(PackedVector2Array([inward]),true,"turn inward along final actual approach"):return
	await ticks(8);await key(KEY_E)
	for i in 180:
		if not offered.is_empty():break
		await ticks(1)
	if not expect(offered.size()==1 and int(offered[0].id)==serial and offered[0].source==&"manual_throw" and not p.is_carrying() and game.pit.energy>0 and run_state.ledger.offerings==1 and run_state.ledger.deliveries==1,"real ballistic offering exact original cat, one manual receipt and credit"):return
	print("Connectivity expedition %d %s: %.2fm active input, %.2fs, actual capsule probes %d"%( [seed_id,mode,distance,float(frames)/60,physical_probes]))
	print("checks: %d    failures: 0\nRESULT: ALL PASS (%d)"%[checks,seed_id]);quit(0)
