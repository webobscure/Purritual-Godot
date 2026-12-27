class_name HostileWarningJourneyTree
extends "res://tests/newcomer_journey.gd"
## Real F5 ordinary enemy spawner/AI, actual world visual warnings and input;
## separate trial F5 bosses use real summon/Health/physics. Placement and
## meter fixtures shorten tests, not attack state, timing or damage.
var main:Node
var p:CharacterBody3D
var world:Node
var audio:Node
var access:Node
var registry:Script
var cats:Script
var notices:Array[Dictionary]=[]
var expected_boss:String=""

func _one(event:String,source:Node3D,admitted:bool) -> void:
	var visible:=false
	var kind: StringName=&""
	var progress:=0.
	if source.has_method("windup_kind"):
		kind=source.windup_kind();progress=source.windup_progress()
		match kind:
			&"root_snare":visible=source._root_snare.armed and source._root_snare.warning.is_visible_in_tree()
			&"marsh_lantern":
				var manager:=get_first_node_in_group("marsh_islands")
				if is_instance_valid(manager):
					for site:Dictionary in manager.snapshot():
						if site.owner_serial==source.serial and site.phase==&"warning":visible=site.view.get_node("Warning").is_visible_in_tree()
			_:visible=source._view.warning_visible(kind)
	elif event=="warn_paw":
		visible=source.telegraph.is_visible_in_tree() and not source.hitbox.is_open()
	else:
		visible=is_instance_valid(source._tell) and source._tell.is_visible_in_tree()
		if visible:progress=source._tell.progress
	notices.append({"key":event,"id":source.get_instance_id(),"visible":visible,"accepted":admitted,"kind":kind,"progress":progress,"admitted_now":audio.instances(event)>0,"hp":p.health.hp})

func _quiet() -> void:
	p.auto_attack=false;main.waves.active=false;main.enemy_spawner.clear();main.spawner.set_enabled(false)
	for c in get_nodes_in_group("cats"):c.queue_free()
	await ticks(4)
	audio.stop_all();notices.clear()

func _find_pair(distance:float, marsh:=false) -> Dictionary:
	# Actual free map pair around the clearing, no missing/removed obstacle.
	# Set player at fixture point, then let its camera settle before checking.
	for i in 16:
		var radial:=Vector3(cos(TAU*i/16),0,sin(TAU*i/16))
		var source:=radial*8.6
		if not world.is_free(source,2.7 if marsh else .7):continue
		for j in 8:
			var d:=radial.rotated(Vector3.UP,TAU*j/8)
			var target:=source+d*distance
			if not world.is_free(target,.7) or not world.segment_clear(source,target,.55):continue
			if target.length()<3.0 or target.length()>20.:continue
			p.global_position=target;p.velocity=Vector3.ZERO;p._knockback=Vector3.ZERO
			await ticks(18)
			var camera:=root.get_camera_3d()
			if camera!=null and camera.is_position_in_frustum(source+Vector3.UP*.5):return {"source":source,"target":target,"dir":d}
	return {}

func _wait_notice(id:int,key:String,limit:=450) -> Dictionary:
	for i in limit:
		for row:Dictionary in notices:
			if row.id==id and row.key==key:return row
		await ticks(1)
	expect(false,"real actor committed "+key);return {}

func _swing_away(direction: Vector3) -> void:
	var camera:=root.get_camera_3d()
	var at:=root.get_final_transform()*camera.unproject_position(p.global_position+direction*4.)
	var motion:=InputEventMouseMotion.new();motion.position=at;motion.global_position=at
	Input.parse_input_event(motion);Input.flush_buffered_events()
	for down in [true,false]:
		var button:=InputEventMouseButton.new();button.position=at;button.global_position=at;button.button_index=MOUSE_BUTTON_LEFT;button.pressed=down
		Input.parse_input_event(button);Input.flush_buffered_events();await ticks(1)

