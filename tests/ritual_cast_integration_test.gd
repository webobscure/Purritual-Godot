extends Node3D
## End-to-end spell contracts on the shipped stage: OS events and real Health nodes.
## The test arranges targets and state but does not advance or release the cast by hand.
const MAIN := preload("res://scenes/world/ritual_clearing.tscn")
const ENEMY := preload("res://scenes/entities/enemy.tscn")
const DAMAGE := 16
const COOLDOWN := 2.4
const WINDUP := 0.18

var checks := 0
var failures := 0
var main: Node
var p: CharacterBody3D
var damage_log: Array = []
var status_log: Array = []
var swings: Array = []

func check(label: String, ok: bool, detail := "") -> void:
	checks += 1
	if not ok: failures += 1
	print("  [%s] %s%s" % ["PASS" if ok else "FAIL", label, "   " + detail if detail else ""])

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()

func _run() -> void:
	print("=== RITUAL CAST INTEGRATION ===")
	get_window().size = Vector2i(1280, 720)
	await _start()
	var installed: bool = p.has_method("try_ritual_cast") and "ritual_cast" in p and Events.has_signal("ritual_cast_changed")
	check("the shipped stage has the cast and HUD signal", installed)
	if installed:
		Events.connect("ritual_cast_changed", _status_changed)
		await _exact_empty_timing()
		await _input_and_locked_cone()
		await _independent_combat()
		await _pause_and_lifecycle()
		await _boss_stages()
		Events.disconnect("ritual_cast_changed", _status_changed)
	await _dispose()
	print("checks: %d    failures: %d\nRESULT: %s" % [checks, failures, "ALL PASS" if failures == 0 else "FAILURES PRESENT"])
	TestExit.quit(get_tree(), 0 if failures == 0 else 1)

func _ticks(n: int) -> void:
	for i in n: await get_tree().physics_frame

func _start(mode: RunState.Mode = RunState.Mode.RUN) -> void:
	await _dispose()
	RunState.requested_mode = mode
	RunState.requested_seed = 642
	main = MAIN.instantiate()
	main.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(main)
	for i in 180:
		if main.flow.state_name() == "HUNT": break
		await _ticks(1)
	check("shipped stage reached HUNT", main.flow.state_name() == "HUNT")
	main.waves.active = false
	main.spawner.set_enabled(false)
	main.enemy_spawner.clear()
	for cat in get_tree().get_nodes_in_group("cats"): cat.queue_free()
	p = main.player
	p.auto_attack = false
	p.global_position = Vector3(0, 0, 10)
	damage_log.clear()
	status_log.clear()
	swings.clear()
	p.attack_started.connect(func(y: float, t: Node3D) -> void: swings.append([y, t]))
	await _ticks(2)

func _dispose() -> void:
	Pause.clear_all()
	HitStop.reset()
	for action in ["move_right", "move_up", "move_left", "move_down"]: Input.action_release(action)
	if is_instance_valid(main):
		if is_instance_valid(main.flow.boss): main.flow.boss.queue_free()
		main.queue_free()
		while is_instance_valid(main): await _ticks(1)
	await _ticks(2)

func _status_changed(remaining: float, total: float, available: bool) -> void:
	status_log.append([remaining, total, available])

func _remaining() -> float:
	return p.ritual_cast.remaining

func _available() -> bool:
	return p.ritual_cast.is_available()

func _cooldown() -> void:
	for i in 300:
		if _available(): break
		await _ticks(1)
	check("cast becomes available again within a bounded wait", _available(), "remaining %.3f" % _remaining())

func _dummy(offset: Vector3, on := true) -> Enemy:
	var e: Enemy = ENEMY.instantiate()
	main.add_child(e)
	e.global_position = p.global_position + offset
	e.state = Enemy.State.CHASE
	e.set_active(on)
	# Hold behaviour only: a living active target remains eligible for real damage.
	e.set_physics_process(false)
	e.health.max_hp = 100
	e.health.hp = 100
	e.health.damaged.connect(func(amount: int, _left: int, source: Node) -> void: damage_log.append([e.get_instance_id(), amount, source]))
	return e

func _hits(e: Node3D, amount: int) -> int:
	var id := e.get_instance_id()
	return damage_log.filter(func(entry: Array) -> bool: return entry[0] == id and entry[1] == amount and entry[2] == p).size()

