class_name FeralSupportProductionJourneyTree
extends "res://tests/performance_budget_journey.gd"
## Optional next-release profile of actual production broadphase, anchored
## to an independent exact pre-change full-list reference over real ground.
## Ground support is presentation only; no actor motion/damage changes.
var patches:Array[Vector4]=[]
var old_probe:Callable
var candidate_probe:Callable
var verified_probe_count:=0
var verified_probe_mismatch:=0
var probe_return_candidate:=false

func _read_reference()->void:
	patches.clear()
	var batch:Script=load("res://scripts/presentation/static_decor_batch.gd")
	for record in batch.records(main.get_node("Arena/Ground")):
		if not record.mesh is CylinderMesh:continue
		var cylinder:=record.mesh as CylinderMesh
		if absf(cylinder.top_radius-cylinder.bottom_radius)>.00001:continue
		var at:Vector3=record.transform.origin
		patches.append(Vector4(at.x,at.z,cylinder.top_radius,at.y+cylinder.height*.5))

func _reference_floor(at:Vector3)->float:
	var top:=0.
	for patch in patches:
		if Vector2(at.x-patch.x,at.z-patch.y).length()<patch.z+.10:top=maxf(top,patch.w)
	return top

func _check_points(foe:Node)->bool:
	var original:Callable=_reference_floor
	var production:Callable=foe._view._support_floor_at
	var points:=PackedVector3Array()
	var far:=int(main.get_node("Arena").arena_radius+4.)
	for x in range(-far*4,far*4+1):
		for z in range(-far*4,far*4+1):points.append(Vector3(x*.25,0,z*.25))
	for patch in patches:
		points.append(Vector3(patch.x,0,patch.y))
		for i in 16:
			var a:=TAU*i/16.
			for eps in [-.002,-.0001,0.,.0001,.002]:
				var radius:float=patch.z+.10+float(eps)
				points.append(Vector3(patch.x+cos(a)*radius,0,patch.y+sin(a)*radius))
	for x in range(-far,far+1,4):
		for z in range(-far,far+1,4):
			for eps in [-.0001,0.,.0001]:points.append(Vector3(x+eps,0,z-eps))
	for at:Vector3 in [Vector3(100000.,0,0),Vector3(-100000.,0,0),Vector3(0,0,100000.),Vector3(0,0,-100000.)]:points.append(at)
	var matches:=0;var raised:=0
	for at:Vector3 in points:
		var want:float=original.call(at);var got:float=production.call(at)
		if want!=got:
			print("SUPPORT mismatch ",at," old=",want," new=",got);break
		matches+=1
		if want>.0:raised+=1
	if not expect(matches==points.size() and raised>0,"all actual dense support grid/circle/grid seams identical %d points, %d raised"%[matches,raised]):return false
	# Interleave same sampled inputs, old A/B and B/A to reduce scheduler
	# confounding. Process CPU clock and wall are both reported, not conflated.
	var subset:=PackedVector3Array()
	for i in range(0,points.size(),maxi(1,floori(float(points.size())/4096.))):subset.append(points[i])
	for mode in ["original","candidate","candidate","original"]:
		var probe:Callable=original if mode=="original" else production
		var start_cpu:=_cpu_ticks();var start_us:=Time.get_ticks_usec();var total:=0.
		for i in 8:
			for at:Vector3 in subset:total+=float(probe.call(at))
		var elapsed:=Time.get_ticks_usec()-start_us;var cpu_end:=_cpu_ticks()
		print("SUPPORT_MICRO ",JSON.stringify({"mode":mode,"samples":subset.size()*8,"sum":total,"wall_us":elapsed,"cpu_ms":float(cpu_end-start_cpu)*1000./clock_ticks_per_s,"patches":patches.size()}))
	return true

## Witness the actual moving rig's own support requests before measurement.
## Both modes run the same 12 check ticks, and use direct uninstrumented
## callbacks in the measured window. No CPU timing credited to verification.
func _verified_floor(at:Vector3)->float:
	var old:float=old_probe.call(at)
	var candidate:float=candidate_probe.call(at)
	verified_probe_count+=1
	if old!=candidate:verified_probe_mismatch+=1
	return candidate if probe_return_candidate else old

func _check_actual_paw_positions(foes:Array)->bool:
	var observed:=0
	var mismatches:=0
	for foe in foes:
		var view:Node=foe._view
		for prefix in ["FL","FR","HL","HR"]:
			var at:Vector3=view.pose.foot_world(prefix)
			observed+=1
			if view._support_floor_at(at)!=_reference_floor(at):mismatches+=1
	return expect(observed==400 and mismatches==0,"all 400 actual posed paw positions agree with original support")

