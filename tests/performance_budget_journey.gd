class_name PerformanceBudgetJourneyTree
extends "res://tests/boss_matrix_journey.gd"
## 090 engineering profile, not a graphics benchmark or human playthrough.
## Real-time ordinary F5 plus real replay seeds; no --fixed-fps. Reuses the
## 069 actual physical-input boss pilot, no boss health/invulnerability cheats.
## District samples are quiet real geometry; two crowd fixtures intentionally
## preserve actors with controlled invulnerability, separately labeled.
const BUDGET_CPU_P95_MS:=16.667
const BUDGET_MEMORY_MB:=512.
const BUDGET_NORMAL_NODES:=5000
const BUDGET_CROWD_NODES:=10000
const LEGACY_PHYSICS_MEAN_MS:=8.0
const WARM_TICKS:=120
const MEASURE_TICKS:=300
const NAV_R:=1.05
const PERF_ZONES:=[&"forest",&"swamp",&"graveyard",&"ruins"]
const BOSS_SEEDS:={&"great_one":2,&"veiled_oracle":17,&"briar_regent":4,&"bengal_huntress":1,&"lunar_guardian":0}
const PEAK_COMPOSITION:={&"shadow_creature":80,&"fast_shadow":20,&"skeleton_cultist":6,&"tiny_demon":3,&"forest_rootsnarer":3,&"marsh_lantern":3,&"graveyard_bellringer":2,&"ruins_sentinel":3}
var repetition:=0
var launch_us:=0
var first_frame_us:=0
var profile_rows:Array[Dictionary]=[]
var load_rows:Array[Dictionary]=[]
var sample_active:=false
var sample_previous:=0
var sample_start_us:=0
var proc_samples:Array[float]=[]
var phys_samples:Array[float]=[]
var frame_phys_samples:Array[float]=[]
var clock_ticks_per_s:=0
var sample_cpu_ticks:=-1
var sample_feral:Dictionary={}
var wall_samples:Array[float]=[]
var memory_samples:Array[float]=[]
var node_samples:Array[int]=[]
var crowd_min:=999999
var crowd_max:=0
var cat_min:=999999
var cat_max:=0
var nav:AStar2D
var cells:Dictionary={}
var travel_m:=0.
var travel_previous:=Vector3.INF
var graphics_snapshot:Dictionary={}
var runtime_manifest:=""

func _initialize()->void:
	launch_us=Time.get_ticks_usec()
	process_frame.connect(_performance_frame)
	physics_frame.connect(_performance_physics)
	call_deferred("_journey")

func _performance_frame()->void:
	var now:=Time.get_ticks_usec()
	if first_frame_us==0:first_frame_us=now-launch_us
	if not sample_active:return
	proc_samples.append(Performance.get_monitor(Performance.TIME_PROCESS)*1000.)
	frame_phys_samples.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)*1000.)
	wall_samples.append(float(now-sample_previous)/1000.)
	sample_previous=now
	memory_samples.append(Performance.get_monitor(Performance.MEMORY_STATIC)/1048576.)
	node_samples.append(get_node_count())
	var enemies:=get_nodes_in_group("enemies").size()
	var cats:=get_nodes_in_group("cats").size()
	crowd_min=mini(crowd_min,enemies);crowd_max=maxi(crowd_max,enemies)
	cat_min=mini(cat_min,cats);cat_max=maxi(cat_max,cats)

func _performance_physics()->void:
	if sample_active:phys_samples.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)*1000.)

func _metrics(samples:Array[float])->Dictionary:
	if samples.is_empty():return {"n":0,"mean":-1.,"p50":-1.,"p95":-1.,"max":-1.}
	var ordered:=samples.duplicate();ordered.sort()
	var total:=0.
	for x:float in ordered:total+=x
	var n:=ordered.size()
	return {"n":n,"mean":total/n,"p50":ordered[clampi(ceili(n*.5)-1,0,n-1)],"p95":ordered[clampi(ceili(n*.95)-1,0,n-1)],"max":ordered[-1]}

## Independent Linux process CPU clock: actual user+system time of this
## Godot process (all threads), not wall/scheduler time or GPU time. The
## engine monitor budgets are deliberately unchanged; this is a diagnostic
## when catch-up ticks repeat a previous per-frame monitor under contention.
func _cpu_ticks()->int:
	var file:=FileAccess.open("/proc/self/stat",FileAccess.READ)
	if file==null:return -1
	var stat:=file.get_line()
	file.close()
	var at:=stat.rfind(")")
	if at<0:return -1
	var fields:=stat.substr(at+2).split(" ",false)
	if fields.size()<13 or not fields[11].is_valid_int() or not fields[12].is_valid_int():return -1
	return int(fields[11])+int(fields[12])

