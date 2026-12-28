extends Node3D
## The Shadow Creature against the brief, with the real enemy, player, Health and physics:
## its numbers, the chase, the way round a tree, the wind-up and the single blow, the
## player's i-frames, being hit by the player's existing swing, dying once with one reward,
## and the collision layers (no shoving, no friendly fire, PawSwipe untouched). Then the
## shipped scene: no enemies of their own in RUN or SLICE, gone before the summon, held
## still by DEFEAT.

const PLAYER := preload("res://scenes/entities/player.tscn")
const ENEMY := preload("res://scenes/entities/enemy.tscn")
const CAT := preload("res://scenes/entities/cat.tscn")
const BOSS := preload("res://scenes/entities/great_one.tscn")
const MAIN := preload("res://scenes/world/ritual_clearing.tscn")

var checks: int = 0
var failures: int = 0
var _world: Node3D
var _player: CharacterBody3D
var _shadow: EnemyDefinition

func check(name: String, condition: bool, detail: String = "") -> void:
	checks += 1
	if not condition:
		failures += 1
	print("  [%s] %s%s" % ["PASS" if condition else "FAIL", name, ("   " + detail) if detail != "" else ""])

func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame

func _ready() -> void:
	print("=== SHADOW CREATURE ===")
	RunState.requested_mode = RunState.Mode.RUN
	_shadow = EnemyRegistry.get_enemy(EnemyRegistry.SHADOW_CREATURE)
	_numbers()
	await _chase()
	await _round_a_tree()
	await _windup_and_blow()
	await _iframes()
	await _hurt_by_the_player()
	await _death()
	await _layers()
	await _paw_swipe()
	await _in_the_level()
	print("\n=================================")
	print("checks: %d    failures: %d" % [checks, failures])
	print("RESULT: %s" % ("ALL PASS" if failures == 0 else "FAILURES PRESENT"))
	print("=================================")
	TestExit.quit(get_tree(), 0 if failures == 0 else 1)

func _fresh(seed: int = 9) -> void:
	if _world != null:
		_world.queue_free()
		await get_tree().process_frame
	World.use_layout(WorldLayout.new())
	RunState.begin_run(RunState.Mode.RUN, seed)
	_world = Node3D.new()
	add_child(_world)
	var floor_body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(200, 1, 200)
	shape.shape = box
	floor_body.add_child(shape)
	_world.add_child(floor_body)
	floor_body.position = Vector3(0, -0.5, 0)
	_player = PLAYER.instantiate()
	_world.add_child(_player)
	_player.control_enabled = false
	_player.global_position = Vector3.ZERO
	await _frames(2)

func _enemy(at: Vector3) -> Enemy:
	var e: Enemy = ENEMY.instantiate()
	e.definition = _shadow
	_world.add_child(e)
	e.global_position = at
	return e

## The player cannot be hurt (so it is not knocked about) for the parts about movement.
func _untouchable() -> void:
	_player.get_node("Health").grant_invulnerability(1e9)

# --- numbers ------------------------------------------------------------------------------

func _numbers() -> void:
	var s := _shadow
	check("its numbers are the 2D Shadow Creature's (EnemyTypes.ts), in metres",
		s.max_hp == 30 and s.damage == 1 and is_equal_approx(s.chase_speed(), 3.5) and is_equal_approx(s.attack_range(), 1.04)
		and s.attack_windup_ms == 320.0 and s.attack_cooldown_ms == 1100.0 and is_equal_approx(s.detection_radius(), 7.6)
		and is_equal_approx(s.body_radius(), 0.44) and s.xp_value == 1 and is_equal_approx(s.knockback_resistance, 0.2),
		"30 HP, 3.5 m/s, reach 1.04 m, wind-up 320 ms, cooldown 1100 ms, sight 7.6 m, xp 1")
	check("and it wants the player and nothing else", s.weight_of(EnemyDefinition.Target.PLAYER) > 0.0
		and s.weight_of(EnemyDefinition.Target.CARRIED_CAT) == 0.0 and s.weight_of(EnemyDefinition.Target.LOOSE_CAT) == 0.0)

