class_name MushroomCatJourneyTree
extends "res://tests/forest_windfall_journey.gd"
## Real expanded F5, ordinary CatSpawner intervals/zone/rarity RNG and actual
## player movement/catch/throw. Combat isolation: disable waves; EN's wounded
## case uses one accepted Health damage call, not HP assignment. The Russian
## case is naturally full HP. Never force a species or reserve its spawn.
const ID:=&"mushroom_cat"
const ZONE:=&"swamp"
var game:Node
var w:Node
var p:CharacterBody3D
var births:Dictionary={}
var native:Node3D
var caught:Array[int]=[]
var thrown:Array[int]=[]
var offered:Array[int]=[]
var effects:Array=[]
var heals:Array=[]
var seed:int
var archive:Node

func _birth(c:Node3D)->void:
	var z:StringName=w.zone_at(c.global_position)
	births[c.serial]={"id":c.definition.id,"zone":z,"at":c.global_position,"object":c.get_instance_id(),"stock":game.spawner._enabled and game.spawner.alive_count()<=game.spawner.max_alive}
	if c.definition.id==ID:
		print("NATIVE MUSHROOM BIRTH ",births[c.serial])
		if not is_instance_valid(native):native=c

func _pos()->Vector2:return Vector2(p.global_position.x,p.global_position.z)
func _drive(d:Vector2)->void:
	for a in ["move_left","move_right","move_up","move_down"]:Input.action_release(a)
	if absf(d.x)>.001:Input.action_press("move_right" if d.x>0 else "move_left",absf(d.x))
	if absf(d.y)>.001:Input.action_press("move_down" if d.y>0 else "move_up",absf(d.y))

func _walkable_direction(diff:Vector2)->Vector2:
	if diff.length()<.05:return Vector2.ZERO
	var toward:=diff.normalized()
	# Only ordinary walking directions through the real world. This is a
	# test driver reading terrain, not a player teleport or new navigation.
	for angle:float in [0.,.42,-.42,.85,-.85,1.3,-1.3,1.8,-1.8]:
		var d:=toward.rotated(angle)
		if w.segment_clear(p.global_position,p.global_position+xyz(d*minf(1.3,diff.length())),.46):return d
	return toward

func _go(goal:Vector2,loaded:bool,limit:=1800)->bool:
	for i in limit:
		var diff:=goal-_pos()
		if diff.length()<.27:_drive(Vector2.ZERO);return true
		if loaded and (not p.is_carrying() or carry.get_parent()!=p.carry_anchor):break
		_drive(_walkable_direction(diff)*clampf(diff.length(),.27,1.0));await ticks(1)
	_drive(Vector2.ZERO)
	print("walk blocked ",p.global_position," goal ",goal)
	return false

func _capture()->bool:
	for i in 1800:
		if not is_instance_valid(native):break
		if p.is_carrying():
			_drive(Vector2.ZERO);return p._carried_cat==native
		var diff:=Vector2(native.global_position.x,native.global_position.z)-_pos()
		_drive(_walkable_direction(diff)*clampf(diff.length(),0.,1.) if diff.length()>.62 else Vector2.ZERO)
		if p.catch_candidate()==native and p.catch_target()==null:await key(KEY_E)
		await ticks(1)
	_drive(Vector2.ZERO)
	return false

func _mantle_size(mesh:MeshInstance3D)->Vector2:
	var camera:=root.get_camera_3d();var a:=mesh.get_aabb()
	var lo:=Vector2.INF;var hi:=-Vector2.INF
	for x in [a.position.x,a.end.x]:
		for y in [a.position.y,a.end.y]:
			for z in [a.position.z,a.end.z]:
				var at:=mesh.global_transform*Vector3(x,y,z)
				if camera.is_position_behind(at):return Vector2.ZERO
				var point:=root.get_final_transform()*camera.unproject_position(at)
				lo=lo.min(point);hi=hi.max(point)
	return hi-lo