func _case(mode:String,initial:bool)->bool:
	if not await _new_main(2026,initial):return false
	await _quiet()
	p.control_enabled=false;p.global_position=Vector3(0,0.,20.);p.health.grant_invulnerability(1e12)
	var reg:Script=load("res://scripts/enemy/enemy_registry.gd")
	main.enemy_spawner.spawn_group(reg.get_enemy(&"shadow_creature"),100)
	var foes:=get_nodes_in_group("enemies")
	if not expect(foes.size()==100,"actual old native 100 Feral admitted"):return false
	_read_reference()
	if initial and not _check_points(foes[0]):return false
	for foe in foes:foe._view.pose.floor_probe=foe._view._support_floor_at if mode=="candidate" else _reference_floor
	await ticks(WARM_TICKS)
	old_probe=_reference_floor
	candidate_probe=foes[0]._view._support_floor_at
	verified_probe_count=0;verified_probe_mismatch=0;probe_return_candidate=mode=="candidate"
	for foe in foes:foe._view.pose.floor_probe=_verified_floor
	await ticks(12)
	if not expect(verified_probe_count>=400 and verified_probe_mismatch==0,"actual warmed native pose support requests all exact %d (%s)"%[verified_probe_count,mode]):return false
	for foe in foes:foe._view.pose.floor_probe=foe._view._support_floor_at if mode=="candidate" else _reference_floor
	_sample_begin();await ticks(MEASURE_TICKS)
	if not _sample_end("legacy100","crowd",{"fixture":"actual diagnostic matched 100 Shadow seed2026; candidate uses actual production broadphase; original exact pre-change full-list reference is substituted test-locally","probe_mode":mode}):return false
	if not _check_actual_paw_positions(foes):return false
	return expect(crowd_min==crowd_max and crowd_min==100,"complete actual 100 Feral diagnostic no actor loss "+mode)

func _distinct_arena()->bool:
	var old_patches:Array[Vector4]=patches.duplicate()
	var old_arena_id:int=main.get_node("Arena").get_instance_id()
	if not await _new_main(83,false):return false
	await _quiet()
	var reg:Script=load("res://scripts/enemy/enemy_registry.gd")
	var at:=Vector3.INF
	for point in [Vector3(7,0,1),Vector3(-7,0,1),Vector3(1,0,7),Vector3(1,0,-7)]:
		if world.is_free(point,.8):at=point;break
	if not expect(at.is_finite(),"distinct new arena has actual clear spawn point"):return false
	var foe:Node=main.enemy_spawner.spawn(reg.get_enemy(&"shadow_creature"),at)
	await ticks(3)
	_read_reference()
	var different:=0;var same:=0
	for x in range(-14*4,14*4+1):
		for z in range(-14*4,14*4+1):
			var spot:=Vector3(x*.25,0,z*.25)
			var old:=0.
			for patch in old_patches:
				if Vector2(spot.x-patch.x,spot.z-patch.y).length()<patch.z+.10:old=maxf(old,patch.w)
			var now:=_reference_floor(spot)
			if old!=now:different+=1
			if foe._view._support_floor_at(spot)==now:same+=1
	return expect(main.get_node("Arena").get_instance_id()!=old_arena_id and different>0 and same==113*113,"actual physical R distinct seed invalidates ground cache; %d differing old points, all %d exact new"%[different,same])

func _journey()->void:
	if not expect(_isolated(),"verified disposable diagnostic"):return
	repetition=1;runtime_manifest=OS.get_environment("PERF_RUNTIME_MANIFEST_SHA")
	run_state=root.get_node("RunState");events=root.get_node("Events");language=root.get_node("Language");world=root.get_node("World");balance=root.get_node("Balance")
	root.size=Vector2i(1280,720)
	var accessibility:=root.get_node("Accessibility")
	for id in [&"graphics_background_particles",&"graphics_shadows",&"graphics_dense_decor"]:
		graphics_snapshot[String(id)]=accessibility.graphics_enabled(id)
	graphics_snapshot["reduced_effects"]=accessibility.reduced
	graphics_snapshot["rigged_cats"]=root.get_node("ViewModes").rigged_cats
	var output:Array=[]
	if OS.execute("/usr/bin/getconf",PackedStringArray(["CLK_TCK"]),output,true)==0:clock_ticks_per_s=int(String(output[0]).strip_edges())
	if not expect(clock_ticks_per_s>0,"independent process CPU clock"):return
	await ticks(3)
	var initial:=true
	for mode in ["original","candidate","candidate","original"]:
		if not await _case(mode,initial):return
		initial=false
	if not await _distinct_arena():return
	root.get_node("AudioManager").stop_all()
	print("checks: %d    failures: 0\nRESULT: ALL PASS (production exact support A/B/B/A and distinct arena)"%checks);quit(0)
