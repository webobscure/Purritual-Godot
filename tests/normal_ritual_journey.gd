class_name NormalRitualJourneyTree
extends "res://tests/newcomer_journey.gd"
## 060: real normal timer and real E/carry/ballistic/manual receipt in RUN.
## No forced species/position/stats, no kill or removal to free a population slot.
## Explicit test-only progress checkpoints use the existing pit.add_energy
## (not a fabricated ledger offering) between genuine early/mid/late rescues.
## Enemy pressure is isolated after HUNT, and real mandatory blessings are
## answered with choices irrelevant to ordinary Normal capture/energy.
const TARGET:=155
const CAP:=11
const NORMAL:=&"normal_cat"
var game:Node
var w:Node
var p:CharacterBody3D
var target:Node3D
var births:Dictionary={}
var caught:Array[int]=[]
var thrown:Array[int]=[]
var accepted:Array[int]=[]
var chosen_blessings:Array[StringName]=[]
var max_population:=0
var invalid_birth:=false
var seed:int
var carried_m:=0.0
var checkpoints:Array[int]=[]
var actual_credit:=0

func _birth(cat:Node3D)->void:
	var count:int=game.spawner.alive_count()
	max_population=maxi(max_population,count)
	var zone:StringName=w.zone_at(cat.global_position)
	births[cat.serial]={"object":cat.get_instance_id(),"id":cat.definition.id,"zone":zone,"at":cat.global_position}
	invalid_birth=invalid_birth or count>CAP or not cat.definition.implemented \
		or not cat.definition.unlocked_by_default or not cat.definition.can_spawn_in(zone) or cat.get_meta(&"omen_target",false)
	print("NORMAL BALANCE BIRTH serial=",cat.serial," kind=",cat.definition.id," zone=",zone," count=",count," at=",cat.global_position)

func _xy(v:Vector3)->Vector2:return Vector2(v.x,v.z)
func _xyz(v:Vector2)->Vector3:return Vector3(v.x,0,v.y)
func _drive(d:Vector2)->void:
	for a in ["move_left","move_right","move_up","move_down"]:Input.action_release(a)
	if absf(d.x)>.001:Input.action_press("move_right" if d.x>0 else "move_left",absf(d.x))
	if absf(d.y)>.001:Input.action_press("move_down" if d.y>0 else "move_up",absf(d.y))

func _steer(diff:Vector2)->Vector2:
	if diff.length()<.05:return Vector2.ZERO
	var toward:=diff.normalized()
	for angle:float in [0.,.42,-.42,.85,-.85,1.3,-1.3,1.8,-1.8,2.4,-2.4]:
		var d:=toward.rotated(angle)
		if w.segment_clear(p.global_position,p.global_position+_xyz(d*minf(1.3,diff.length())),.46):return d
	return toward

func _ordinary(c:Node3D)->bool:
	return is_instance_valid(c) and not c.is_queued_for_deletion() and c.definition.id==NORMAL \
		and births.has(c.serial) and births[c.serial].object==c.get_instance_id() and not accepted.has(c.get_instance_id()) \
		and not c.get_meta(&"omen_target",false) and c.is_available()

func _nearest_normal()->Node3D:
	var best:Node3D
	var dist:=INF
	for c:Node3D in get_nodes_in_group("cats"):
		if not _ordinary(c):continue
		var d:=p.global_position.distance_squared_to(c.global_position)
		# Prefer a direct path when two ordinary candidates are similarly near.
		if not w.segment_clear(p.global_position,c.global_position,.46):d+=25.
		if d<dist:dist=d;best=c
	return best

func _hunt_normal()->bool:
	target=null
	for i in 2700:
		if p.is_carrying():
			_drive(Vector2.ZERO)
			return p._carried_cat==target
		if not p.health.is_alive():break
		if not _ordinary(target) or (i%120==0 and p.catch_target()==null):
			target=_nearest_normal()
		# E only when the game's own candidate is a legitimate ordinary cat.
		var ready:Node3D=p.catch_candidate()
		if _ordinary(ready) and p.catch_target()==null:
			target=ready
			_drive(Vector2.ZERO)
			await key(KEY_E)
		elif is_instance_valid(target):
			var diff:=_xy(target.global_position-p.global_position)
			_drive(_steer(diff)*clampf(diff.length(),0.,1.) if diff.length()>.62 else Vector2.ZERO)
		else:_drive(Vector2.ZERO)
		await ticks(1)
	_drive(Vector2.ZERO)
	print("NO NORMAL CAPTURE ",p.global_position," population ",game.spawner.alive_count()," seen ",births)
	return false

