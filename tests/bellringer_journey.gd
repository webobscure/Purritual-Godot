class_name BellringerJourneyTree
extends "res://tests/forest_windfall_journey.gd"
## Staged actor exercised through the configured ordinary F5 scene. Normal
## player movement/attack and enemy physics; only test placement and the wave
## schedule are controlled so the chosen native enemy is reproducible.
var main: Node
var p: CharacterBody3D
var director: Node
var spawner: Node
var world: Node
var def: Resource
var away: Vector2
var anchor: Vector2
var births: Array[Node3D] = []
var deaths: Array[Vector2i] = []

func _flat(v: Vector3) -> Vector2: return Vector2(v.x,v.z)

func _mouse_at(view: Vector2) -> void:
	var pixel := root.get_final_transform()*view
	for down in [true,false]:
		var event := InputEventMouseButton.new()
		event.position=pixel
		event.global_position=pixel
		event.button_index=MOUSE_BUTTON_LEFT
		event.pressed=down
		Input.parse_input_event(event)
		Input.flush_buffered_events()

func _setup(m: Node) -> void:
	main=m
	p=m.player
	director=m.waves
	spawner=m.enemy_spawner
	world=root.get_node("World")
	def=load("res://scripts/enemy/enemy_registry.gd").get_enemy(&"graveyard_bellringer")
	p.auto_attack=false
	# Keep director's actual HUNT authority and target, but hold normal clock
	# until the contention test. No mock director/spawner/health objects.
	director.set_physics_process(false)
	director.run_time=120.0
	director._upkeep=10.0
	main.spawner.set_enabled(false)
	for c in get_nodes_in_group("cats"): c.queue_free()
	spawner.clear()
	await ticks(3)

func _place_anchor() -> bool:
	var path := PackedVector2Array()
	for d in world.layout.paths:
		if d.zone==&"graveyard": path=d.points
	if not await _walk(p,PackedVector2Array([path[0],path[1]]),false): return false
	anchor=path[1]
	away=path[1].direction_to(path[2])
	return true

func _new_bell(location: Vector2) -> Node3D:
	var b: Node3D=spawner.spawn(def,xyz(location))
	b._cooldown=0.0 # test fixture: no initial random cooldown, actual rise/notice/chase/windup still ticks.
	return b

func _wait_call(b:Node3D) -> bool:
	for i in 145:
		if b.windup_kind()==&"bell_summon":
			await ticks(2)
			return true
		await ticks(1)
	return false

func _reset() -> bool:
	spawner.clear()
	await ticks(4)
	director._budget=0.0
	return await _walk(p,PackedVector2Array([anchor]),false)

func _fill(target: int) -> bool:
	# Frozen genuine registered enemy actors. Choose clear points well away
	# from the active fight; not a mocked alive_count and not fake group Nodes.
	var registry: Script=load("res://scripts/enemy/enemy_registry.gd")
	var filler: Resource=registry.get_enemy(&"fast_shadow")
	for road: Dictionary in world.layout.walkways():
		var pts: PackedVector2Array=road.points
		for i in pts.size()-1:
			var start:=pts[i];var end:=pts[i+1]
			var count:=floori(start.distance_to(end)/2.0)
			for k in range(count):
				if spawner.alive_count()>=target:return true
				var at:=xyz(start.lerp(end,(k+.5)/float(count)))
				if at.distance_to(p.global_position)<17 or not world.is_free(at,.72):continue
				var occupied:=false
				for e in spawner.alive():
					if at.distance_to(e.global_position)<1.1:
						occupied=true
						break
				if occupied:continue
				var e:Node3D=spawner.spawn(filler,at)
				e.set_active(false)
	return spawner.alive_count()>=target

