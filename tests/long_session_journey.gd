class_name LongSessionJourneyTree
extends "res://tests/normal_ritual_journey.gd"
## 094: one actual ordinary F5 process, 25 terminal runs/native R restarts,
## 26th fresh HUNT. Five repeated seed/route cohorts expose live-object leaks,
## not differences in the amount of authored scenery. Bounded actual timer
## cats + input E, meter fixture, accepted Health terminal fixtures. Placement
## fallback is separately disclosed; this is a lifecycle test, not a balance run.
const COHORTS:=[
	{"seed":15,"choice":0,"zone":&"swamp","boss":&"great_one"},
	{"seed":3,"choice":1,"zone":&"graveyard","boss":&"veiled_oracle"},
	{"seed":1,"choice":0,"zone":&"forest","boss":&"briar_regent"},
	{"seed":8,"choice":0,"zone":&"forest","boss":&"bengal_huntress"},
	{"seed":2,"choice":1,"zone":&"ruins","boss":&"lunar_guardian"},
]
const HISTORY:="user://run_history_test_094.json"
const ARCHIVE:="user://bestiary_test_094_long_session.json"
const TRIALS:="user://personal_trials_test_094.json"
const AUTOLOADS:=["Events","RunState","Language","Accessibility","Pause","AudioManager","InputSetup","ViewModes","HitStop","GamepadControls","World"]
const CONTROLLERS:=["LevelFlow","PauseMenu","HUD","CatSpawner","EnemySpawner","WaveDirector","ModalDirector","RitualPit","BestiaryRecorder","RunHistoryRecorder","ChallengeTracker","PilgrimMapState","FirstRunGuide","RunRecap","EnemyIntentMarks","CatThreats"]
var history:Node
var archive:Node
var trials:Node
var route:Node
var menu:Node
var roster:Script
var history_type:Script
var profile_type:Script
var initial_run:int
var run_index:int
var fixture:Dictionary
var old_ids:Array[int]=[]
var old_refs:Array[WeakRef]=[]
var old_names:Array[String]=[]
var samples:Dictionary={}
var history_expected:Array[Dictionary]=[]
var boss_bits:Dictionary={}
var states:Array[String]=[]
var boss_births:Array[int]=[]
var beats:Array[String]=[]
var terminal_values:Array[Dictionary]=[]
var deaths:=0
var wins:=0
var stale_events:=0
var starts:=0
var natural_count:=0
var placement_count:=0
var fixture_positioned:=false
var manual_count:=0
var terminal_count:=0
var route_count:=0
var distinct_bosses:Dictionary={}
var outcomes:Dictionary={"VICTORY":0,"DEFEAT":0}
var last_cat_id:int=-1
var last_serial:int=-1
var limit:=25

func _birth(cat:Node3D)->void:
	if not is_instance_valid(game) or not game.is_ancestor_of(cat) or run_state.run_number!=initial_run+run_index:
		stale_events+=1;return
	births[cat.serial]={"object":cat.get_instance_id(),"id":cat.definition.id,"zone":w.zone_at(cat.global_position),"at":cat.global_position,"marked":cat.get_meta(&"omen_target",false)}
	max_population=maxi(max_population,game.spawner.alive_count())

func _actor_event(actor:Node3D,kind:String)->void:
	if not is_instance_valid(game) or not game.is_ancestor_of(actor) or run_state.run_number!=initial_run+run_index:stale_events+=1;return
	match kind:
		"caught":caught.append(actor.get_instance_id())
		"thrown":thrown.append(actor.get_instance_id())
		"accepted":accepted.append(actor.get_instance_id())
		"boss":boss_births.append(actor.get_instance_id())

func _receipt(r:Dictionary)->void:
	if int(r.get("run",-1))!=run_state.run_number or run_state.run_number!=initial_run+run_index:stale_events+=1;return
	receipts.append(r.duplicate(true))

