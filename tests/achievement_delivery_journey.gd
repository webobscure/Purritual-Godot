class_name AchievementDeliveryJourneyTree
extends "res://tests/newcomer_journey.gd"
## Real F5 -> true final district crossing and actual ordinary boss seen/defeat
## -> durable V2 events -> blocked local adapter -> process relaunch delivery.
## Four other bosses and three visits are explicit earlier-history fixtures;
## final facts are obtained only from resolved movement/actual Health events.
const PATH := "user://bestiary_test_078_delivery.json"
const QUEUE := PATH+".delivery.json"
const SINK := PATH+".sink.json"
const REGIONS := PATH+".regions.json"
var game: Node
var recorder: Node
var profile: RefCounted
var world: Node
var profile_type: Script
var catalog: Script
var v2: Script
var ids: Script
var roster: Script
var notices: Array[PackedStringArray]=[]

func _write(path: String, data: Dictionary) -> void:
	var f:=FileAccess.open(path,FileAccess.WRITE);f.store_string(JSON.stringify(data)+"\n");f.flush();f.close()
func _read(path: String) -> String:
	return FileAccess.get_file_as_string(path) if FileAccess.file_exists(path) else ""
func _has(names: PackedStringArray, name: String) -> bool:
	return name in names
func _all(names: PackedStringArray) -> bool:
	return names.size()==ids.NAMES.size() and Array(names).all(func(name: String)->bool:return name in ids.NAMES)

func _arrive() -> bool:
	game=await arrival(MAIN)
	if game==null:return false
	await ticks(3)
	var guide:=get_first_node_in_group("first_run_guide")
	if is_instance_valid(guide) and guide.is_open():
		if not await click(guide._skip):return false
	if not await hunt(game):return false
	recorder=game.get_node("BestiaryRecorder")
	return expect(not recorder._genuine() and recorder._delivery==null and not FileAccess.file_exists("user://achievement_delivery.json") and not FileAccess.file_exists("user://achievement_local_sink.json"),"headless default archive cannot attach or write player outbox/sink")

func _opt_in(regular: bool) -> bool:
	if not expect(recorder.use_test_profile(PATH) and recorder.prepare()==regular,"isolated bestiary recorder opt-in; actual ordinary RUN only"):return false
	profile=recorder.profile
	if regular:
		# Stop incidental unrelated scan facts, keep actual events/delivery loop.
		recorder._hunt_complete=true
	return expect((recorder._delivery!=null)==regular,"delivery observer shares genuine recorder lifecycle")

func _quiet() -> void:
	game.player.auto_attack=false
	game.waves.active=false;game.enemy_spawner.clear();game.spawner.set_enabled(false)
	for c in get_nodes_in_group("cats"):c.queue_free()
	await ticks(4)

func _cross_forest() -> bool:
	# Fixture placement remains in the clearing on an actual seeded path.
	# Then ordinary Input movement, real collision/World classification only.
	var forest:Dictionary={}
	for path:Dictionary in world.layout.paths:
		if path.zone==&"forest":forest=path;break
	if not expect(not forest.is_empty(),"actual seeded map contains forest path"):return false
	var points:PackedVector2Array=forest.points
	var a2:=points[0];var dir:Vector2=(points[1]-a2).normalized()
	var start:=Vector3.ZERO;var end:=Vector3.ZERO;var found:=false
	for offset in range(0,20):
		var a:=a2-dir*float(offset)*.25
		var av:=Vector3(a.x,0,a.y)
		if world.zone_at(av)!=&"clearing":continue
		for step in range(1,36):
			var b:=a+dir*float(step)*.20
			var bv:=Vector3(b.x,0,b.y)
			if world.zone_at(bv)==&"forest" and world.segment_clear(av,bv,.75):
				start=av;end=bv;found=true;break
		if found:break
	if not expect(found,"real clear crossing segment from clearing to forest") :return false
	var p:Node3D=game.player
	p.global_position=start;p.velocity=Vector3.ZERO;p._knockback=Vector3.ZERO;await ticks(2)
	if not expect(world.zone_at(p.global_position)==&"clearing" and not "region/forest" in profile.regions.durable_ids(),"fixture placement alone does not grant visit") :return false
	for i in 200:
		if world.zone_at(p.global_position)==&"forest":break
		movement(end-p.global_position);await ticks(1)
	_stop_moving();await ticks(5)
	return expect(world.zone_at(p.global_position)==&"forest" and "region/forest" in profile.regions.durable_ids() and v2.FOUR_DISTRICTS in profile.durable_milestones(),"actual physical movement across resolved boundary durably grants fourth district")