func _journey() -> void:
	if not expect(_isolated(),"disposable real F5"):return
	root.size=Vector2i(800,600)
	await ticks(3)
	var m:=await arrival(MAIN)
	if not is_instance_valid(m):return
	var guide:=get_first_node_in_group("first_run_guide")
	if not await click(guide._skip):return
	if not await hunt(m):return
	await _setup(m)
	var registry: Script=load("res://scripts/enemy/enemy_registry.gd")
	if not expect(def!=null and def.id==&"graveyard_bellringer" and registry.all().has(def) and registry.archive_v1().size()==4 and registry.all().size()==8,
			"released native Bellringer; frozen v1 archive still four"):return
	root.get_node("Language").choose("ru")
	if not expect(p.tr(def.display_name)=="Кладбищенский звонарь","Russian bellringer name"):return
	root.get_node("Language").choose("en")
	if not expect(p.tr(def.display_name)=="Graveyard Bellringer","English bellringer name"):return
	if not expect(await _place_anchor(),"physically walked into real graveyard district"):return
	root.get_node("Events").enemy_spawned.connect(func(e:Node3D): births.append(e))
	root.get_node("Events").enemy_died.connect(func(e:Node3D,xp:int):deaths.append(Vector2i(e.serial,xp)))
	var b:=_new_bell(anchor+away*3.05)
	if not expect(await _wait_call(b) and director.bell_pending_count()==1 and b.bell_casts==1 and b.bell_summon.pending>=0,
			"ordinary CHASE reserves real vacancy and starts visible brief call"):return
	var view:=b.get_node("ModelRoot/View")
	var bell:=view.find_child("BronzeBell",true,false) as Node3D
	var mark:=view.get_node("CallGlyphs")
	for size in [Vector2i(800,600),Vector2i(1280,720)]:
		root.size=size
		await ticks(2)
		var camera:=root.get_camera_3d()
		if not expect(is_instance_valid(bell) and bell.is_visible_in_tree() and view._summon_mark.visible
				and camera.is_position_in_frustum(bell.global_position) and camera.is_position_in_frustum(mark.global_position)
				and view._arm.rotation.x<-.01,"readable held brass bell and summon glyph on real camera at %s"%size):return
	var before: int=spawner.alive_count()
	b.health.grant_invulnerability(240)
	if not expect(not b.health.apply_damage(1,p) and not b.health.apply_damage(0,p)
			and b.windup_kind()==&"bell_summon" and b.bell_interruptions==0 and director.bell_pending_count()==1,
			"rejected i-frame and zero damage never interrupt or consume ticket"):return
	await ticks(17) # i-frames elapsed; actual cast not over.
	var toward:=(_flat(b.global_position)-_flat(p.global_position)).normalized()
	if not await _walk(p,PackedVector2Array([_flat(b.global_position)-toward*1.35]),false):return
	var old_hp: int=b.health.hp
	_mouse_at(root.get_camera_3d().unproject_position(b.global_position+Vector3.UP*.65))
	for i in 28:
		if b.bell_interruptions>0:break
		await ticks(1)
	if not expect(b.health.hp<old_hp and b.bell_interruptions==1 and b.state==b.State.RECOVER and not mark.visible
			and director.bell_pending_count()==0 and spawner.alive_count()==before and b.bell_summons==0,
			"real aimed LMB strike accepted by Health interrupts call, clears glyph/ticket, no spawn"):return

	if not await _reset():return
	b=_new_bell(anchor+away*3.3)
	if not await _wait_call(b):return
	var left:float=b._timer
	var admitted:int=director.bell_admitted
	var released:int=director.spawned
	var budget:float=director._budget
	await key(KEY_ESCAPE)
	await ticks(95)
	if not expect(paused and b._timer==left and director.bell_admitted==admitted
			and director.bell_pending_count()==1,"pause freezes genuine cast and reservation"):return
	await key(KEY_ESCAPE)
	for i in 110:
		if b.bell_summons==1:break
		await ticks(1)
	var echo:Node3D=b.bell_summon.live_echo()
	if not expect(is_instance_valid(echo) and echo.definition==registry.get_enemy(&"shadow_creature")
			and echo.xp_value_override==0 and echo.definition.xp_value>0 and b.bell_summons==1
			and director.spawned==released+1 and director.bell_admitted==admitted+1
			and director.bell_pending_count()==0 and director._budget==budget-1,
			"uninterrupted release creates exactly one existing no-XP shadow, consumes ordinary ticket and budget"):return
	var radius:float=echo.definition.body_radius()
	if not expect(world.is_free(echo.global_position,radius+.18) and world.segment_clear(b.global_position,echo.global_position,radius)
			and echo.global_position.distance_to(p.global_position)>=3.8 and echo.global_position.distance_to(main.pit.global_position)>=4.0
			and spawner.alive_count()<=director.current_target() and spawner.alive_count()<=director.HARD_CAP,
			"genuine echo spawns in clear ground behind owner, safely away from player/pit, within real wave cap"):return
	var consumed: int=b.bell_summon.pending
	if not expect(consumed==-1 and director.release_bell_slot(b,1)==null and director.bell_admitted==admitted+1,
			"replayed consumed ticket cannot spawn another actor"):return
	var original_xp: int=main.xp_field.dropped
	var serial: int=echo.serial
	echo.health.apply_damage(echo.health.hp,p)
	await ticks(4)
	if not expect(deaths[-1]==Vector2i(serial,0) and main.xp_field.dropped==original_xp and b.bell_summon.live_echo()==null
			and registry.get_enemy(&"shadow_creature").xp_value>0,"echo death grants no XP; registry untouched, ownership cleared"):return
	var normal:Node3D=spawner.spawn(registry.get_enemy(&"shadow_creature"),xyz(anchor+away*8))
	normal.health.apply_damage(normal.health.hp,p)
	await ticks(4)
	if not expect(normal.xp_value_override==-1 and main.xp_field.dropped==original_xp+normal.definition.xp_value,
			"ordinary Shadow still grants its original XP exactly once"):return

	if not await _reset():return
	# All deterministic candidate rays blocked by genuine temporary cylinder
	# obstacles registered in World and physically present. No pretend room.
	b=_new_bell(anchor+away*3.3)
	if not await _wait_call(b):return
	var blocks: Array[Node3D]=[]
	var points: Array[Vector3]=[]
	var line:=(_flat(b.global_position)-_flat(p.global_position)).normalized()
	for angle in [0.0,.62,-.62,1.15,-1.15]:
		var at:=b.global_position+xyz(line).rotated(Vector3.UP,float(angle))*1.55
		var wall:=StaticBody3D.new()
		wall.collision_layer=1
		wall.collision_mask=0
		var shape:=CylinderShape3D.new()
		shape.radius=.72
		shape.height=2.1
		var col:=CollisionShape3D.new()
		col.shape=shape
		wall.add_child(col)
		col.position.y=1.05
		main.add_child(wall)
		wall.global_position=at
		world.add_obstacle(at,.72)
		blocks.append(wall)
		points.append(at)
	admitted=director.bell_admitted
	budget=director._budget
	await ticks(90)
	var sealed: bool=director.bell_pending_count()==0 and director.bell_admitted==admitted \
		and director._budget==budget and b.bell_summons==0
	for k in blocks.size():
		world.remove_obstacle(points[k],.72)
		blocks[k].queue_free()
	await ticks(2)
	if not expect(sealed,"solid registered wall blocks every legal summon ray; no fallback through obstacle/no budget"):return

	if not await _reset():return
	# Arrival at exact target after reservation: release must revalidate.
	b=_new_bell(anchor+away*3.3)
	if not await _wait_call(b):return
	admitted=director.bell_admitted
	budget=director._budget
	if not expect(_fill(director.current_target()),"real normal registered actors fill ordinary target during call"):return
	await ticks(90)
	if not expect(b.bell_summons==0 and director.bell_admitted==admitted and director._budget==budget
			and director.bell_pending_count()==0 and spawner.alive_count()<=director.current_target(),
			"full current target fizzles at release; no spawn, debt or leaked ticket"):return

	if not await _reset():return
	# Two competing casters, one actual available normal slot. Placement
	# straddles the marked path, using World clearance rather than a warp.
	var side:=away.orthogonal()
	var a_spot:=anchor+away*3.35+side*.65
	var b_spot:=anchor+away*3.35-side*.65
	if not expect(world.is_free(xyz(a_spot),.55) and world.is_free(xyz(b_spot),.55),"two real clear caster placements"):return
	var target:int=director.current_target()
	var a:=_new_bell(a_spot)
	b=_new_bell(b_spot)
	if not expect(_fill(target-1),"only one real vacancy left for two casters"):return
	admitted=director.bell_admitted
	for i in 160:
		if director.bell_pending_count()==1:break
		await ticks(1)
	if not expect(director.bell_pending_count()==1 and a.bell_casts+b.bell_casts==1,
			"concurrent casters reserve only the one actual available ticket"):return
	var counted:int=spawner.alive_count()
	director._budget=3.0
	director.set_physics_process(true)
	await ticks(3)
	director.set_physics_process(false)
	if not expect(director.bell_pending_count()==1 and spawner.alive_count()==counted and director._budget==0.0,
			"ordinary wave physics cannot steal a reserved vacancy or bank future births"):return
	await ticks(90)
	if not expect(director.bell_admitted==admitted+1 and a.bell_summons+b.bell_summons==1
			and director.bell_pending_count()==0 and spawner.alive_count()==target,
			"only one competition winner releases; actual alive group exactly target"):return
	var winner:Node3D=a if a.bell_summons==1 else b
	var child:Node3D=winner.bell_summon.live_echo()
	if not expect(is_instance_valid(child) and not winner.bell_summon.start(winner),
			"living echo prevents another owner reservation"):return

	if not await _reset():return
	# Multiple simultaneous staged casters are an adversarial test of the
	# shared per-tick birth cap, not the later ordinary roster's two-caster cap.
	director.run_time=600.0
	var casters: Array[Node3D]=[]
	for i in 12:
		var theta:=TAU*i/12.0
		var at:=anchor+away.rotated(theta)*3.3
		if not world.is_free(xyz(at),.55) or not world.segment_clear(xyz(at),p.global_position,.18):continue
		var apart:=true
		for c in casters:
			if c.global_position.distance_to(xyz(at))<1.6:apart=false
		if not apart:continue
		casters.append(_new_bell(at))
		if casters.size()==4:break
	if not expect(casters.size()==4,"four free simultaneous caster placements, under ordinary mature target"):return
	admitted=director.bell_admitted
	for i in 130:
		if director.bell_pending_count()==4:break
		await ticks(1)
	if not expect(director.bell_pending_count()==4,"four synchronized real calls reserve distinct available slots"):return
	await ticks(85)
	if not expect(director.bell_pending_count()==0 and director.bell_admitted-admitted<=director.MAX_PER_TICK
			and director.bell_admitted>admitted and director.max_spawned_in_a_tick<=director.MAX_PER_TICK,
			"same-frame calls obey aggregate regular MAX_PER_TICK and rejected ticket disappears"):return
	director.run_time=120.0

	if not await _reset():return
	b=_new_bell(anchor+away*3.3)
	if not await _wait_call(b):return
	admitted=director.bell_admitted
	spawner.remove(b)
	await ticks(90)
	if not expect(director.bell_pending_count()==0 and director.bell_admitted==admitted and spawner.alive_count()==0,
			"caster removed mid-windup cleans reservation without spawning"):return

	if not await _reset():return
	b=_new_bell(anchor+away*3.3)
	if not await _wait_call(b):return
	b.stun(.3)
	await ticks(90)
	if not expect(director.bell_pending_count()==0 and b.bell_summons==0 and b.state!=b.State.WINDUP,
			"real stun cancellation cannot leak or finish hidden cast"):return
	if not await _reset():return
	b=_new_bell(anchor+away*3.3)
	if not await _wait_call(b):return
	var owner_serial:int=b.serial
	b.health.apply_damage(b.health.hp,p)
	await ticks(80)
	if not expect(director.bell_pending_count()==0 and deaths[-1]==Vector2i(owner_serial,def.xp_value)
			and spawner.alive_count()==0,"lethal accepted hit cancels, owner reward once and no echo"):return

	if not await _reset():return
	b=_new_bell(anchor+away*3.3)
	if not await _wait_call(b):return
	var terminal_owner: Node3D=b
	var accepted: Array[bool]=[false]
	root.get_node("Events").enemy_spawned.connect(func(child:Node3D):
		if child.xp_value_override==0:
			accepted[0]=terminal_owner.health.apply_damage(terminal_owner.health.hp,p),
		CONNECT_ONE_SHOT)
	var terminal_serial: int=b.serial
	admitted=director.bell_admitted
	for i in 100:
		if b.is_dead():break
		await ticks(1)
	if not expect(accepted[0] and b.state==b.State.DEAD and b.bell_interruptions==0 and b.bell_summons==1
			and director.bell_admitted==admitted+1 and director.bell_pending_count()==0 and deaths[-1]==Vector2i(terminal_serial,def.xp_value),
			"synchronous spawn listener's accepted lethal hit cannot be overwritten by RECOVER or consume ticket twice"):return

	# Fresh replay through player's actual pause menu destroys all prior ticket
	# state; no hidden summons or stale child owner in the new scene.
	await key(KEY_ESCAPE)
	if not await click(main.get_node("PauseMenu")._replay):return
	m=await arrival(MAIN)
	await ticks(8)
	if not expect(m.waves.bell_pending_count()==0 and m.waves.bell_admitted==0,"ordinary same-seed replay is fresh"):return
	if not await hunt(m):return
	await _setup(m)
	if not await _place_anchor():return
	b=_new_bell(anchor+away*3.3)
	if not await _wait_call(b):return
	var hard:int=director.HARD_CAP
	if not expect(_fill(hard),"actual living actor group reaches hard cap"):return
	await ticks(90)
	if not expect(director.bell_pending_count()==0 and director.bell_admitted==0 and spawner.alive_count()==hard,
			"hard cap cannot be exceeded by a release even after reservation"):return
	if not await _reset():return
	b=_new_bell(anchor+away*3.3)
	if not await _wait_call(b):return
	p.health.apply_damage(p.health.hp,b)
	await ticks(90)
	if not expect(main.flow.state_name()=="DEFEAT" and not director.active and director.bell_pending_count()==0
			and director.bell_admitted==0 and b.bell_summons==0,"real defeat freezes/removes pending call before release"):return
	var seed_id:int=world.layout.seed
	print("checks: %d    failures: 0\nRESULT: ALL PASS (%d)"%[checks,seed_id])
	quit(0)