func _terminal(result:RefCounted)->void:
	terminal_values.append({"ordinal":run_index+1,"outcome":String(result.outcome),"elapsed_ms":result.elapsed_ms,"district_id":String(result.district_id),"offerings":result.offerings,"manual_deliveries":result.manual_deliveries,"boss_id":String(result.boss_id),"run_seed":str(result.run_seed),"run_mode":result.run_mode,"last_attacker":String(result.last_attacker),"last_wound":String(result.last_wound),"report_line":result.report_line})

func _reset_evidence()->void:
	births.clear();caught.clear();thrown.clear();accepted.clear();receipts.clear();states.clear();boss_births.clear();beats.clear();terminal_values.clear()
	deaths=0;wins=0;max_population=0;carried_m=0.;last_cat_id=-1;last_serial=-1;target=null;fixture_positioned=false

func _remember(obj:Object,label:String)->void:
	if is_instance_valid(obj):old_ids.append(obj.get_instance_id());old_refs.append(weakref(obj));old_names.append(label)

func _remember_old()->void:
	old_ids.clear();old_refs.clear();old_names.clear()
	_remember(game,"clearing")
	for name:String in CONTROLLERS:_remember(game.get_node_or_null(name),name)
	for n:Node in [p,route,game.flow.boss,game._kitten]:_remember(n,"actor/route")
	for n:Node in get_nodes_in_group("cats"):_remember(n,"loose cat")
	for obj:Object in [run_state.stats,run_state.experience,run_state.upgrades,run_state.blessings,run_state.ledger,run_state.ledger.harmony,run_state.leash,w.layout,history.profile,archive.profile,archive._delivery,trials.profile,game.flow.terminal_snapshot()]:_remember(obj,"run refcounted")
	if archive._delivery!=null:
		_remember(archive._delivery.queue,"old outbox");_remember(archive._delivery.adapter,"old preview sink")

func _old_gone()->bool:
	var retained:Array=[]
	for i in old_refs.size():
		if old_refs[i].get_ref()!=null or is_instance_id_valid(old_ids[i]):retained.append([old_names[i],old_ids[i]])
	old_refs.clear();old_ids.clear();old_names.clear() # do not count our own WeakRefs as a leak
	if not retained.is_empty():print("LONG 094 RETAINED ",str(retained))
	return retained.is_empty()

func _connection_signature()->Dictionary:
	var counts:Dictionary={};var invalid:Array=[]
	for name:String in AUTOLOADS:
		var singleton:=root.get_node_or_null(name)
		if singleton==null:continue
		for info:Dictionary in singleton.get_signal_list():
			var sig:StringName=info.name
			var list:Array=singleton.get_signal_connection_list(sig)
			counts[name+"/"+String(sig)]=list.size()
			for connection:Dictionary in list:
				var call:Callable=connection.callable
				var obj:Object=call.get_object()
				if not call.is_valid() or not is_instance_valid(obj):invalid.append([name,String(sig),"invalid callable"])
				elif obj is Node and (not obj.is_inside_tree() or obj.is_queued_for_deletion() or (obj!=root and not root.is_ancestor_of(obj))):invalid.append([name,String(sig),str(obj)])
	return {"counts":counts,"invalid":invalid}

func _node_count(n:Node)->int:
	var total:=1
	for c:Node in n.get_children(true):total+=_node_count(c)
	return total

