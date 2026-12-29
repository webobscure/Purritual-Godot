class_name OrangeCatJourneyTree
extends "res://tests/newcomer_journey.gd"
## Ordinary F5 and timed spawner, actual voluntary movement and E. Enemy waves
## are quieted as a test-only hunting isolation; the player never commands the
## cat's species, ability, state, cast or offering, and it keeps its birth ID.
const ORANGE := &"orange_cat"
var game: Node
var p: CharacterBody3D
var world: Node
var target: Node3D
var ability: RefCounted
var born: Array = []
var caught: Array = []
var _max_step := 0.0
var _peak := 0.0
var _burst_frames := 0
var _hunt_ticks := 0

func _birth(cat: Node3D) -> void:
	if not is_instance_valid(game) or game!=current_scene:return
	born.append({"cat":cat,"serial":cat.serial,"id":cat.get_instance_id(),"species":cat.definition.id,"at":cat.global_position,"game_s":float(_hunt_ticks)/60.0,"zone":world.zone_at(cat.global_position)})

func _flat(v:Vector3) -> Vector3:
	return Vector3(v.x,0,v.z)

func _walk(at:Vector3,tol:float,limit:int=1500) -> bool:
	for i in limit:
		var d:=_flat(at-p.global_position)
		if d.length()<=tol:
			_stop_moving();await ticks(5);return true
		movement(world.steer(p.global_position,d.normalized(),.55,3.0,false))
		await ticks(1)
	_stop_moving();return false

func _pursuit() -> void:
	var d:=_flat(target.global_position-p.global_position)
	movement(world.steer(p.global_position,d.normalized(),.48,2.7,false) if d.length()>.70 else Vector3.ZERO)