func _node_counts()->Dictionary:
	var types:Dictionary={}
	var stack:Array[Node]=[root]
	while not stack.is_empty():
		var n:Node=stack.pop_back()
		var type:=n.get_class()
		types[type]=int(types.get(type,0))+1
		for child in n.get_children():stack.append(child)
	var selected:Dictionary={}
	for key in [&"MeshInstance3D",&"MultiMeshInstance3D",&"Skeleton3D",&"CollisionShape3D",&"GPUParticles3D",&"AudioStreamPlayer",&"AudioStreamPlayer3D",&"Node3D",&"Control",&"Label3D",&"AnimationTree",&"AnimationPlayer"]:
		selected[String(key)]=int(types.get(String(key),0))
	return selected

## Existing Feral adapter pose timers (wall microseconds, not CPU). Read only
## at sample boundaries, not in the live hot path. Count only the same actual
## views present across both snapshots; a removed/new view is never inferred.
func _feral_snapshot()->Dictionary:
	var result:Dictionary={}
	for foe in get_nodes_in_group("enemies"):
		if not is_instance_valid(foe) or not "_view" in foe:continue
		var view:Node=foe._view
		if not is_instance_valid(view) or not "stats" in view:continue
		var stats:Dictionary=view.stats
		if not stats.has("pose_us") or not stats.has("calls"):continue
		result[view.get_instance_id()]=Vector2i(int(stats.pose_us),int(stats.calls))
	return result

func _feral_delta()->Dictionary:
	var after:=_feral_snapshot()
	var matched:=0;var calls:=0;var elapsed_us:=0
	for id in sample_feral:
		if not after.has(id):continue
		var delta:Vector2i=after[id]-sample_feral[id]
		if delta.x<0 or delta.y<0:continue
		matched+=1;calls+=delta.y;elapsed_us+=delta.x
	return {"matched_views":matched,"start_views":sample_feral.size(),"end_views":after.size(),"pose_calls":calls,"pose_wall_us":elapsed_us,"mean_pose_wall_us":float(elapsed_us)/calls if calls>0 else 0.,"pose_wall_ms_per_tick":float(elapsed_us)/1000./maxi(phys_samples.size(),1)}

func _sample_begin()->void:
	proc_samples.clear();phys_samples.clear();frame_phys_samples.clear();wall_samples.clear();memory_samples.clear();node_samples.clear()
	crowd_min=999999;crowd_max=0;cat_min=999999;cat_max=0
	sample_feral=_feral_snapshot()
	sample_cpu_ticks=_cpu_ticks()
	sample_start_us=Time.get_ticks_usec();sample_previous=sample_start_us
	sample_active=true