func _sample()->bool:
	# Same seed, settled HUNT paused at the same menu checkpoint; object counts
	# include real Godot live Objects/resources, not estimated megabytes or RSS.
	await ticks(4);await process_frame
	var connections:=_connection_signature()
	if not expect(connections.invalid.is_empty(),"all autoload signal callables have live owners"):
		print("LONG 094 INVALID ",str(connections.invalid));return false
	var counts:Dictionary=connections.counts
	var singleton_counts:Dictionary={}
	for name in CONTROLLERS:
		var n:=game.get_node_or_null(name)
		if n==null:return expect(false,"missing scene controller "+String(name))
		singleton_counts[name]=game.get_children().filter(func(c:Node)->bool:return c.name==StringName(name)).size()
	if not expect(singleton_counts.values().all(func(v:int)->bool:return v==1) and get_nodes_in_group("player").size()==1 and get_nodes_in_group("ordinary_omen_route").size()==1 and get_nodes_in_group("world_builder").size()==1 and get_nodes_in_group("first_run_guide").size()==1 and get_nodes_in_group("boss").is_empty(),"one actual current controller/player/route/world/guide, no old boss") :return false
	var sample:Dictionary={"index":run_index,"seed":run_state.run_seed,"run":run_state.run_number,"scene_nodes":_node_count(game),"tree_nodes":get_node_count(),"monitor_nodes":int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),"objects":int(Performance.get_monitor(Performance.OBJECT_COUNT)),"resources":int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)),"orphans":int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)),"signals":counts,"cats":get_nodes_in_group("cats").size(),"language":language.current,"mesh_cache":root.get_node("Resources")._meshes.size(),"material_cache":root.get_node("Resources")._materials.size()}
	var key:=str(fixture.seed)
	if not samples.has(key):samples[key]=[]
	samples[key].append(sample)
	var public_sample:=sample.duplicate();public_sample.erase("signals");public_sample["signal_total"]=counts.values().reduce(func(a:int,b:int)->int:return a+b,0)
	print("LONG 094 SAMPLE ",JSON.stringify(public_sample))
	# Node and signal equality are compared in the final report with actual
	# per-seed arrays, after the first full roster/resource warm-up.
	return true

func _route_walk(goal:Vector2,limit_frames:=300)->bool:
	for i in limit_frames:
		var diff:=goal-_xy(p.global_position)
		if diff.length()<.32:_stop_moving();return true
		var steer:=_steer(diff)
		movement(_xyz(steer).rotated(Vector3.UP,-float(p._camera_yaw)))
		await ticks(1)
	_stop_moving();return false

func _choose_route()->bool:
	var option:Dictionary=route.options[int(fixture.choice)]
	if not expect(option.zone==fixture.zone and roster.select(false,option.id,option.zone)==fixture.boss and route.selection==-1 and route.last_chosen_omen().is_empty(),"actual generated route and roster fixture, no earlier run selection"):return false
	# Physically circle the altar along its walkable clearing annulus, then
	# move outward into the real gate. No forced route, selection or position.
	var here:=_xy(p.global_position);var goal:=_xy(option.gate)
	var a:=here.angle();var delta:=wrapf(goal.angle()-a,-PI,PI)
	var steps:=maxi(1,ceili(absf(delta)/.40))
	for i in steps:
		var angle:=a+delta*float(i+1)/steps
		if not await _route_walk(Vector2.from_angle(angle)*8.5,200):return false
	if not await _route_walk(goal,240):return false
	_stop_moving();await ticks(50)
	if not expect(route.selection==int(fixture.choice) and route.last_chosen_omen().id==option.id and route.last_chosen_omen().zone==fixture.zone,"native movement and held physical gate commit actual route") :return false
	route_count+=1
	return true