# --- chase ----------------------------------------------------------------------------------

func _chase() -> void:
	await _fresh()
	_untouchable()
	var e := _enemy(Vector3(6, 0, 0))
	var states := {}
	var peak := 0.0
	var reached := -1.0
	var t := 0.0
	while t < 4.0 and reached < 0.0:
		await get_tree().physics_frame
		t += 1.0 / 60.0
		states[e.state_name()] = true
		peak = maxf(peak, Vector2(e.velocity.x, e.velocity.z).length())
		if e.state == Enemy.State.WINDUP:
			reached = t
	# rise 0.38 s + notice 0.32 s + (6 - 1.04) / 3.5 m/s = 2.1 s
	check("it rises, notices, chases at 3.5 m/s and closes to striking range",
		states.has("SPAWNING") and states.has("NOTICE") and states.has("CHASE") and absf(peak - 3.5) < 0.15
		and reached > 1.8 and reached < 2.6, "peak %.2f m/s, winding up after %.2f s" % [peak, reached])

func _round_a_tree() -> void:
	await _fresh()
	_untouchable()
	var post := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.6
	cyl.height = 3.0
	cs.shape = cyl
	post.add_child(cs)
	_world.add_child(post)
	post.global_position = Vector3(4.0, 1.5, 0.0)
	World.add_obstacle(Vector3(4.0, 0, 0), 0.6)
	var e := _enemy(Vector3(8, 0, 0.05))
	var closest := INF
	var reached := false
	var t := 0.0
	while t < 6.0 and not reached:
		await get_tree().physics_frame
		t += 1.0 / 60.0
		closest = minf(closest, Vector2(e.global_position.x - 4.0, e.global_position.z).length())
		reached = e.state == Enemy.State.WINDUP
	check("a tree between them: it goes round and still arrives", reached and closest >= 0.6 + 0.44 - 0.08,
		"closest %.2f m to the trunk's centre (trunk + body = 1.04), arrived after %.1f s" % [closest, t])

# --- the strike --------------------------------------------------------------------------------

func _windup_and_blow() -> void:
	await _fresh()
	var hp: Health = _player.get_node("Health")
	hp.invulnerable_ms = 0.0
	var e := _enemy(Vector3(0.9, 0, 0))
	var hits := []
	var results := []
	var seen_strikes := 0
	var on_hit := func(amount: int, _r: int, source: Node) -> void: hits.append([Time.get_ticks_msec(), source])
	hp.damaged.connect(on_hit)
	var windup_at := -1
	var blow_at := -1
	var ring := 0.0
	var view: EnemyView = e.get_node("ModelRoot/View")
	var t := 0.0
	while t < 6.0:
		await get_tree().physics_frame
		t += 1.0 / 60.0
		if e.state == Enemy.State.WINDUP and windup_at < 0:
			windup_at = Time.get_ticks_msec()
		if e.state == Enemy.State.WINDUP:
			ring = maxf(ring, view.telegraph_radius())
		if hits.size() == 1 and blow_at < 0:
			blow_at = hits[0][0]
		if e.strike_count() > seen_strikes:
			seen_strikes = e.strike_count()
			results.append(e.last_strike)
		# Keep the player standing where it is, so every strike is in reach.
		_player.global_position = Vector3.ZERO
		_player.velocity = Vector3.ZERO
	hp.damaged.disconnect(on_hit)
	var windup_ms := blow_at - windup_at
	check("a readable wind-up: 320 ms from the first frame of it to the blow, the ground ring opening to its reach",
		absf(windup_ms - 320.0) <= 34.0 and ring > 1.0, "%d ms, ring %.2f m" % [windup_ms, ring])
	check("one blow per strike: every strike in reach hurt exactly once", e.strike_count() >= 3 and hits.size() == e.strike_count()
		and hits.all(func(h: Array) -> bool: return h[1] == e), "%d strikes, %d hits in 6 s %s" % [e.strike_count(), hits.size(), results])
	var gaps_ok := true
	for i in range(1, hits.size()):
		# The cooldown starts at the blow and the next wind-up only after it: >= 1100 + 320.
		gaps_ok = gaps_ok and hits[i][0] - hits[i - 1][0] >= 1100 + 320 - 40
	check("and it waits out its cooldown between strikes (2D attackCooldownMs)", gaps_ok)

	# Stepping out of the strike's arc during the wind-up dodges it.
	await _fresh()
	hp = _player.get_node("Health")
	hp.invulnerable_ms = 0.0
	var e2 := _enemy(Vector3(0.95, 0, 0))
	var dodged := false
	var hurt := false
	var t2 := 0.0
	while t2 < 3.0 and not dodged:
		await get_tree().physics_frame
		t2 += 1.0 / 60.0
		if e2.state == Enemy.State.WINDUP and e2.windup_progress() > 0.5:
			_player.global_position = Vector3(0.95, 0, 1.5)   # sidestep past its shoulder
		if e2.strike_count() == 1:
			dodged = true
			hurt = hp.hp < hp.max_hp
	check("stepping aside during the wind-up dodges the blow", dodged and not hurt)

