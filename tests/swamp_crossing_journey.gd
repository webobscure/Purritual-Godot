class_name SwampCrossingJourneyTree
extends "res://tests/forest_windfall_journey.gd"
## Two clean actual F5 sessions. The tired heavy cat and granted Grave Seal
## are named setup fixtures only; neither player nor cat is teleported, and
## all crossings, input, real traction, dash traces, capture and throw are live.
const PLAN := preload("res://scripts/world/swamp_crossing.gd")
var _records: Array[Dictionary]=[]

func _release_moves() -> void:
	for action in ["move_left","move_right","move_up","move_down"]:Input.action_release(action)

func _drive(cmd:Vector2) -> void:
	_release_moves()
	if absf(cmd.x)>.001:Input.action_press("move_right" if cmd.x>0 else "move_left",absf(cmd.x))
	if absf(cmd.y)>.001:Input.action_press("move_down" if cmd.y>0 else "move_up",absf(cmd.y))

func _measure(p:CharacterBody3D, points:PackedVector2Array, loaded:bool, layout:RefCounted) -> bool:
	_records.clear()
	distance=0
	frames=0
	var prior := -1.0
	var age := 0
	for goal in points:
		var reached:=false
		for i in 1600:
			var old:=p.global_position
			var delta:=goal-Vector2(old.x,old.z)
			if delta.length()<.18:
				reached=true
				break
			var factor:float=layout.swamp_speed_factor(old)
			if factor!=prior:age=0
			else:age+=1
			prior=factor
			_drive(delta.normalized()*clampf(delta.length()/1.0,.22,1.0))
			await ticks(1)
			var metres:=p.global_position.distance_to(old)
			distance+=metres
			frames+=1
			_records.append({"factor":factor,"speed":metres*60.0,"age":age,"remaining":delta.length(),"from":old,"to":p.global_position})
			if loaded and (not p.is_carrying() or carry.get_parent()!=p.carry_anchor):
				_release_moves();return false
		_release_moves()
		if not reached:
			print("blocked real ford passage ",p.global_position," to ",goal)
			return false
	return true

func _wet_speed(base:float) -> bool:
	var stable_wet:=0
	var restored:=false
	var entered:=false
	var wet_top:=0.0
	for r in _records:
		if r.factor<1:
			entered=true
			if r.age>=6 and r.remaining>1.3:
				stable_wet+=1
				wet_top=maxf(wet_top,float(r.speed))
				if absf(float(r.speed)-base*PLAN.MUCK_FACTOR)>.055:return false
		elif entered and r.age>=5 and r.remaining>1.3 and absf(float(r.speed)-base)<.055:
			restored=true
	print("WET: actual cruise ",wet_top," m/s, unmodified ",base,"; steady wet ticks ",stable_wet,"; immediate clean surface/restored motion ",restored)
	return entered and stable_wet>10 and restored

func _dry_speed(base:float) -> bool:
	var maximum:=0.0
	for r in _records:
		if r.factor!=1.0:return false
		maximum=maxf(maximum,float(r.speed))
	return maximum>=base*.975 and maximum<=base+.055

func _dash_check(p: CharacterBody3D,layout:RefCounted,wet:bool,seal:Node) -> float:
	for i in 100:
		if p.dash_available() and seal.remaining<=.001:break
		await ticks(1)
	if not expect(p.dash_available() and layout.swamp_speed_factor(p.global_position)==(PLAN.MUCK_FACTOR if wet else 1.0),"dash starts on the actual requested ground surface"):return -1
	var expected:float=p._dash_speed()*(PLAN.MUCK_FACTOR if wet else 1.0)/60.0
	var trail:Node=p._dash_trail
	var before_serial:int=trail._serial
	var before_seal:int=seal._serial
	var departure:=p.global_position
	key_state(KEY_SHIFT,true)
	var measured:=0.0
	var ticks_dash:=0
	for t in 13:
		var old:=p.global_position
		await ticks(1)
		if p._dash_left>0:
			var step:=p.global_position.distance_to(old)
			if not expect(absf(step-expected)<.025,"actual dash tick %d distance %.3f matches local commanded %.3f"%[t,step,expected]):return -1
			measured+=step
			ticks_dash+=1
	key_state(KEY_SHIFT,false)
	var recorded:=0.0
	var clean:=true
	for slot in trail.slots:
		if int(slot.serial)<=before_serial:continue
		var a:Vector3=slot.from;var b:Vector3=slot.to
		recorded+=a.distance_to(b)
		clean=clean and a.distance_to(b)<=expected+.025 and (b-departure).length()<=measured+.08
	var seal_at_departure:=false
	for slot in seal.slots:
		if slot.active and int(slot.serial)>before_seal:
			seal_at_departure=seal_at_departure or (slot.at as Vector3).distance_to(departure)<.10
	if not expect(ticks_dash==10 and clean and trail._serial-before_serial==10 and absf(recorded-measured)<.08 and seal._serial==before_seal+1 and seal_at_departure,
			"dash trail and actual Grave Seal recorded only the %.3fm traversed, same duration, one legal departure seal"%measured):return -1
	return measured

