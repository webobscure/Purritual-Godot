class_name DistrictAmbienceJourneyTree
extends "res://tests/newcomer_journey.gd"
## Actual ordinary F5 and physical keyboard district traversal. The only
## fixture isolates unrelated enemy/cat traffic; no player positions, body,
## HP, audio clock or district state are injected. Headless checks actual
## PCM, stream/playback identities, mixer and gains, not perceived loudness.
const ZONES := [&"forest",&"swamp",&"graveyard",&"ruins"]
const R := 1.05 # generous legal walking envelope, full player radius inside
var game:Node
var p:CharacterBody3D
var world:Node
var mix:Node
var bed:Node
var observed:Dictionary={}
var overlaps:=0
var invariant:=true
var violations:Dictionary={}
var max_weight_step:=0.
var previous_weights:=PackedFloat32Array([0.,0.])
var previous_ids:Array=[]
var tracking:=false
var trace_ids:Array=[]
var distance_m:=0.
var max_step:=0.
var previous_position:=Vector3.INF
var graph:AStar2D
var cells:Dictionary={}
var reversed:=false
var want_reverse:=false
var reverse_from:=&""
var reverse_at:=Vector3.INF
var reverse_playback:AudioStreamPlayback
var reverse_slot:=-1

func _xy(v:Vector3)->Vector2:return Vector2(v.x,v.z)
func _xyz(v:Vector2)->Vector3:return Vector3(v.x,0.,v.y)
func _count_beds()->int:
	return int(bed._ids[0]!=&"")+int(bed._ids[1]!=&"")

func _guard(ok:bool,label:String)->void:
	if not ok:
		violations[label]=int(violations.get(label,0))+1
		invariant=false

func _sample()->void:
	if not tracking or not is_instance_valid(bed) or not is_instance_valid(p):return
	if previous_position.is_finite():
		var step:=_xy(p.global_position-previous_position).length()
		distance_m+=step;max_step=maxf(max_step,step)
	previous_position=p.global_position
	var ids:Array=bed._ids.duplicate()
	var w:PackedFloat32Array=bed._weights.duplicate()
	if ids!=trace_ids:
		print("AMBIENCE_BORDER raw=",world.zone_at(p.global_position)," desired=",bed._desired," ids=",ids," weights=",w," at=",p.global_position)
		trace_ids=ids.duplicate()
	_guard(w[0]+w[1]<=1.0001 and w[0]>=0. and w[1]>=0.,"linear_sum")
	_guard(not (ids[0]!=&"" and ids[0]==ids[1]) and bed._slots.size()==2,"unique_two")
	for i in 2:
		var q:AudioStreamPlayer=bed._slots[i]
		_guard(q.bus==&"Ritual Environment","bus")
		if ids[i]!=&"":
			observed[ids[i]]=true
			_guard(q.stream==mix.district_ambience_stream(ids[i]) and (q.playing or (paused and q.stream_paused)),"live_or_paused_stream")
			if previous_ids.size()==2 and previous_ids[i]==ids[i]:
				var diff:=absf(w[i]-previous_weights[i]);max_weight_step=maxf(max_weight_step,diff)
				_guard(diff<=.017,"smooth_weight")
		else:_guard(q.stream==null and w[i]==0.,"empty_slot")
	if ids[0]!=&"" and ids[1]!=&"" and w[0]>.025 and w[1]>.025:overlaps+=1
	previous_ids=ids;previous_weights=w

func _digest(data:PackedByteArray)->String:
	var h:=HashingContext.new();h.start(HashingContext.HASH_SHA256);h.update(data);return h.finish().hex_encode()