func _foe_at_angle(distance: float, deg: float) -> Enemy:
	return _dummy(Vector3.FORWARD.rotated(Vector3.UP, deg_to_rad(deg)) * distance)

func _tap_key(key: Key) -> void:
	await get_tree().process_frame
	for pressed in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = key
		e.keycode = key
		e.pressed = pressed
		Input.parse_input_event(e)
		Input.flush_buffered_events()

func _tap_mouse(button: MouseButton, world: Vector3) -> void:
	await get_tree().process_frame
	var cam := get_viewport().get_camera_3d()
	var target := get_viewport().get_final_transform() * cam.unproject_position(world)
	for pressed in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = button
		e.position = target
		e.global_position = target
		e.pressed = pressed
		Input.parse_input_event(e)
		Input.flush_buffered_events()

func _exact_empty_timing() -> void:
	var view: MeshInstance3D = p.ritual_cast.view
	check("one retained idle fan mesh exists", view != null and not view.active and not view.visible and view.mesh != null
		and p.find_children("RitualCastView", "", true, false).size() == 1)
	var first_mesh := view.mesh.get_instance_id()
	check("invalid direction is rejected without consuming a ready cooldown",
		not p.try_ritual_cast(Vector3.ZERO) and not p.try_ritual_cast(Vector3.INF) and _available())
	Pause.request(&"ritual_cast_test")
	check("even a ready cast cannot be committed while paused", not p.try_ritual_cast(Vector3.FORWARD) and is_zero_approx(_remaining()))
	Pause.release(&"ritual_cast_test")
	AudioManager.stop_all()
	var sounds := AudioManager.admitted
	var last_sound := int(AudioManager._last_start.get("ritual_cast", -1))
	check("casting at empty space is valid and starts an independent timer", p.try_ritual_cast(Vector3(0, 0, -9))
		and p.ritual_cast.pending and absf(_remaining() - COOLDOWN) < 0.001 and view.phase == view.Phase.WINDUP)
	check("windup is silent: the distinct cast sound has not fired", int(AudioManager._last_start.get("ritual_cast", -1)) == last_sound)
	var elapsed_ticks := 0
	while p.ritual_cast.pending and elapsed_ticks < 20:
		await _ticks(1)
		elapsed_ticks += 1
	var expect_windup_ticks := ceili(WINDUP * Engine.physics_ticks_per_second)
	check("empty cast releases after the real 0.18 s game-time windup", absi(elapsed_ticks - expect_windup_ticks) <= 1
		and not p.ritual_cast.pending and view.phase == view.Phase.RELEASED, "%d ticks" % elapsed_ticks)
	check("actual empty release emits one distinct cast sound", AudioManager.admitted == sounds + 1
		and int(AudioManager._last_start.get("ritual_cast", -1)) > last_sound)
	while not _available() and elapsed_ticks < 180:
		await _ticks(1)
		elapsed_ticks += 1
	check("empty cast becomes available at 2.4 s from acceptance, not 2.4 s after release",
		_available() and absi(elapsed_ticks - ceili(COOLDOWN * Engine.physics_ticks_per_second)) <= 1,
		"%d ticks" % elapsed_ticks)
	check("empty cast neither commits a basic swing nor invents damage", swings.is_empty() and damage_log.is_empty())
	check("the release sound is one-shot", AudioManager.admitted == sounds + 1)
	check("finished VFX vanishes, keeps its allocated mesh", not view.active and not view.visible and view.mesh.get_instance_id() == first_mesh)

