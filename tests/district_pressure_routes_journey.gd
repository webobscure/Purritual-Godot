class_name DistrictPressureRoutesJourneyTree
extends "res://tests/forest_windfall_journey.gd"
## Ordinary F5, one genuine cat birth and one late-clock sample. Only the
## selected timer-born cat's initial position is a fixture. The player walks
## generated roads, uses E for each catch and throw, and never gets HP, XP,
## perks, enemies, attack times, targets, geometry or RNG injected.
const ZONES := [&"forest",&"swamp",&"graveyard",&"ruins"]
const IDS := [&"forest_rootsnarer",&"marsh_lantern",&"graveyard_bellringer",&"ruins_sentinel"]
const SEEDS := [42,83,3,6]
var game:Node
var p:CharacterBody3D
var world:Node
var waves:Node
var seed_index:int
var cat_births:Dictionary={}
var native_births:Dictionary={}
var native_nodes:Array[Node3D]=[]
var cat_id:int
var cat_serial:int
var catch_ids:Array[int]=[]
var throw_ids:Array[int]=[]
var missed:=0
var accepted_ids:Array[int]=[]
var wounds:Array[Dictionary]=[]
var commitments:Dictionary={}
var pressure:Dictionary={}
var native_seen:=0
var max_alive:=0
var mature_births:=0
var stock_hp:int
var observed_mud:=false
var stage:="early"

func _birth(e:Node3D)->void:
	if not waves.active or waves.run_time<(240.0 if seed_index==3 else 300.0):return
	mature_births+=1
	max_alive=maxi(max_alive,game.enemy_spawner.alive_count())
	if e.definition.id!=IDS[seed_index]:return
	var z:StringName=world.zone_at(e.global_position)
	var row:Dictionary={"serial":e.serial,"zone":z,"time":waves.run_time,"at":e.global_position,"gap":p.global_position.distance_to(e.global_position),"legal":world.is_free(e.global_position,e.definition.body_radius()+.19),"visible":waves.is_visible(e.global_position),"carry":p.is_carrying()}
	native_births[e.serial]=row
	native_nodes.append(e)
	print("NATIVE BIRTH ",row)

func _held()->bool:
	return is_instance_valid(carry) and carry.get_instance_id()==cat_id and carry.serial==cat_serial and carry.get_parent()==p.carry_anchor and p.is_carrying()

func _release_moves()->void:
	for action in ["move_left","move_right","move_up","move_down"]:Input.action_release(action)

func _drive(cmd:Vector2)->void:
	_release_moves()
	if absf(cmd.x)>.001:Input.action_press("move_right" if cmd.x>0 else "move_left",absf(cmd.x))
	if absf(cmd.y)>.001:Input.action_press("move_down" if cmd.y>0 else "move_up",absf(cmd.y))

func _pos()->Vector2:return Vector2(p.global_position.x,p.global_position.z)

func _tick()->void:
	await ticks(1)
	if paused and game.flow.state_name()=="HUNT":await key(KEY_1)

func _observe()->void:
	if not is_instance_valid(p) or not waves.active or not _held():return
	if world.layout.swamp_speed_factor(p.global_position)<1:observed_mud=true
	for e in native_nodes:
		if not is_instance_valid(e) or e.is_dead() or e.is_queued_for_deletion():continue
		var serial:int=e.serial
		if e.global_position.distance_to(p.global_position)<7.5:native_seen+=1
		if not commitments.has(serial) and e.state_name()=="WINDUP":
			var centre:Vector3=e._root_snare.center if seed_index==0 else p.global_position
			var kind:StringName=e.windup_kind()
			if kind!=[&"root_snare",&"marsh_lantern",&"bell_summon",&"melee"][seed_index]:continue
			commitments[serial]={"kind":kind,"strikes":e.strike_count(),"start":p.global_position,"center":centre,"time":waves.run_time,"hp":p.health.hp,"echoes":e.bell_summons if seed_index==2 else 0}
			print("COMMIT ",serial," ",commitments[serial])
		if not commitments.has(serial) or not pressure.is_empty():continue
		var mark:Dictionary=commitments[serial]
		if e.strike_count()<=mark.strikes:continue
		var valid:=false
		var result:String=e.last_strike
		match seed_index:
			0,3:valid=result in ["hit","out_of_reach","out_of_arc","blocked_wall","obstructed"]
			1:
				var islands:=get_first_node_in_group("marsh_islands")
				if is_instance_valid(islands):
					for site:Dictionary in islands.snapshot():
						if site.owner_serial==serial and site.phase==&"active" and site.view.is_visible_in_tree():
							valid=p.global_position.distance_to(site.at)>site.radius or wounds.any(func(x):return x.serial==serial)
							result="active island, distance %.2f / %.2f"%[p.global_position.distance_to(site.at),site.radius]
			2:
				valid=e.bell_summons>mark.echoes and is_instance_valid(e.bell_summon.live_echo())
				result="echo born in shared budget"
		if valid:
			pressure={"serial":serial,"kind":mark.kind,"result":result,"time":waves.run_time,"moved":p.global_position.distance_to(mark.start),"hp":p.health.hp}
			print("PRESSURE ",pressure)

