extends Node3D
## D15-K: real accepted Health contacts, not attacks or animations, create marks.
## Test the shipped stage's player/AttackHitbox, RitualCast, CombatFeedback/Effects,
## actual boss phase/death signal ordering and the retained pooled presentation.
const MAIN := preload("res://scenes/world/ritual_clearing.tscn")
const ENEMY := preload("res://scenes/entities/enemy.tscn")
const EPS := 0.002
const SURFACE_LIFT := 0.065

class GameClock extends Node:
	var elapsed := 0.0
	func _process(delta: float) -> void:
		elapsed += delta

var checks := 0
var failures := 0
var main: Node
var p: CharacterBody3D
var fx: Node
var cf: CombatFeedback
var marks: Node3D
var legacy: Array = []
var contacts: Array = []
var casts: Array = []
var body_entered: Array[int] = []
var area_entered: Array[int] = []
var order: Array[String] = []
var enemy_numbers: Array = []
var other_numbers: Array[int] = []
var stopped: Array[float] = []
var stopped_minor: Array[float] = []
var deaths: Array[int] = []

func check(label: String, ok: bool, detail := "") -> void:
	checks += 1
	if not ok: failures += 1
	print("  [%s] %s%s" % ["PASS" if ok else "FAIL", label, "   " + detail if detail else ""])

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()

func _run() -> void:
	print("=== IMPACT FEEDBACK ===")
	Events.enemy_hit_number.connect(func(e: Node3D, n: int) -> void: enemy_numbers.append([e.get_instance_id(), n]))
	Events.damage_number.connect(func(_at: Vector3, n: int, _c: Color) -> void: other_numbers.append(n))
	Events.hit_stop.connect(func(ms: float) -> void: stopped.append(ms))
	Events.hit_stop_minor.connect(func(ms: float) -> void: stopped_minor.append(ms))
	Events.enemy_died.connect(func(e: Node3D, _xp: int) -> void: deaths.append(e.get_instance_id()))
	await _late_dagger()
	await _dagger_refusals_and_area()
	await _ritual_fan()
	await _boss_contact()
	await _run_reset()
	await _pool()
	await _dispose()
	print("checks: %d    failures: %d\nRESULT: %s" % [checks, failures, "ALL PASS" if failures == 0 else "FAILURES PRESENT"])
	TestExit.quit(get_tree(), 0 if failures == 0 else 1)

func _ticks(n: int) -> void:
	for i in n: await get_tree().physics_frame

func _frames(n: int) -> void:
	for i in n: await get_tree().process_frame

func _clear_observations() -> void:
	legacy.clear()
	contacts.clear()
	casts.clear()
	body_entered.clear()
	area_entered.clear()
	order.clear()
	enemy_numbers.clear()
	other_numbers.clear()
	stopped.clear()
	stopped_minor.clear()
	deaths.clear()

func _dispose() -> void:
	Pause.clear_all()
	HitStop.reset()
	AudioManager.voice_ms_override = -1
	AudioManager.clock_override_ms = -1
	AudioManager.stop_all()
	if Events.ritual_contact_landed.is_connected(_on_ritual): Events.ritual_contact_landed.disconnect(_on_ritual)
	if is_instance_valid(main):
		if is_instance_valid(main.flow.boss): main.flow.boss.queue_free()
		main.enemy_spawner.clear()
		main.queue_free()
		while is_instance_valid(main): await _ticks(1)
	for cat in get_tree().get_nodes_in_group("cats"): cat.queue_free()
	await _frames(2)

func _start() -> void:
	await _dispose()
	RunState.requested_mode = RunState.Mode.RUN
	RunState.requested_seed = 1062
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
	main.modals.process_mode = Node.PROCESS_MODE_DISABLED
	main.level_up.process_mode = Node.PROCESS_MODE_DISABLED
	for cat in get_tree().get_nodes_in_group("cats"): cat.queue_free()
	p = main.player
	p.auto_attack = false
	p.global_position = Vector3(0, 0, 10)
	p.health.grant_invulnerability(1e12)
	fx = get_tree().get_first_node_in_group("effects")
	cf = fx.get_node("CombatFeedback") as CombatFeedback
	marks = cf.impact_marks
	await _ticks(2)
	await _frames(2)
	check("the new mark pool is on the stage's real CombatFeedback, listening to this player",
		marks != null and marks.get_parent() == cf and cf._player == p and p.attack_area.hit_contact_landed.has_connections())
	p.attack_area.hit_landed.connect(_on_legacy)
	p.attack_area.hit_contact_landed.connect(_on_dagger)
	p.attack_area.body_entered.connect(func(n: Node3D) -> void: body_entered.append(n.get_instance_id()))
	p.attack_area.area_entered.connect(func(n: Area3D) -> void: area_entered.append(n.get_instance_id()))
	# Connect after stage feedback so our snapshot sees the same synchronous marker.
	Events.ritual_contact_landed.connect(_on_ritual)
	_clear_observations()