func _seen_and_defeat(missing: String) -> bool:
	# Meter-only fixture shortens summoning; real ordinary roster unchanged.
	game.pit.add_energy(game.pit.target_energy-game.pit.energy)
	for i in 800:
		if game.flow.state_name()=="BOSS_FIGHT":break
		await ticks(1)
	var boss:Node3D=game.flow.boss
	if not expect(game.flow.state_name()=="BOSS_FIGHT" and is_instance_valid(boss) and boss.health.is_alive() and "boss/"+String(game.flow.selected_boss_id())==missing,"true ordinary seeded summon supplies the previously missing pantheon member") :return false
	await ticks(4)
	if not expect(profile.bits(missing)==catalog.SEEN and v2.PANTHEON_SEEN in profile.durable_milestones() and not v2.PANTHEON_DEFEATED in profile.durable_milestones(),"actual fight entry grants seen cohort only after durable checkpoint") :return false
	if not expect(_has(recorder._delivery.queue.pending(),v2.PANTHEON_SEEN) and not _has(recorder._delivery.queue.pending(),v2.PANTHEON_DEFEATED),"observer enqueues true V2 seen but not premature defeat") :return false
	if not expect(boss.health.apply_damage(boss.health.hp,game.player),"accepted lethal Health hit against actual summoned boss") :return false
	for i in 90:
		if game.flow.state_name()=="VICTORY":break
		await ticks(1)
	await ticks(5)
	return expect(game.flow.state_name()=="VICTORY" and boss.health.hp==0 and profile.bits(missing)==(catalog.SEEN|catalog.DEFEATED) and _all(profile.durable_milestones()),"accepted ordinary victory persists final pantheon defeat; all V1/V2 names coexist")