func _bind_scene()->bool:
	game=await arrival(MAIN)
	if game==null:return false
	await ticks(2) # deferred scene-owned challenge/map bind, still ordinary INTRO
	p=game.player;w=root.get_node("World");seed=run_state.run_seed
	route=get_first_node_in_group("ordinary_omen_route");menu=game.get_node("PauseMenu")
	history=game.get_node("RunHistoryRecorder");archive=game.get_node("BestiaryRecorder");trials=game.get_node("ChallengeTracker")
	game.flow.run_finished.connect(_terminal)
	if not expect(run_state.run_number==initial_run+run_index and seed==int(fixture.seed) and run_state.is_ordinary_clearing() and not game.flow.boss_roster_trial and game.flow.terminal_snapshot()==null and p.health.hp==p.health.max_hp and run_state.ledger.offerings==0 and run_state.ledger.deliveries==0 and run_state.upgrades.owned().is_empty() and not p.is_carrying() and not paused and is_equal_approx(Engine.time_scale,1.0),"fresh current ordinary seeded authority, HP/ledger/boss/gear/pause/hitstop reset") :return false
	if not expect(not archive._genuine() and not history.available() and archive.use_test_profile(ARCHIVE) and archive.prepare() and history.use_test_profile(HISTORY) and history.prepare() and trials.use_test_profile(TRIALS) and trials.prepare(),"explicit named test-only scene history, archive, trials, no default player data") :return false
	if not expect(history.profile.rows().size()==mini(run_index,10) and (run_index==0 or int(history.profile.rows()[0].ordinal)==run_index),"actual bounded history has only prior completed runs, no duplicate on fresh boot") :return false
	if not await hunt(game):return false
	await key(KEY_ESCAPE)
	if not expect(menu.is_open() and paused and root.get_node("Pause").holds(&"player_pause") and not menu._settings_page.visible,"actual Escape pauses new run, no inherited modal") :return false
	if not await click(menu._settings):return false
	var choice:String="ru" if run_index%2==0 else "en"
	if not await click(menu._russian if choice=="ru" else menu._english):return false
	if not expect(language.current==choice and paused and root.get_node("Pause").reasons().size()==1,"native language switch in original pause, no combat/movement release") :return false
	await key(KEY_ESCAPE)
	if not await click(menu._map_button):return false
	if not expect(menu._map_page.visible and paused and game.get_node("PilgrimMapState").discovered_junctions().is_empty(),"actual fresh pilgrim chart with no carried-over junction selection") :return false
	await key(KEY_ESCAPE)
	if not expect(menu._menu.visible and paused,"native Back closes chart without releasing pause") :return false
	if not await _sample():return false
	await key(KEY_ESCAPE)
	return expect(not paused and not menu.is_open(),"native pause resumes same current run")

func _try_natural(frames:int)->bool:
	target=null
	for i in frames:
		if p.is_carrying():_drive(Vector2.ZERO);return p._carried_cat==target
		if not p.health.is_alive():break
		if not _ordinary(target) or (i%120==0 and p.catch_target()==null):target=_nearest_normal()
		var ready:Node3D=p.catch_candidate()
		if _ordinary(ready) and p.catch_target()==null:
			target=ready;_drive(Vector2.ZERO);await key(KEY_E)
		elif is_instance_valid(target):
			var diff:=_xy(target.global_position-p.global_position)
			_drive(_steer(diff)*clampf(diff.length(),0.,1.) if diff.length()>.62 else Vector2.ZERO)
		else:_drive(Vector2.ZERO)
		await ticks(1)
	_drive(Vector2.ZERO);return false