func _on_legacy(target: Node, amount: int) -> void:
	legacy.append([target.get_instance_id(), amount])
	order.append("legacy")

func _latest(slots: Array) -> Dictionary:
	var newest: Dictionary = {}
	for s in slots:
		if newest.is_empty() or int(s["serial"]) > int(newest["serial"]): newest = s
	return newest

func _mark_observation(slots: Array) -> Array:
	var slot := _latest(slots)
	if slot.is_empty(): return [0, false, Vector3.INF]
	var marker: MeshInstance3D = slot["node"]
	return [slot["serial"], marker.visible, marker.global_position]

func _on_dagger(at: Vector3, away: Vector3, amount: int, run: int) -> void:
	order.append("contact")
	contacts.append([at, away, amount, run, p.attack_area.is_open(), p._attack_active,
		_mark_observation(marks._dagger)])

func _on_ritual(at: Vector3, away: Vector3, run: int) -> void:
	casts.append([at, away, run, _mark_observation(marks._ritual)])

func _audio_reset() -> void:
	AudioManager.stop_all()
	AudioManager.reset_stats()
	AudioManager.clock_override_ms = 1000
	AudioManager.voice_ms_override = 5000

func _audio_attempts() -> int:
	return AudioManager.admitted + AudioManager.dropped

func _foe(offset: Vector3, serial: int = -1) -> Enemy:
	var e: Enemy = ENEMY.instantiate()
	e.definition = EnemyRegistry.get_enemy(EnemyRegistry.SHADOW_CREATURE)
	e.serial = serial
	main.add_child(e)
	e.global_position = p.global_position + offset
	e.state = Enemy.State.CHASE
	e.set_active(true)
	e.set_physics_process(false)
	e.health.max_hp = 100
	e.health.hp = 100
	return e

func _away(centre: Vector3, origin: Vector3) -> Vector3:
	var d := centre - origin
	d.y = 0.0
	return d.normalized()

func _expected(centre: Vector3, origin: Vector3, radius: float, height: float) -> Vector3:
	return centre - _away(centre, origin) * (radius + SURFACE_LIFT) + Vector3.UP * height

func _enemy_expected(e: Enemy, centre: Vector3, origin: Vector3) -> Vector3:
	return _expected(centre, origin, e.definition.body_radius(),
		clampf(float(e.definition.look.get("height", 1.15)) * 0.56, 0.42, 1.05))

func _mark_at(record: Array, at: Vector3) -> bool:
	return record.size() == 3 and record[0] > 0 and record[1] and record[2].distance_to(at) < EPS

func _spark_at(at: Vector3) -> bool:
	var slot := _latest(fx._emitters)
	return not slot.is_empty() and slot["serial"] > 0 and (slot["node"] as GPUParticles3D).global_position.distance_to(at) < EPS

func _wait_open() -> void:
	for i in 40:
		if p.attack_area.is_open(): break
		await _ticks(1)
	check("original dagger damage window opens", p.attack_area.is_open())

func _wait_closed() -> void:
	for i in 80:
		if not p.is_swinging(): break
		await _ticks(1)
	check("original dagger damage window closes", not p.is_swinging() and not p.attack_area.is_open())

func _wait_basic() -> void:
	for i in 100:
		if p._attack_cooldown <= 0.0 and not p.is_swinging(): break
		await _ticks(1)
	# Audio has a deliberately fixed test clock; reset between distinct commits,
	# and wait actual process frames for the separate presentation budget.
	await _frames(2)
	check("original dagger cooldown ready", p._attack_cooldown <= 0.0 and not p.is_swinging())

func _wait_cast() -> void:
	for i in 300:
		if p.ritual_cast.is_available(): break
		await _ticks(1)
	await _frames(2)
	check("original ritual cooldown ready", p.ritual_cast.is_available())