func _journey() -> void:
	if not expect(_isolated(),"real F5 delivery disposable profile") :return
	requested_language=OS.get_environment("PURRITUAL_JOURNEY_LANGUAGE");language=root.get_node("Language");language.choose(requested_language)
	run_state=root.get_node("RunState");events=root.get_node("Events");world=root.get_node("World")
	profile_type=load("res://scripts/bestiary/profile.gd");catalog=load("res://scripts/bestiary/catalog.gd");v2=load("res://scripts/bestiary/achievement_catalog_v2.gd");ids=load("res://scripts/achievements/achievement_ids.gd");roster=load("res://scripts/bosses/boss_roster.gd")
	root.size=Vector2i(850,480)
	var phase:=OS.get_environment("PURRITUAL_DELIVERY_PHASE")
	if not await _arrive():return
	if phase=="trial":
		if not _opt_in(false):return
		await _quiet()
		game.pit.add_energy(game.pit.target_energy-game.pit.energy)
		for i in 800:
			if game.flow.state_name()=="BOSS_FIGHT":break
			await ticks(1)
		var boss:Node3D=game.flow.boss
		if not expect(game.flow.state_name()=="BOSS_FIGHT" and is_instance_valid(boss) and boss.health.is_alive(),"actual route trial summons a real boss"):return
		if not expect(boss.health.apply_damage(boss.health.hp,game.player),"actual trial Health defeat is accepted in gameplay only"):return
		await ticks(5)
		if not expect(game.flow.state_name()=="VICTORY" and boss.health.hp==0,"real trial victory reached"):return
		if not expect(not FileAccess.file_exists(PATH) and not FileAccess.file_exists(QUEUE) and not FileAccess.file_exists(SINK),"even actual route trial victory cannot create achievement outbox or local acceptance"):return
	elif phase=="earn":
		if not expect(not FileAccess.file_exists(PATH) and not FileAccess.file_exists(QUEUE) and not FileAccess.file_exists(SINK),"distinct fresh process profile with no receipt files"):return
		# Ordinary no-omen named-stream selection is pure and does not consume any
		# gameplay draw. The later naturally summoned identity must match exactly.
		var missing:="boss/"+String(roster.select(false))
		var stamps:Dictionary={}
		for id in profile_type.ARCHIVIST_V1:
			if id!=missing:stamps[id]=5 if id.begins_with("cat/") else 9
		for id in v2.PANTHEON:
			if id!=missing:stamps[id]=9
		_write(PATH,{"version":1,"stamps":stamps})
		_write(REGIONS,{"version":1,"visited":["region/swamp","region/graveyard","region/ruins"]})
		DirAccess.make_dir_absolute(SINK+".new")
		if not _opt_in(true):return
		profile.v2_checkpoint_saved.connect(func(keys:PackedStringArray)->void:notices.append(keys.duplicate()))
		var baseline:PackedStringArray=profile.durable_milestones()
		if not expect(not v2.PANTHEON_SEEN in baseline and not v2.PANTHEON_DEFEATED in baseline and not v2.FOUR_DISTRICTS in baseline and recorder._delivery.queue.pending()==baseline and not baseline.is_empty(),"startup reconciles original durable V1 names but no missing V2 fact") :return
		var before:=_read(QUEUE);var archive_before:=_read(PATH)
		profile.checkpoint_saved.emit(PackedStringArray(ids.NAMES));profile.v2_checkpoint_saved.emit(PackedStringArray(ids.NAMES));notices.clear()
		if not expect(_read(QUEUE)==before and _read(PATH)==archive_before and recorder._delivery.queue.pending()==baseline,"forged signal payload rejected; reads only actual durable milestones") :return
		await _quiet()
		if not expect(recorder._delivery.queue.last_error!=OK and recorder._delivery.queue.pending()==baseline and not FileAccess.file_exists(SINK),"actual scene attempts local delivery, obstruction leaves original durable pending IDs"):return
		if not await _cross_forest():return
		if not expect(v2.FOUR_DISTRICTS in recorder._delivery.queue.pending() and not FileAccess.file_exists(SINK) and notices.size()==1,"genuine region checkpoint enqueues V2 despite unavailable fake adapter") :return
		# Real Escape pause suspends retry cadence and leaves exact outbox bytes.
		var q_before:=_read(QUEUE)
		await key(KEY_ESCAPE)
		if not expect(paused and game.get_node("PauseMenu").is_open(),"actual pause menu during queued local delivery") :return
		var retry_clock:float=recorder._delivery._next_retry
		await ticks(12)
		if not expect(_read(QUEUE)==q_before and not FileAccess.file_exists(SINK) and recorder._delivery._next_retry==retry_clock,"paused retry never advances timer or changes pending/acceptance") :return
		await key(KEY_ESCAPE)
		if not expect(not paused,"real Escape resumes scene") :return
		if not await _seen_and_defeat(missing):return
		if not expect(_all(recorder._delivery.queue.pending()) and recorder._delivery.queue.acknowledged().is_empty() and not FileAccess.file_exists(SINK) and notices.size()==3,"all seven stable keys durably queued through real 3 V2 checkpoints while adapter failed") :return
		var stored:Dictionary=JSON.parse_string(_read(QUEUE))
		if not expect(stored.pending.size()==7 and stored.acknowledged.is_empty() and stored.backend=="local_preview_v1","offline pending bytes survive this process ending") :return
		# Durable queue must survive a process restart, not a second fake unlock.
		DirAccess.remove_absolute(SINK+".new")
	elif phase=="relaunch":
		var before:=_read(QUEUE);var archive_before:=_read(PATH);var regions_before:=_read(REGIONS)
		if not expect(not before.is_empty() and JSON.parse_string(before).pending.size()==7 and not FileAccess.file_exists(SINK),"fresh Godot process sees all pending keys from previous run") :return
		if not _opt_in(true):return
		if not expect(_all(profile.durable_milestones()) and _all(recorder._delivery.queue.pending()) and _read(QUEUE)==before,"startup reads exact prior archive and pending bytes, no duplicate enqueue") :return
		for i in 600:
			if recorder._delivery.queue.pending().is_empty():break
			await ticks(1)
		if not expect(recorder._delivery.queue.pending().is_empty() and _all(recorder._delivery.queue.acknowledged()) and _all(recorder._delivery.adapter.accepted()),"real scene retries local simulator and acknowledges all seven exactly once") :return
		var final_queue:=_read(QUEUE);var final_sink:=_read(SINK)
		if not expect(JSON.parse_string(final_sink).accepted.size()==7 and JSON.parse_string(final_queue).acknowledged.size()==7 and _read(PATH)==archive_before and _read(REGIONS)==regions_before,"outbox/preview acknowledgements are separate from immutable archive facts") :return
		var old_run:int=run_state.run_number
		await key(KEY_R);await ticks(13)
		if not await _arrive():return
		if not expect(run_state.run_number!=old_run,"physical R loads a new ordinary scene") :return
		if not _opt_in(true):return
		await ticks(12)
		if not expect(recorder._delivery.queue.pending().is_empty() and _all(recorder._delivery.queue.acknowledged()) and _read(QUEUE)==final_queue and _read(SINK)==final_sink and _read(PATH)==archive_before and _read(REGIONS)==regions_before,"ordinary restart reconciliation is idempotent and all persisted bytes unchanged") :return
	else:
		expect(false,"known delivery proof phase");return
	if not expect(not FileAccess.file_exists("user://achievement_delivery.json") and not FileAccess.file_exists("user://achievement_local_sink.json"),"no default player achievement files or live Steam involved") :return
	print("checks: %d    failures: 0\nRESULT: ALL PASS (%s/%s)"%[checks,requested_language,phase]);quit(0)