func _sample_end(scenario:String,kind:String,meta:Dictionary)->bool:
	sample_active=false
	var window_s:=float(Time.get_ticks_usec()-sample_start_us)/1000000.
	var cpu_end:=_cpu_ticks()
	var cpu_ms:=float(cpu_end-sample_cpu_ticks)*1000./clock_ticks_per_s if clock_ticks_per_s>0 and sample_cpu_ticks>=0 and cpu_end>=sample_cpu_ticks else -1.
	var process_stats:=_metrics(proc_samples)
	var physics_stats:=_metrics(phys_samples)
	var frame_stats:=_metrics(wall_samples)
	var frame_physics_stats:=_metrics(frame_phys_samples)
	if not expect(process_stats.n>=30 and physics_stats.n>=MEASURE_TICKS-2 and not memory_samples.is_empty() and not node_samples.is_empty(),"complete actual real-time sample window "+scenario):return false
	var peak_mem:float=memory_samples.max()
	var peak_nodes:int=node_samples.max()
	var cpu_p95:float=process_stats.p95+physics_stats.p95
	var node_limit:=BUDGET_CROWD_NODES if kind=="crowd" else BUDGET_NORMAL_NODES
	var exceeded:Array[String]=[]
	if cpu_p95>BUDGET_CPU_P95_MS:exceeded.append("cpu_p95_ms")
	if peak_mem>BUDGET_MEMORY_MB:exceeded.append("memory_peak_mb")
	if peak_nodes>node_limit:exceeded.append("nodes_peak")
	if scenario=="legacy100" and physics_stats.mean>LEGACY_PHYSICS_MEAN_MS:exceeded.append("legacy100_physics_mean_ms")
	var row:Dictionary={"runtime_manifest":runtime_manifest,"rep":repetition,"scenario":scenario,"kind":kind,"seed":run_state.run_seed,"wall_window_s":window_s,"process_cpu_ms":cpu_ms,"process_cpu_ms_per_physics_tick":cpu_ms/physics_stats.n if cpu_ms>=0. else -1.,"process_cpu_ms_per_frame":cpu_ms/process_stats.n if cpu_ms>=0. else -1.,"process_cpu_wall_ratio":cpu_ms/(window_s*1000.) if cpu_ms>=0. else -1.,"physics_per_process_frame":frame_physics_stats,"physics_samples":physics_stats,"process_samples":process_stats,"wall_frames":frame_stats,"conservative_cpu_p95_ms":cpu_p95,"memory_mb_start":memory_samples[0],"memory_mb_end":memory_samples[-1],"memory_mb_peak":peak_mem,"memory_mb_growth":memory_samples[-1]-memory_samples[0],"nodes_start":node_samples[0],"nodes_end":node_samples[-1],"nodes_peak":peak_nodes,"enemies_min":crowd_min,"enemies_max":crowd_max,"cats_min":cat_min,"cats_max":cat_max,"hp":p.health.hp,"control_enabled":p.control_enabled,"budget_exceeded":exceeded,"graphics":graphics_snapshot,"node_types_end":_node_counts(),"feral_pose":_feral_delta(),"metadata":meta}
	profile_rows.append(row);print("PERF_ROW ",JSON.stringify(row))
	return true

func _new_main(expected_seed:int,initial:bool)->bool:
	var before:=Time.get_ticks_usec()
	var previous_run:int=run_state.run_number
	if not initial:
		_stop_moving();measuring=false;started=false;sample_active=false
		# Replay is deliberately SAME-seed only. The existing documented
		# test/CLI seed field pins a fresh normal run, and physical R invokes
		# the actual production restart. No boss override or fake scene.
		run_state.requested_seed=expected_seed
		await key(KEY_R)
		for i in 2000:
			if run_state.run_number!=previous_run and is_instance_valid(current_scene) and current_scene.scene_file_path==MAIN:break
			await ticks(1)
	main=await arrival(MAIN)
	if main==null:return false
	var guide:Node=main.get_node("FirstRunGuide")
	if guide.is_open():
		# Normally hidden in headless returning-user mode. If an opted-in
		# disposable launch shows it, use the actual control rather than a
		# fake state write, and disclose that cold timing includes it.
		if not await click(guide._skip):return false
	if not await hunt(main):return false
	p=main.player
	if not expect(run_state.is_ordinary_clearing() and run_state.run_seed==expected_seed and p.control_enabled and p.health.hp==10 and p.health.max_hp==10 and not p.health.is_invulnerable(),"actual ordinary HUNT seed%d, stock10HP/control"%expected_seed):return false
	var loaded_us:=Time.get_ticks_usec()-(launch_us if initial else before)
	var load_row:Dictionary={"runtime_manifest":runtime_manifest,"rep":repetition,"seed":expected_seed,"mode":"cold_f5" if initial else "warm_native_restart","to_hunt_ms":loaded_us/1000.,"first_frame_ms":first_frame_us/1000. if initial else -1.,"nodes":get_node_count(),"memory_mb":Performance.get_monitor(Performance.MEMORY_STATIC)/1048576.,"graphics":graphics_snapshot}
	load_rows.append(load_row);print("PERF_LOAD ",JSON.stringify(load_row))
	return true

func _quiet()->void:
	main.waves.active=false;main.spawner.set_enabled(false);main.enemy_spawner.clear();p.auto_attack=false
	for c in get_nodes_in_group("cats"):c.queue_free()
	await ticks(5)

