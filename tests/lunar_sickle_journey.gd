class_name LunarSickleJourneyTree
extends "res://tests/newcomer_journey.gd"
## Ordinary F5, physically chosen staged card, actual RMB/cast, actual actor
## Health (including guard). Only the staged pool and scene geometry/poses are fixtures.
const SICKLE := &"lunar_sickle"
var game: Node
var p: CharacterBody3D
var sickle: Node
var origin := Vector3.ZERO
var aim := Vector3.FORWARD
var w: Node
var logs: Dictionary = {}

func _tap(at: Vector3, button: MouseButton = MOUSE_BUTTON_RIGHT) -> void:
	var mouse := root.get_final_transform() * root.get_camera_3d().unproject_position(at)
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = button
		e.position = mouse
		e.global_position = mouse
		e.pressed = down
		Input.parse_input_event(e)
		Input.flush_buffered_events()
		await ticks(1)

func _settle() -> void:
	for i in 420:
		if p.ritual_cast.is_available() and not sickle.active: break
		await ticks(1)

func _launch() -> bool:
	await _tap(origin + aim * 7.0)
	for i in 50:
		if sickle.active: break
		await ticks(1)
	return sickle.active

func _watch(target: Node3D) -> void:
	var id := target.get_instance_id()
	logs[id] = []
	target.health.damaged.connect(func(amount: int, _left: int, source: Node) -> void:
		if source == p: logs[id].append(amount))

func _log(target: Node3D) -> Array:
	return logs.get(target.get_instance_id(), [])

func _enemy(at: Vector3, kind: StringName = &"shadow_creature") -> Node3D:
	var d: Resource = load("res://scripts/enemy/enemy_registry.gd").get_enemy(kind)
	var e: Node3D = game.enemy_spawner.spawn(d, at)
	e.set_physics_process(false)
	e.health.max_hp = 200; e.health.hp = 200
	_watch(e)
	return e

func _find_lane() -> bool:
	# Fixture selection only: find an unobstructed playable lane away from altar.
	# p is placed once, then real input/physics drives every release and flight.
	for z in [8.0, -8.0, 10.0, -10.0, 6.0, -6.0]:
		for x in [0.0, 5.0, -5.0, 8.0, -8.0]:
			var a := Vector3(x,0,z)
			for d in [Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD, Vector3.BACK]:
				if a.length() < 5.0: continue
				var b: Vector3 = a + d * 8.1
				if w.is_inside(b, 1.0) and w.is_free(a, .8) and w.segment_clear(a,b,.8) and w.distance_to_edge(a) > 1.0 and b.length() > 5.0:
					origin = a; aim = d; return true
	return false

func _reset_actors() -> void:
	game.enemy_spawner.clear()
	for c in get_nodes_in_group("cats"): c.queue_free()
	await ticks(4)

func _wall(at: Vector3) -> StaticBody3D:
	var wall := StaticBody3D.new()
	wall.collision_layer = 1; wall.collision_mask = 0
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.35, 2.0, 3.2) if absf(aim.x) > .5 else Vector3(3.2, 2.0, .35)
	var c := CollisionShape3D.new(); c.shape = shape; c.position.y = 1.0
	wall.add_child(c)
	var m := MeshInstance3D.new(); var box := BoxMesh.new(); box.size = shape.size; m.mesh = box; m.position.y=1.0
	wall.add_child(m); game.add_child(wall); wall.global_position = at
	return wall

