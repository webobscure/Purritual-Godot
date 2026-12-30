class_name MarshLanternJourneyTree
extends "res://tests/forest_windfall_journey.gd"
## Real F5 -> real EnemySpawner -> stock Enemy CHASE/WINDUP/release; scripted
## setup places only the chosen native species and one tired cat. All player movement,
## E catch, health acceptance, pause, replay and physics are production code.
var islands_script: Script
var wounds: Array = []
var sources: Array = []
var accepted_iframes: Array[bool] = []

func _site(manager: Node) -> Dictionary:
	var sites: Array = manager.snapshot()
	return {} if sites.is_empty() else sites[0]

func _walk_to(p: CharacterBody3D, at: Vector3, carrying: bool) -> bool:
	return await _walk(p,PackedVector2Array([Vector2(at.x,at.z)]),carrying)

func _pause(menu: Node) -> bool:
	await key(KEY_ESCAPE)
	return expect(paused and menu.visible,"actual Escape pause")

func _view_ok(site: Dictionary, warning: bool, active: bool) -> bool:
	var v: Node3D=site.view
	if not is_instance_valid(v) or not v.is_visible_in_tree() or absf(v.global_position.y-islands_script.HEIGHT)>.003: return false
	var cam := root.get_camera_3d()
	var rect := root.get_visible_rect()
	var visible := not cam.is_position_behind(v.global_position)
	for i in 12:
		var at: Vector3=v.global_position+Vector3(cos(TAU*i/12),0,sin(TAU*i/12))*islands_script.RADIUS
		visible=visible and rect.has_point(cam.unproject_position(at))
	var ring: MeshInstance3D=v.get_node("Warning") if warning else v.get_node("LiveBoundary") if active else v.get_node("Remnant")
	var extent: AABB=ring.mesh.get_aabb()
	return visible and ring.is_visible_in_tree() and absf(extent.size.x-islands_script.RADIUS*2)<.01 and absf(extent.size.z-islands_script.RADIUS*2)<.01 \
		and v.get_node("LiveHatching").visible==active and v.get_node("CinderBed").visible==active \
		and v.get_node("ClockTeeth").visible==(warning or active)