func _pcm()->bool:
	var signatures:Dictionary={}
	var differences:Dictionary={}
	for zone in ZONES:
		var stream:AudioStreamWAV=mix.district_ambience_stream(zone)
		if not expect(stream!=null and stream.mix_rate==22050 and not stream.stereo and stream.format==AudioStreamWAV.FORMAT_16_BITS and stream.loop_mode==AudioStreamWAV.LOOP_FORWARD and stream.loop_begin==0 and stream.loop_end==176400 and stream.data.size()==352800,"real cached 8-second PCM loop: "+String(zone)):return false
		var d:=stream.data
		var count:=stream.loop_end
		var first:=float(d.decode_s16(0))/32767.
		var last:=first;var total:=0.;var sq:=0.;var peak:=0.;var diff:=0.;var largest:=0.
		for i in count:
			var v:=float(d.decode_s16(i*2))/32767.
			var step:=absf(v-last)
			sq+=v*v;total+=v;peak=maxf(peak,absf(v));diff+=step;largest=maxf(largest,step);last=v
		var rms:=sqrt(sq/count);var seam:=absf(last-first);var mean_step:=diff/(count-1)
		var signature:=_digest(d)
		signatures[signature]=true
		differences[zone]=mean_step/rms
		print("AMBIENCE_PCM ",zone," rms=",rms," peak=",peak," dc=",total/count," seam=",seam," step=",mean_step," maxstep=",largest," sha=",signature)
		if not expect(rms>.06 and rms<=.156 and peak<=.571 and absf(total/count)<.0002 and seam<=largest+.0001 and seam<=maxf(.04,mean_step*7.),"bounded non-clipping PCM, near-zero DC and no discontinuous loop seam: "+String(zone)):return false
	if not expect(signatures.size()==4 and differences.forest>differences.ruins*1.35 and differences.swamp>differences.ruins and differences.graveyard>differences.ruins,"four genuinely distinct signals; foliage/water/stone brighter than the hollow low bed"):return false
	return expect(mix.district_ambience_stream(&"unknown")==null and mix.district_ambience_stream(&"clearing")==null,"no ambient track in clearing or unknown district")

## A graph of actual registered free-space, not a path teleport. It only
## guides physical keyboard: inner loop lets us test the real noisy borders
## without following a 500m outer route in both independent processes.
func _map(ring:bool,allowed:Array=[])->void:
	graph=AStar2D.new();cells.clear()
	for x in range(-32,33):
		for z in range(-32,33):
			var point:=Vector2(x,z)
			if point.length()>32. or point.length()<3.2 or (ring and point.length()<16.7):continue
			if not world.is_inside(_xyz(point),R) or not world.is_free(_xyz(point),R):continue
			if not allowed.is_empty() and not world.zone_at(_xyz(point)) in allowed:continue
			var id:=graph.get_available_point_id()
			graph.add_point(id,point);cells[Vector2i(x,z)]=id
	for cell:Vector2i in cells:
		var a:Vector2=Vector2(cell)
		for offset:Vector2i in [Vector2i(1,0),Vector2i(0,1),Vector2i(1,1),Vector2i(1,-1)]:
			var other:=cell+offset
			if not cells.has(other):continue
			var b:=Vector2(other)
			if ring and Geometry2D.get_closest_point_to_segment(Vector2.ZERO,a,b).length()<16.2:continue
			if world.segment_clear(_xyz(a),_xyz(b),R):graph.connect_points(cells[cell],cells[other])

func _target(zone:StringName)->Vector2:
	var best:=Vector2.INF;var cost:=INF
	var center:Vector2=world.layout.zone(zone).centre
	var target:=center.normalized()*22.5
	for cell:Vector2i in cells:
		var v:=Vector2(cell)
		if v.length()<19. or v.length()>28. or world.zone_at(_xyz(v))!=zone:continue
		if v.distance_to(target)<cost:
			cost=v.distance_to(target);best=v
	return best

func _walk(at:Vector3,limit:=360,tol:=.31)->bool:
	for i in limit:
		var diff:=_xy(at-p.global_position)
		if diff.length()<=tol:_stop_moving();return true
		if want_reverse and not reversed:
			var raw:StringName=world.zone_at(p.global_position)
			if raw==reverse_from:
				reverse_at=p.global_position
			elif _reversing():
				# Stop only after the actual crossed border admits a new bed.
				_stop_moving();return true
		movement(_xyz(diff).rotated(Vector3.UP,-float(p._camera_yaw)))
		await ticks(1)
	_stop_moving()
	print("AMBIENCE walk blocked ",p.global_position," to ",at)
	return false