func _walk_loaded(goal:Vector2, loaded:bool, limit:=1800)->bool:
	for i in limit:
		if not p.health.is_alive() or (loaded and not _held()):break
		var diff:=goal-_pos()
		if diff.length()<.24:
			_release_moves();return true
		var cmd:=diff.normalized()*clampf(diff.length(),.25,1.0)
		_drive(cmd)
		if seed_index==3 and loaded and i%8==0:await _ruins_defend(cmd)
		await _tick()
	_release_moves()
	print("walk blocked or lost cat ",p.global_position," goal ",goal," hp ",p.health.hp," carry ",p.is_carrying())
	return false

func _route(points:PackedVector2Array,loaded:bool)->bool:
	for at:Vector2 in points:
		if not await _walk_loaded(at,loaded):return false
	return true

func _cat_catch(limit:=950)->bool:
	for i in limit:
		if _held():
			_release_moves();return true
		if not is_instance_valid(carry) or not p.health.is_alive():break
		var diff:=Vector2(carry.global_position.x,carry.global_position.z)-_pos()
		_drive(diff.normalized()*clampf(diff.length(),0.,1.0) if diff.length()>.62 else Vector2.ZERO)
		if p.catch_candidate()==carry and p.catch_target()==null:
			await key(KEY_E)
		await _tick()
	_release_moves()
	print("catch failed ",p.global_position," cat ",carry.global_position if is_instance_valid(carry) else "gone"," hp=",p.health.hp)
	return false

# Normal cursor ritual input against an actual nearby non-native flanker.
# No casts are injected through the combat system, and never target the native
# witness before its genuine wind-up has had a chance to resolve.
func _ruins_defend(wish:Vector2)->void:
	var nearest:Node3D
	var best:=5.0
	for f:Node3D in game.enemy_spawner.alive():
		if f.definition.id==IDS[seed_index]:continue
		var d:=p.global_position.distance_to(f.global_position)
		if d<best and world.segment_clear(p.global_position,f.global_position,.18):
			nearest=f;best=d
	if not is_instance_valid(nearest):return
	if p.ritual_cast.is_available():
		var cam:=root.get_camera_3d()
		var at:=nearest.global_position
		if not cam.is_position_behind(at) and root.get_visible_rect().has_point(cam.unproject_position(at)):
			var mouse:=root.get_final_transform()*cam.unproject_position(at)
			for down in [true,false]:
				var ev:=InputEventMouseButton.new()
				ev.button_index=MOUSE_BUTTON_RIGHT;ev.position=mouse;ev.global_position=mouse;ev.pressed=down
				Input.parse_input_event(ev);Input.flush_buffered_events()
				await _tick()
	if best<2.1 and wish.length()>.9 and p.dash_available() and _held():
		var facing:Vector3=-p.model_root.global_transform.basis.z
		if Vector2(facing.x,facing.z).dot(wish)>.85 and world.segment_clear(p.global_position,p.global_position+xyz(wish*3.0),.7):
			await key(KEY_SHIFT)