func _released() -> void:
	for i in 150:
		if not p.ritual_cast.pending: break
		await _ticks(1)
	check("real ritual windup resolved", not p.ritual_cast.pending)

func _late_dagger() -> void:
	await _start()
	var e := _foe(Vector3(0, 0, -6.0))
	var id := e.get_instance_id()
	var hp0 := e.health.hp
	var origin: Vector3 = p.global_position
	var centre := origin + Vector3(0.25, 0, -1.3)
	var at := _enemy_expected(e, centre, origin)
	var moved := origin + Vector3(8.0, 0.0, 0.0)
	e.health.damaged.connect(func(_amount: int, _hp: int, _source: Node) -> void: e.global_position = moved)
	var sparks0: int = cf.paw_sparks
	var particles0: int = fx.started
	var n0: int = marks.dagger_shown
	_audio_reset()
	p._try_attack(0.0)
	check("windup makes no contact, particle spark or impact mark", contacts.is_empty() and legacy.is_empty()
		and marks.dagger_shown == n0 and cf.paw_sparks == sparks0)
	await _wait_open()
	check("open empty hitbox still does not fabricate an impact", e.health.hp == hp0 and contacts.is_empty())
	e.global_position = centre
	for i in 10:
		if not contacts.is_empty(): break
		await _ticks(1)
	check("late body_entered really hits while the original 90ms window is open",
		body_entered.has(id) and e.health.hp == hp0 - 12 and contacts.size() == 1
		and contacts[0][4] and contacts[0][5] > 0.0 and contacts[0][5] <= 90.0)
	check("exact legacy hit_landed and accepted contact emit once in that order",
		legacy == [[id, 12]] and order == ["legacy", "contact"] and contacts.size() == 1
		and contacts[0][2] == 12 and contacts[0][3] == RunState.run_number)
	check("Health callback moves target; marker and spark use its PRE-hit near-facing body rim",
		e.global_position.distance_to(moved) < EPS and contacts.size() == 1
		and contacts[0][0].distance_to(at) < EPS and contacts[0][1].dot(_away(centre, origin)) > 0.999
		and _mark_at(contacts[0][6], at) and _spark_at(at), "expected %s" % str(at))
	check("one accepted dagger keeps exactly the original sparks, hit tone and number",
		cf.paw_sparks == sparks0 + 1 and fx.started == particles0 + 1 and marks.dagger_shown == n0 + 1
		and marks.ritual_shown == 0 and enemy_numbers == [[id, 12]] and other_numbers.is_empty()
		and stopped.is_empty() and stopped_minor.size() == (1 if Balance.HIT_STOP_ENEMY_HIT_MS > 0.0 else 0)
		and _audio_attempts() == 2 and AudioManager.instances("player_attack") == 1 and AudioManager.instances("enemy_hit") == 1)
	# Same node re-enters the SAME open window: no duplicate accepted Health damage.
	if p.attack_area.is_open():
		e.global_position = centre
		p.attack_area._try_hit(e)
	await _wait_closed()
	check("re-entry in one swing still cannot duplicate damage, marks, sparks or either signal",
		e.health.hp == hp0 - 12 and contacts.size() == 1 and legacy.size() == 1
		and cf.paw_sparks == sparks0 + 1 and marks.dagger_shown == n0 + 1)

func _offset_area(centre: Vector3) -> Array:
	var parent := Node3D.new()
	parent.name = "OffsetHealthOwner"
	main.add_child(parent)
	parent.global_position = centre
	var health := Health.new()
	health.name = "Health"
	health.max_hp = 12
	parent.add_child(health)
	# Actual child Area signal: deliberately offset its origin from Health's parent.
	var area := Area3D.new()
	area.name = "OffsetChildArea"
	area.collision_layer = 64
	area.collision_mask = 0
	area.monitoring = false
	area.monitorable = true
	var shape := CollisionShape3D.new()
	var ball := SphereShape3D.new()
	ball.radius = 0.2
	shape.shape = ball
	area.add_child(shape)
	parent.add_child(area)
	area.position = Vector3(-0.7, 1.0, 0)
	return [parent, area, health]