func _mantle(c:Node3D,rigged:bool)->bool:
	var view:Node=c.presentation().active_view()
	var front:MeshInstance3D=view.find_child("MushroomMantleSpine",true,false)
	var back:MeshInstance3D=view.find_child("MushroomMantleHip",true,false)
	if not is_instance_valid(front) or not is_instance_valid(back):return false
	var valid:=front.is_visible_in_tree() and back.is_visible_in_tree() and front.mesh is ArrayMesh and back.mesh is ArrayMesh
	for m:MeshInstance3D in [front,back]:
		var mat:=m.mesh.surface_get_material(0) as StandardMaterial3D
		valid=valid and mat!=null and mat.vertex_color_use_as_albedo and not mat.emission_enabled and m.global_transform.is_finite()
		if rigged:
			var socket:BoneAttachment3D=m.get_parent() as BoneAttachment3D
			if socket==null:return false
			var sk:Skeleton3D=socket.get_parent() as Skeleton3D
			if sk==null:return false
			var idx:=sk.find_bone(socket.bone_name)
			if idx<0:return false
			var target:=sk.global_transform*sk.get_bone_global_pose(idx)*m.transform
			valid=valid and target.origin.distance_to(m.global_position)<.035 and m.global_position.distance_to(c.global_position)<.9
		else:valid=valid and m.get_parent().name=="Body"
	return valid