func _reversing()->bool:
	return want_reverse and not reversed and bed._desired!=reverse_from and _count_beds()==2 and reverse_slot>=0 and bed._ids[reverse_slot]==reverse_from

func _do_reverse()->bool:
	var oldplay:AudioStreamPlayback=bed._slots[reverse_slot].get_stream_playback()
	if not reverse_at.is_finite():return false
	reversed=true
	var direction:=_xy(reverse_at-p.global_position).normalized()
	var goal:=reverse_at+_xyz(direction)*.18
	if not await _walk(goal,120,.13):return false
	await ticks(18)
	print("AMBIENCE_REVERSE raw=",world.zone_at(p.global_position)," desired=",bed._desired," ids=",bed._ids," weights=",bed._weights," same=",bed._slots[reverse_slot].get_stream_playback()==reverse_playback)
	if not expect(world.zone_at(p.global_position)==reverse_from and bed._desired==reverse_from and bed._ids[reverse_slot]==reverse_from and oldplay==reverse_playback and bed._slots[reverse_slot].get_stream_playback()==reverse_playback,"physical border reversal reuses the same retiring playback before zero gain"):return false
	want_reverse=false
	return true

func _walk_zone(zone:StringName)->bool:
	var destination:=_target(zone)
	if not destination.is_finite():return false
	var start:=graph.get_closest_point(_xy(p.global_position))
	var finish:=graph.get_closest_point(destination)
	var path:=graph.get_point_path(start,finish)
	if path.is_empty():return false
	for point:Vector2 in path:
		if not await _walk(_xyz(point)):return false
		if _reversing():
			if not await _do_reverse():return false
			return await _walk_zone(zone)
	_stop_moving()
	# A short third-zone crossing may first retire one side, then start a
	# fresh 1.35s fade. Wait for the real stable target, with a 4s cap.
	for i in 240:
		var slot:int=bed._ids.find(zone)
		if world.zone_at(p.global_position)==zone and slot>=0 and bed._weights[slot]>.999 and _count_beds()==1:break
		if _reversing():
			if not await _do_reverse():return false
			return await _walk_zone(zone)
		await ticks(1)
	var i:int=bed._ids.find(zone)
	return world.zone_at(p.global_position)==zone and i>=0 and bed._weights[i]>.999 and _count_beds()==1

func _slot(zone:StringName)->AudioStreamPlayer:
	var i:int=bed._ids.find(zone)
	return null if i<0 else bed._slots[i]

func _pause_audio()->bool:
	await key(KEY_ESCAPE)
	var menu:Node=game.get_node("PauseMenu")
	if not expect(paused and menu.is_open(),"actual Esc pauses the live district"):return false
	var weights:PackedFloat32Array=bed._weights.duplicate()
	var ids:Array=bed._ids.duplicate()
	var active:AudioStreamPlayer=_slot(world.zone_at(p.global_position))
	var playback:AudioStreamPlayback=active.get_stream_playback()
	await ticks(24)
	if not expect(active.stream_paused and bed._weights==weights and bed._ids==ids and active.get_stream_playback()==playback,"pause freezes fade and pauses existing playback (no new stream)"):return false
	if not await click(menu._settings):return false
	if not await click(menu._sound):return false
	var panel:Control=menu._sound_page
	var lower:BaseButton=panel.find_child("Environment",true,false).get_node("Lower")
	for i in 10:
		if not await click(lower):return false
	var bus:=AudioServer.get_bus_index(&"Ritual Environment")
	if not expect(mix.volume(&"environment")==0 and AudioServer.is_bus_mute(bus) and not AudioServer.is_bus_mute(AudioServer.get_bus_index(&"Ritual Effects")) and active.get_stream_playback()==playback,"real localized settings mute only Environment; the existing bed is not restarted"):return false
	await key(KEY_ESCAPE);await key(KEY_ESCAPE);await key(KEY_ESCAPE)
	return expect(not paused and not active.stream_paused and active.get_stream_playback()==playback,"resume continues the same playback, even while Environment is muted")