func _nav_map(ring:bool)->void:
	nav=AStar2D.new();cells.clear()
	for x in range(-32,33):
		for z in range(-32,33):
			var point:=Vector2(x,z)
			if point.length()>32. or point.length()<3.2 or (ring and point.length()<16.7):continue
			if not world.is_inside(_floor_to3(point),NAV_R) or not world.is_free(_floor_to3(point),NAV_R):continue
			var id:=nav.get_available_point_id();nav.add_point(id,point);cells[Vector2i(x,z)]=id
	for cell:Vector2i in cells:
		var a:=Vector2(cell)
		for offset:Vector2i in [Vector2i(1,0),Vector2i(0,1),Vector2i(1,1),Vector2i(1,-1)]:
			var other:=cell+offset
			if not cells.has(other):continue
			var b:=Vector2(other)
			if ring and Geometry2D.get_closest_point_to_segment(Vector2.ZERO,a,b).length()<16.2:continue
			if world.segment_clear(_floor_to3(a),_floor_to3(b),NAV_R):nav.connect_points(cells[cell],cells[other])

func _floor_to3(at:Vector2)->Vector3:return Vector3(at.x,0.,at.y)
func _zone_goal(zone:StringName)->Vector2:
	var center:Vector2=world.layout.zone(zone).centre
	var target:=center.normalized()*22.5
	var best:=Vector2.INF;var cost:=INF
	for cell:Vector2i in cells:
		var v:=Vector2(cell)
		if v.length()<19. or v.length()>28. or world.zone_at(_floor_to3(v))!=zone:continue
		if v.distance_to(target)<cost:cost=v.distance_to(target);best=v
	return best
func _physical_walk(at:Vector3)->bool:
	for i in 360:
		var diff:=_flat(at-p.global_position)
		if is_instance_valid(p) and travel_previous.is_finite():travel_m+=_flat(p.global_position-travel_previous).length()
		travel_previous=p.global_position
		if diff.length()<=.30:_stop_moving();return true
		movement(diff.rotated(Vector3.UP,-float(p._camera_yaw)))
		await ticks(1)
	_stop_moving();return false
func _district_walk(zone:StringName)->bool:
	var target:=_zone_goal(zone)
	if not target.is_finite():return false
	var start:=nav.get_closest_point(_v2(p.global_position));var finish:=nav.get_closest_point(target)
	var path:=nav.get_point_path(start,finish)
	if path.is_empty():return false
	for at:Vector2 in path:
		if not await _physical_walk(_floor_to3(at)):return false
	_stop_moving();await ticks(5)
	return world.zone_at(p.global_position)==zone

func _districts_and_peak(zones:Array=PERF_ZONES)->bool:
	await _quiet()
	_nav_map(false)
	for zone:StringName in zones:
		if not expect(await _district_walk(zone),"physically reaches actual district "+String(zone)):return false
		await ticks(WARM_TICKS)
		var at:=p.global_position
		_sample_begin();await ticks(MEASURE_TICKS)
		if not _sample_end(String(zone),"district",{"fixture":"quiet native district; waves/cats disabled only for rendering/terrain CPU isolation", "at":str(at),"zone":String(world.zone_at(p.global_position)),"physical_travel_m":travel_m,"warm_ticks":WARM_TICKS,"measured_ticks":MEASURE_TICKS}):return false
		if not expect(world.zone_at(p.global_position)==zone and p.health.hp==10 and crowd_max==0 and cat_max==0,"quiet actual district profile has fixed live world and stock health"):return false
		if zone==&"forest":_nav_map(true)
	# Actual physical return to a stable forest point. Peak workload is a
	# declared stress fixture at the native 120 hard target with everywhere
	# released definitions, not an alleged unassisted 16-minute hunt.
	if world.zone_at(p.global_position)!=&"forest":
		if not expect(await _district_walk(&"forest"),"physical return to forest for controlled peak crowd"):return false
	main.waves.active=false;p.auto_attack=false;p.health.grant_invulnerability(1e12)
	var count:=0
	var registry:Script=load("res://scripts/enemy/enemy_registry.gd")
	for id in PEAK_COMPOSITION:
		var d:Resource=registry.get_enemy(id)
		var n:int=PEAK_COMPOSITION[id]
		if not expect(d!=null and (d.cap()==0 or n<=d.cap()),"fixed released crowd species at or below its actual cap "+String(id)):return false
		main.enemy_spawner.spawn_group(d,n);count+=n
	for i in int(balance.RUN_CAT_MAX_ALIVE):main.spawner.spawn_one()
	if not expect(count==int(main.waves.HARD_CAP) and main.enemy_spawner.alive_count()==count,"native production spawner admits 120 actual live mixed foes"):return false
	await ticks(WARM_TICKS)
	_sample_begin();await ticks(MEASURE_TICKS)
	if not _sample_end("peak120","crowd",{"fixture":"fixed late-hunt maximum mixed actor count, real native AI/attacks, HP protected only to prevent terminal freeze; not a natural timed hunt", "at":str(p.global_position),"composition":PEAK_COMPOSITION,"warm_ticks":WARM_TICKS,"measured_ticks":MEASURE_TICKS}):return false
	return expect(crowd_min==120 and crowd_max==120 and main.flow.state_name()=="HUNT" and cat_max<=int(balance.RUN_CAT_MAX_ALIVE),"all 120 actual enemies remain live for complete peak window")