func _enemy(kind_id:StringName,cue:String,distance:float,root_evade:=false,cat_fixture:=false) -> bool:
	await _quiet()
	var pair:=await _find_pair(distance,kind_id==&"marsh_lantern")
	if not expect(not pair.is_empty(),"actual seeded free ground and camera for "+String(kind_id)):return false
	if kind_id==&"graveyard_bellringer":
		# Retain the real HUNT director authority/reservation cap; freeze only
		# its unrelated wave schedule (same fixture seam as Bellringer QA).
		main.waves.active=true;main.waves.set_physics_process(false);main.waves.run_time=120.;main.waves._upkeep=10.
	if cue=="warn_lunge":
		# Audio clock/voice hold fixture only, no attack timing modification.
		audio.clock_override_ms=10000;audio.voice_ms_override=5000
		for k in ["player_attack","player_attack","leash_refuse","catch_miss","player_hit","boss_hit","catch_reach","decoy_fade"]:
			audio.clock_override_ms+=200;audio.play(k)
		if not expect(audio.active_voices()==8,"actual eight voice pool saturated before real enemy lunge"):return false
	if cat_fixture:
		var cat:Node3D=main.spawner._spawn_at(pair.source+pair.dir*.55,cats.get_species(&"normal_cat"));cat.begin_ability_rest(8.)
		await ticks(2)
	var e:Node3D=main.enemy_spawner.spawn(registry.get_enemy(kind_id),pair.source)
	var id:=e.get_instance_id()
	var before:int=p.health.hp
	if root_evade:
		audio.choose_volume(&"effects",0);access.choose_reduced(true)
		if not expect(AudioServer.is_bus_mute(AudioServer.get_bus_index("Ritual Effects")) and access.reduced,"real stored Effects mute and reduced motion before root warning"):return false
	var request:=await _wait_notice(id,cue)
	if request.is_empty():return false
	if not expect(request.visible and request.accepted and request.admitted_now and request.hp==before and e.windup_kind()==request.kind,"actual %s ordinary AI visible wind-up and real admitted audio BEFORE harm"%cue):return false
	if not expect(notices.filter(func(x:Dictionary)->bool:return x.id==id).size()==1,"one sound request on real committed warning (not every tick)"):return false
	if cue=="warn_lunge":
		if not expect(audio.stolen>=1 and audio.instances("warn_lunge")==1,"real enemy committed lunge displaces lower sound in full pool"):return false
		audio.clock_override_ms+=300
		await _swing_away(pair.dir)
		if not expect(p.is_swinging() and audio.instances("warn_lunge")==1 and audio.active_voices()<=8,"real LMB swing while admitted critical warning cannot cut its voice"):return false
		audio.stop_all();audio.clock_override_ms=-1;audio.voice_ms_override=-1
	if cue=="warn_bolt":
		if not expect(request.progress>0.0 and e._view._orb.scale.x>1.,"ranged cue only after real orb has begun visibly charging"):return false
	if root_evade:
		var committed:Vector3=e._root_snare.center
		var timer:float=e._timer
		await key_input_pause()
		if not expect(paused and e._root_snare.warning.is_visible_in_tree(),"real pause holds existing muted visual warning"):return false
		timer=e._timer;var count:=notices.size();await ticks(18)
		if not expect(e._timer==timer and notices.size()==count and e._root_snare.center==committed,"paused danger time/geometry fixed, no replayed cue"):return false
		await key(KEY_ESCAPE)
		if not expect(not paused,"actual Escape resumes warning"):return false
		# Walk out of the unchanged true full-radius mark without dash/invulnerability.
		var away:Vector3=pair.dir
		for i in 120:
			if p.global_position.distance_to(committed)>=1.9:break
			movement(away);await ticks(1)
		_stop_moving()
		if not expect(p.global_position.distance_to(committed)>=1.65 and e._root_snare.center==committed,"muted reduced-motion warning still gives a genuine stock walk escape"):return false
		var strikes:int=e.strike_count()
		for i in 180:
			if e.strike_count()>strikes:break
			await ticks(1)
		if not expect(e.strike_count()>strikes and p.health.hp==before and e.last_strike in ["out_of_reach","no_mark"],"real muted root release does not wound outside fixed mark"):return false
		audio.choose_volume(&"effects",100);access.choose_reduced(false)
	else:
		# A few physics ticks leave visible warning untouched, not a second request.
		await ticks(4)
		if not expect(notices.filter(func(x:Dictionary)->bool:return x.id==id).size()==1,"no repeated cue during the same committed %s"%cue):return false
	# Actual despawn/cancel never starts another stale warning.
	main.enemy_spawner.remove(e);await ticks(4)
	return expect(notices.filter(func(x:Dictionary)->bool:return x.id==id).size()==1,"retired real actor cannot make a late warning")

func key_input_pause() -> void:
	await key(KEY_ESCAPE)

