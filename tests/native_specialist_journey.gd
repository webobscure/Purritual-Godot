class_name NativeSpecialistJourneyTree
extends "res://tests/forest_windfall_journey.gd"
## Ordinary F5 and genuine WaveDirector budget, kind and position RNG. The
## player walks the actual native roads. Census fixture: for the four windows
## we set clock age, not budget or allow-list; observe births before freezing
## their AI, then retire older observed actors to keep vacancies. This is a
## release/placement test, not a balance, rendering or survival playtest.
const IDS := [&"forest_rootsnarer",&"marsh_lantern",&"graveyard_bellringer",&"ruins_sentinel"]
const ZONES := [&"forest",&"swamp",&"graveyard",&"ruins"]
const WINDOWS := [135.,165.,210.,240.]
const GATES := [90.,120.,165.,195.]
var main:Node
var waves:Node
var w:Node
var walker:CharacterBody3D
var rows:Array[Dictionary]=[]
var observe:=false
var legal:=true
var crossed:=0
var v1:Array[StringName]=[&"shadow_creature",&"fast_shadow",&"skeleton_cultist",&"tiny_demon"]

func _birth(e:Node3D)->void:
	if not observe:return
	var zone:StringName=w.zone_at(e.global_position)
	var id:StringName=e.definition.id
	var at:=e.global_position
	var gap:=Vector2(at.x-walker.global_position.x,at.z-walker.global_position.z).length()
	var j:=IDS.find(id)
	legal=legal and gap>=waves.SPAWN_RING.x-.02 and gap<=waves.SPAWN_RING.y+.02 and not waves.is_visible(at) and w.is_free(at,e.definition.body_radius()+.19)
	legal=legal and (v1.has(id) or (j>=0 and ZONES[j]==zone and waves.run_time>=GATES[j]))
	legal=legal and main.enemy_spawner.alive_count()<=waves.HARD_CAP and waves.allowed_kinds.is_empty() and waves.spawned_by_kind.get(id,0)>0
	crossed+=int(zone!=w.zone_at(walker.global_position))
	rows.append({"id":id,"zone":zone,"time":waves.run_time,"serial":e.serial})
	# Do not mend health or move actors. After observing the genuine birth,
	# freeze this census actor; 040 independently exercises real live pressure.
	e.set_active(false)
	e.set_physics_process(false)

func _hub(start:Vector2)->bool:
	var p:=Vector2(walker.global_position.x,walker.global_position.z)
	var a:=p.normalized()
	if a==Vector2.ZERO:a=start.normalized()
	var delta:=wrapf(start.angle()-a.angle(),-PI,PI)
	var pts:=PackedVector2Array([a*8.0])
	var n:=maxi(1,ceili(absf(delta)/.3))
	for i in range(1,n+1):pts.append(Vector2.from_angle(a.angle()+delta*float(i)/n)*8.0)
	pts.append(start)
	return await _walk(walker,pts,false)