func _go(goal:Vector2,limit:=1800)->bool:
	for i in limit:
		if not p.is_carrying() or p._carried_cat!=target:break
		var old:=p.global_position
		var diff:=goal-_xy(old)
		if diff.length()<.23:_drive(Vector2.ZERO);return true
		_drive(_steer(diff)*clampf(diff.length(),.27,1.))
		await ticks(1)
		carried_m+=p.global_position.distance_to(old)
	_drive(Vector2.ZERO)
	print("NORMAL RETURN BLOCK ",p.global_position," goal ",goal)
	return false

func _return_to_pit()->bool:
	var goal:=_xy(p.global_position).normalized()*5.45
	if await _go(goal,1100):return true
	# Terrain-only diagnostic navigation through the shipping road graph.
	# There are no position assignments or collision switches.
	var selected:Dictionary={}
	var index:=-1
	var best:=INF
	for path:Dictionary in w.layout.paths:
		var pts:PackedVector2Array=path.points
		for i in pts.size():
			var d:=_xy(p.global_position).distance_squared_to(pts[i])
			if d<best and w.segment_clear(p.global_position,_xyz(pts[i]),.46):
				best=d;selected=path;index=i
	if selected.is_empty():return false
	var road:PackedVector2Array=selected.points
	for i in range(index,-1,-1):
		if not await _go(road[i]):return false
	return await _go(road[0].normalized()*5.45)

func _answer_blessings()->bool:
	var screen:Node=game.blessing_screen
	for i in 200:
		if not screen.is_open() and run_state.ledger.ready==0:
			if not paused:return true
		if screen.is_open() and not screen._closing and not screen.offers.is_empty():
			var chosen:=-1
			# No active benefit for this test: never pick snare, a new hunt
			# blessing or conditional energy. Scent is presentation only; every
			# alternative below affects a kind absent from accepted receipts,
			# enemies (disabled), or repeats a non-existent previous effect.
			for id in [&"ghost_whisperer",&"heavy_devotion",&"consecrated_ground",&"salt_circle",&"warding_bell",&"the_pit_remembers",&"scent_of_the_offered"]:
				for j in screen.offers.size():
					if chosen<0 and screen.offers[j].id==id:chosen=j
			if chosen<0:return false
			var id:StringName=screen.offers[chosen].id
			await key([KEY_1,KEY_2,KEY_3][chosen])
			chosen_blessings.append(id)
			print("NORMAL BALANCE mandatory actual non-energy blessing ",id)
			await key(KEY_ENTER) # finish already selected tablet's fall
		await ticks(1)
	return false

func _deliver(phase:String)->bool:
	var before:int=game.pit.energy
	var n:=receipts.size()
	if not expect(run_state.value(&"ritual_energy_gain")==1.0 and game.spawner.max_alive==11 and not invalid_birth,"stock energy and cap during "+phase):return false
	if not expect(await _hunt_normal(),"actual unforced normal capture "+phase):return false
	var serial:int=target.serial
	var obj:=target.get_instance_id()
	if not expect(births[serial].object==obj and caught.back()==obj and target.definition.ritual_energy==3 and target.definition.sacrifice_effect==&"","same real timer-born Normal, worth 3 without effect"):return false
	var previous_m:=carried_m
	if not expect(await _return_to_pit() and carried_m-previous_m>.4 and game.pit.energy==before,"same Normal physically carried into real throw range, no free energy"):return false
	await key(KEY_E)
	if not expect(not p.is_carrying() and thrown.back()==obj,"actual E ballistic throw of same serial"):return false
	for i in 180:
		if receipts.size()>n:break
		await ticks(1)
	if not expect(receipts.size()==n+1,"one actual accepted receipt"):return false
	var r:Dictionary=receipts[n]
	var credit:=mini(3,TARGET-before)
	if not expect(r.id==serial and r.species==NORMAL and r.source==&"manual_throw" and r.manual \
		and r.before==before and r.after==before+credit and r.energy==3 and r.reward_labels.is_empty() \
		and game.pit.energy==r.after and accepted.back()==obj and run_state.ledger.has_offering(serial) \
		and run_state.ledger.deliveries==n+1,"real manual receipt commits exact bounded credit +%d at %d→%d"%[credit,before,r.after]):return false
	actual_credit+=credit
	print("NORMAL BALANCE OFFER phase=",phase," serial=",serial," actual=",credit," raw=",r.energy," carry_m=",carried_m-previous_m," progress=",r.after)
	if game.pit.energy<TARGET and not expect(await _answer_blessings(),"mandatory real blessing if owed answered without any energy bonus"):return false
	return true

