extends Node
## Cap / rejection / lifecycle stress. Real HUNT scene and real Enemy actors;
## deliberately start and release attacks through the same methods as the
## frame-based F5 journey, so placement fixtures can exercise the shared cap.
const MAIN := preload("res://scenes/world/ritual_clearing.tscn")
const ISLANDS := preload("res://scripts/enemy/marsh_islands.gd")
var checks := 0
var failures := 0

func ck(ok: bool, label: String) -> void:
	checks+=1
	failures+=int(not ok)
	print("[%s] %s" % ["PASS" if ok else "FAIL",label])

func _ready() -> void:
	process_mode=PROCESS_MODE_ALWAYS
	_run.call_deferred()

func _run() -> void:
	RunState.requested_mode=RunState.Mode.RUN
	RunState.requested_seed=42
	var main:=MAIN.instantiate()
	add_child(main)
	while main.flow.state_name()!="HUNT": await get_tree().physics_frame
	main.waves.active=false
	main.enemy_spawner.clear()
	var def:=EnemyRegistry.get_enemy(&"marsh_lantern")
	var manager:=ISLANDS.new()
	main.add_child(manager)
	var points:Array[Vector3]=[]
	# Sample the real authored world and its actual registered solid circles.
	# Each disk has a full obstacle-free annulus, including any dynamic gate.
	for r in [9.0,12.0,19.0,25.0,31.0,40.0]:
		for i in 64:
			var at:=Vector3(cos(TAU*i/64)*r,0,sin(TAU*i/64)*r)
			if not World.is_free(at,ISLANDS.ESCAPE_RADIUS):continue
			if points.any(func(old:Vector3):return old.distance_to(at)<ISLANDS.MIN_SPACING+.4):continue
			points.append(at)
	if points.size()<8:
		ck(false,"at least eight valid distinct real-ground disks")
		TestExit.quit(get_tree(),1)
		return
	var owners:Array[Enemy]=[]
	for i in 4:
		var e:Enemy=main.enemy_spawner.spawn(def,points[i])
		e.set_physics_process(false)
		owners.append(e)
	var p:=owners[0]
	ck(not manager.can_reserve(p,Vector3.ZERO) and not manager.can_reserve(p,Vector3(World.layout.world_radius-1,0,0)),"pit and rim cannot form a dangerous dead-end")
	var obstruction:=points[0]
	World.add_obstacle(obstruction+Vector3.RIGHT*2.0,.30)
	ck(not manager.can_reserve(p,obstruction),"off-centre solid in escape annulus prevents casting even when core is free")
	# Fixture moves one actor to each separately valid point; the F5 journey
	# uses no teleport for the player, and verifies the authentic AI wind-up.
	p.global_position=points[4]
	var first:Vector3=p.global_position
	ck(manager.reserve(p),"first actual owner reservation")
	p._begin(&"marsh_lantern",Vector3.FORWARD)
	ck(not manager.reserve(p),"same pending warning cannot multiply")
	p._release()
	ck(manager.released==1 and manager.count()==1,"release turns only one existing warning live")
	ck(not manager.can_reserve(owners[1],first+Vector3.RIGHT*(ISLANDS.MIN_SPACING-.1)),"no overlapping route denial from even a different owner")
	p.global_position=points[5]
	ck(manager.reserve(p),"separate second mark")
	p._begin(&"marsh_lantern",Vector3.FORWARD)
	p._release()
	ck(not manager.can_reserve(p,points[6]) and manager.count()==2,"per-owner cap counts two actual sites")
	# Four distinct owner/cell pairs fill exactly 6 across the scene.
	var index:=0
	for e in [owners[1],owners[2]]:
		for i in 2:
			e.global_position=points[2+index] if index<2 else points[6+index-2]
			index+=1
			if not manager.reserve(e):
				ck(false,"reserve separate cell for owner %d" % e.serial)
				continue
			e._begin(&"marsh_lantern",Vector3.FORWARD)
			e._release()
	ck(manager.count()==6 and manager.released==6 and not manager.can_reserve(owners[3],points[8] if points.size()>8 else points[1]),"shared hard cap six at most and no additional release")
	var all_clear:=true
	var data:=manager.snapshot()
	for a in data:
		all_clear=all_clear and World.is_free(a.at,ISLANDS.ESCAPE_RADIUS)
		for b in data:
			if a.at!=b.at: all_clear=all_clear and a.at.distance_to(b.at)>=ISLANDS.MIN_SPACING
	ck(all_clear,"every live island has full physically clear annulus and separated neighbours")
	get_tree().paused=true
	var frozen:=manager.snapshot()
	for i in 30: await get_tree().physics_frame
	ck(manager.snapshot()==frozen,"paused cap held: active and pending lifetime unchanged")
	main.enemy_spawner.remove(owners[1])
	await get_tree().process_frame
	await get_tree().process_frame
	ck(manager.count()==4 and get_tree().get_nodes_in_group("marsh_island").size()==4,"removing owner while paused synchronously retires every visual site")
	get_tree().paused=false
	owners[0].set_active(false)
	ck(manager.count()==2,"disabled owner loses its active patches immediately")
	owners[2].pull_into(main.pit.global_position,.25)
	ck(manager.count()==0 and get_tree().get_nodes_in_group("marsh_island").is_empty(),"ritual pull removes danger immediately before falling animation")
	owners[3].global_position=points[1]
	if manager.reserve(owners[3]):
		owners[3]._begin(&"marsh_lantern",Vector3.FORWARD)
		owners[3].stun(1.0)
		ck(manager.count()==0 and manager.released==6,"stun cancels warning without surprise release")
	else:
		ck(false,"uncommitted interruption fixture")
	owners[3]._stun_left=0
	if manager.reserve(owners[3]):
		owners[3]._begin(&"marsh_lantern",Vector3.FORWARD)
		# A genuine layout mutation after preview fails closed, not a delayed hit
		# through a moving wall or newly occupied return path.
		World.add_obstacle(points[1]+Vector3.RIGHT*2.0,.30)
		owners[3]._release()
		ck(manager.count()==0 and manager.released==6,"release revalidates entire announced footprint, skips newly blocked site")
	else:
		ck(false,"closed path fixture")
	# Terminal event synchronously clears any remaining ordinary live danger.
	owners[3].global_position=points[2]
	if manager.reserve(owners[3]):
		owners[3]._begin(&"marsh_lantern",Vector3.FORWARD)
		owners[3]._release()
	Events.level_state_changed.emit("DEFEAT")
	ck(manager.count()==0 and not manager.can_reserve(owners[3],points[3]),"terminal phase denies all future casts and leaves no damage nodes")
	print("checks: %d    failures: %d\nRESULT: %s" % [checks,failures,"ALL PASS" if failures==0 else "FAILURES PRESENT"])
	TestExit.quit(get_tree(),int(failures!=0))