func _journey() -> void:
	if not expect(_isolated(),"real ordinary F5 isolated Orange hunt"):return
	root.size=Vector2i(850,480);requested_language=OS.get_environment("PURRITUAL_JOURNEY_LANGUAGE")
	language=root.get_node("Language");run_state=root.get_node("RunState");events=root.get_node("Events");world=root.get_node("World")
	game=await arrival(MAIN);await ticks(4)
	var recorder:=game.get_node("BestiaryRecorder")
	if not expect(recorder.use_test_profile("user://bestiary_test_orange.json") and recorder.prepare(),"isolated ordinary field archive recording enabled"):return
	events.cat_spawned.connect(_birth)
	events.cat_captured.connect(func(c:Node3D):caught.append([c.get_instance_id(),c.serial]))
	events.offering_made.connect(func(r:Dictionary):receipts.append(r.duplicate(true)))
	var guide:Node=game.get_node("FirstRunGuide")
	if language.current!=requested_language:
		if not await click(guide._language):return
	if not await click(guide._skip) or not await hunt(game):return
	p=game.player
	# The natural stock cat timer is never forced, reset or narrowed. Quiet
	# the enemy director (independent RNG/clock) for this isolated chase test.
	# Our observation clock counts the real 60 Hz stock-spawner physics ticks.
	game.waves.active=false;game.enemy_spawner.clear();p.auto_attack=false;p.health.grant_invulnerability(1e9)
	var def:Resource=load("res://scripts/cat/cat_registry.gd").get_species(ORANGE)
	var forest:Dictionary=world.layout.zone(&"forest")
	if not expect(def.implemented and def.ritual_energy==5 and def.sacrifice_effect==&"speed_surge" and def.movement_speed_px==130 and def.flee_speed_px==305 and def.spawn_weight==60 and forest.cat_weights[ORANGE]==1.3,"released original Orange stats, weight, gift and forest preference"):return
	# Reach the real forest-side road while timed births continue. A genuine
	# Orange must be born after the initial cats, not forced through spawn_one.
	var forest_c:Vector2=forest.centre
	var road:=Vector3(forest_c.x,0,forest_c.y).normalized()*35.0
	var chosen:Dictionary={}
	for i in 3100:
		for birth in born:
			if birth.species==ORANGE and birth.game_s>=5.0 and is_instance_valid(birth.cat) and birth.cat.is_available():
				chosen=birth;break
		if not chosen.is_empty():break
		# Never remove cats until a real timed birth is found.
		var d:=_flat(road-p.global_position)
		movement(world.steer(p.global_position,d.normalized(),.48,3.0,false) if d.length()>1.0 else Vector3.ZERO)
		_hunt_ticks+=1
		await ticks(1)
	_stop_moving()
	print("BIRTHS ",born.map(func(row):return [row.serial,row.species,row.game_s,row.zone]))
	if not expect(not chosen.is_empty(),"ordinary stock interval produced an Orange after the initial births, no forced species or population cap"):return
	target=chosen.cat;ability=target.abilities[0]
	var serial:int=target.serial;var id:int=target.get_instance_id()
	if not expect(target.definition==def and target.personality_id in def.allowed_personalities and target.get_collision_mask_value(1) and target.can_be_caught() and not target.is_rescue_protected() and game.spawner.alive_count()<=game.spawner.max_alive,"same legal born actor, actual temperament and unchanged collision/catch contract"):return
	# Preserve that real birth's actor, stop other test population changes now.
	game.spawner.set_enabled(false);game.waves.active=false;game.enemy_spawner.clear()
	for c in get_nodes_in_group("cats"):
		if c!=target:c.queue_free()
	await ticks(4)
	var base_speed:float=run_state.value(run_state.MOVE_SPEED)
	var base_energy:int=game.pit.energy
	var spawn_rng:int=run_state.rng(run_state.STREAM_CATS_SPAWN).state
	var upgrade_rng:int=run_state.rng(run_state.STREAM_UPGRADES).state
	var gift_rng:int=run_state.rng(run_state.STREAM_SACRIFICE_EFFECTS).state
	var before_rng:int=ability.rng.state
	# Chase actual movement only. Do not push this particular cat into a forced
	# FLEE or tired state; personality and the ability decide it themselves.
	for i in 2400:
		if ability.is_bursting():break
		_pursuit();await ticks(1)
	if not expect(ability.is_bursting() and target.state==target.State.FLEE,"natural alarm and ordinary pursuit trigger Orange's own committed rush"):return
	var ability_state:float=ability._burst_left
	_stop_moving();await key(KEY_ESCAPE)
	var paused_at:=target.global_position;var frozen:float=ability._burst_left
	await ticks(40)
	if not expect(paused and target.global_position==paused_at and ability._burst_left==frozen and ability.is_bursting(),"actual ESC freezes committed burst, collision state and clock"):return
	await key(KEY_ESCAPE)
	if not expect(not paused and ability._burst_left<=ability_state,"actual ESC resumes the same burst"):return
	var prev:=target.global_position
	while ability.is_bursting() and _burst_frames<70:
		_pursuit();await ticks(1)
		_max_step=maxf(_max_step,prev.distance_to(target.global_position));_peak=maxf(_peak,target.velocity.length())
		prev=target.global_position;_burst_frames+=1
	if not expect(ability.is_resting() and target.is_tired() and target.presentation().shows_tired() and target.can_be_caught() and target.velocity.length()<.001 and _max_step<target.flee_speed*1.38/60.0+.03 and target.get_collision_mask_value(1),"real short rush (peak %.2fm/s, step %.3fm) ends in stationary marked catchable TIRED" % [_peak,_max_step]):return
	# Verify the actual gameplay-view body uses the distinct UV-baked stripes;
	# the visible mesh and tired cue project to a readable camera footprint.
	var body:MeshInstance3D=target.presentation().active_view().find_child("Body",true,false)
	var coat:ShaderMaterial=body.get_surface_override_material(0)
	var mask:Texture2D=coat.get_shader_parameter("coat_mask")
	var camera:=root.get_camera_3d()
	var a:=Vector2(INF,INF);var b:=Vector2(-INF,-INF)
	for k in 8:
		var uv:=camera.unproject_position(body.global_transform*body.get_aabb().get_endpoint(k));a=a.min(uv);b=b.max(uv)
	var physical:Vector2=(root.get_final_transform()*Rect2(a,b-a)).size
	# The transverse torso stripes repeat every TAU/2.85 author units.
	# Measure that actual projected spacing, not an arbitrary horizontal
	# silhouette width (a cat facing the camera can be narrow but long).
	var left:=root.get_final_transform()*camera.unproject_position(body.global_transform*Vector3(0,0,-1.10))
	var right:=root.get_final_transform()*camera.unproject_position(body.global_transform*Vector3(0,0,1.10))
	var band_spacing:=left.distance_to(right)
	if not expect(mask.resource_path.ends_with("orange_tabby_grounded.png") and coat.get_shader_parameter("fur_color")==Color("d08a50") and coat.get_shader_parameter("patch_color")==Color("794223") and CatC2Look.PALETTE[&"orange_cat"]["fur"]==Color("f08a3c") and CatC2Look.PALETTE[&"orange_cat"]["patch"]==Color("8e3b13") and coat.get_shader_parameter("feline_style")==true and minf(physical.x,physical.y)>=10.0 and band_spacing>=3.0 and root.get_visible_rect().intersects(Rect2(a,b-a)),"actual gameplay-camera UV tabby body %s; torso stripe period %.2fpx (headless geometry)" % [physical,band_spacing]):return
	# A whole first recovery goes by without capture: it must stay still, then
	# genuinely return to ordinary behavior rather than becoming trapped.
	var stop:=target.global_position
	var rest_ticks:=0
	var stationary:=true
	while ability.is_resting() and rest_ticks<180:
		_pursuit();await ticks(1);rest_ticks+=1
		if ability.is_resting():stationary=stationary and target.global_position.distance_to(stop)<.003
	if not expect(stationary and not ability.is_resting() and rest_ticks>=40 and rest_ticks<=75 and not target.is_rescue_protected(),"actual tired clock expires (remaining %d ticks), no permanent freeze or rescue privilege" % rest_ticks):return
	# Real second pursuit: close to the same cat, E during the next short rest.
	var rest_before:int=ability.rests
	for i in 2200:
		if p.is_carrying():break
		if ability.is_resting() and ability.rests>rest_before and p.catch_candidate()==target and p.catch_target()==null:
			_stop_moving();await key(KEY_E)
		else:_pursuit()
		await ticks(1)
	_stop_moving()
	if not expect(p.is_carrying() and p._carried_cat==target and target.serial==serial and target.get_instance_id()==id and caught==[[id,serial]] and not ability.is_resting() and not ability.is_bursting(),"actual E wind-up closes in next recovery on the original timed-born Orange; capture cancels ability"):return
	if not expect(run_state.value(run_state.MOVE_SPEED)==base_speed and game.pit.energy==base_energy and receipts.is_empty() and run_state.rng(run_state.STREAM_CATS_SPAWN).state==spawn_rng and run_state.rng(run_state.STREAM_UPGRADES).state==upgrade_rng and ability.rng.state!=before_rng,"chase/catch only uses own ability RNG, no unearned speed, energy or other RNG draws"):return
	if not expect(await _walk(Vector3(0,0,-9),.20,2600) and await _walk(Vector3(0,0,-4.55),.18,600),"real physical loaded return and align manual throw"):return
	await key(KEY_E)
	for i in 150:
		if not receipts.is_empty():break
		await ticks(1)
	if not expect(receipts.size()==1 and receipts[0].species==ORANGE and receipts[0].id==serial and receipts[0].source==&"manual_throw" and game.pit.energy==base_energy+5 and is_equal_approx(run_state.value(run_state.MOVE_SPEED),base_speed*1.25) and run_state.rng(run_state.STREAM_SACRIFICE_EFFECTS).state==gift_rng,"same real ballistic receipt pays exactly five plus deterministic +25% movement speed, never an extra RNG roll"):return
	var modifier:Dictionary={}
	for mod in run_state.stats.modifiers():
		if mod.get("source",&"")==&"sacrifice:speed_surge":modifier=mod;break
	print("SPEED_MOD ",modifier)
	if not expect(not modifier.is_empty() and float(modifier.remaining_ms)>=11800.0 and float(modifier.remaining_ms)<=12000.0,"accepted offering installed the original 12-second timed Speed Surge modifier"):return
	await key(KEY_ESCAPE);await ticks(70)
	if not expect(paused and is_equal_approx(run_state.value(run_state.MOVE_SPEED),base_speed*1.25),"pause freezes the earned speed window"):return
	await key(KEY_ESCAPE)
	var elapsed:=0
	while run_state.value(run_state.MOVE_SPEED)>base_speed+.01 and elapsed<760:
		elapsed+=1;await ticks(1)
	if not expect(elapsed>=680 and elapsed<=750 and is_equal_approx(run_state.value(run_state.MOVE_SPEED),base_speed) and receipts.size()==1,"original twelve-game-second Speed Surge expires once, after %d resumed ticks" % elapsed):return
	var archive:=game.get_node("BestiaryRecorder")
	if not expect(is_instance_valid(archive) and archive.profile.bits("cat/orange_cat")==7 and archive.profile.catalog.pages.has("cat/orange_cat"),"real seen/caught/offered stamps fill Orange's new folio"):return
	var hint:String=archive.profile.catalog.pages["cat/orange_cat"].hint
	if not expect(hint.contains("+25%") and hint.contains("12") and (hint!=archive.tr(hint) if requested_language=="ru" else hint==archive.tr(hint)),"Orange folio states real recovery and localized speed gift"):return
	events.cat_spawned.disconnect(_birth) # old scene is freed during the real reload
	await key(KEY_R);await ticks(100);game=await arrival(MAIN)
	if not expect(not is_instance_id_valid(id) and is_equal_approx(run_state.value(run_state.MOVE_SPEED),base_speed) and run_state.ledger.offerings==0,"ordinary R restart clears actor, receipt and timed effect"):return
	print("checks: %d    failures: 0\nRESULT: ALL PASS (%s)" % [checks,requested_language]);quit()
