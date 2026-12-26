class_name ForestRootsnarerJourneyTree
extends "res://tests/forest_windfall_journey.gd"
## Real configured F5, normal physics/input/Health and the ordinary EnemySpawner.
## Combat isolation fixtures: staged enemies placed on known clear actual
## paths, simple visible solid test walls, one tired cat for carry/mud, and the
## final HP=1 terminal setup. Never assign player positions, strike timers,
## target marks, effects, damage results or view transforms in the driver.
const ROOT_ID := &"forest_rootsnarer"
const ROOT_KIND := &"root_snare"
const MARK_RADIUS := 1.55
var _game: Node
var _p: CharacterBody3D
var _world: Node
var _registry: Script
var _home: Vector2
var _axis: Vector2
var _wounds: Array[Dictionary]=[]
var _walls: Array[StaticBody3D]=[]
var _deaths:=0

func _release_moves() -> void:
	for action in ["move_left","move_right","move_up","move_down"]:Input.action_release(action)

func _drive(cmd:Vector2) -> void:
	_release_moves()
	if absf(cmd.x)>.001:Input.action_press("move_right" if cmd.x>0 else "move_left",absf(cmd.x))
	if absf(cmd.y)>.001:Input.action_press("move_down" if cmd.y>0 else "move_up",absf(cmd.y))

func _position() -> Vector2:return Vector2(_p.global_position.x,_p.global_position.z)

func _wait_unhurt() -> void:
	for i in 200:
		if not _p.health.is_invulnerable():break
		await ticks(1)

func _at_home() -> bool:
	await _wait_unhurt()
	return await _walk(_p,PackedVector2Array([_home]),_p.is_carrying())

func _spawn(dir:Vector2, distance_m:=4.1) -> Node3D:
	var at:=_p.global_position+xyz(dir.normalized()*distance_m)
	if not expect(_world.is_free(at,.65),"direct staged Rootsnarer fixture uses actual free world ground"):return null
	var e:Node3D=_game.enemy_spawner.spawn(_registry.get_enemy(ROOT_ID),at)
	await ticks(2)
	return e

func _mark(e:Node3D) -> bool:
	if not is_instance_valid(e):return false
	for i in 450:
		if e.windup_kind()==ROOT_KIND and e._root_snare.armed and e._root_snare.warning.is_visible_in_tree():return true
		await ticks(1)
	return expect(false,"real Rootsnarer AI reaches ordinary marked windup")

func _release_strike(e:Node3D) -> bool:
	var before:int=e.strike_count()
	for i in 220:
		if e.strike_count()>before:return true
		await ticks(1)
	return expect(false,"ordinary physics windup actually released a strike")

func _retire(e) -> void:
	if is_instance_valid(e) and not e.is_queued_for_deletion():_game.enemy_spawner.remove(e)
	await ticks(3)

func _wall(at:Vector3,dir:Vector2, width:=7.0) -> StaticBody3D:
	var body:=StaticBody3D.new()
	body.name="VisibleWorldWallFixture"
	body.collision_layer=1
	body.collision_mask=0
	var box:=BoxShape3D.new()
	box.size=Vector3(width,2.4,.28)
	var col:=CollisionShape3D.new()
	col.shape=box
	body.add_child(col)
	var mesh:=MeshInstance3D.new()
	var b:=BoxMesh.new()
	b.size=box.size
	mesh.mesh=b
	var mat:=StandardMaterial3D.new()
	mat.albedo_color=Color("887f71")
	mesh.material_override=mat
	body.add_child(mesh)
	_game.add_child(body)
	body.global_position=Vector3(at.x,1.2,at.z)
	body.rotation.y=atan2(dir.x,dir.y)
	_walls.append(body)
	return body

func _clear_walls() -> void:
	for wall in _walls:
		if is_instance_valid(wall):wall.queue_free()
	_walls.clear()
	await ticks(3)

func _bounds(node:MeshInstance3D) -> Rect2:
	var cam:=root.get_camera_3d()
	var aabb:=node.mesh.get_aabb()
	var rect:=Rect2(root.get_final_transform()*cam.unproject_position(node.to_global(aabb.position)),Vector2.ZERO)
	for i in 8:
		rect=rect.expand(root.get_final_transform()*cam.unproject_position(node.to_global(aabb.get_endpoint(i))))
	return rect