func _input_and_locked_cone() -> void:
	var center := _dummy(Vector3(0, 0, -3.2))
	var inside := _foe_at_angle(4.0, 23)
	var body_edge := _dummy(Vector3(0, 0, -5.15))
	var side_edge := _foe_at_angle(4.0, 31)
	var entrant := _dummy(Vector3(0, 0, 7.0))
	var evacuee := _dummy(Vector3(1.0, 0, -2.7))
	var angle_miss := _foe_at_angle(4.2, 45)
	var distant := _dummy(Vector3(0, 0, -6.0))
	var behind := _dummy(Vector3(0, 0, 1.5))
	var inactive := _dummy(Vector3(0, 0, -3), false)
	var pulled := _dummy(Vector3(0.7, 0, -2.7))
	pulled.state = Enemy.State.PULLED
	var dead := _dummy(Vector3(-0.2, 0, -2.5))
	dead.health.hp = 0
	var refused := _dummy(Vector3(-0.5, 0, -3.2))
	refused.health.grant_invulnerability(1e9)
	var cat: CharacterBody3D = main.spawner.spawn_one(CatRegistry.get_species(CatRegistry.NORMAL))
	cat.global_position = p.global_position + Vector3(0, 0, -1.5)
	cat.state = cat.State.TIRED
	cat._tired_ms = 1e5
	cat.set_physics_process(false)
	await _ticks(2)
	var view: MeshInstance3D = p.ritual_cast.view
	check("cast starts ready, without spending cooldown", _available() and is_zero_approx(_remaining()))
	var hp0: int = p.health.hp
	var origin: Vector3 = p.global_position
	p.model_root.rotation.y = PI
	# Face AWAY from the targets: the RMB path must use the click, not model facing.
	await _tap_mouse(MOUSE_BUTTON_RIGHT, origin + Vector3.FORWARD * 4.0)
	check("physical RMB commits a distinct cast with the 2.4 second cooldown", not _available()
		and absf(_remaining() - COOLDOWN) <= 0.025 and swings.is_empty(), "remaining %.3f" % _remaining())
	check("accepted cast does not instantly apply damage", damage_log.is_empty() and view.phase == view.Phase.WINDUP)
	check("RMB locked the projected mouse direction rather than facing", p.ritual_cast.direction.dot(Vector3.FORWARD) > 0.99
		and is_equal_approx(p.ritual_cast.origin.distance_to(origin), 0.0), "dir %s" % str(p.ritual_cast.direction))
	check("cast status notifies the HUD on accept", not status_log.is_empty()
		and absf(status_log[-1][1] - COOLDOWN) < 0.01 and not status_log[-1][2])
	var before: float = _remaining()
	await _tap_key(KEY_C)
	check("C during RMB cooldown cannot re-commit or refill cooldown", _remaining() <= before + 0.001)
	await _ticks(5)
	check("windup cannot resolve before 0.18s", damage_log.is_empty() and _remaining() > COOLDOWN - WINDUP)
	# Move far enough and face opposite while winding up. Only the original cone may land.
	p.global_position = origin + Vector3(8, 0, 0)
	p.model_root.rotation.y = PI / 2
	entrant.global_position = origin + Vector3(0.25, 0, -3.0)
	evacuee.global_position = origin + Vector3(0, 0, -7.0)
	var moved_cone := _dummy(Vector3(0, 0, -3.0))
	for i in 35:
		if not damage_log.is_empty(): break
		await _ticks(1)
	check("cast releases around the original 0.18s windup", not damage_log.is_empty()
		and _remaining() <= COOLDOWN - WINDUP + 0.025 and _remaining() >= COOLDOWN - WINDUP - 0.05, "remaining %.3f" % _remaining())
	check("the visual fan also stays at the accepted world origin and yaw until release",
		view.phase == view.Phase.RELEASED and view.global_position.distance_to(origin) < 0.01
		and (-view.global_transform.basis.z).dot(Vector3.FORWARD) > 0.99)
	await _ticks(20)
	check("locked position/direction: center and inside-cone enemy take 16 exactly once", center.health.hp == 84 and inside.health.hp == 84
		and _hits(center, DAMAGE) == 1 and _hits(inside, DAMAGE) == 1, "%d/%d hp" % [center.health.hp, inside.health.hp])
	check("range intersects an enemy body whose center is just beyond 5.0m", body_edge.health.hp == 84 and _hits(body_edge, DAMAGE) == 1,
		"%d hp" % body_edge.health.hp)
	check("body crossing the 27 degree side boundary grazes the fan once", side_edge.health.hp == 84 and _hits(side_edge, DAMAGE) == 1)
	check("targets are sampled at release (late entrant hit; evacuee missed)", entrant.health.hp == 84 and evacuee.health.hp == 100)
	check("outside angle/range, behind, and cone from the moved player all miss",
		angle_miss.health.hp == 100 and distant.health.hp == 100 and behind.health.hp == 100 and moved_cone.health.hp == 100)
	check("inactive, leaving, dead and invulnerable enemies are refused", inactive.health.hp == 100 and pulled.health.hp == 100
		and dead.health.hp == 0 and refused.health.hp == 100)
	check("the player's health and the loose cat are untouched", p.health.hp == hp0 and cat.is_available() and not p.is_carrying())
	check("no duplicate or extra damage during the resolved cast", p.ritual_cast.last_hit_count == 5 and damage_log.size() == 5 and damage_log.all(func(e: Array) -> bool: return e[1] == DAMAGE and e[2] == p))
	await _cooldown()
	check("HUD status ends in a ready notification", not status_log.is_empty() and absf(status_log[-1][0]) < 0.001 and status_log[-1][2])
	for e in [center, inside, body_edge, side_edge, entrant, evacuee, angle_miss, distant, behind, inactive, pulled, dead, refused, moved_cone, cat]: e.queue_free()
	await _ticks(2)