func _unmute()->bool:
	var active:AudioStreamPlayer=_slot(world.zone_at(p.global_position))
	var playback:AudioStreamPlayback=active.get_stream_playback()
	await key(KEY_ESCAPE)
	var menu:Node=game.get_node("PauseMenu")
	if not await click(menu._settings):return false
	if not await click(menu._sound):return false
	var raise:BaseButton=menu._sound_page.find_child("Environment",true,false).get_node("Raise")
	for i in 10:
		if not await click(raise):return false
	if not expect(mix.volume(&"environment")==100 and not AudioServer.is_bus_mute(AudioServer.get_bus_index(&"Ritual Environment")) and active.get_stream_playback()==playback,"unmute restores mixer gain, not playback or zone admission"):return false
	await key(KEY_ESCAPE)
	if not await click(menu._motion):return false
	await key(KEY_ESCAPE);await key(KEY_ESCAPE)
	await ticks(46)
	if not expect(root.get_node("Accessibility").reduced and absf(bed._reduced_gain-.45)<.001 and active.volume_db<=-28. and active.get_stream_playback()==playback,"existing reduced-effects toggle lowers the bed without replay"):return false
	await key(KEY_ESCAPE)
	if not await click(menu._settings):return false
	if not await click(menu._motion):return false
	await key(KEY_ESCAPE);await key(KEY_ESCAPE)
	await ticks(46)
	return expect(not root.get_node("Accessibility").reduced and bed._reduced_gain>.999 and active.get_stream_playback()==playback,"restoring effects smoothly restores the original bed")

func _strike_and_priority()->bool:
	var active:AudioStreamPlayer=_slot(world.zone_at(p.global_position))
	var playback:AudioStreamPlayback=active.get_stream_playback()
	var strikes:Dictionary={"count":0,"duck":1.0,"voice":false}
	var on_voice:=func(priority:int)->void:
		if priority==mix.Priority.LOW and mix.instances("player_attack")>0:
			strikes.count+=1;strikes.duck=minf(strikes.duck,bed._duck)
			for i in mix._voices.size():
				if mix._voices[i].get("event","")=="player_attack" and mix._players[i].playing and mix._players[i].volume_db==-12. and mix._players[i].bus==&"Ritual Effects":strikes.voice=true
	mix.voice_admitted.connect(on_voice)
	var cam:=root.get_camera_3d()
	var at:=root.get_final_transform()*cam.unproject_position(p.global_position+Vector3(1.,0.,-2.))
	var motion:=InputEventMouseMotion.new();motion.position=at;motion.global_position=at;Input.parse_input_event(motion);Input.flush_buffered_events()
	for down in [true,false]:
		var e:=InputEventMouseButton.new();e.position=at;e.global_position=at;e.button_index=MOUSE_BUTTON_LEFT;e.pressed=down;Input.parse_input_event(e);Input.flush_buffered_events();await ticks(2)
	mix.voice_admitted.disconnect(on_voice)
	if not expect(strikes.count>0 and strikes.voice and strikes.duck<=.521 and active.get_stream_playback()==playback and mix._players.size()==8,"physical LMB attack admits its original full-gain one-shot; bed ducks without stealing a pool voice"):return false
	# Actual existing cue admission under a synthetic competing event storm;
	# the storm is not a claim about a naturally occurring hundred-enemy run.
	for e in ["player_hit","boss_hit","cat_meow","enemy_hit","enemy_death","ritual_accept","catch_miss","boss_swipe"]:mix.play(e)
	var before:int=mix.stolen
	var heard:bool=mix.play_environment("boss_summon")
	var found:=false
	for i in mix._voices.size():
		if mix._voices[i].get("event","")=="boss_summon" and mix._players[i].playing and mix._players[i].volume_db==-12. and mix._players[i].bus==&"Ritual Environment":found=true
	if not expect(heard and found and bed._duck<=.131 and active.volume_db<=-39. and mix.active_voices()<=8 and mix.stolen>=before and active.get_stream_playback()==playback,"critical tell keeps its original bus/gain under a voice storm; bed instantly ducks >17 dB without replacing a voice"):return false
	print("AMBIENCE MIX critical_db=",active.volume_db," bed_base=",bed.BED_DB," voices=",mix.active_voices())
	return true