func _legacy100()->bool:
	if not await _new_main(2026,false):return false
	await _quiet()
	# Mirrors the older diagnostic's controlled location/immune stationary
	# workload, but through the actual ordinary F5 scene. Its independent
	# hard threshold remains unchanged in enemy_load_test.gd.
	p.control_enabled=false;p.global_position=Vector3(0,0.,20.);p.health.grant_invulnerability(1e12)
	var registry:Script=load("res://scripts/enemy/enemy_registry.gd")
	main.enemy_spawner.spawn_group(registry.get_enemy(&"shadow_creature"),100)
	await ticks(WARM_TICKS)
	_sample_begin();await ticks(MEASURE_TICKS)
	if not _sample_end("legacy100","crowd",{"fixture":"old 100 Shadow load comparison, seed2026 stationary protected player at (0,0,20), production actors; 8ms mean physics reference unchanged","warm_ticks":WARM_TICKS,"measured_ticks":MEASURE_TICKS}):return false
	return expect(crowd_min==100 and crowd_max==100,"old 100 Shadow reference measures full actual live pack")

func _reset_pilot(id:StringName)->void:
	style="base";expected_id=id;development=false;seed=run_state.run_seed
	started=false;measuring=false;terminal="";cap_reason="";marker.clear();marker_age=0.;escape_goal=Vector3.INF
	last_replan=-10.;last_motion=Vector3.ZERO;last_path_progress=0.;last_click=-10.;last_cast_click=-10.;last_contact=0.
	previous_boss_hp=0;previous_player_hp=0;previous_position=Vector3.ZERO;pending_wound=[];orbit_sign=1.;host_start=0;released_this_marker=false
	report={"expected_boss":String(expected_id),"seed":seed,"style":style,"development_trial":false,
		"game_s":0.0,"physics_ticks":0,"slow_ticks":0,"move_m":0.0,"move_key_presses":0,
		"lmb_presses":0,"rmb_presses":0,"dash_presses":0,"dash_accepted":0,"dagger_starts":0,"manual_dagger_starts":0,
		"dagger_hits":0,"dagger_nominal":0,"cast_starts":0,"cast_releases":0,"boss_damage":0,"boss_nominal":0,"boss_hits":0,"other_damage":0,
		"received":0,"wound_nominal":0,"wounds":[],"melee_s":0.0,"cast_s":0.0,"evasion_s":0.0,"blocked_evasion_s":0.0,
		"cues":{},"releases":{},"max_player_radius":0.0,"max_no_contact_s":0.0}