func _independent_combat() -> void:
	await _start()
	var e := _dummy(Vector3(0, 0, -1.2))
	p.model_root.rotation.y = 0.0
	await _tap_key(KEY_SPACE)
	var basic_cd: float = p._attack_cooldown
	check("Space still starts the basic attack, not the spell", swings.size() == 1 and _available() and basic_cd > 0)
	await _tap_key(KEY_C)
	check("physical C casts while basic attack is cooling down", not _available() and swings.size() == 1 and p._attack_cooldown <= basic_cd)
	await _ticks(30)
	check("C facing path and basic attack overlap for exactly 16 + 12 HP", e.health.hp == 72 and _hits(e, 12) == 1 and _hits(e, DAMAGE) == 1, "%d hp" % e.health.hp)
	for i in 45:
		if p._attack_cooldown <= 0.0: break
		await _ticks(1)
	var remaining: float = _remaining()
	await _tap_mouse(MOUSE_BUTTON_LEFT, e.global_position)
	check("LMB still starts another basic attack while cast waits", swings.size() == 2 and _remaining() <= remaining and _remaining() > 0.0)
	await _ticks(28)
	check("LMB contributes another original 12 HP", e.health.hp == 60 and _hits(e, 12) == 2)
	p.auto_attack = true
	for i in 35:
		if swings.size() >= 3: break
		await _ticks(1)
	p.auto_attack = false
	await _ticks(20)
	check("RUN auto attack also remains independent during spell cooldown", swings.size() == 3 and e.health.hp == 48
		and _hits(e, 12) == 3 and _hits(e, DAMAGE) == 1 and _remaining() > 0.0, "%d hp" % e.health.hp)
	# Other weapons retain their own damage/cadence independently.
	RunState.upgrades.take(UpgradeRegistry.get_upgrade(UpgradeRegistry.SPIRIT_BOLT))
	await _ticks(2)
	var bolt = p.weapons.get_node_or_null("SpiritBolt")
	for i in 160:
		if bolt != null and bolt.hits > 0: break
		await _ticks(1)
	check("Spirit Bolt still hits for its own configured damage, not the cast's", bolt != null and bolt.hits > 0
		and _hits(e, int(bolt.stats()["damage"])) == bolt.hits and _hits(e, DAMAGE) == 1)