func _dagger_refusals_and_area() -> void:
	await _start()
	var e := _foe(Vector3(0, 0, -4.0))
	var hp0 := e.health.hp
	var n0: int = marks.dagger_shown
	var spark0: int = cf.paw_sparks
	_audio_reset()
	p._try_attack(0.0)
	await _wait_closed()
	check("real miss makes no contact, spark or impact mark", contacts.is_empty() and legacy.is_empty()
		and cf.paw_sparks == spark0 and marks.dagger_shown == n0 and e.health.hp == hp0 and _audio_attempts() == 1)
	await _wait_basic()
	e.global_position = p.global_position + Vector3(0, 0, -1.2)
	e.health.grant_invulnerability(1e9)
	_audio_reset()
	p._try_attack(0.0)
	await _wait_closed()
	check("invulnerable Health refusal makes no contact or duplicate feedback", e.health.hp == hp0
		and contacts.is_empty() and legacy.is_empty() and marks.dagger_shown == n0 and cf.paw_sparks == spark0
		and _audio_attempts() == 1 and enemy_numbers.is_empty())
	await _wait_basic()
	e.health._invuln_left = 0.0
	var old_damage: int = p.attack_area.damage
	p.attack_area.damage = 0
	p._try_attack(0.0)
	await _wait_closed()
	check("zero damage is not a contact and creates no mark/spark", e.health.hp == hp0 and contacts.is_empty()
		and legacy.is_empty() and marks.dagger_shown == n0 and cf.paw_sparks == spark0)
	p.attack_area.damage = old_damage
	e.queue_free()
	await _wait_basic()
	var centre: Vector3 = p.global_position + Vector3(1.3, 0, -1.25)
	var fixture := _offset_area(centre)
	var parent := fixture[0] as Node3D
	var child := fixture[1] as Area3D
	var health := fixture[2] as Health
	var contact := _expected(centre, p.global_position, 0.40, 0.60)
	var incorrect := _expected(child.global_position, p.global_position, 0.40, 0.60)
	var id := child.get_instance_id()
	var moved: Vector3 = p.global_position + Vector3(-7.0, 0, 0)
	health.died.connect(func() -> void: parent.global_position = moved)
	await _ticks(2)
	_audio_reset()
	p._try_attack(0.0)
	for i in 35:
		if not contacts.is_empty(): break
		await _ticks(1)
	check("real offset child Area supplies original legacy target even on lethal Health callback",
		area_entered.has(id) and health.hp == 0 and legacy == [[id, 12]] and parent.global_position.distance_to(moved) < EPS)
	check("lethal Area contact is at Health owner's PRE-death centre, NEVER offset child's origin",
		contacts.size() == 1 and contacts[0][0].distance_to(contact) < EPS
		and contacts[0][0].distance_to(incorrect) > 0.2 and _mark_at(contacts[0][6], contact) and _spark_at(contact))
	check("generic lethal Area still only one accepted dagger mark/spark (no invented enemy tone/number)",
		marks.dagger_shown == n0 + 1 and cf.paw_sparks == spark0 + 1 and _audio_attempts() == 1
		and enemy_numbers.is_empty() and deaths.is_empty() and stopped.is_empty() and stopped_minor.is_empty())
	parent.queue_free()
	await _wait_closed()
	await _wait_basic()
	# Also prove an actual Enemy death cannot suppress its accepted final strike's mark.
	var lethal := _foe(Vector3(0.15, 0, -1.2))
	lethal.health.hp = 12
	var lethal_id := lethal.get_instance_id()
	var expected := _enemy_expected(lethal, lethal.global_position, p.global_position)
	var dead_move: Vector3 = p.global_position + Vector3(9, 0, 0)
	lethal.health.died.connect(func() -> void: lethal.global_position = dead_move)
	_clear_observations()
	await _ticks(2)
	_audio_reset()
	p._try_attack(0.0)
	for i in 35:
		if not contacts.is_empty(): break
		await _ticks(1)
	check("actual Feral dies normally; lethal accepted contact and death signal both once",
		lethal.is_dead() and deaths == [lethal_id] and legacy == [[lethal_id, 12]] and contacts.size() == 1
		and contacts[0][0].distance_to(expected) < EPS and _mark_at(contacts[0][6], expected)
		and marks.dagger_shown == n0 + 2 and cf.paw_sparks == spark0 + 2)
	check("original real death number, one kill hit-stop and original sounds remain exactly",
		enemy_numbers == [[lethal_id, 12]] and stopped_minor.size() == 1 + (1 if Balance.HIT_STOP_ENEMY_HIT_MS > 0.0 else 0)
		and _audio_attempts() == 3 and AudioManager.instances("enemy_death") == 1)