func _fixture_near_pit()->bool:
	# Bounded lifecycle setup only after genuine route selection. Existing
	# timer-born ordinary Normal, no new spawn/serial/effect or fake receipt.
	# Move player physically to the near pit ring wherever feasible, then
	# use actual free-space placement for the test-owned cat if needed.
	_drive(Vector2.ZERO);_stop_moving()
	for i in 60:
		if p.catch_target()==null or p.is_carrying():break
		await ticks(1)
	var ring:Vector2=_xy(p.global_position).normalized()*6.65
	if not await _route_walk(ring,260):
		var fixed:=Vector3(0,0,6.65)
		if not w.is_free(fixed,.48):return false
		p.global_position=fixed;p.velocity=Vector3.ZERO;p._knockback=Vector3.ZERO;fixture_positioned=true
		print("LONG 094 FIXTURE player valid near-pit placement (terrain fallback)")
	if p.is_carrying():
		target=p._carried_cat
		return _ordinary_identity(target)
	for i in 420:
		target=null
		var refuge:=get_first_node_in_group("cat_refuge")
		var occupant:Node3D=refuge.occupant() if is_instance_valid(refuge) else null
		for c:Node3D in get_nodes_in_group("cats"):
			if _ordinary(c) and c!=occupant:target=c;break
		if is_instance_valid(target):break
		await ticks(1)
	if not _ordinary(target):return false
	var at:Vector3=p.global_position
	var tangent:=Vector3(-at.z,0,at.x).normalized()
	var placements:=[at+tangent*1.05,at-tangent*1.05,at-at.normalized()*1.05,at+at.normalized()*1.05]
	var chosen:=Vector3.INF
	for place:Vector3 in placements:
		place.y=0.
		var occupied:=false
		for c:Node3D in get_nodes_in_group("cats"):
			if c!=target and c.global_position.distance_to(place)<.85:occupied=true;break
		if not occupied and w.is_inside(place,.4) and w.is_free(place,.36) and w.segment_clear(at,place,.36) and place.distance_to(game.pit.global_position)>4.8:chosen=place;break
	if not chosen.is_finite():return false
	print("LONG 094 FIXTURE existing timer-born Normal serial=",target.serial," at=",target.global_position," → validated near-pit ",chosen)
	target.global_position=chosen;target.velocity=Vector3.ZERO;fixture_positioned=true
	for i in 120:
		if p.is_carrying():return p._carried_cat==target
		var ready:Node3D=p.catch_candidate()
		if ready==target and p.catch_target()==null:await key(KEY_E)
		elif is_instance_valid(target):
			var diff:=_xy(target.global_position-p.global_position)
			_drive(_steer(diff)*clampf(diff.length(),0.,1.) if diff.length()>.65 else Vector2.ZERO)
		await ticks(1)
	_drive(Vector2.ZERO);return false

func _ordinary_identity(cat:Node3D)->bool:
	return is_instance_valid(cat) and cat.definition.id==NORMAL and births.has(cat.serial) and births[cat.serial].object==cat.get_instance_id() and not bool(births[cat.serial].marked)

func _delivery()->bool:
	# Isolate enemy pressure after genuine gate selection; preserve cat timer,
	# route, normal player and health/energy mechanics. Try physical delivery
	# in every run within bounded lifetime-harness budget.
	game.waves.active=false;game.enemy_spawner.clear()
	var natural:=await _try_natural(360)
	if not natural:
		if not await _fixture_near_pit():return expect(false,"bounded existing-cat lifecycle placement could not obtain actual E capture")
	if not expect(p.is_carrying() and p._carried_cat==target and _ordinary_identity(target) and caught.size()==1 and caught[0]==target.get_instance_id(),"actual current ordinary timer-born cat/serial caught once by real E") :return false
	last_cat_id=target.get_instance_id();last_serial=target.serial
	var goal:=_xy(p.global_position).normalized()*5.45
	var arrived:=await _go(goal,480)
	if not arrived:
		# Explicit valid-point fallback if terrain prevents a timely return in
		# the lifecycle harness. Same captured actor, actual next physical carry
		# into the altar throw distance, no fabricated offering.
		var fixed:=Vector3(0,0,6.65)
		if not p.is_carrying() or p._carried_cat!=target or not w.is_free(fixed,.48):return false
		p.global_position=fixed;p.velocity=Vector3.ZERO;p._knockback=Vector3.ZERO;fixture_positioned=true
		print("LONG 094 FIXTURE carrying player relocated to valid near-pit ring")
		if not await _go(Vector2(0,5.45),240):return false
	if carried_m<=.35:
		var direction:=_xy(p.global_position).normalized()
		if not await _go(direction*6.3,180) or not await _go(direction*5.45,180):return false
	if fixture_positioned:placement_count+=1
	else:natural_count+=1
	if not expect(carried_m>.35 and p.is_carrying() and target.get_instance_id()==last_cat_id and game.pit.energy==0,"actual physical carry of accepted same actor within throw range, no free energy") :return false
	var target_energy:int=game.pit.target_energy
	game.pit.add_energy(target_energy-3)
	if not expect(game.pit.energy==target_energy-3 and run_state.ledger.offerings==0 and receipts.is_empty(),"test-only meter checkpoint wrote no ledger receipt") :return false
	await key(KEY_E);_drive(Vector2.ZERO)
	for i in 180:
		if not receipts.is_empty():break
		await ticks(1)
	if not expect(receipts.size()==1 and accepted==[last_cat_id] and thrown==[last_cat_id] and receipts[0].id==last_serial and receipts[0].run==run_state.run_number and receipts[0].species==NORMAL and receipts[0].manual and receipts[0].source==&"manual_throw" and receipts[0].before==target_energy-3 and receipts[0].after==target_energy and receipts[0].energy==3 and run_state.ledger.deliveries==1 and run_state.ledger.has_offering(last_serial),"one actual E throw, exact new-run serial/identity and bounded manual receipt") :return false
	manual_count+=1
	await ticks(3)
	if not expect(not is_instance_id_valid(last_cat_id) and run_state.ledger.offerings==1 and not p.is_carrying(),"actual offered actor disposed; new ledger single accepted receipt") :return false
	print("LONG 094 DELIVERY index=",run_index," seed=",seed," serial=",last_serial," carry_m=",carried_m," natural=",not fixture_positioned)
	return true