func _boss_case(id:StringName,seed_id:int)->bool:
	if not await _new_main(seed_id,false):return false
	await _quiet()
	p.auto_attack=true
	_reset_pilot(id)
	if not expect(_select_build() and p.health.hp==10 and p.auto_attack and run_state.blessings.order.is_empty(),"boss profile stock HP/base blade+staff, no added power"):return false
	pilot=PilotTick.new();pilot.process_physics_priority=-100;pilot.step=_step;main.add_child(pilot)
	if not events.level_state_changed.is_connected(_on_flow):events.level_state_changed.connect(_on_flow)
	main.pit.add_energy(main.pit.target_energy)
	for i in 900:
		if started:break
		await ticks(1)
	if not expect(started and is_instance_valid(boss) and boss.boss_id()==id and main.flow.selected_boss_id()==id and main.flow._boss_route==&"" and main.flow._boss_zone==&"" and not main.flow.boss_roster_trial and report.hp_start==10 and not report.invuln_start,"native neutral ordinary released summon "+String(id)):return false
	await ticks(WARM_TICKS)
	if not expect(measuring and cap_reason.is_empty(),"actual boss fight remains live through warm-up"):return false
	_sample_begin();await ticks(MEASURE_TICKS)
	var valid:bool=measuring and terminal.is_empty() and cap_reason.is_empty() and report.dagger_hits>0 and report.cast_starts>0 and report.boss_damage>0 and report.other_damage==0 and not report.cues.is_empty() and report.move_key_presses>0
	var extra:Dictionary={"fixture":"actual native ordinary neutral boss, base stock player, real WASD/Shift/LMB/RMB pilot, live warmed early-phase fight (not terminal win)","boss_id":String(boss.boss_id()),"boss_scene":boss.scene_file_path,"boss_hp_start":report.boss_hp_start,"boss_hp_now":boss.health.hp,"accepted_boss_damage":report.boss_damage,"dagger_hits":report.dagger_hits,"cast_starts":report.cast_starts,"cast_releases":report.cast_releases,"real_cues":report.cues,"real_releases":report.releases,"accepted_wounds":report.received,"warm_ticks":WARM_TICKS,"measured_ticks":MEASURE_TICKS}
	if not _sample_end(String(id),"boss",extra):return false
	measuring=false;_stop_moving();p.auto_attack=false
	return expect(valid,"native actual boss profile includes real combat and visible cues, no terminal/cap "+String(id))

func _journey()->void:
	if not expect(_isolated(),"verified exact disposable 090 profile"):return
	repetition=int(OS.get_environment("PERF_REPETITION"))
	runtime_manifest=OS.get_environment("PERF_RUNTIME_MANIFEST_SHA")
	if not expect(repetition in [1,2,3],"declared independent repeat 1..3"):return
	run_state=root.get_node("RunState");events=root.get_node("Events");language=root.get_node("Language");world=root.get_node("World");balance=root.get_node("Balance")
	root.size=Vector2i(1280,720)
	var clock_output:Array=[]
	if OS.execute("/usr/bin/getconf",PackedStringArray(["CLK_TCK"]),clock_output,true)==0 and not clock_output.is_empty():
		var freq:=String(clock_output[0]).strip_edges()
		if freq.is_valid_int():clock_ticks_per_s=int(freq)
	print("PERF_CLOCK ",JSON.stringify({"linux_clock_ticks_per_s":clock_ticks_per_s,"process_cpu_available":clock_ticks_per_s>0 and _cpu_ticks()>=0}))
	var accessibility:=root.get_node("Accessibility")
	for id in [&"graphics_background_particles",&"graphics_shadows",&"graphics_dense_decor"]:
		if accessibility.has_method("graphics_enabled"):graphics_snapshot[String(id)]=accessibility.graphics_enabled(id)
	graphics_snapshot["reduced_effects"]=accessibility.reduced
	graphics_snapshot["rigged_cats"]=root.get_node("ViewModes").rigged_cats
	var smoke:=OS.get_cmdline_user_args().has("--performance-smoke")
	var boss_smoke:=OS.get_cmdline_user_args().has("--performance-boss-smoke")
	await ticks(3)
	if not await _new_main(42,true):return
	if boss_smoke:
		if not await _boss_case(&"lunar_guardian",0):return
		if not expect(profile_rows.size()==1 and load_rows.size()==2,"preliminary actual native R/boss smoke complete"):return
		root.get_node("AudioManager").stop_all()
		print("RESULT: ALL PASS (preliminary native R/boss smoke only)")
		quit(0)
		return
	if not await _districts_and_peak([&"forest"] if smoke else PERF_ZONES):return
	if not await _legacy100():return
	if smoke:
		if not await _boss_case(&"lunar_guardian",0):return
		if not expect(profile_rows.size()==4 and load_rows.size()==3,"preview smoke completed actual district, both crowds and native Lunar replay"):return
		root.get_node("AudioManager").stop_all()
		print("RESULT: ALL PASS (preliminary performance workflow smoke only)")
		quit(0)
		return
	for id in BOSS_SEEDS:
		if not await _boss_case(id,int(BOSS_SEEDS[id])):return
	if not expect(profile_rows.size()==11 and load_rows.size()==7,"all 4 districts, 2 crowd loads, 5 native bosses and 7 actual scene starts measured"):return
	var a:=root.get_node("AudioManager");a.stop_all()
	print("checks: %d    failures: 0\nRESULT: ALL PASS (performance measurement %d; diagnostic budgets reported separately)"%[checks,repetition])
	quit(0)