func _ritual_fan() -> void:
	await _start()
	# Deliberately reverse scene insertion / distance from existing stable serial order.
	var later := _foe(Vector3(-0.2, 0, -2.5), 70)
	var first := _foe(Vector3(0.7, 0, -4.0), 20)
	var refused := _foe(Vector3(0, 0, -3.0), 2)
	refused.health.grant_invulnerability(1e9)
	var want := _enemy_expected(first, first.global_position, p.global_position)
	var later_want := _enemy_expected(later, later.global_position, p.global_position)
	var moved: Vector3 = p.global_position + Vector3(7, 0, 0)
	first.health.damaged.connect(func(_n: int, _hp: int, _s: Node) -> void: first.global_position = moved)
	var first_id := first.get_instance_id()
	var later_id := later.get_instance_id()
	var marks0: int = marks.ritual_shown
	var sparks0: int = cf.paw_sparks
	var particles0: int = fx.started
	_audio_reset()
	check("spell accepts without emitting an impact yet", p.try_ritual_cast(Vector3.FORWARD) and casts.is_empty()
		and marks.ritual_shown == marks0 and first.health.hp == 100)
	await _released()
	check("two real accepted targets still take 16 each with stable serial order, first refused target untouched",
		first.health.hp == 84 and later.health.hp == 84 and refused.health.hp == 100
		and p.ritual_cast.last_hit_count == 2 and enemy_numbers == [[first_id, 16], [later_id, 16]])
	check("one teal mark per accepted cast uses first accepted SERIAL contact (not first inserted or nearest)",
		casts.size() == 1 and casts[0][0].distance_to(want) < EPS and casts[0][0].distance_to(later_want) > 0.5
		and casts[0][2] == RunState.run_number and _mark_at(casts[0][3], want)
		and first.global_position.distance_to(moved) < EPS and marks.ritual_shown == marks0 + 1)
	check("multi-target cast adds no duplicate particle/dagger, sound, numbers or hit-stop",
		contacts.is_empty() and legacy.is_empty() and marks.dagger_shown == 0 and cf.paw_sparks == sparks0
		and fx.started == particles0 and stopped.is_empty() and other_numbers.is_empty()
		and stopped_minor.size() == (2 if Balance.HIT_STOP_ENEMY_HIT_MS > 0.0 else 0)
		and _audio_attempts() == 3 and AudioManager.instances("ritual_cast") == 1
		and AudioManager.instances("enemy_hit") == 1)
	for n in [first, later, refused]: n.queue_free()
	await _wait_cast()
	_clear_observations()
	_audio_reset()
	check("spell still accepts into empty space", p.try_ritual_cast(Vector3.FORWARD))
	await _released()
	check("empty cast releases its normal audio but no impact", casts.is_empty() and marks.ritual_shown == marks0 + 1
		and p.ritual_cast.last_hit_count == 0 and _audio_attempts() == 1)
	await _wait_cast()
	var block := _foe(Vector3(0, 0, -2.8))
	block.health.grant_invulnerability(1e9)
	_audio_reset()
	check("spell accepts at an invulnerable target", p.try_ritual_cast(Vector3.FORWARD))
	await _released()
	check("every target refused: no teal mark or fake numbers/particles", block.health.hp == 100 and casts.is_empty()
		and marks.ritual_shown == marks0 + 1 and p.ritual_cast.last_hit_count == 0
		and enemy_numbers.is_empty() and _audio_attempts() == 1 and fx.started == particles0)
	await _wait_cast()
	block.health._invuln_left = 0.0
	_audio_reset()
	check("valid pending cast before control lock", p.try_ritual_cast(Vector3.FORWARD))
	p.control_enabled = false
	await _ticks(30)
	check("negated cast has no contact, damage or release audio", not p.ritual_cast.pending and block.health.hp == 100
		and casts.is_empty() and marks.ritual_shown == marks0 + 1 and _audio_attempts() == 0)