func _finish_run()->bool:
	for i in 850:
		if game.flow.state_name()=="BOSS_FIGHT":break
		await ticks(1)
	var boss:Node3D=game.flow.boss
	if not expect(game.flow.state_name()=="BOSS_FIGHT" and is_instance_valid(boss) and boss.boss_id()==fixture.boss and game.flow.selected_boss_id()==fixture.boss and game.flow._boss_route==route.last_chosen_omen().id and game.flow._boss_zone==fixture.zone and boss_births==[boss.get_instance_id()] and get_nodes_in_group("boss").size()==1 and boss.health.is_alive(),"actual ordinary selected native boss + current route, single real actor") :return false
	var key:="boss/"+String(fixture.boss)
	var previous:int=boss_bits.get(key,0)
	boss_bits[key]=previous|1
	if not expect(archive.profile.bits(key)==boss_bits[key],"actual archive sees current boss, no fabricated defeat") :return false
	var won:=run_index%2==0
	if won:
		if not expect(boss.health.apply_damage(boss.health.hp*4,p),"accepted lethal current-boss Health fixture") :return false
	else:
		if not expect(p.health.apply_described_damage(p.health.hp,boss,fixture.boss,&"unattributed",run_state.run_number),"accepted lethal current-player Health fixture, actual boss authority (not a played attack)") :return false
	var outcome:="VICTORY" if won else "DEFEAT"
	for i in 700:
		if game.flow.state_name()==outcome:break
		await ticks(1)
	var result:RefCounted=game.flow.terminal_snapshot()
	if not expect(result!=null and result.outcome==StringName(outcome) and game.flow.state_name()==outcome and result.run_seed==seed and result.boss_id==fixture.boss and result.district_id==fixture.zone and result.offerings==1 and result.manual_deliveries==1 and wins==(1 if won else 0) and deaths==(0 if won else 1) and terminal_values.size()==1,"one real alternate terminal and frozen receipt/boss/route/seed authority") :return false
	if not expect(states.count("HUNT")==1 and states.count("RITUAL_COMPLETE")==1 and states.count("BOSS_SUMMON")==1 and states.count("BOSS_FIGHT")==1 and states.count(outcome)==1,"each real lifecycle state emitted once, no previous run state callback"):return false
	if won:
		boss_bits[key]=previous|9
		for i in 700:
			if beats.has("end"):break
			await ticks(1)
		if not expect(boss.health.hp==0 and beats==["fall","summoned","kitten","release","end"] and is_instance_valid(game._kitten),"actual victory choreography and single spawned kitten finish") :return false
	else:
		if not expect(p.health.hp==0 and beats.is_empty() and not is_instance_valid(game._kitten),"actual defeat emits no victory kitten or beats") :return false
	await ticks(5)
	if not expect(archive.profile.bits(key)==boss_bits[key] and history.saved==1 and history.profile.rows().size()==mini(run_index+1,10) and history.profile.rows()[0]==terminal_values[0],"durable actual bounded history single ordinal plus exact archive seen/defeat flags") :return false
	history_expected.push_front(terminal_values[0].duplicate(true))
	if history_expected.size()>10:history_expected.pop_back()
	if not expect(history.profile.rows()==history_expected,"only newest actual ten results in order, never duplicate or stale receipt") :return false
	distinct_bosses[fixture.boss]=true;outcomes[outcome]+=1;terminal_count+=1
	print("LONG 094 TERMINAL ",JSON.stringify({"index":run_index,"run":run_state.run_number,"seed":seed,"route":route.last_chosen_omen().id,"zone":fixture.zone,"boss":fixture.boss,"outcome":outcome,"history_ordinal":history.profile.rows()[0].ordinal}))
	return true