func _journey() -> void:
	if not expect(_isolated(),"disposable engine F5"):return
	root.size=Vector2i(800,600) if OS.get_cmdline_user_args().has("--run-seed=42") else Vector2i(1280,720)
	run_state=root.get_node("RunState")
	language=root.get_node("Language")
	requested_language="ru" if OS.get_cmdline_user_args().has("--run-seed=42") else "en"
	await ticks(3)
	var main := await arrival(MAIN)
	if not is_instance_valid(main):return
	var guide:=get_first_node_in_group("first_run_guide")
	if language.current!=requested_language and not await click(guide._language):return
	if not await click(guide._skip):return
	if not await hunt(main):return
	islands_script=load("res://scripts/enemy/marsh_islands.gd")
	main.waves.active=false
	main.enemy_spawner.clear()
	var p: CharacterBody3D=main.player
	var world := root.get_node("World")
	var registry: Script=load("res://scripts/enemy/enemy_registry.gd")
	var def: Resource=registry.get_enemy(&"marsh_lantern")
	if not expect(def!=null and registry.all().has(def) and def.attack_kind==&"marsh_lantern" and tr(def.display_name)==("Болотный фонарь" if requested_language=="ru" else "Marsh Lantern"),"new actual released definition and translated name"):return
	var menu: Node=main.get_node("PauseMenu")
	if not await _pause(menu): return
	if not await click(menu._settings):return
	var access := root.get_node("Accessibility")
	if not access.reduced and not await click(menu._motion):return
	await key(KEY_ESCAPE)
	await key(KEY_ESCAPE)
	if not expect(access.reduced and not paused,"real reduced motion enabled before first danger"): return
	# Find a physically open ground disk with an independent, unobstructed
	# approach. Need not warp the player or clear any obstacle.
	var at := Vector3.INF
	var away := Vector3.ZERO
	for i in 32:
		var dir:=Vector3(cos(TAU*i/32),0,sin(TAU*i/32))
		var point:=dir*8.6
		if world.is_free(point,islands_script.ESCAPE_RADIUS) and world.is_free(point+dir*4.4,.7) and world.segment_clear(point,point+dir*4.4,.6):
			at=point
			away=dir
			break
	if not expect(at.is_finite() and await _walk_to(p,at+away*4.1,false),"actual input to a free open ground patch away from altar"):return
	var lamp: Node3D=main.enemy_spawner.spawn(def,at)
	var view: Node=lamp.get_node("ModelRoot/View")
	if not expect(view.has_node("Pivot/CagedLantern/LampCore") and view.has_node("Pivot/CagedLantern/LanternFrame") and view.get_node("Pivot/CagedLantern/LanternFrame").mesh is ArrayMesh and view.get_node("Pivot/CagedLantern/LanternFrame").mesh.get_aabb().size.y>.5 and view.get_node("Pivot/Hood").mesh!=null,"real new hood/caged lamp/ragged body actor"):return
	var ph: Node=p.get_node("Health")
	ph.wound_accepted.connect(func(id: StringName,kind: StringName,run: int):
		wounds.append([id,kind,run])
		accepted_iframes.append(ph.is_invulnerable()))
	ph.damaged.connect(func(_amount: int,_hp: int,source: Node): sources.append(source))
	var initial_hp: int=ph.hp
	var manager: Node
	for i in 300:
		await ticks(1)
		manager=get_first_node_in_group("marsh_islands")
		if is_instance_valid(manager) and not _site(manager).is_empty(): break
	if not expect(is_instance_valid(manager) and manager.count()==1 and lamp.windup_kind()==&"marsh_lantern","native chase begins a real reserved warning"):return
	var site := _site(manager)
	var centre: Vector3=site.at
	var real_radius: float=site.radius
	var wood:Node=main.get_node("Arena/Ground")
	var ground_y:=0.0
	var static_decor:Script=load("res://scripts/presentation/static_decor_batch.gd")
	for record in static_decor.records(wood):
		if record.mesh is CylinderMesh and absf(record.mesh.top_radius-record.mesh.bottom_radius)<.00001:
			var aabb: AABB=record.transform*record.mesh.get_aabb()
			ground_y=maxf(ground_y,aabb.end.y)
	if not expect(site.phase==&"warning" and _view_ok(site,true,false) and site.view.global_position.y-.035>ground_y and manager.hits==0,"actual warning boundary visible above the highest raised floor patch, not yet harmful"):return
	if not await _pause(menu):return
	var frozen:Array=manager.snapshot()
	await ticks(120)
	if not expect(manager.snapshot()==frozen and ph.hp==initial_hp,"two paused seconds do not spend warning/simulation time"):return
	await key(KEY_ESCAPE)
	# Enter along stock movement, verify warning never harms, then immediately
	# exit through the real open annulus. Don't attempt to alter lamp's AI.
	var approach: Vector3=centre+away*(real_radius-.28)
	if not expect(await _walk_to(p,approach,false),"physically enter the drawn warning rim"):return
	if not expect(_site(manager).phase==&"warning" and ph.hp==initial_hp and manager.hits==0,"inside hollow warning, zero accepted damage"):return
	var outside: Vector3=centre+away*(real_radius+.28)
	if not expect(await _walk_to(p,outside,false),"walk out before ignition"):return
	for i in 120:
		var data:=_site(manager)
		if data.get("phase")==&"active":break
		await ticks(1)
	if not expect(_site(manager).phase==&"active" and _site(manager).at==centre and _view_ok(_site(manager),false,true) and manager.hits==0 and ph.hp==initial_hp,"same world-fixed circle ignites visibly; narrow outside margin remains safe"):return
	if not await _pause(menu):return
	frozen=manager.snapshot()
	await ticks(120)
	if not expect(manager.snapshot()==frozen and ph.hp==initial_hp,"active island also freezes in actual pause"):return
	await key(KEY_ESCAPE)
	# Catch a real heavy cat at the safe edge via the stock E interaction.
	var cats: Script=load("res://scripts/cat/cat_registry.gd")
	carry=main.spawner._spawn_at(outside+away*.45,cats.get_species(&"fat_cat"))
	carry.state=carry.State.TIRED
	carry._tired_ms=2000
	await key(KEY_E)
	for i in 70:
		if p.is_carrying():break
		await ticks(1)
	if not expect(p.is_carrying() and carry.get_parent()==p.carry_anchor,"E caught heavy cat at safe edge"):return
	if not expect(await _walk_to(p,centre+away*.65,true),"stock carry movement steps inside solid live ring"):return
	if not expect(ph.hp==initial_hp-1 and accepted_iframes==[true] and wounds.size()==1 and wounds[0]==[&"marsh_lantern",&"marsh_island",run_state.run_number] and sources[0]==lamp,"one accepted damage, stock i-frames, real lamp and attack provenance"):return
	var wound_text:String=main.get_node("RunRecap")._wound_text(&"marsh_lantern",&"marsh_island")
	if not expect(wound_text==("Болотный фонарь\nБолотный уголёк" if requested_language=="ru" else "Marsh Lantern\nMarsh ember"),"real recap translates both source and accepted move"):return
	var dir:=Vector3(-away.z,0,away.x)
	if not expect(await _walk_to(p,centre+dir*(real_radius+.35),true),"carrying escape through real free annulus without mandatory battle"):return
	var old_hits: int=manager.hits
	var had_fade:=false
	for i in 380:
		var record:=_site(manager)
		if record.is_empty() or record.at!=centre:break
		if record.phase==&"fade" and not had_fade:
			had_fade=true
			if not expect(_view_ok(record,false,false),"harmless remnant has broken rim, no hatching or clock"):return
			if not expect(await _walk_to(p,centre+dir*.6,true) and manager.hits==old_hits,"cross the visible fading remnant itself, already harmless"):return
		await ticks(1)
	if not expect(had_fade and not manager.snapshot().any(func(s:Dictionary):return s.at==centre) and manager.hits==old_hits,"timer visibly fades then removes original site, no lingering hurt"):return
	if not expect(await _walk_to(p,centre+dir*.6,true) and manager.hits==old_hits,"physically traverse old island after expiry without wound"):return
	# Continue a natural clock while moving clear. The real lamp can leave
	# multiple sites, but not overlap their outer radius + escape.
	if not expect(is_instance_valid(lamp),"ordinary lamp survived crossing, no scripted immortality or kill required"):return
	var have_site:bool=manager.count()>0
	for i in 260:
		if have_site: break
		await ticks(1)
		have_site=manager.count()>0
	if not expect(have_site and manager.count()<=islands_script.OWNER_CAP,"living owner continues ordinary cooldown-based drops, bounded per owner"):return
	# Declared lethal fixture only after all genuine traversal: validates
	# simultaneous accepted death and immediate cancellation of its sites.
	if not lamp.is_dead(): lamp.health.apply_damage(lamp.health.hp,p)
	if not expect(manager.count()==0 and get_nodes_in_group("marsh_island").is_empty(),"owner death removes every warning/active/remnant immediately"):return
	await ticks(90)
	if not expect(manager.count()==0 and manager.hits==old_hits,"no orphan damage after owner removal"):return
	await key(KEY_R)
	main=await arrival(MAIN)
	if not await hunt(main):return
	if not expect(get_nodes_in_group("marsh_islands").is_empty() and get_nodes_in_group("marsh_island").is_empty(),"real restart contains no island, old actor or delayed tick"):return
	print("checks: %d    failures: 0\nRESULT: ALL PASS (%d)" % [checks,world.layout.seed])
	quit(0)