func _iframes() -> void:
	await _fresh()
	var hp: Health = _player.get_node("Health")
	var times := []
	var on_hit := func(_a: int, _r: int, _s: Node) -> void: times.append(Time.get_ticks_msec())
	hp.damaged.connect(on_hit)
	for i in 4:
		_enemy(Vector3(cos(i * 1.57) * 0.95, 0, sin(i * 1.57) * 0.95))
	var t := 0.0
	while t < 5.0:
		await get_tree().physics_frame
		t += 1.0 / 60.0
		_player.global_position = Vector3.ZERO
		_player.velocity = Vector3.ZERO
	hp.damaged.disconnect(on_hit)
	var ok := times.size() >= 2
	for i in range(1, times.size()):
		ok = ok and times[i] - times[i - 1] >= Balance.PLAYER_IFRAMES_MS - 20
	check("four at once still hurt no faster than the player's 750 ms of i-frames", ok, "%d hits in 5 s" % times.size())

# --- the player hits back ------------------------------------------------------------------------------

func _hurt_by_the_player() -> void:
	await _fresh()
	_untouchable()
	var e := _enemy(Vector3(0, 0, -1.3))
	await _frames(3)
	_player.model_root.rotation.y = 0.0      # facing -Z, at it
	var eh: Health = e.health
	_player._try_attack()
	await get_tree().create_timer(0.3).timeout
	check("the player's existing swing hurts it: 12 of its 30", eh.hp == 18, "%d / %d" % [eh.hp, eh.max_hp])
	check("and shoves it back (2D knockback, resisted 20 %)", e.global_position.z < -1.5, "now %.2f m away" % -e.global_position.z)