func _boss_contact() -> void:
	await _start()
	# This baseline measures the Great One specifically, not the seeded normal boss pool.
	main.flow.boss_roster_trial = true
	main.flow.boss_trial_override = &"great_one"
	main.flow.debug_force_summon()
	for i in 480:
		if main.flow.state_name() == "BOSS_FIGHT": break
		await _ticks(1)
	var boss: Node3D = main.flow.boss
	if boss == null:
		check("real boss fight reached", false)
		return
	check("real Great One reached BOSS_FIGHT", main.flow.state_name() == "BOSS_FIGHT" and boss._fight_active and boss.boss_id() == &"great_one")
	boss.set_physics_process(false)
	p.global_position = boss.global_position + Vector3(0, 0, Balance.boss_body_radius() + 1.0)
	await _ticks(2)
	_clear_observations()
	_audio_reset()
	var h: Health = boss.health
	var hp0 := h.hp
	var at := _expected(boss.global_position, p.global_position, Balance.boss_body_radius(), 1.20)
	p._try_attack(0.0)
	for i in 35:
		if not contacts.is_empty(): break
		await _ticks(1)
	check("real boss dagger contact is lower near-facing flank, not body centre, with original 12 damage",
		hp0 - h.hp == 12 and contacts.size() == 1 and contacts[0][0].distance_to(at) < EPS
		and _mark_at(contacts[0][6], at) and _spark_at(at) and marks.dagger_shown == 1)
	check("boss dagger still has exactly one normal boss damage number/hit-stop and original two sounds",
		other_numbers == [12] and stopped.size() == 1 and stopped_minor.is_empty() and _audio_attempts() == 2)
	await _wait_closed()
	await _wait_basic()
	p.global_position = boss.global_position + Vector3(0, 0, Balance.boss_body_radius() + 4.3)
	h.hp = 16
	await _ticks(2)
	_clear_observations()
	_audio_reset()
	var marks0: int = marks.ritual_shown
	at = _expected(boss.global_position, p.global_position, Balance.boss_body_radius(), 1.20)
	check("spell accepts actual boss body intersection from farther than its centre range", p.try_ritual_cast(Vector3.FORWARD))
	await _released()
	check("lethal real boss hit changes to VICTORY and locks control synchronously, yet preserves accepted contact",
		h.hp == 0 and main.flow.state_name() == "VICTORY" and not p.control_enabled and p.ritual_cast.last_hit_count == 1
		and casts.size() == 1 and casts[0][0].distance_to(at) < EPS and _mark_at(casts[0][3], at)
		and marks.ritual_shown == marks0 + 1)
	# Existing GreatOne.on_defeated and Events.boss_defeated both request boss_defeat;
	# the pre-existing single-voice cap admits one and refuses the other. The contact
	# mark must not add ANY new sound, number or hit-stop beyond that legacy contract.
	check("lethal boss spell has one number/hit-stop and exactly the original four audible sounds, one capped duplicate attempt",
		other_numbers == [16] and stopped.size() == 1 and stopped_minor.is_empty()
		and AudioManager.instances("ritual_cast") == 1 and AudioManager.instances("boss_hit") == 1
		and AudioManager.instances("boss_defeat") == 1 and AudioManager.instances("victory") == 1
		and AudioManager.admitted == 4 and AudioManager.dropped == 1,
		"numbers %s stops %s audio %s admitted/dropped %d/%d" % [other_numbers, stopped, AudioManager.playing_events(), AudioManager.admitted, AudioManager.dropped])