func _local_pressure(home:Vector2,outer:Vector2)->bool:
	var wait_goal:=outer
	var gate:Script=load("res://scripts/enemy/passage_pressure.gd")
	for i in 4200:
		if not pressure.is_empty():
			_release_moves();return true
		if not _held() or not p.health.is_alive():break
		# During natural windup, follow the ordinary walkable witness. No
		# displacement override, dash charge, custom safety or attack change.
		var evading:=false
		for e in native_nodes:
			if not is_instance_valid(e) or e.state_name()!="WINDUP" or not commitments.has(e.serial):continue
			if seed_index not in [0,3]:continue
			var w:Dictionary=gate.escape(p,gate.snapshot(self,p.global_position))
			if w.get("allowed",false) and (w.dir as Vector2).length()>.1:
				_drive(w.dir)
				print("live walking witness ",w.dir," duration ",w.duration)
				for t in ceili(float(w.duration)*60.):
					if not _held() or not p.health.is_alive():break
					await _tick()
				_release_moves()
				evading=true
				break
		if evading:continue
		var goal:=wait_goal
		# Approach a nearby real native enemy without walking into its model.
		var target:Node3D
		var best:=INF
		for e in native_nodes:
			if not is_instance_valid(e) or e.is_dead() or e.is_queued_for_deletion():continue
			var d:=e.global_position.distance_to(p.global_position)
			if d<best and d<(22 if seed_index==3 else 12) and world.segment_clear(p.global_position,e.global_position,.5):best=d;target=e
		if is_instance_valid(target):
			var diff:=Vector2(target.global_position.x,target.global_position.z)-_pos()
			var range_m:float=[4.3,4.7,3.8,1.6][seed_index]
			if diff.length()>range_m+.4:goal=_pos()+diff.normalized()*3.4
			elif diff.length()<range_m-.6:goal=_pos()-diff.normalized()*3.4
			else:goal=_pos()
		elif _pos().distance_to(goal)<.5:
			wait_goal=home if wait_goal==outer else outer
			goal=wait_goal
		var wish:=goal-_pos()
		var cmd:=wish.normalized() if wish.length()>.3 else Vector2.ZERO
		# Walk away from a close minor flank when waiting for a specialist.
		if not is_instance_valid(target):
			for f:Node3D in game.enemy_spawner.alive():
				if f.global_position.distance_to(p.global_position)<1.9:
					var away:=(_pos()-Vector2(f.global_position.x,f.global_position.z)).normalized()
					if world.segment_clear(p.global_position,p.global_position+xyz(away*2.),.6):cmd=away
		_drive(cmd)
		if seed_index==3 and i%8==0:await _ruins_defend(cmd)
		await _tick()
	_release_moves()
	print("pressure failure hp ",p.health.hp," held ",_held()," births ",mature_births," native ",native_births," commits ",commitments," pos ",p.global_position," wounds ",wounds)
	return false