func _visual(e:Node3D) -> bool:
	var attack:Node3D=e._root_snare
	var warning:MeshInstance3D=attack.warning
	var vertices:PackedVector3Array=warning.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var farthest:=0.0
	for local in vertices:
		var at:=warning.to_global(local)-Vector3(attack.center.x,0,attack.center.z)
		farthest=maxf(farthest,Vector2(at.x,at.z).length())
	var body:Node3D=e.get_node("ModelRoot/View")
	var parts:=body.find_children("*","MeshInstance3D",true,false)
	var rect:=Rect2()
	for part:MeshInstance3D in parts:
		if part.mesh==null or not part.is_visible_in_tree():continue
		var r:=_bounds(part)
		rect=r if not rect.has_area() else rect.merge(r)
	var marker_rect:=_bounds(warning)
	var screen:=Rect2(Vector2.ZERO,Vector2(root.size))
	return expect(body.has_node("RootStump/CarvedStumpHead") and body.has_node("RootStump/RootArm-1") and parts.size()>=17
		and screen.encloses(rect) and rect.size.y>=26 and rect.size.x>=18 and screen.encloses(marker_rect) and marker_rect.size.x>=35
		and absf(farthest-MARK_RADIUS)<.002 and warning.global_position.y>=.12 and warning.material_override.no_depth_test,
		"real low-poly bark/crown roots silhouette %s, %d mesh parts; exact %.3fm full fixed warning %s in %s"%[rect.size,parts.size(),farthest,marker_rect.size,root.size])

func _move_edge(e:Node3D,dir:Vector2,desired:float,reaction_ticks:int,expect_mud:=false) -> Dictionary:
	var snare:Node3D=e._root_snare
	var committed:Vector3=snare.center
	var radius:=0.0
	var elapsed:=0
	var mud_ok:=true
	await ticks(reaction_ticks)
	for i in 150:
		if e.windup_kind()!=ROOT_KIND or radius>=desired:break
		var delta:=_position()-Vector2(committed.x,committed.z)
		radius=delta.length()
		if radius>=desired:break
		if expect_mud:
			mud_ok=mud_ok and _world.layout.swamp_speed_factor(_p.global_position)<1.0
		# Human-scale reaction, then ordinary full directional input;
		# releasing at the measured edge lets stock deceleration settle
		# the player. No teleport or future damage check determines motion.
		_drive(dir.normalized())
		await ticks(1)
		elapsed+=1
		if not _p.health.is_alive():break
	_release_moves()
	var before_release:float=e._timer
	var untouched:bool=snare.center==committed and snare.warning.global_position.is_equal_approx(committed+Vector3.UP*.13)
	var edge_radius:=(_p.global_position-committed).length()
	return {"radius":edge_radius,"untouched":untouched,"mud":mud_ok,"frames":elapsed,"remaining":before_release}