func _journey()->void:
	if not expect(_isolated(),"true F5 on a disposable profile"):return
	root.size=Vector2i(850,480)
	await ticks(3)
	main=await arrival(MAIN)
	if not is_instance_valid(main):return
	if OS.get_cmdline_user_args().has("--route-trial"):
		await _legacy_trial()
		return
	var guide:=get_first_node_in_group("first_run_guide")
	var seed:=42 if OS.get_cmdline_user_args().has("--run-seed=42") else 83
	var lang:Node=root.get_node("Language")
	var wanted:="en" if seed==42 else "ru"
	if lang.current!=wanted:
		if not await click(guide._language):return
	if not await click(guide._skip):return
	if not await hunt(main):return
	w=root.get_node("World"); waves=main.waves; walker=main.player
	if not expect(w.layout.expanded_run and main.flow.state_name()=="HUNT" and waves.allowed_kinds.is_empty() and lang.current==wanted,"normal expanded run / empty diagnostic allow-list / "+wanted):return
	main.spawner.set_enabled(false)
	walker.auto_attack=false
	root.get_node("Events").enemy_spawned.connect(_birth)
	observe=true
	# Do not advance to the late window until the real first minute has elapsed.
	while waves.run_time<59.8:await ticks(1)
	if not expect(rows.size()>0 and rows.all(func(r:Dictionary)->bool:return r.id==&"shadow_creature") and legal,"unchanged first minute: only real Feral births (%d)"%rows.size()):return
	waves.active=false
	main.enemy_spawner.clear()
	await ticks(2)
	for j in 4:
		var road:=PackedVector2Array()
		for pth:Dictionary in w.layout.paths:
			if pth.zone==ZONES[j]:road=pth.points.duplicate();break
		if not expect(road.size()>=3 and await _hub(road[0]) and await _walk(walker,road,false),"ordinary movement to "+String(ZONES[j])):return
		if not expect(w.zone_at(walker.global_position)==ZONES[j],"actual player in native district"):return
		var seen_before:=rows.size()
		waves.run_time=WINDOWS[j]
		waves.active=true
		var match_row:Dictionary={}
		for n in 3600:
			await ticks(1)
			for k in range(seen_before,rows.size()):
				if rows[k].id==IDS[j]:
					match_row=rows[k];break
			if not match_row.is_empty():break
			# Census: retire only already-recorded actors, without killing,
			# seeding, forcing a kind/point or injecting budget. The director
			# must earn every subsequent ticket through real physics time.
			if main.enemy_spawner.alive_count()>=4:
				main.enemy_spawner.alive()[0].queue_free()
		waves.active=false
		if not expect(not match_row.is_empty() and match_row.zone==ZONES[j] and legal,"natural %s on its true native soil, all observed births legal; %s"%[IDS[j],str(match_row)]):return
		print("NATIVE_FIRST ",ZONES[j]," ",match_row," window ",WINDOWS[j]," births ",rows.size()-seen_before)
		main.enemy_spawner.clear()
		await ticks(2)
		if j<3:
			road.reverse()
			if not expect(await _walk(walker,road,false),"return from native road without teleport"):return
	if not expect(legal and crossed>0 and waves.max_spawned_in_a_tick<=waves.MAX_PER_TICK,"actual accepted birth zone (including %d across player boundary), original per-tick and population caps"%crossed):return
	var rs:=root.get_node("RunState")
	if not expect(main.pit.energy==0 and rs.experience.total_xp==0 and rs.ledger.offerings==0,"no XP, offerings or energy produced by census"):return
	print("checks: %d    failures: 0\nRESULT: ALL PASS (%d)"%[checks,seed])
	quit(0)

func _legacy_trial()->void:
	var guide:=get_first_node_in_group("first_run_guide")
	if is_instance_valid(guide) and guide.is_open():
		if not await click(guide._skip):return
	if not await hunt(main):return
	w=root.get_node("World");waves=main.waves;walker=main.player
	if not expect(not w.layout.expanded_run and w.layout.route_variant and waves.allowed_kinds.is_empty(),"real legacy D16 route trial with unchanged ordinary list"):return
	main.spawner.set_enabled(false)
	walker.auto_attack=false
	root.get_node("Events").enemy_spawned.connect(_birth)
	observe=true
	waves.run_time=600.
	for i in 2000:
		await ticks(1)
		if rows.size()>=16:break
	if not expect(rows.size()>=16 and legal and rows.all(func(r:Dictionary)->bool:return v1.has(r.id)),"mature D16 timed births stay within the four legacy enemies"):return
	var picks_ok:=true
	for path:Dictionary in w.layout.paths:
		var soil:=xyz(path.points[-1])
		for i in 160:
			var kind=waves.pick_kind(soil)
			picks_ok=picks_ok and kind!=null and v1.has(kind.id)
	if not expect(picks_ok,"640 native-zone legacy trial rolls, no district specialist leakage"):return
	print("checks: %d    failures: 0\nRESULT: ALL PASS (legacy)"%checks)
	quit(0)