func _run_reset() -> void:
	await _start()
	var e := _foe(Vector3(0, 0, -1.2))
	var old_run: int = RunState.run_number
	var n0: int = marks.dagger_shown
	var sparks0: int = cf.paw_sparks
	var began := [false]
	e.health.damaged.connect(func(_amount: int, _hp: int, _s: Node) -> void:
		if not began[0]:
			began[0] = true
			RunState.begin_run(RunState.Mode.RUN, 1063)
			p.auto_attack = false)
	await _ticks(2)
	p._try_attack(0.0)
	for i in 40:
		if not began[0]: await _ticks(1)
		else: break
	check("real accepted damage survives reset callback and legacy hit_landed, not stale contact",
		RunState.run_number != old_run and e.health.hp == 88 and legacy.size() == 1 and contacts.is_empty()
		and marks.dagger_shown == n0 and cf.paw_sparks == sparks0)
	# A stale value-only event must not resurrect effects in the new run.
	p.attack_area.hit_contact_landed.emit(Vector3.ZERO, Vector3.FORWARD, 12, old_run)
	Events.ritual_contact_landed.emit(Vector3.ZERO, Vector3.FORWARD, old_run)
	check("both listeners reject a stale previous-run contact value",
		marks.dagger_shown == n0 and marks.ritual_shown == 0 and cf.paw_sparks == sparks0 and marks.marks_showing() == 0)
	await _start()
	var a := _foe(Vector3(0.0, 0, -3.0), 1)
	var b := _foe(Vector3(0.4, 0, -3.4), 2)
	old_run = RunState.run_number
	began = [false]
	a.health.damaged.connect(func(_amount: int, _hp: int, _s: Node) -> void:
		if not began[0]:
			began[0] = true
			RunState.begin_run(RunState.Mode.RUN, 1064)
			p.auto_attack = false)
	await _ticks(2)
	check("ritual accepts before a real Health run-reset callback", p.try_ritual_cast(Vector3.FORWARD))
	await _released()
	check("run reset in first accepted Health callback prevents stale teal mark and remaining old fan damage",
		RunState.run_number != old_run and a.health.hp == 84 and b.health.hp == 100 and marks.ritual_shown == 0
		and marks.marks_showing() == 0 and casts.is_empty())

func _resources() -> Array:
	var out := []
	for slots in [marks._dagger, marks._ritual]:
		for s in slots:
			var m: MeshInstance3D = s["node"]
			out.append([m.get_instance_id(), m.mesh.get_instance_id(), m.material_override.get_instance_id()])
	return out

func _colour_means(mesh: Mesh) -> Color:
	var colors: PackedColorArray = mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	var r := Color(0, 0, 0, 0)
	for c in colors: r += c
	return r / float(maxi(1, colors.size()))