func _death() -> void:
	await _fresh()
	_untouchable()
	var e := _enemy(Vector3(0, 0, -1.2))
	var rewards := []
	var on_death := func(en: Node3D, xp: int) -> void: rewards.append([en, xp])
	Events.enemy_died.connect(on_death)
	await _frames(3)
	_player.model_root.rotation.y = 0.0
	# Time-scaled hit-stop and the physics-clock cooldown need not expire on
	# a half-second SceneTree timer. Issue three genuine accepted swings,
	# without forcing the cooldown or asserting on an actor after its fade.
	var accepted: Array = []
	_player.attack_started.connect(func(_yaw: float, _target: Node3D) -> void: accepted.append(true))
	for i in 3:
		for tick in 90:
			if _player._attack_cooldown <= 0.0: break
			await get_tree().physics_frame
		if not is_instance_valid(e) or e.is_dead(): break
		e.global_position = Vector3(0, 0, -1.2)
		_player._try_attack()
		for tick in 24:
			await get_tree().physics_frame
			if not rewards.is_empty() or (not _player.is_swinging() and tick>0): break
	var dead := accepted.size()==3 and is_instance_valid(e) and e.is_dead()
	var again := is_instance_valid(e) and e.health.apply_damage(30, _player)
	await get_tree().create_timer(0.6).timeout
	Events.enemy_died.disconnect(on_death)
	check("three swings and it is dead", dead)
	check("the death is announced once, worth 1 xp, whatever lands after it", rewards.size() == 1 and rewards[0][1] == 1 and not again,
		"%d announcements" % rewards.size())
	check("and it leaves the world after its fade", not is_instance_valid(e))

	# Killed mid-wind-up: the blow never comes.
	await _fresh()
	var hp: Health = _player.get_node("Health")
	var e2 := _enemy(Vector3(0.9, 0, 0))
	while e2.state != Enemy.State.WINDUP:
		await get_tree().physics_frame
		_player.global_position = Vector3.ZERO
	var strikes := e2.strike_count()
	e2.health.apply_damage(30, _player)
	await get_tree().create_timer(0.6).timeout
	check("killed in its wind-up, it never strikes", hp.hp == hp.max_hp and (not is_instance_valid(e2) or e2.strike_count() == strikes))

# --- bodies -------------------------------------------------------------------------------------------

func _layers() -> void:
	await _fresh()
	_untouchable()
	var e := _enemy(Vector3(3, 0, 0))
	var paw: Area3D = BOSS.instantiate().get_node("PawAttackArea")
	var attack: Area3D = _player.get_node("AttackArea")
	check("its body is on the enemy layer (7) and meets the world only",
		e.collision_layer == 1 << 6 and e.collision_mask == 1, "layer %d mask %d" % [e.collision_layer, e.collision_mask])
	check("the player's swing reaches the boss and enemies; the boss's paw still only the player",
		attack.collision_mask == (1 << 3) | (1 << 6) and paw.collision_mask == 1 << 1)
	paw.get_parent().free()

	# A pack converging on a still player: nobody is pushed by a body, and no enemy collides
	# with another; they keep apart by steering.
	var pack: Array[Enemy] = []
	for i in 10:
		pack.append(_enemy(Vector3(cos(i * 0.63) * 5.0, 0, sin(i * 0.63) * 5.0)))
	var twin := _enemy(Vector3(5, 0, 0))   # on top of the first
	pack.append(twin)
	var cat: CharacterBody3D = CAT.instantiate()
	cat.personality_id = CatPersonality.LAZY
	_world.add_child(cat)
	cat.global_position = Vector3(1.5, 0, 0)
	var enemy_contacts := 0
	var p0 := _player.global_position
	var t := 0.0
	while t < 3.0:
		await get_tree().physics_frame
		t += 1.0 / 60.0
		for en in pack:
			for k in en.get_slide_collision_count():
				if en.get_slide_collision(k).get_collider() is Enemy or en.get_slide_collision(k).get_collider() == _player:
					enemy_contacts += 1
	var min_gap := INF
	for i in pack.size():
		for j in range(i + 1, pack.size()):
			min_gap = minf(min_gap, Vector2(pack[i].global_position.x - pack[j].global_position.x, pack[i].global_position.z - pack[j].global_position.z).length())
	check("eleven converging on the player: it is not shoved an inch", _player.global_position.distance_to(p0) < 0.001)
	check("they never touch each other or the player as bodies, and steer apart", enemy_contacts == 0 and min_gap > 0.6,
		"closest pair %.2f m apart" % min_gap)
	check("the cat among them is untouched: no Health to hurt, still a loose cat", cat.get_node_or_null("Health") == null and cat.is_available())