func _journey()->void:
	if not expect(_isolated(),"real ordinary F5 on a disposable profile"):return
	root.size=Vector2i(850,480);await ticks(3)
	game=await arrival(MAIN)
	if game==null:return
	w=root.get_node("World");p=game.player;run_state=root.get_node("RunState");events=root.get_node("Events");language=root.get_node("Language")
	seed=run_state.run_seed;requested_language="en" if seed%2==0 else "ru"
	archive=game.get_node("BestiaryRecorder")
	if not expect(archive.use_test_profile("user://bestiary_test_mushroom_%d.json"%seed),"isolated ordinary archive observer enabled"):return
	var guide:=get_first_node_in_group("first_run_guide")
	if language.current!=requested_language and not await click(guide._language):return
	events.cat_spawned.connect(_birth)
	events.cat_captured.connect(func(c:Node3D):caught.append(c.get_instance_id()))
	events.cat_thrown.connect(func(c:Node3D):thrown.append(c.get_instance_id()))
	events.cat_sacrificed.connect(func(c:Node3D,_amount:int):offered.append(c.get_instance_id()))
	events.offering_made.connect(func(r:Dictionary):receipts.append(r.duplicate(true)))
	events.sacrifice_effect.connect(func(l:Array):effects.append(l.duplicate()))
	p.health.healed.connect(func(n:int,remaining:int):heals.append([n,remaining]))
	if not await click(guide._skip) or not await hunt(game):return
	game.waves.active=false;game.enemy_spawner.clear()
	var road:=PackedVector2Array()
	for path:Dictionary in w.layout.paths:
		if path.zone==ZONE:road=path.points.duplicate();break
	if not expect(w.layout.expanded_run and game.spawner._enabled and await _walk(p,road,false),"walked actual generated swamp trail with ordinary cat timer live"):return
	if not expect(w.zone_at(p.global_position)==ZONE,"actual native soil"):return
	# Wait for the ordinary interval/cap branch, never request a species.
	for i in 2200:
		if is_instance_valid(native):break
		if game.spawner.alive_count()>=game.spawner.max_alive:break
		await ticks(1)
	if not expect(is_instance_valid(native),"actual normal timer selected a native Mushroom before population cap (%d cats)"%births.size()):
		print("births ",births)
		return
	var birth:Dictionary=births[native.serial]
	if not expect(birth.zone==ZONE and birth.stock and births.values().all(func(b):return b.id!=ID or b.zone==ZONE),"actual accepted birth on swamp, all observed mushroom births legal native only"):return
	var serial:int=native.serial;var object_id:=native.get_instance_id()
	if not expect(native.definition.ritual_energy==5 and native.definition.carry_speed_multiplier==1.0 and native.definition.throw_multiplier==1.0,"original energy, stock carry and throw data"):return
	# Health wound fixture uses the real acceptance path and deliberately
	# leaves the victim alive. Nothing heals during the hunt or carry.
	var missing:=5 if requested_language=="en" else 0
	if missing>0:
		if not expect(p.health.apply_damage(missing),"one real accepted damage fixture leaves five missing HP"):return
	var before_hp:int=p.health.hp;var maximum:int=p.health.max_hp
	var stats_before:Dictionary=run_state.stats.snapshot()
	carry=native
	if not expect(await _capture() and carry.serial==serial and carry.get_instance_id()==object_id and caught==[object_id],"real E capture of the exact native timer-born cat"):return
	await ticks(4)
	if not expect(_mantle(carry,true),"actual C2 carries two visible matte fungus clusters on synchronized real spine/hip bones"):return
	var front:MeshInstance3D=carry.presentation().active_view().find_child("MushroomMantleSpine",true,false)
	var projected:=_mantle_size(front)
	if not expect(projected.x>3.0 and projected.y>3.0,"actual 850×480 camera sees recognizable fungus projection %s"%projected):return
	var modes:=root.get_node("ViewModes")
	var rig:Node=carry.presentation().active_view()
	modes.set_rigged_cats(false);await ticks(4)
	if not expect(_mantle(carry,false) and p._carried_cat==carry,"procedural fallback retains body-mounted fungi and same carry"):return
	var count:int=carry.presentation().get_child_count()
	modes.set_rigged_cats(true);await ticks(4)
	if not expect(carry.presentation().active_view()==rig and carry.presentation().get_child_count()==count and _mantle(carry,true),"return to cached rig, no growing geometry or changed cat"):return
	# Join the nearest accessible point of the real road, then walk its
	# generated waypoints inward with the same cat, never jump home.
	var index:=road.size()-1
	var best:=INF
	for i in road.size():
		var dist:=_pos().distance_to(road[i])
		if dist<best and w.segment_clear(p.global_position,xyz(road[i]),.48):best=dist;index=i
	if not expect(await _go(road[index],true),"same cat walked to a true return road waypoint"):return
	for i in range(index-1,-1,-1):
		if not expect(await _go(road[i],true),"ordinary return along the generated swamp road"):return
	if not expect(await _go(road[0].normalized()*5.45,true) and p.health.hp==before_hp and heals.is_empty() and run_state.stats.snapshot()==stats_before,"walking, capture and carry did not passively mend or apply a stat"):return
	await key(KEY_E)
	if not expect(thrown==[object_id] and not p.is_carrying(),"actual E throws that exact cat ballistically"):return
	for i in 150:
		if not receipts.is_empty():break
		await ticks(1)
	var amount:=mini(maximum-before_hp,maxi(1,roundi(maximum*.30)))
	var canonical:="SPORE MEND  +%d HP"%amount
	var local:="ИСЦЕЛЕНИЕ СПОРАМИ  +%d ОЗ"%amount if requested_language=="ru" else canonical
	var hud:Node=game.get_node("HUD")
	var expect_heals:=[[amount,before_hp+amount]] if amount>0 else []
	if not expect(receipts.size()==1 and receipts[0].id==serial and receipts[0].source==&"manual_throw" and receipts[0].energy==5 and receipts[0].reward_labels==[canonical] and offered==[object_id] and game.pit.energy==5 and run_state.ledger.deliveries==1,"one real manual receipt, matching cat ID, base energy and actual mend"):return
	if not expect(p.health.hp==before_hp+amount and p.health.max_hp==maximum and heals==expect_heals and effects==[[canonical]] and hud.toast_text()==local and run_state.stats.snapshot()==stats_before,"actual accepted heal %d, precise localized receipt and no fake full-health signal"%amount):return
	await ticks(20)
	if not expect(p.health.hp==before_hp+amount and heals==expect_heals and run_state.experience.total_xp==0,"no repeat, passive HP, or XP from the offering"):return
	if not expect(is_instance_valid(archive),"live archive recorder exists"):return
	var profile:RefCounted=archive.profile
	if not expect(profile.bits("cat/mushroom_cat")==7 and not profile.ARCHIVIST_V1.has("cat/mushroom_cat"),"earned own archive stamps, frozen v1 achievements unchanged"):return
	await key(KEY_ESCAPE)
	var menu:Node=game.get_node("PauseMenu")
	if not await click(menu._bestiary):return
	var book:Control=menu._book
	var ix:int=profile.catalog.shelves[0].find("cat/mushroom_cat")
	if not expect(ix>=0 and await click(book.rows[ix]) and book.art.key=="mushroom_cat" and book.title.tr(book.title.text)==("Грибной кот" if requested_language=="ru" else "Mushroom Cat") and not book.caution.text.is_empty(),"actual discovered unique fungal engraving and localized field note"):return
	print("MUSHROOM ROUTE seed=",seed," birth=",birth," HP=",before_hp,"→",p.health.hp," heal=",amount," energy=",game.pit.energy," projected=",projected)
	print("checks: %d    failures: 0\nRESULT: ALL PASS (%d)"%[checks,seed]);quit(0)