func _growth()->bool:
	var report:Dictionary={};var stable:=true;var monotone:=false
	for key:String in samples:
		var cohort:Array=samples[key]
		var n:Array=[];var scene:Array=[];var orphan:Array=[];var objects:Array=[];var resources:Array=[];var signals:Array=[];var cats:Array=[];var mesh_cache:Array=[];var material_cache:Array=[]
		for s:Dictionary in cohort:
			n.append(s.tree_nodes);scene.append(s.scene_nodes);orphan.append(s.orphans);objects.append(s.objects);resources.append(s.resources);cats.append(s.cats);mesh_cache.append(s.mesh_cache);material_cache.append(s.material_cache)
			signals.append(s.signals.values().reduce(func(a:int,b:int)->int:return a+b,0))
		# Compare repeated cohorts after treating first complete five-boss
		# circuit as intentional asset/cache warm-up. No drift in actual node
		# counts, orphan counts, or per-autoload signal signatures after settle.
		for i in range(2,cohort.size()):
			stable=stable and n[i]==n[1] and scene[i]==scene[1] and orphan[i]==orphan[1] and cohort[i].signals==cohort[1].signals and cats[i]==cats[1]
		var obj_increase:=cohort.size()>=4;var res_increase:=cohort.size()>=4
		for i in range(2,cohort.size()):
			obj_increase=obj_increase and objects[i]>objects[i-1]
			res_increase=res_increase and resources[i]>resources[i-1]
		monotone=monotone or obj_increase or res_increase
		report[key]={"tree_nodes":n,"scene_nodes":scene,"orphans":orphan,"objects":objects,"resources":resources,"signal_total":signals,"cats":cats,"mesh_cache":mesh_cache,"material_cache":material_cache,"warm_object_strict_growth":obj_increase,"warm_resource_strict_growth":res_increase}
	print("LONG 094 COHORTS ",JSON.stringify(report))
	return expect(stable and not monotone,"same-seed warmed live nodes/orphans and per-signal connections stable, no strictly monotone warmed object/resource growth")