func _journey() -> void:
	if not expect(_isolated(), "disposable real F5 project"): return
	root.size = Vector2i(850, 480)
	requested_language = OS.get_environment("PURRITUAL_JOURNEY_LANGUAGE")
	language = root.get_node("Language"); run_state = root.get_node("RunState"); w = root.get_node("World")
	game = await arrival(MAIN)
	await ticks(5)
	var guide: Node = game.get_node("FirstRunGuide")
	if language.current != requested_language:
		if not await click(guide._language): return
	if not await click(guide._skip): return
	if not await hunt(game): return
	p = game.player
	p.auto_attack = false; game.waves.active = false; game.spawner.set_enabled(false)
	p.health.grant_invulnerability(1e9)
	await _reset_actors()
	var registry: Script = load("res://scripts/progression/upgrade_registry.gd")
	var d: Resource = registry.get_upgrade(SICKLE)
	if not expect(d != null and d.max_level == 1 and d.run_only and registry.all().size() == 15 and not registry.all().has(d) and p.weapons.weapon(SICKLE) == null, "staged rank one, original fifteen-card deck and no unowned blade"): return
	# The genuine level choice draws from a test-only one-card pool. Restore the
	# actual pool as soon as the real player input chooses the staged card.
	var old_pool: Callable = run_state.upgrades.pool
	run_state.upgrades.pool = func() -> Array: return [d]
	run_state.experience.add_xp(run_state.experience.to_next())
	for i in 150:
		if game.level_up._open: break
		await ticks(1)
	var card: Node = game.level_up._cards[0]
	if not expect(game.level_up._open and paused and card.is_visible_in_tree() and card._title.tr(card._title.text) == ("ЛУННЫЙ СЕРП" if requested_language == "ru" else "LUNAR SICKLE") and card._text.tr(card._text.text).contains("8") and card._text.tr(card._text.text).contains("6"), "real localized staged choice card describes 8/6 per pass"): return
	await key(KEY_1)
	run_state.upgrades.pool = old_pool
	sickle = p.weapons.weapon(SICKLE)
	if not expect(not paused and is_instance_valid(sickle) and run_state.upgrades.level_of(SICKLE) == 1 and not run_state.upgrades.take(d) and not sickle.active and not sickle._visual.visible, "actual input takes exactly one rank, waits for committed ritual"): return
	if not expect(_find_lane(), "found legal lane for real targets and projectile"): return
	p.global_position = origin; p.velocity = Vector3.ZERO
	await ticks(12)
	var first := _enemy(origin+aim*2.7)
	var second := _enemy(origin+aim*4.4, &"ruins_sentinel")
	second.model_root.rotation.y = atan2(aim.x, aim.z)
	var late := _enemy(origin+aim*1.6)
	late.health.grant_invulnerability(305)
	var cat: Node3D = game.spawner._spawn_at(origin+aim*3.5,load("res://scripts/cat/cat_registry.gd").get_species(&"normal_cat"))
	cat.set_physics_process(false)
	var id := cat.get_instance_id()
	var xp: int = run_state.experience.total_xp
	var energy: int = game.pit.energy
	await ticks(2)
	var mesh_id: int = sickle._visual.mesh.get_instance_id()
	var rng: Dictionary = {}
	for stream in run_state._streams: rng[stream] = run_state._streams[stream].state
	if not expect(await _launch() and sickle.launches==1 and sickle._visual.visible and sickle.direction.dot(aim) > .99 and sickle.at.distance_to(origin)<.6 and is_equal_approx(sickle._visual.global_position.y,.72), "real RMB release spawns one silver crescent at the committed body-level origin"): return
	# Rejected repeat input plus a genuine pause midair cannot create extra casts.
	await _tap(origin+aim*7.0)
	await key(KEY_ESCAPE)
	var still: Vector3 = sickle.at
	var life: float = sickle._life
	await ticks(35)
	if not expect(paused and sickle.active and sickle.at==still and sickle._life==life and sickle.launches==1, "pause freezes life and flight; repeated RMB while cooling adds nothing"):return
	await key(KEY_ESCAPE)
	for i in 180:
		if not sickle.active:break
		await ticks(1)
	print("PASSLOG ",_log(first),_log(second),_log(late),sickle.accepted_hits)
	if not expect(_log(first)==[16,8,8] and _log(second)==[6,3,8] and _log(late)==[8,8], "one actual accepted hit per leg, rejected overlap can later land, shield front 3 and rear 8"): return
	if not expect(sickle.accepted_hits==6 and not sickle.active and not sickle._visual.visible and sickle._visual.mesh.get_instance_id()==mesh_id and cat.get_instance_id()==id and not cat.is_queued_for_deletion() and not cat.is_stolen() and run_state.experience.total_xp==xp and game.pit.energy==energy, "blade retires and uses one retained mesh; no cat contact or phantom reward"): return
	if not expect(rng.has(&"upgrade_offers") and run_state._streams[&"upgrade_offers"].state==rng[&"upgrade_offers"], "flight consumes no extra upgrade RNG"):return
	await _reset_actors(); await _settle()
	# Real authored solid with no registered World circle, victim outside original
	# 5m ritual fan. Only the projectile is under test here, not legacy fan LOS.
	var target := _enemy(origin+aim*6.4)
	var wall := _wall(origin+aim*3.0)
	await ticks(3)
	if not expect(await _launch(),"actual launch towards a real unregistered solid"):return
	var max_range := 0.0; var turned := false
	while sickle.active:
		max_range = maxf(max_range,sickle.at.distance_to(origin)); turned = turned or sickle.returning
		await ticks(1)
	if not expect(turned and max_range<2.6 and _log(target).is_empty(),"physical shape sweep turns before wall; no hit through wall"): return
	wall.queue_free(); await ticks(5); await _settle()
	# Insert a physical wall after outgoing blade passed it. Recall must disappear
	# on contact, not tunnel to the original caster or damage a target beyond it.
	if not expect(await _launch(),"second launch reused the same blade"):return
	for i in 90:
		if sickle.at.distance_to(origin)>4.4:break
		await ticks(1)
	var return_target:=_enemy(origin+aim*1.2)
	wall=_wall(origin+aim*3.0)
	await ticks(120)
	if not expect(not sickle.active and _log(return_target).is_empty(),"solid added behind outbound blade blocks homeward contact"):return
	wall.queue_free();await _reset_actors();await _settle()
	if not expect(await _launch(),"launch before a ritual phase transition"):return
	game.flow.debug_force_summon() # fixture uses the real cinematic transition
	if not expect(not sickle.active and not sickle._visual.visible,"phase change synchronously retires flight"):return
	for i in 500:
		if game.flow.state_name()=="BOSS_FIGHT":break
		await ticks(1)
	if not expect(game.flow.state_name()=="BOSS_FIGHT" and is_instance_valid(game.flow.boss),"ordinary boss gate reached"):return
	var boss: Node3D = game.flow.boss
	boss.set_physics_process(false)
	p.auto_attack=false;p.health.grant_invulnerability(1e9)
	var radius: float = boss.get_node("Collision").shape.radius
	# Original 5m fan hits boss rim; crescent penetrates and returns through same rim.
	origin = boss.global_position + Vector3(0,0,radius+4.0)
	aim = Vector3.FORWARD
	p.global_position=origin;p.velocity=Vector3.ZERO
	await ticks(16);await _settle();_watch(boss)
	if not expect(await _launch(),"real RMB releases in boss fight"):return
	for i in 180:
		if not sickle.active:break
		await ticks(1)
	print("BOSSLOG ",_log(boss))
	if not expect(_log(boss).count(6)==2 and _log(boss).count(16)==1 and _log(boss).size()==3,"actual boss Health accepts six once each direction, plus one original fan"):return
	await _settle()
	if not expect(await _launch(),"active flight before real R restart"):return
	var old := sickle.get_instance_id()
	await key(KEY_R);await ticks(100)
	game=await arrival(MAIN)
	if not expect(not is_instance_id_valid(old) and game.player.weapons.weapon(SICKLE)==null and run_state.upgrades.level_of(SICKLE)==0,"R restarts without weapon, stale contact, retained flight or rank"):return
	print("checks: %d    failures: 0\nRESULT: ALL PASS (%s)" % [checks,requested_language])
	quit()