func _journey()->void:
	if not expect(_isolated(),"verified disposable F5 profile only"):return
	requested_language=OS.get_environment("PURRITUAL_JOURNEY_LANGUAGE")
	language=root.get_node("Language");run_state=root.get_node("RunState");events=root.get_node("Events")
	mix=root.get_node("AudioManager");world=root.get_node("World")
	root.size=Vector2i(850,480) if requested_language=="ru" else Vector2i(1280,720)
	await ticks(3)
	game=await arrival(MAIN)
	if game==null:return
	var guide:Node=game.get_node("FirstRunGuide")
	if language.current!=requested_language:
		if not await click(guide._language):return
	if not await click(guide._skip):return
	if not await hunt(game):return
	p=game.player;bed=game.get_node("DistrictAmbience")
	# Quiet deterministic geometry fixture; movement and Health remain stock.
	game.waves.active=false;game.spawner.set_enabled(false);game.enemy_spawner.clear()
	for c in get_nodes_in_group("cats"):c.queue_free()
	await ticks(5)
	if not expect(p.health.hp==10 and p.health.max_hp==10 and run_state.is_ordinary_clearing() and language.current==requested_language and world.zone_at(p.global_position)==&"clearing" and _count_beds()==0 and bed.get_child_count()==2 and mix.get_child_count()==8,"real ordinary F5; clearing silent, exactly two scene-local beds, unchanged eight-event pool and stock HP"):return
	if not _pcm():return
	if OS.get_cmdline_user_args().has("--ambience-terminal-only"):
		# Separate focused ordinary F5 run. Real accepted lethal Health path,
		# not a forced LevelFlow state. Also exercise the actual stop-all API.
		_map(false)
		if not expect(await _walk_zone(&"forest"),"physical live bed before stop/terminal probe"):return
		var player_slot:AudioStreamPlayer=_slot(&"forest")
		var oldplay:AudioStreamPlayback=player_slot.get_stream_playback()
		mix.stop_all()
		if not expect(_count_beds()==0 and bed._slots.all(func(q):return not q.playing and q.stream==null),"global stop-all genuinely releases an active district playback"):return
		await ticks(110)
		if not expect(_count_beds()==1 and _slot(&"forest").get_stream_playback()!=oldplay,"ordinary live district may fade back once after explicit global stop, never duplicates"):return
		if not expect(p.health.apply_damage(p.health.hp) and not p.health.is_alive(),"genuine accepted lethal Health damage in the actual district"):return
		await ticks(4)
		if not expect(game.flow.state_name()=="DEFEAT" and _count_beds()==0 and bed._stopped and bed._slots.all(func(q):return not q.playing and q.stream==null),"real terminal defeat immediately releases playing room tone"):return
		await ticks(90)
		if not expect(_count_beds()==0 and bed.get_child_count()==2 and mix.get_child_count()==8,"dead run cannot admit district ambience again"):return
		print("checks: %d    failures: 0\nRESULT: ALL PASS (terminal)"%checks)
		quit(0)
		return
	tracking=true;physics_frame.connect(_sample)
	_map(false)
	if not expect(await _walk_zone(&"forest"),"physical keyboard enters actual forest and fades to a single cached loop"):return
	if not await _pause_audio():return
	_map(true,[&"forest",&"swamp"])
	reverse_from=&"forest";reverse_slot=bed._ids.find(reverse_from);reverse_playback=bed._slots[reverse_slot].get_stream_playback();want_reverse=true
	if not expect(await _walk_zone(&"swamp") and reversed,"physical forest→swamp crossing transitions under bus mute and reversal completed"):return
	if not await _unmute():return
	_map(true)
	if not expect(await _walk_zone(&"graveyard"),"physical swamp→graveyard crossing uses its own loop"):return
	if not await _strike_and_priority():return
	if not expect(await _walk_zone(&"ruins"),"physical graveyard→ruins crossing uses its own low bed"):return
	print("AMBIENCE WALK metres=",distance_m," maxstep=",max_step," weight_step=",max_weight_step," overlap_ticks=",overlaps," zones=",observed.keys()," violations=",violations," hp=",p.health.hp," reversed=",reversed)
	if not expect(invariant and observed.size()==4 and overlaps>20 and reversed and distance_m>40. and max_step<.22 and p.health.hp==10,"all four admitted by real movement; crossfades preserve ≤1 gain/2 unique beds and no position jumps"):return
	tracking=false
	# Genuine ritual completion (controlled energy boundary) silences the
	# district while the old LevelFlow cinematic owns the critical cue.
	game.pit.add_energy(game.pit.target_energy)
	await ticks(110)
	if not expect(game.flow.state_name()!="HUNT" and _count_beds()==0 and bed._slots.all(func(q):return not q.playing and q.stream==null),"actual ritual completion fades district out and releases both playback streams"):return
	# Real R reload from the original F5 route, preserving only the already
	# generated private bank and mixer settings; no old scene/audio players.
	var old_bed:WeakRef=weakref(bed);var old_stream:AudioStreamWAV=mix.district_ambience_stream(&"ruins")
	var old_run:int=run_state.run_number
	await key(KEY_R)
	game=await arrival(MAIN)
	for i in 120:
		if run_state.run_number!=old_run and is_instance_valid(current_scene) and current_scene.has_node("DistrictAmbience"):break
		await ticks(1)
	game=current_scene;bed=game.get_node("DistrictAmbience");p=game.player
	if not expect(old_bed.get_ref()==null and run_state.run_number!=old_run and bed.get_child_count()==2 and mix.get_child_count()==8 and mix.district_ambience_stream(&"ruins")==old_stream and _count_beds()==0,"R replaces run-local controller and frees old nodes; one cached bank, no accumulated loops"):return
	if not await hunt(game):return
	game.waves.active=false;game.spawner.set_enabled(false);game.enemy_spawner.clear()
	for c in get_nodes_in_group("cats"):c.queue_free()
	await ticks(4)
	_map(false)
	if not expect(await _walk_zone(&"forest"),"new run really starts its own district playback after reset"):return
	# Pause with an active bed, then true R again to prove paused playback
	# cleanup. Muting or restart never tampers with simulation/Health.
	old_bed=weakref(bed);old_run=run_state.run_number
	await key(KEY_ESCAPE)
	if not expect(paused and _slot(&"forest").stream_paused,"second R starts from an actually paused live bed"):return
	await key(KEY_R)
	for i in 160:
		if run_state.run_number!=old_run and is_instance_valid(current_scene) and current_scene.has_node("DistrictAmbience"):break
		await ticks(1)
	game=current_scene;bed=game.get_node("DistrictAmbience")
	if not expect(old_bed.get_ref()==null and not paused and bed.get_child_count()==2 and mix.get_child_count()==8 and _count_beds()==0,"R while paused frees the old playing loop and resets pause without a new duplicate"):return
	# Private deterministic audio synthesis does not advance global RNG.
	var bank:Script=load("res://scripts/presentation/district_ambience_bank.gd")
	seed(81035);var expected := [randi(),randi()]
	seed(81035);var duplicate:AudioStreamWAV=bank._texture(0);var actual := [randi(),randi()]
	if not expect(expected==actual and _digest(duplicate.data)==_digest(mix.district_ambience_stream(&"forest").data),"same private synth seed reproduces PCM and does not advance global RNG"):return
	duplicate=null
	mix.stop_all()
	print("checks: %d    failures: 0\nRESULT: ALL PASS (%s)"%[checks,requested_language])
	quit(0)