func _marker_bounds(node:MeshInstance3D) -> Rect2:
	var cam:=root.get_camera_3d()
	var box:=node.mesh.get_aabb()
	var at:=root.get_final_transform()*cam.unproject_position(node.to_global(box.position))
	var rect:=Rect2(at,Vector2.ZERO)
	for i in 8:
		var q:=node.to_global(box.get_endpoint(i))
		rect=rect.expand(root.get_final_transform()*cam.unproject_position(q))
	return rect

func _label_bounds(label:Label3D) -> Rect2:
	var cam:=root.get_camera_3d()
	var quad:=label.generate_triangle_mesh()
	var vertices:=quad.get_faces()
	var pad:=label.pixel_size*label.outline_size
	var points:=PackedVector2Array()
	for v in vertices:
		for dx:float in [-pad,pad]:
			for dy:float in [-pad,pad]:
				var at:=label.global_position+cam.global_basis.x*(v.x+dx)+cam.global_basis.y*(v.y+dy)
				points.append(root.get_final_transform()*cam.unproject_position(at))
	var rect:=Rect2(points[0],Vector2.ZERO)
	for p in points:rect=rect.expand(p)
	return rect

func _journey() -> void:
	if not expect(_isolated(),"real F5 disposable crossing profile"):return
	var seed_id:=42 if OS.get_cmdline_user_args().has("--run-seed=42") else 83
	root.size=Vector2i(800,600) if seed_id==42 else Vector2i(1280,720)
	await ticks(3)
	var main:=await arrival(MAIN)
	if not is_instance_valid(main):return
	var guide:=get_first_node_in_group("first_run_guide")
	var lang:=root.get_node("Language")
	var wanted:="en" if seed_id==42 else "ru"
	if lang.current!=wanted:
		if not await click(guide._language):return
	if not await click(guide._skip):return
	if not await hunt(main):return
	var world:=root.get_node("World")
	var layout:RefCounted=world.layout
	var f:Dictionary=layout.swamp_crossing
	if not expect(layout.expanded_run and not f.is_empty() and layout.seed==seed_id,"ordinary 94m RUN builds actual ford in the chosen seed"):return
	var p:CharacterBody3D=main.player
	var crossing:=main.get_node("World/SwampCrossingGuide")
	var state:=root.get_node("RunState")
	var map:=main.get_node("PilgrimMapState")
	if not expect(map.overview_roads().size()==8 and not map.discovered_junctions().has(&"swamp_lower_ford"),"overview never exposes the optional dry bank before walking it"):return
	main.waves.active=false
	main.enemy_spawner.clear()
	main.spawner.set_enabled(false)
	p.auto_attack=false
	var short:PackedVector2Array=f.short
	var bank:PackedVector2Array=f.long
	var centre:Vector2=f.centre
	var forward:Vector2=f.forward
	if not expect(await _walk(p,f.approach,false),"walked from actual spawn along existing swamp road to real fork"):return
	await ticks(5)
	var wet_mark:=crossing.get_node("WetMark0") as MeshInstance3D
	var dry_mark:=crossing.get_node("DryMark1") as MeshInstance3D
	var wet_rect:=_marker_bounds(wet_mark)
	var dry_rect:=_marker_bounds(dry_mark)
	var actual_window:=Rect2(Vector2.ZERO,Vector2(root.size))
	var a:PackedVector3Array=wet_mark.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var b:PackedVector3Array=dry_mark.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	if not expect(layout.swamp_speed_factor(p.global_position)==1.0 and crossing.labels[0].visible and crossing.labels[1].visible
			and actual_window.encloses(wet_rect) and actual_window.encloses(dry_rect) and minf(wet_rect.size.x,dry_rect.size.x)>12
			and a.size()!=b.size() and not wet_rect.intersects(dry_rect),"before mud: distinct wave tablet and plank chevron visible at %s, %s and %s"%[root.size,wet_rect.size,dry_rect.size]):return
	if not expect(crossing.labels[0].text==("ТОПЬ · МЕДЛЕННО" if wanted=="ru" else "MUD · SLOW")
			and crossing.labels[1].text==("СУХАЯ КРОМКА" if wanted=="ru" else "DRY BANK"),"readable localized danger/dry names before entry (%s)"%wanted):return
	var wet_label:=_label_bounds(crossing.labels[0])
	var dry_label:=_label_bounds(crossing.labels[1])
	if not expect(actual_window.encloses(wet_label) and actual_window.encloses(dry_label) and not wet_label.intersects(dry_label) and minf(wet_label.size.y,dry_label.size.y)>12,
			"actual translated world label glyph bounds fit both choices: %s vs %s"%[wet_label.size,dry_label.size]):return
	# The essential markings must survive the existing optional-prop switch.
	root.get_node("ViewModes").props_changed.emit(false)
	if not expect(crossing.get_node("MuckSurface").is_visible_in_tree() and wet_mark.is_visible_in_tree() and dry_mark.is_visible_in_tree(),"route warnings don't disappear with decorative foliage"):return
	root.get_node("ViewModes").props_changed.emit(true)
	var normal:float=p.move_speed()
	if not expect(await _measure(p,short,false,layout) and _wet_speed(normal),"unloaded movement feels only the real bounded muck; exits restore speed"):return
	var empty_short:=Vector2(distance,frames/60.0)
	var reverse_bank:=bank.duplicate();reverse_bank.reverse()
	if not expect(await _measure(p,reverse_bank,false,layout) and _dry_speed(normal),"long dry route never touches slowdown, traversable both ways"):return
	print("EMPTY seed ",seed_id," short (m,s) ",empty_short," vs dry ",Vector2(distance,frames/60.0))
	# *Declared fixture*: actual cat inside water, created by existing spawner
	# and made tired. Input E must still perform the original capture.
	var beat:=centre-forward*.85
	if not expect(await _walk(p,PackedVector2Array([beat]),false),"physical approach into centre of muck"):return
	var cats:Script=load("res://scripts/cat/cat_registry.gd")
	carry=main.spawner._spawn_at(xyz(beat+forward*.55),cats.get_species(&"fat_cat"))
	carry.state=carry.State.TIRED
	carry._tired_ms=2000
	await key(KEY_E)
	for i in 100:
		if p.is_carrying():break
		await ticks(1)
	if not expect(p.is_carrying() and carry.get_parent()==p.carry_anchor and layout.swamp_speed_factor(p.global_position)==PLAN.MUCK_FACTOR,"real E capture still works inside the actual mud"):return
	var serial:int=carry.serial
	var upgrades:Script=load("res://scripts/progression/upgrade_registry.gd")
	if not expect(state.upgrades.take(upgrades.get_upgrade(&"grave_seal")),"declared actual Grave Seal setup fixture"):return
	var seal:Node=p.weapons.weapon(&"grave_seal")
	var stat_before:Dictionary=state.stats.snapshot()
	var hp:int=p.health.hp
	# Actual pause within the muck; no wall-clock expiry of a fake status.
	await key(KEY_ESCAPE)
	var frozen:=p.global_position
	await ticks(30)
	if not expect(paused and p.global_position==frozen and layout.swamp_speed_factor(frozen)==PLAN.MUCK_FACTOR,"ordinary menu pause preserves actual local surface without ticking a debuff"):return
	await key(KEY_ESCAPE)
	if not expect(not paused,"resume real hunt"):return
	var wet_dash:=await _dash_check(p,layout,true,seal)
	if wet_dash<0:return
	if not expect(await _walk(p,PackedVector2Array([short[0]]),true),"same cat returns to the real inner fork after dash"):return
	var loaded:float=p.move_speed()*p._carry_factor()
	var results:Array[Vector2]=[]
	for raw:PackedVector2Array in [short,short,bank,bank]:
		var points:=raw.duplicate()
		if results.size()%2==1:points.reverse()
		if not expect(await _measure(p,points,true,layout),"same serial %d loaded passage %d via real movement"%[serial,results.size()]):return
		if not expect(_wet_speed(loaded) if results.size()<2 else _dry_speed(loaded),"carried speed is multiplicative inside only; outside the stock carry cap"):return
		results.append(Vector2(distance,frames/60.0))
	if not expect(results[0].x+5<results[2].x and results[1].x+5<results[3].x,"actual loaded distances & times: wet out/back then dry out/back %s"%[results]):return
	# A dry-board dash uses exactly the unmodified carried dash. Walk into
	# the dry approach so model facing is earned by motion, not assigned.
	var dry_a:=bank[0].lerp(bank[1],.32)
	if not expect(await _walk(p,PackedVector2Array([dry_a]),true),"physical dry dash approach"):return
	var dry_dash:=await _dash_check(p,layout,false,seal)
	if dry_dash<0:return
	if not expect(absf(wet_dash/dry_dash-PLAN.MUCK_FACTOR)<.045 and state.stats.snapshot()==stat_before and p.health.hp==hp,
			"mud dash %.3fm vs dry %.3fm; no stat, HP, perk or persistent slow modification"%[wet_dash,dry_dash]):return
	if not expect(await _walk(p,PackedVector2Array([bank[1],bank[0]]),true),"real dry lane remains a safe carrying return"):return
	# Same physical heavy cat comes home on author's approach, then E scores.
	var home:PackedVector2Array=f.approach.duplicate();home.reverse()
	var throw_radius:=6.5*float(carry.definition.throw_multiplier)
	home.append(home[-1].normalized()*throw_radius)
	var receipts:Array[Dictionary]=[]
	root.get_node("Events").offering_made.connect(func(r:Dictionary): receipts.append(r.duplicate()))
	if not expect(await _walk(p,home,true) and layout.swamp_speed_factor(p.global_position)==1.0,"the same cat returns to ordinary altar with no lingering slowing"):return
	await key(KEY_E)
	for i in 180:
		if not receipts.is_empty():break
		await ticks(1)
	if not expect(receipts.size()==1 and int(receipts[0].id)==serial and not p.is_carrying(),"original ballistic offering scores exact same wet-caught cat once"):return
	print("checks: %d    failures: 0\nRESULT: ALL PASS (%d)"%[checks,seed_id])
	quit(0)