func _journey()->void:
	if not expect(_isolated(),"real F5 on a disposable profile"):return
	root.size=Vector2i(850,480)
	await ticks(3)
	game=await arrival(MAIN)
	if game==null:return
	var guide:=get_first_node_in_group("first_run_guide")
	world=root.get_node("World");seed_index=SEEDS.find(world.layout.seed)
	if not expect(seed_index>=0,"four deterministic independent routes"):return
	requested_language="en" if seed_index%2==0 else "ru"
	language=root.get_node("Language")
	if language.current!=requested_language and not await click(guide._language):return
	# Signals before HUNT starts: a fixture cannot pretend to be a timed cat.
	waves=game.waves;p=game.player;events=root.get_node("Events");run_state=root.get_node("RunState")
	events.cat_spawned.connect(func(c:Node3D):cat_births[c.serial]={"id":c.get_instance_id(),"species":c.definition.id})
	events.enemy_spawned.connect(_birth)
	events.cat_captured.connect(func(c:Node3D):catch_ids.append(c.get_instance_id()))
	events.cat_thrown.connect(func(c:Node3D):throw_ids.append(c.get_instance_id()))
	events.cat_throw_missed.connect(func(_r:int):missed+=1)
	events.cat_sacrificed.connect(func(c:Node3D,_value:int):accepted_ids.append(c.get_instance_id()))
	events.offering_made.connect(func(r:Dictionary):receipts.append(r.duplicate(true)))
	p.health.damaged.connect(func(amount:int,remain:int,s:Node):wounds.append({"amount":amount,"hp":remain,"serial":s.serial if is_instance_valid(s) and "serial" in s else -1,"stage":stage}))
	if not await click(guide._skip) or not await hunt(game):return
	stock_hp=p.health.max_hp
	if not expect(world.layout.expanded_run and waves.active and waves.allowed_kinds.is_empty() and p.auto_attack,"ordinary expanded HUNT, stock autoattack and no diagnostic allow-list"):return
	physics_frame.connect(_observe)
	var layout:WorldLayout=world.layout
	var route:Dictionary=[layout.forest_shortcut,layout.swamp_crossing,layout.graveyard_watch,layout.ruins_gate][seed_index]
	if not expect(not route.is_empty(),"real generated feature "+String(ZONES[seed_index])):return
	var approach:PackedVector2Array=route.get("approach",PackedVector2Array())
	var outbound:PackedVector2Array=route.long.duplicate()
	var direct:PackedVector2Array=route.short.duplicate()
	if seed_index==3:
		for road:Dictionary in layout.paths:
			if road.zone==ZONES[seed_index]:
				approach=PackedVector2Array([road.points[0],direct[0]])
				# The old road runs past the junction to a deeper, native section.
				outbound.append(road.points[-1])
	if not expect(await _route(approach,false) and await _route(outbound,false),"walked actual approach and real alternate trail to the outer fork, normal waves alive"):return
	print("AT FORK ",p.global_position," age ",waves.run_time," cats ",cat_births," hp ",p.health.hp)
	# Choose a real, ordinary timer-born cat. Only its initial position moves;
	# personality, species, stamina, and ability timers stay natural.
	for c:Node3D in get_nodes_in_group("cats"):
		if c.is_available() and cat_births.has(c.serial) and c.definition.id==&"normal_cat":carry=c;break
	if not expect(is_instance_valid(carry),"real timer-born Normal Cat available"):return
	cat_id=carry.get_instance_id();cat_serial=carry.serial
	var cat_dir:Vector2=(direct[0]-direct[-1]).normalized()
	if seed_index==3:cat_dir=(outbound[-2]-outbound[-1]).normalized()
	var at:=p.global_position+xyz(cat_dir*.60)
	if not expect(world.is_free(at,.40) and cat_births[cat_serial].id==cat_id,"position-only cat fixture on free real trail, same serial "+str(cat_serial)):return
	carry.teleport_to(at)
	if not expect(await _cat_catch() and catch_ids==[cat_id],"real E capture of the exact timer-born cat"):return
	stage="mature"
	# Ruins uses an earlier late-clock window: Sentinel is already eligible
	# (195s) but a four-minute hunt has fewer accumulated enemies. The other
	# three districts retain the mature 300s fixture. No budget or RNG edit.
	waves.run_time=240. if seed_index==3 else 300.
	# The ruins' direct return gate is still closed. Do not send the driver
	# into the grille: pace the open old road on the outer side instead.
	var pressure_home:Vector2=direct[0]
	var pressure_outer:Vector2=direct[-1]
	if seed_index==3:
		pressure_home=outbound[-2]
		pressure_outer=outbound[-1]
	if not expect(await _local_pressure(pressure_home,pressure_outer),"natural native windup and resolved pressure while holding same cat"):return
	var birth:Dictionary=native_births[pressure.serial]
	if not expect(birth.zone==ZONES[seed_index] and birth.legal and not birth.visible and birth.gap>=waves.SPAWN_RING.x-.02 and birth.gap<=waves.SPAWN_RING.y+.02 and birth.carry and native_seen>0,"naturally born native actor from legal offscreen ring actually pressured carrier"):return
	if not expect(p.health.hp>0 and p.health.max_hp==stock_hp and _held(),"stock HP and same cat survived actual native pressure"):return
	stage="home"
	var back:=direct.duplicate();back.reverse()
	if seed_index==3:
		back=outbound.duplicate();back.reverse()
	if not expect(await _route(back,true),"same cat crossed the actual return passage under continuing waves"):return
	if seed_index==1:
		if not expect(observed_mud,"actual swamp mud crossed with same cat"):return
	approach.reverse()
	if not expect(await _route(approach,true),"walked original approach back to clearing with same cat"):return
	var radial:=approach[-1].normalized()
	if not expect(await _walk_loaded(radial*10.0,true),"carried back to genuine pit approach"):return
	if seed_index==0:
		# Throw away from the pit, then walk to recover the same airborne cat.
		if not expect(await _walk_loaded(radial*12.0,true),"deliberately face away from pit"):return
		var energy:int=game.pit.energy
		await key(KEY_E)
		for i in 150:
			if missed>0:break
			await _tick()
		if not expect(throw_ids==[cat_id] and missed==1 and is_instance_valid(carry) and carry.is_available() and game.pit.energy==energy and receipts.is_empty() and run_state.ledger.offerings==0,"ordinary ballistic miss, same cat landed, no offering resources"):return
		if not expect(await _cat_catch() and catch_ids==[cat_id,cat_id],"walk and recatch the same missed cat by E"):return
		if not expect(await _walk_loaded(radial*10.0,true),"same recovered cat returns toward pit"):return
	if not expect(await _walk_loaded(radial*5.45,true),"walk facing the actual pit, stock offering aim"):return
	await key(KEY_E)
	for i in 150:
		if receipts.size()>0:break
		await _tick()
	if not expect(receipts.size()==1 and receipts[0].id==cat_serial and receipts[0].source==&"manual_throw" and accepted_ids==[cat_id] and run_state.ledger.offerings==1 and run_state.ledger.deliveries==1 and game.pit.energy==receipts[0].energy and game.pit.energy>0,"exactly one genuine manual offering of the original cat with matching energy and ledger"):return
	if not expect(mature_births>1 and waves.active and waves.allowed_kinds.is_empty() and max_alive<=waves.HARD_CAP and waves.max_spawned_in_a_tick<=waves.MAX_PER_TICK and p.health.is_alive(),"ordinary waves kept spawning throughout route, no disabled AI or injected health"):return
	print("ROUTE SUMMARY seed=",layout.seed," zone=",ZONES[seed_index]," cat=",cat_serial," pressure=",pressure," HP=",p.health.hp," births=",mature_births," max alive=",max_alive," wounds=",wounds," energy=",game.pit.energy," misses=",missed)
	print("checks: %d    failures: 0\nRESULT: ALL PASS (%d)"%[checks,layout.seed]);quit(0)