func _checkpoint(amount:int)->bool:
	# The only resource fixture: jump progress BETWEEN genuine receipts, via
	# the existing non-offering add_energy path. Explicitly not a natural run.
	var before:int=game.pit.energy
	var deliveries:int=run_state.ledger.deliveries
	var offered:int=run_state.ledger.offerings
	var n:=receipts.size()
	if amount<=before or amount>=TARGET:return false
	game.pit.add_energy(amount-before)
	checkpoints.append(amount-before)
	return expect(game.pit.energy==amount and run_state.ledger.deliveries==deliveries and run_state.ledger.offerings==offered \
		and receipts.size()==n,"TEST-ONLY stage checkpoint %d→%d: no fabricated ledger/receipt"%[before,amount])

func _journey()->void:
	if not expect(_isolated(),"disposable configured ordinary F5"):return
	root.size=Vector2i(850,480);await ticks(3)
	game=await arrival(MAIN)
	if game==null:return
	w=root.get_node("World");p=game.player;run_state=root.get_node("RunState");language=root.get_node("Language");events=root.get_node("Events")
	seed=run_state.run_seed
	requested_language="en" if seed%2==0 else "ru"
	var guide:=get_first_node_in_group("first_run_guide")
	if language.current!=requested_language and not await click(guide._language):return
	events.cat_spawned.connect(_birth)
	events.cat_captured.connect(func(c:Node3D):caught.append(c.get_instance_id()))
	events.cat_thrown.connect(func(c:Node3D):thrown.append(c.get_instance_id()))
	events.cat_sacrificed.connect(func(c:Node3D,_amount:int):accepted.append(c.get_instance_id()))
	events.offering_made.connect(func(r:Dictionary):receipts.append(r.duplicate(true)))
	if not await click(guide._skip) or not await hunt(game):return
	game.waves.active=false
	game.enemy_spawner.clear()
	var route:=get_first_node_in_group("ordinary_omen_route")
	if not expect(w.layout.expanded_run and game.pit.energy==0 and game.pit.target_energy==155 and game.spawner._enabled and game.spawner.max_alive==11 \
		and is_instance_valid(route) and route.wants_population_slot() and game.spawner._regular_population_cap()==10,"actual RUN, optional marked-route slot stays reserved even with no seal selected"):return
	var stats:Dictionary=run_state.stats.snapshot()
	var hp:int=p.health.hp
	# Full long hub loiter: ordinary timer fills its ten allowed slots but
	# never consumes the reserved marked-cat slot. All actors remain live.
	for i in 4400:
		if game.spawner.alive_count()==10:break
		await ticks(1)
	if not expect(game.spawner.alive_count()==10 and max_population==10 and _nearest_normal()!=null,"actual capped loiter fills ten ordinary cats, a reachable Normal still exists; one marked slot reserved"):return
	var loiter_births:=births.size()
	await ticks(360)
	if not expect(game.spawner.alive_count()==10 and births.size()==loiter_births and not invalid_birth and route.wants_population_slot(),"another six game seconds at ordinary cap: no extra spawn or lost reservation"):return
	for i in 2:
		if not await _deliver("early"):return
	if not _checkpoint(77):return
	for i in 2:
		if not await _deliver("mid"):return
	if not _checkpoint(148):return
	for i in 3:
		if not await _deliver("late"):return
	if not expect(receipts.size()==7 and actual_credit==19 and checkpoints==[71,65] and actual_credit+checkpoints[0]+checkpoints[1]==155 \
		and caught.size()==7 and thrown.size()==7 and accepted.size()==7 and run_state.ledger.offerings==7 \
		and p.health.hp==hp and run_state.stats.snapshot()==stats and not invalid_birth and max_population<=11,"seven genuine Normal-only offerings; exact 19 real credits +136 fixture credits, stock HP/stats"):return
	if not expect(game.pit.energy==155 and run_state.ledger.closed and receipts.back().before==154 and receipts.back().after==155 and receipts.back().energy==3,"last Normal clips to one actual energy; ledger closed without rare or bonus"):return
	for i in 250:
		if game.flow.state_name()=="BOSS_SUMMON":break
		await ticks(1)
	if not expect(game.flow.state_name()=="BOSS_SUMMON" and not game.spawner._enabled and game.pit.energy==155,"actual BOSS_SUMMON reached and cat timer stopped"):return
	print("NORMAL BALANCE seed=",seed," locale=",requested_language," actual_credit=",actual_credit," fixture=",checkpoints," births=",births.size()," peak=",max_population," walked_m=",carried_m," selected=",chosen_blessings)
	print("checks: %d    failures: 0\nRESULT: ALL PASS (%d)"%[checks,seed]);quit(0)