func _paw_swipe() -> void:
	await _fresh()
	var boss: Node3D = BOSS.instantiate()
	_world.add_child(boss)
	boss.global_position = Vector3(0, 0, -6)
	await _frames(2)
	if boss.has_method("set_fight_active"):
		boss.set_fight_active(false)
	var paw: AttackHitbox = boss.get_node("PawAttackArea")
	var e := _enemy(Vector3.ZERO)
	e.set_active(false)
	await _frames(2)
	var centre: Vector3 = (paw.get_node("CollisionShape3D") as Node3D).global_position
	centre.y = 0.0
	e.global_position = centre
	_player.global_position = centre + Vector3(0.3, 0, 0)
	await _frames(3)
	var php: Health = _player.get_node("Health")
	paw.open()
	await _frames(3)
	paw.close()
	check("PawSwipe hits the player standing in it and never the enemy beside it",
		e.health.hp == e.health.max_hp and php.hp < php.max_hp, "enemy %d / %d, player %d / %d" % [e.health.hp, e.health.max_hp, php.hp, php.max_hp])
	# The player's swing on the boss, unchanged.
	_player.global_position = boss.global_position + Vector3(0, 0, Balance.boss_body_radius() + 0.6)
	_player.model_root.rotation.y = 0.0
	var bh: Health = boss.get_node("Health")
	var before := bh.hp
	_player._try_attack()
	await get_tree().create_timer(0.3).timeout
	check("and the player's swing still lands on the boss for its 12", before - bh.hp == 12, "%d -> %d" % [before, bh.hp])
	boss.queue_free()

# --- in the shipped scene -----------------------------------------------------------------------------------

func _in_the_level() -> void:
	if _world != null:
		_world.queue_free()
		await get_tree().process_frame
	World.use_layout(WorldLayout.new())
	for mode in [RunState.Mode.RUN, RunState.Mode.SLICE]:
		RunState.requested_mode = mode
		var main := MAIN.instantiate()
		add_child(main)
		await get_tree().create_timer(6.0).timeout
		# Stage B: RUN's enemies come from the waves, and only from them; SLICE has none.
		var n: int = get_tree().get_nodes_in_group("enemies").size()
		if mode == RunState.Mode.SLICE:
			check("SLICE: no enemy comes at all", n == 0)
		else:
			check("RUN: enemies come only from the WaveDirector", n == main.waves.spawned, "%d alive, %d from the waves" % [n, main.waves.spawned])
		main.waves.active = false
		main.enemy_spawner.clear()
		main.queue_free()
		await get_tree().process_frame
	RunState.requested_mode = RunState.Mode.RUN
	var m := MAIN.instantiate()
	add_child(m)
	while m.flow.state_name() != "HUNT":
		await get_tree().process_frame
	m.enemy_spawner.spawn_group(_shadow, 6)
	await _frames(30)
	var spawned: int = get_tree().get_nodes_in_group("enemies").size()
	m.flow.debug_force_summon()
	await get_tree().process_frame
	check("the ritual completing takes every enemy out before the summon", spawned == 6 and get_tree().get_nodes_in_group("enemies").is_empty(),
		"%d spawned" % spawned)
	m.queue_free()
	await get_tree().process_frame
	var m2 := MAIN.instantiate()
	add_child(m2)
	while m2.flow.state_name() != "HUNT":
		await get_tree().process_frame
	var pack: Array = m2.enemy_spawner.spawn_group(_shadow, 5)
	await get_tree().create_timer(1.0).timeout
	var ph: Health = m2.player.get_node("Health")
	ph.hp = 1
	ph.apply_damage(1)
	await get_tree().process_frame
	var at := []
	for en in pack:
		at.append(en.global_position)
	var strikes := 0
	for en in pack:
		strikes += en.strike_count()
	await get_tree().create_timer(1.5).timeout
	var still := true
	var struck_after := 0
	for i in pack.size():
		still = still and pack[i].global_position.distance_to(at[i]) < 0.01
		struck_after += pack[i].strike_count()
	check("DEFEAT holds every enemy where it stands, and none strikes the body", m2.flow.state_name() == "DEFEAT" and still and struck_after == strikes)
	m2.queue_free()
	await get_tree().process_frame