func _journey() -> void:
	if not expect(_isolated(),"real F5 forest enemy QA disposable profile"):return
	var seed_id:=42 if OS.get_cmdline_user_args().has("--run-seed=42") else 83
	var wanted:="en" if seed_id==42 else "ru"
	root.size=Vector2i(800,600) if wanted=="en" else Vector2i(1280,720)
	await ticks(3)
	_game=await arrival(MAIN)
	if not is_instance_valid(_game):return
	var guide:=get_first_node_in_group("first_run_guide")
	var lang:=root.get_node("Language")
	if lang.current!=wanted:
		if not await click(guide._language):return
	if not await click(guide._skip):return
	if not await hunt(_game):return
	_p=_game.player
	_world=root.get_node("World")
	_registry=load("res://scripts/enemy/enemy_registry.gd")
	var definition:Resource=_registry.get_enemy(ROOT_ID)
	var access:=root.get_node("Accessibility")
	access.choose_reduced(wanted=="ru")
	if not expect(definition!=null and definition.spawn.get("staged",false) and definition.attack_kind==ROOT_KIND and definition.attack_windup_ms==1400 and access.reduced==(wanted=="ru"),"real registry staged enemy, localized/reduced settings, authored 1.4s tell"):return
	var events:=root.get_node("Events")
	events.enemy_died.connect(func(e:Node3D,_xp:int):
		if e.definition.id==ROOT_ID:_deaths+=1)
	_p.health.wound_accepted.connect(func(attacker:StringName,kind:StringName,number:int):_wounds.append({"attacker":attacker,"kind":kind,"run":number,"at":_p.global_position}))
	_game.waves.active=false
	_game.enemy_spawner.clear()
	_game.spawner.set_enabled(false)
	for cat in get_nodes_in_group("cats"):cat.queue_free()
	_p.auto_attack=false
	var forest:=PackedVector2Array()
	for road in _world.layout.paths:
		if road.zone==&"forest":forest=road.points
	_axis=forest[0].direction_to(forest[1])
	_home=forest[0].lerp(forest[1],.54)
	if not expect(await _walk(_p,PackedVector2Array([forest[0],_home]),false) and _world.zone_at(_p.global_position)==&"forest","actual physical walk from player spawn to clear native forest road"):return
	var root_enemy:=await _spawn(_axis)
	if not await _mark(root_enemy):return
	var snare:Node3D=root_enemy._root_snare
	if not _visual(root_enemy):return
	var fixed:Vector3=snare.center
	var outer_transform:Transform3D=snare.warning.global_transform
	var start_hp:int=_p.health.hp
	await ticks(20)
	if not expect(root_enemy.windup_kind()==ROOT_KIND and snare.center==fixed and snare.warning.global_transform==outer_transform and snare.charge>.10 and _p.health.hp==start_hp,"visible marker charges, immutable world geometry and no damage during warning"):return
	await key(KEY_ESCAPE)
	var paused_timer:float=root_enemy._timer
	var paused_charge:float=snare.charge
	await ticks(55)
	if not expect(paused and root_enemy._timer==paused_timer and snare.charge==paused_charge and snare.warning.visible and _p.health.hp==start_hp,"normal pause freezes warning, charge and damage timing"):return
	await key(KEY_ESCAPE)
	if not await _release_strike(root_enemy):return
	if not expect(root_enemy.last_strike=="hit" and _p.health.hp==start_hp-1 and _wounds.size()==1 and _wounds[-1].attacker==ROOT_ID and _wounds[-1].kind==ROOT_KIND and _wounds[-1].run==root.get_node("RunState").run_number and not snare.armed and not snare.warning.visible and snare.impact.visible,
			"stationary target gets ONE accepted Rootsnarer wound at actual release; visible roots erupt at committed point"):return
	if not expect(_game.flow._last_attacker==ROOT_ID and _game.flow._last_wound==ROOT_KIND,"actual LevelFlow accepted last-wound attribution"):return
	await ticks(24)
	if not expect(not snare.impact.visible and _p.health.hp==start_hp-1 and root_enemy.strike_count()==1,"brief eruption ends on physics, no damage-over-time or hidden follow-up"):return
	await _retire(root_enemy)
	# Actual unregistered solid box tests the real physics LOS, not merely
	# navigation's circle registry. It appears before a cast and mid-windup.
	if not await _at_home():return
	var wall:=_wall(_p.global_position+xyz(_axis*1.65),_axis)
	root_enemy=await _spawn(_axis)
	if not is_instance_valid(root_enemy):return
	await ticks(150)
	snare=root_enemy._root_snare
	if not expect(root_enemy.global_position.distance_to(_p.global_position)<definition.attack_range()+.4 and root_enemy.state_name()=="CHASE" and not snare.line_clear(root_enemy.global_position,_p.global_position) and snare.mark_count==0 and root_enemy.strike_count()==0 and _wounds.size()==1,
			"physical solid wall prevents mark/strike even in actual cast range; no invisible through-wall attack"):return
	await _clear_walls()
	if not await _mark(root_enemy):return
	var midpoint:=root_enemy.global_position.lerp(snare.center,.5)
	var wall_dir:=Vector2(snare.center.x-root_enemy.global_position.x,snare.center.z-root_enemy.global_position.z).normalized()
	wall=_wall(midpoint,wall_dir,3.8)
	await ticks(3)
	if not expect(not snare.line_clear(root_enemy.global_position,snare.center) and not snare.line_clear(midpoint,snare.center),"new actual wall occludes the previously locked patch, including a ray originating within it"):return
	if not await _release_strike(root_enemy):return
	if not expect(root_enemy.last_strike=="blocked_wall" and _wounds.size()==1 and not snare.warning.visible and not snare.impact.visible,"release validates fresh physical wall; no hit or hidden eruption across it"):return
	await _clear_walls()
	await _retire(root_enemy)
	# Real hidden warning fails closed even when the actor was allowed to
	# commit before a visual layer/scene state invalidated the tell.
	if not await _at_home():return
	root_enemy=await _spawn(_axis)
	if not await _mark(root_enemy):return
	snare=root_enemy._root_snare
	snare.warning.hide()
	if not await _release_strike(root_enemy):return
	if not expect(root_enemy.last_strike=="no_mark" and _wounds.size()==1 and not snare.impact.visible,"missing visible warning cannot deal an invisible hit"):return
	await _retire(root_enemy)
	# An actual dash into a solid wall remains INSIDE the circle at release,
	# so the ordinary Health i-frame gate, not leaving the area, blocks it.
	if not await _at_home():return
	root_enemy=await _spawn(_axis)
	if not await _mark(root_enemy):return
	snare=root_enemy._root_snare
	wall=_wall(snare.center-xyz(_axis*.83),_axis,3.0)
	_drive(-_axis)
	await ticks(12)
	_release_moves()
	while root_enemy._timer>132 and root_enemy.windup_kind()==ROOT_KIND:await ticks(1)
	if not expect(root_enemy.windup_kind()==ROOT_KIND and _p.global_position.distance_to(snare.center)<MARK_RADIUS-.15,"physical dash fixture is pinned by a real wall inside marked circle just before release"):return
	key_state(KEY_SHIFT,true)
	if not await _release_strike(root_enemy):return
	key_state(KEY_SHIFT,false)
	if not expect(root_enemy.last_strike=="blocked" and _wounds.size()==1 and _p.health.is_invulnerable() and _p.global_position.distance_to(snare.center)<MARK_RADIUS,"ordinary real dash i-frames reject the accepted-area root hit, no attribution fabricated"):return
	root_enemy.set_active(false)
	if not expect(not snare.impact.visible and not snare.warning.visible,"disable retires even an already-released burst synchronously"):return
	await _clear_walls()
	await _retire(root_enemy)
	await _wait_unhurt()
	# Stun, death, pull and actual reposition lifecycle; each fixture allows
	# the real actor to wind up before its normal cancellation API is used.
	for mode in ["stun","death","pull","relocate"]:
		if not await _at_home():return
		root_enemy=await _spawn(_axis)
		if not await _mark(root_enemy):return
		snare=root_enemy._root_snare
		match mode:
			"stun":root_enemy.stun(.5)
			"death":root_enemy.health.apply_damage(root_enemy.health.hp,_p)
			"pull":root_enemy.pull_into(_game.pit.global_position,.5)
			"relocate":root_enemy.teleport_to(root_enemy.global_position+xyz(_axis*.8))
		if not expect(not snare.armed and not snare.warning.visible and not snare.impact.visible and root_enemy.strike_count()==0,"normal %s lifecycle cancels its actual pending fixed trap immediately"%mode):return
		if mode=="death" or mode=="pull":await ticks(35)
		else:await ticks(8)
		if not expect(_wounds.size()==1,"%s leaves no delayed hit or old owner damage"%mode):return
		await _retire(root_enemy)
	if not expect(_deaths==1,"ordinary root enemy death grants the existing single enemy_died reward event"):return
	# Same physical heavy cat, real E capture on the forest road. Verify just
	# outside *and* just inside the visible player-centre boundary by walking.
	if not await _at_home():return
	var cats:Script=load("res://scripts/cat/cat_registry.gd")
	carry=_game.spawner._spawn_at(_p.global_position+xyz(_axis*.55),cats.get_species(&"fat_cat"))
	carry.state=carry.State.TIRED
	carry._tired_ms=2000
	await key(KEY_E)
	for i in 100:
		if _p.is_carrying():break
		await ticks(1)
	if not expect(_p.is_carrying() and carry.get_parent()==_p.carry_anchor,"real E captured a heavy cat for worst walking-speed witness"):return
	for outside in [true,false]:
		if not await _at_home():return
		root_enemy=await _spawn(_axis)
		if not await _mark(root_enemy):return
		snare=root_enemy._root_snare
		var before:=_wounds.size()
		var edge:=await _move_edge(root_enemy,-_axis,MARK_RADIUS+.095 if outside else MARK_RADIUS-.23,15)
		var target_center:Vector3=snare.center
		if not expect(edge.untouched and edge.remaining>0 and (edge.radius>MARK_RADIUS if outside else edge.radius<MARK_RADIUS),"walked near actual marked edge within warning time; radius %.3fm, left %.0fms"%[edge.radius,edge.remaining]):return
		if not await _release_strike(root_enemy):return
		if outside:
			if not expect(root_enemy.last_strike=="out_of_reach" and _wounds.size()==before and _p.global_position.distance_to(target_center)>=MARK_RADIUS and _p.global_position.distance_to(target_center)<MARK_RADIUS+.34,"just beyond visible 1.55m border safely misses (actual player centre %.3fm)"%_p.global_position.distance_to(target_center)):return
		else:
			var radius:float=(_wounds[-1].at as Vector3).distance_to(target_center)
			if not expect(root_enemy.last_strike=="hit" and _wounds.size()==before+1 and radius<=MARK_RADIUS and radius>MARK_RADIUS-.36,"just inside visible circle accepts exactly one wound, physical radius %.3fm"%radius):return
		await _retire(root_enemy)
	# The slowest stock travel is a heavy cat in the actual active swamp mud.
	# Follow authored trails back through the hub then to its real ford.
	var crossing:Dictionary=_world.layout.swamp_crossing
	var to_mud:=PackedVector2Array([forest[0]])
	to_mud.append_array(crossing.approach)
	to_mud.append(crossing.centre)
	if not expect(await _walk(_p,to_mud,true) and absf(_world.layout.swamp_speed_factor(_p.global_position)-.52)<.001,"same carried cat reaches the actual bounded swamp mud by physical traversal"):return
	await _wait_unhurt()
	var mud_forward:Vector2=crossing.forward
	root_enemy=await _spawn(-mud_forward)
	if not await _mark(root_enemy):return
	snare=root_enemy._root_snare
	var count:=_wounds.size()
	var mud_edge:=await _move_edge(root_enemy,mud_forward,MARK_RADIUS+.095,15,true)
	if not expect(mud_edge.untouched and mud_edge.mud and mud_edge.radius>MARK_RADIUS and mud_edge.remaining>0,"heavy-cat-in-mud normal movement escapes before real release after 250ms reaction, %.3fm in %.0fms with %.0fms remaining"%[mud_edge.radius,mud_edge.frames*1000.0/60,mud_edge.remaining]):return
	if not await _release_strike(root_enemy):return
	if not expect(root_enemy.last_strike=="out_of_reach" and _wounds.size()==count and _p.is_carrying(),"actual lowest-stock-speed carrier evades fixed trap without dash, still holding cat"):return
	await _retire(root_enemy)
	# Final intentional terminal HP fixture: existing Health acceptance and
	# LevelFlow, not direct terminal calls, must report the new localized wound.
	await _wait_unhurt()
	_p.health.hp=1
	root_enemy=await _spawn(-mud_forward)
	if not await _mark(root_enemy):return
	snare=root_enemy._root_snare
	if not await _release_strike(root_enemy):return
	var snapshot:RefCounted=_game.flow.terminal_snapshot()
	if not expect(snapshot!=null and snapshot.outcome==&"DEFEAT" and snapshot.last_attacker==ROOT_ID and snapshot.last_wound==ROOT_KIND and not snare.armed and not snare.warning.visible and not snare.impact.visible,
			"actual lethal Health hit freezes exact new attribution and clears both mark and eruption at DEFEAT"):return
	var recap:=_game.get_node("RunRecap")
	for i in 200:
		if recap._result!=null:break
		await ticks(1)
	if not expect(recap._result!=null,"actual terminal recap received frozen result"):return
	var text_expected:="Лесной корнелов\nКорневая ловушка" if wanted=="ru" else "Forest Rootsnarer\nRoot snare"
	if not expect(recap._values[5].text==text_expected,"actual localized terminal cause names staged enemy and its own attack (%s)"%wanted):return
	print("checks: %d    failures: 0\nRESULT: ALL PASS (%d)"%[checks,seed_id])
	quit(0)