func _pause_and_lifecycle() -> void:
	await _start()
	var e := _dummy(Vector3(0, 0, -3.0))
	check("direct cast accepts with a valid direction", p.try_ritual_cast(Vector3.FORWARD))
	# Request a real level-up immediately after acceptance; modal should freeze both clocks.
	RunState.experience.add_xp(RunState.experience.to_next())
	for i in 10:
		if main.level_up.is_open(): break
		await _ticks(1)
	check("real XP choice opens during the windup", main.level_up.is_open() and get_tree().paused and e.health.hp == 100)
	var then: float = _remaining()
	var view: MeshInstance3D = p.ritual_cast.view
	var view_age: float = view.age
	await _ticks(25)
	check("modal freezes cooldown and pending damage", is_equal_approx(then, _remaining()) and e.health.hp == 100 and is_equal_approx(view.age, view_age))
	check("pause refuses another cast", not p.try_ritual_cast(Vector3.FORWARD))
	main.level_up.choose(0)
	await _ticks(25)
	check("choice resumes one pending cast", not get_tree().paused and e.health.hp == 84 and _hits(e, DAMAGE) == 1)
	Pause.request(&"ritual_cast_test")
	then = _remaining()
	await _ticks(20)
	check("menu pause also freezes remaining cooldown", is_equal_approx(then, _remaining()))
	Pause.release(&"ritual_cast_test")
	await _cooldown()
	p.control_enabled = false
	check("disabled control rejects even a ready cast", not p.try_ritual_cast(Vector3.FORWARD) and is_zero_approx(_remaining()))
	p.control_enabled = true
	var last_sound := int(AudioManager._last_start.get("ritual_cast", -1))
	check("another cast starts before loss of control", p.try_ritual_cast(Vector3.FORWARD))
	p.control_enabled = false
	await _ticks(25)
	check("loss of control cancels pending damage and visual without resetting spent cooldown",
		e.health.hp == 84 and _hits(e, DAMAGE) == 1 and not view.active and not p.ritual_cast.pending and _remaining() > 0.0)
	check("a canceled windup never emits the release sound", int(AudioManager._last_start.get("ritual_cast", -1)) == last_sound)
	p.control_enabled = true
	await _cooldown()
	check("another cast starts before run reset", p.try_ritual_cast(Vector3.FORWARD))
	RunState.begin_run(RunState.Mode.RUN, 643)
	await _ticks(22)
	check("run reset clears cooldown and pending damage, without a stale hit", _available() and is_zero_approx(_remaining())
		and e.health.hp == 84 and _hits(e, DAMAGE) == 1 and not view.active and not p.ritual_cast.pending)
	check("another cast starts before death", p.try_ritual_cast(Vector3.FORWARD))
	p.health._invuln_left = 0.0
	p.health.apply_damage(p.health.hp)
	await _ticks(25)
	check("death cancels pending damage and rejects future casts", main.flow.state_name() == "DEFEAT" and not p.try_ritual_cast(Vector3.FORWARD)
		and e.health.hp == 84 and _hits(e, DAMAGE) == 1 and not view.active and not p.ritual_cast.pending)
	await _start()
	check("a recreated player gets a fresh and usable spell", _available() and is_zero_approx(_remaining())
		and p.try_ritual_cast(Vector3.FORWARD))

func _boss_stages() -> void:
	await _start()
	var e := _dummy(Vector3(0, 0, -3.0))
	check("spell starts before ritual completion", p.try_ritual_cast(Vector3.FORWARD))
	main.flow.debug_force_summon()
	await _ticks(20)
	check("ritual completion cancels pending damage", main.flow.state_name() == "RITUAL_COMPLETE" and e.health.hp == 100)
	for i in 180:
		if main.flow.state_name() == "BOSS_SUMMON": break
		await _ticks(1)
	var boss: Node3D = main.flow.boss
	if boss == null:
		check("boss exists during BOSS_SUMMON", false)
		return
	var hp: int = boss.health.hp
	var radius := (boss.get_node("Collision").shape as CylinderShape3D).radius
	p.auto_attack = false
	p.global_position = boss.global_position + Vector3(0, 0, radius + 1.0)
	# Let a previous cooldown expire before testing the cinematic gate.
	for i in 180:
		if _remaining() <= 0.0: break
		await _ticks(1)
	# Even accidentally enabling input during this phase must not allow the boss to be hit.
	p.control_enabled = true
	var accepted: bool = p.try_ritual_cast(Vector3.FORWARD)
	await _ticks(24)
	check("BOSS_SUMMON rejects cast and leaves boss HP alone", not accepted and is_zero_approx(_remaining()) and boss.health.hp == hp and main.flow.state_name() == "BOSS_SUMMON")
	p.control_enabled = false
	for i in 360:
		if main.flow.state_name() == "BOSS_FIGHT": break
		await _ticks(1)
	boss.set_physics_process(false)
	p.global_position = boss.global_position + Vector3(0, 0, radius + 4.3)
	await _ticks(2)
	await _cooldown()
	var boss_hits: Array[int] = []
	boss.health.damaged.connect(func(amount: int, _left: int, _source: Node) -> void: boss_hits.append(amount))
	check("BOSS_FIGHT accepts the cast at the actual body edge", main.flow.state_name() == "BOSS_FIGHT"
		and p.try_ritual_cast(Vector3.FORWARD))
	await _ticks(30)
	check("boss body intersects the cone: exactly one 16 HP hit, despite center outside 5m", hp - boss.health.hp == DAMAGE
		and boss_hits == [DAMAGE], "boss damage %d" % (hp - boss.health.hp))