func _journey()->void:
	if not expect(_isolated() and not OS.get_cmdline_user_args().has("--route-trial") and not Array(OS.get_cmdline_user_args()).any(func(a):return a.begins_with("--boss=")),"disposable real ordinary F5 session, no forced boss/trial"):return
	root.size=Vector2i(850,480);w=root.get_node("World");run_state=root.get_node("RunState");language=root.get_node("Language");events=root.get_node("Events")
	roster=load("res://scripts/bosses/boss_roster.gd");history_type=load("res://scripts/history/run_history_profile.gd");profile_type=load("res://scripts/bestiary/profile.gd")
	limit=clampi(int(OS.get_environment("PURRITUAL_LONG_LIMIT")) if not OS.get_environment("PURRITUAL_LONG_LIMIT").is_empty() else 25,1,25)
	events.cat_spawned.connect(_birth)
	events.cat_captured.connect(func(c:Node3D):_actor_event(c,"caught"))
	events.cat_thrown.connect(func(c:Node3D):_actor_event(c,"thrown"))
	events.cat_sacrificed.connect(func(c:Node3D,_value:int):_actor_event(c,"accepted"))
	events.offering_made.connect(_receipt)
	events.boss_spawned.connect(func(b:Node3D):_actor_event(b,"boss"))
	events.boss_defeated.connect(func():wins+=1)
	events.player_died.connect(func():deaths+=1)
	events.victory_beat.connect(func(beat:String):beats.append(beat))
	events.level_state_changed.connect(func(state:String):states.append(state))
	run_state.run_started.connect(func():starts+=1)
	game=await arrival(MAIN)
	if game==null:return
	initial_run=run_state.run_number
	starts=0 # initial configured F5 is not a restart
	for index in range(limit+1):
		run_index=index;fixture=COHORTS[index%COHORTS.size()]
		if index>0:
			var before:int=run_state.run_number;var old_id:int=game.get_instance_id()
			_remember_old();_reset_evidence();_drive(Vector2.ZERO);_stop_moving()
			# Fixture requests next known seed; native R alone reloads the actual
			# configured ordinary scene, never direct test scene construction.
			run_state.requested_seed=int(fixture.seed)
			await key(KEY_R)
			for i in 400:
				if run_state.run_number==before+1 and is_instance_valid(current_scene) and current_scene.get_instance_id()!=old_id:break
				await ticks(1)
			await ticks(4);await process_frame
			if not expect(run_state.run_number==before+1 and is_instance_valid(current_scene) and current_scene.get_instance_id()!=old_id and _old_gone(),"native R new generation; all old scene/actor/controller/profile/ledger/boss weakrefs disposed") :return
		if not await _bind_scene():return
		if index==limit:break
		if not await _choose_route():return
		if not await _delivery():return
		if not await _finish_run():return
		if not expect(stale_events==0,"no event from old run actor or receipt") :return
	if limit==25:
		if not _growth():return
		if not expect(starts==25 and route_count==25 and manual_count==25 and terminal_count==25 and outcomes=={"VICTORY":13,"DEFEAT":12} and distinct_bosses.size()==5 and natural_count+placement_count==25 and stale_events==0 and run_state.ledger.offerings==0 and game.flow.terminal_snapshot()==null,"25 native restarts, five actual bosses, 25 real receipts and alternating actual terminals, final fresh authority") :return
		var all_boss_flags:=true
		for cohort:Dictionary in COHORTS:all_boss_flags=all_boss_flags and archive.profile.bits("boss/"+String(cohort.boss))==9
		var milestones:PackedStringArray=archive.profile.durable_milestones()
		if not expect(all_boss_flags and "FIELD_GODFALL_V1" in milestones and "FIELD_PANTHEON_SEEN_V2" in milestones and "FIELD_PANTHEON_DEFEATED_V2" in milestones,"actual durable archive retains distinct five boss seen/defeat flags across 25 starts, not stale callbacks"):return
	if not expect(not FileAccess.file_exists("user://field_bestiary.json") and not FileAccess.file_exists("user://run_history.json") and not FileAccess.file_exists("user://personal_trials.json") and not FileAccess.file_exists("user://achievement_delivery.json") and not FileAccess.file_exists("user://achievement_local_sink.json"),"headless default player archive/history/trials/queue never written") :return
	print("LONG 094 SUMMARY ",JSON.stringify({"restarts":starts,"terminals":terminal_count,"routes":route_count,"manual_receipts":manual_count,"natural_deliveries":natural_count,"placement_deliveries":placement_count,"outcomes":outcomes,"bosses":distinct_bosses.keys(),"stale_events":stale_events,"profiles":"disposable"}))
	print("checks: %d    failures: 0\nRESULT: ALL PASS (%d restarts)"%[checks,limit]);quit(0)