func _boss_fight() -> bool:
	await _quiet()
	main.pit.add_energy(main.pit.target_energy-main.pit.energy)
	for i in 800:
		if main.flow.state_name()=="BOSS_FIGHT":break
		await ticks(1)
	var b:CharacterBody3D=main.flow.boss
	if not expect(main.flow.state_name()=="BOSS_FIGHT" and is_instance_valid(b) and String(main.flow.selected_boss_id())==expected_boss,"real F5 trial summons exact boss "+expected_boss):return false
	var choices:Dictionary={"great_one":"warn_paw","veiled_oracle":"warn_disc","briar_regent":"warn_charge","bengal_huntress":"warn_leap","lunar_guardian":"warn_arc_wide"}
	var first:String=choices[expected_boss]
	# Actual boss chases until in range. Fixture player starts a safe free
	# ground point near actor, never writes attack state/timers/marks or hitbox.
	var near:=Vector3(0,0,4.0)
	p.global_position=near;p.velocity=Vector3.ZERO;p._knockback=Vector3.ZERO
	var id:=b.get_instance_id()
	var request:=await _wait_notice(id,first,1200)
	if request.is_empty():return false
	if not expect(request.visible and request.accepted and request.admitted_now and b.health.is_alive(),"actual committed boss first visual and admitted warning "+first):return false
	await ticks(4)
	if not expect(notices.filter(func(x:Dictionary)->bool:return x.id==id and x.key==first).size()==1,"one boss cue for one committed tell, not each visual redraw"):return false
	# Get to phase II via accepted actual Health for Bengal / Lunar. Their
	# currently committed first geometry and cue stay immutable.
	if expected_boss in ["bengal_huntress","lunar_guardian"]:
		var chip:int=int(ceil(b.health.max_hp*.55))
		if not expect(b.health.apply_damage(chip,p) and b.health.is_alive(),"actual accepted boss damage crosses second phase without suppressing original cue"):return false
	# A stock Health invulnerability fixture only protects test survival while
	# observing future real attacks, not used to claim an escape or balance.
	p.health.grant_invulnerability(10.)
	var second:String={"veiled_oracle":"warn_ring","bengal_huntress":"warn_counter","lunar_guardian":"warn_arc_narrow"}.get(expected_boss,"")
	if not second.is_empty():
		# Natural subsequent attack, no forced transitions. Stay near free ground
		# so the next ordinary release can select a target.
		for i in 1800:
			if notices.any(func(x:Dictionary)->bool:return x.id==id and x.key==second):break
			if not p.health.is_alive():break
			await ticks(1)
		var matches:=notices.filter(func(x:Dictionary)->bool:return x.id==id and x.key==second)
		if not expect(not matches.is_empty() and matches[0].visible and matches[0].accepted and matches[0].admitted_now,"real next committed variant has matching distinct cue "+second):return false
	var count:=notices.size()
	if not expect(b.health.apply_damage(b.health.hp,p),"actual accepted boss terminal defeat"):return false
	await ticks(6)
	return expect(main.flow.state_name()=="VICTORY" and notices.size()==count and audio.playing_events().all(func(k:String)->bool:return not k.begins_with("warn_")),"terminal cancels old warning voices without new cue")

func _journey() -> void:
	if not expect(_isolated(),"real F5 warning audio disposable profile"):return
	requested_language=OS.get_environment("PURRITUAL_JOURNEY_LANGUAGE");language=root.get_node("Language");language.choose(requested_language)
	run_state=root.get_node("RunState");events=root.get_node("Events");world=root.get_node("World");audio=root.get_node("AudioManager");access=root.get_node("Accessibility")
	registry=load("res://scripts/enemy/enemy_registry.gd");cats=load("res://scripts/cat/cat_registry.gd")
	root.size=Vector2i(1280,720);expected_boss=OS.get_environment("PURRITUAL_WARNING_BOSS")
	main=await arrival(MAIN)
	if main==null:return
	await ticks(3)
	var guide:=get_first_node_in_group("first_run_guide")
	if is_instance_valid(guide) and guide.is_open() and not await click(guide._skip):return
	if not await hunt(main):return
	p=main.player
	audio.hostile_warning_committed.connect(_one)
	if expected_boss.is_empty():
		for row:Array in [[&"shadow_creature","warn_swipe",.95],[&"fast_shadow","warn_lunge",3.2],[&"skeleton_cultist","warn_bolt",6.0],[&"tiny_demon","warn_cat",2.0,false,true],[&"forest_rootsnarer","warn_root",4.1,true],[&"marsh_lantern","warn_marsh",4.1],[&"graveyard_bellringer","warn_bell",3.5]]:
			if not await _enemy(row[0],row[1],row[2],row[3] if row.size()>3 else false,row[4] if row.size()>4 else false):return
		# Physical R: existing warning pool must not carry a previous run cue.
		var old_run:int=run_state.run_number;await key(KEY_R);await ticks(12)
		if not expect(run_state.run_number!=old_run and audio.playing_events().all(func(k:String)->bool:return not k.begins_with("warn_")),"real R restart retires warning voices") :return
	else:
		if not await _boss_fight():return
	print("checks: %d    failures: 0\nRESULT: ALL PASS (%s/%s)"%[checks,requested_language,expected_boss if not expected_boss.is_empty() else "hunt"]);quit(0)