func _pool() -> void:
	await _start()
	var ids := _resources()
	var dagger_mesh: Mesh = marks._dagger[0]["node"].mesh
	var ritual_mesh: Mesh = marks._ritual[0]["node"].mesh
	var mats := {}
	var meshes := {}
	var all_ok := true
	for slots in [marks._dagger, marks._ritual]:
		for s in slots:
			var m: MeshInstance3D = s["node"]
			var ink := m.material_override as StandardMaterial3D
			all_ok = all_ok and m.top_level and not m.visible and m.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			all_ok = all_ok and ink.billboard_mode == BaseMaterial3D.BILLBOARD_ENABLED and ink.vertex_color_use_as_albedo
			all_ok = all_ok and not ink.no_depth_test and ink.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED
			mats[ink.get_instance_id()] = true
			meshes[m.mesh.get_instance_id()] = true
	var warm := _colour_means(dagger_mesh)
	var cold := _colour_means(ritual_mesh)
	check("pool contains exactly six dagger + two ritual world-locked marks, two shared meshes and one depth-tested ink",
		marks.get_child_count() == 8 and marks._dagger.size() == 6 and marks._ritual.size() == 2
		and mats.size() == 1 and meshes.size() == 2 and all_ok and dagger_mesh != ritual_mesh)
	check("two different colored silhouettes: actual warm dagger vs icy teal ritual geometry",
		warm.r > warm.b + 0.1 and cold.g > cold.r + 0.07 and cold.b > cold.r + 0.05, "warm %s cold %s" % [warm, cold])
	_clear_observations()
	_audio_reset()
	var spark0: int = fx.started
	var n0: int = marks.dagger_shown
	var r0: int = marks.ritual_shown
	var dropped0: int = marks.dropped
	var admitted_d := 0
	var admitted_r := 0
	for i in 10:
		if marks.show_dagger(Vector3(i, 0, 3), false): admitted_d += 1
	for i in 3:
		if marks.show_ritual(Vector3(i, 1, 3)): admitted_r += 1
	check("same process frame allows 3 dagger + separately reserved 1 ritual, excess drops bounded",
		admitted_d == 3 and admitted_r == 1 and marks.dagger_shown == n0 + 3 and marks.ritual_shown == r0 + 1
		and marks.dropped == dropped0 + 9 and marks.marks_showing() == 4)
	# Hold display ages only in this pool diagnostic; next-frame budget must refill
	# while existing nodes stay live (no dependence on animation time for admission).
	marks.set_process(false)
	await _frames(2)
	for i in 3: marks.show_dagger(Vector3(i + 10, 0, 3), i == 0)
	marks.show_ritual(Vector3(10, 1, 3))
	marks.set_process(false)
	check("next process frame fills all 8 retained slots; no starvation across categories",
		marks.marks_showing() == 8 and marks.dagger_shown == n0 + 6 and marks.ritual_shown == r0 + 2 and ids == _resources())
	var oldest: int = 1000000000
	var old_node: MeshInstance3D
	for s in marks._dagger:
		if int(s["serial"]) < oldest:
			oldest = s["serial"]
			old_node = s["node"]
	await _frames(2)
	marks.show_dagger(Vector3(99, 0, 3), true)
	marks.show_ritual(Vector3(99, 1, 3))
	marks.set_process(false)
	check("full pools replace oldest within kind; resources and node count stay immutable",
		old_node.global_position.distance_to(Vector3(99, 0, 3)) < EPS and marks.marks_showing() == 8
		and marks.get_child_count() == 8 and ids == _resources())
	check("invalid contact position admits no slot", not marks.show_ritual(Vector3.INF))
	check("pool diagnostics themselves cannot emit any gameplay, sound, particles or numbers",
		legacy.is_empty() and contacts.is_empty() and casts.is_empty() and _audio_attempts() == 0
		and enemy_numbers.is_empty() and stopped.is_empty() and stopped_minor.is_empty() and other_numbers.is_empty() and fx.started == spark0)
	marks.clear()
	await _frames(2)
	var at := Vector3(4, 1, 2)
	marks.show_dagger(at, false)
	marks.show_ritual(at + Vector3.RIGHT)
	var ds := _latest(marks._dagger)
	var rs := _latest(marks._ritual)
	var dm: MeshInstance3D = ds["node"]
	var rm: MeshInstance3D = rs["node"]
	var age: float = ds["age"]
	Pause.request(&"impact_feedback_test")
	var pos0 := marks.position
	marks.position += Vector3(8, 2, 3)
	await _ticks(18)
	check("real pause freezes both mark ages and both top-level world positions even if parent moves",
		absf(float(ds["age"]) - age) < EPS and is_zero_approx(float(rs["age"]))
		and dm.visible and rm.visible and dm.global_position.distance_to(at) < EPS and rm.global_position.distance_to(at + Vector3.RIGHT) < EPS)
	marks.position = pos0
	Pause.release(&"impact_feedback_test")
	# Compare the real scaled display delta with a pausable game clock; no reliance
	# on wall time or frame count for the mark's lifetime.
	var clock := GameClock.new()
	main.add_child(clock)
	HitStop.request(500.0)
	await _frames(1)
	var age0: float = ds["age"]
	var time0 := clock.elapsed
	await _ticks(6)
	await _frames(1)
	var advance: float = float(ds["age"]) - age0
	var elapsed := clock.elapsed - time0
	check("hit-stop advances mark by scaled game time only", dm.visible and rm.visible and Engine.time_scale < 1.0
		and advance > 0.0 and advance < 0.07 and absf(advance - elapsed) < EPS,
		"age %.4f, scaled clock %.4f" % [advance, elapsed])
	HitStop.reset()
	clock.queue_free()
	marks.clear()
	await _frames(2)
	marks.show_dagger(at, false)
	marks.show_ritual(at + Vector3.RIGHT)
	# Exact deterministic age boundary, without the OS scheduler between two steps.
	marks.set_process(false)
	marks._process(0.159)
	check("both ink marks still present just before dagger's .16s game-time expiry", marks.marks_showing() == 2)
	marks._process(0.002)
	check("dagger disappears at .16s but teal mark survives", marks.marks_showing() == 1
		and not (_latest(marks._dagger)["node"] as MeshInstance3D).visible
		and (_latest(marks._ritual)["node"] as MeshInstance3D).visible)
	marks._process(0.018)
	check("teal survives just before .18s", marks.marks_showing() == 1)
	marks._process(0.002)
	check("teal disappears at .18s; pool idle with all resources retained", marks.marks_showing() == 0
		and not marks.is_processing() and ids == _resources())
	await _frames(2)
	marks.show_dagger(at, false)
	marks.show_ritual(at + Vector3.RIGHT)
	RunState.begin_run(RunState.Mode.RUN, 1065)
	p.auto_attack = false
	check("RunState reset clears both live categories synchronously, retaining allocated pool",
		marks.marks_showing() == 0 and not marks.is_processing() and ids == _resources())
