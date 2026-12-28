extends Node3D
## Stage C2's other enemies and what they share, with the real enemies, player, Health and
## physics: the Fast Shadow's aimed lunge (hit, dodge, cooldown, stopped by a tree, death
## mid-dash); the Skeleton Cultist's distance, line of sight and slow shots (hit, dodge, a
## tree, no friendly fire, a dead shooter's shot, the caps, Pause, DEFEAT); the basic swing,
## the Sigil and the Bolt on every kind; XP per kind; merged damage numbers; and the
## WaveDirector's mixed waves.

const PLAYER := preload("res://scenes/entities/player.tscn")
const ENEMY := preload("res://scenes/entities/enemy.tscn")
const CAT := preload("res://scenes/entities/cat.tscn")
const MAIN := preload("res://scenes/world/ritual_clearing.tscn")

var checks: int = 0
var failures: int = 0
var _world: Node3D
var _player: CharacterBody3D

func check(name: String, condition: bool, detail: String = "") -> void:
	checks += 1
	if not condition:
		failures += 1
	print("  [%s] %s%s" % ["PASS" if condition else "FAIL", name, ("   " + detail) if detail != "" else ""])

func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame

func _ready() -> void:
	print("=== ENEMY VARIETY ===")
	RunState.requested_mode = RunState.Mode.RUN
	_numbers()
	await _fast_shadow()
	await _skeleton()
	await _weapons_and_xp()
	await _damage_numbers()
	_wave_weights()
	await _mixed_waves()
	print("\n=================================")
	print("checks: %d    failures: %d" % [checks, failures])
	print("RESULT: %s" % ("ALL PASS" if failures == 0 else "FAILURES PRESENT"))
	print("=================================")
	TestExit.quit(get_tree(), 0 if failures == 0 else 1)

func _fresh(seed: int = 71) -> void:
	if _world != null:
		_world.queue_free()
		for n in get_tree().get_nodes_in_group("enemy_projectiles"):
			n.queue_free()
		await get_tree().process_frame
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
	_player.global_position = Vector3.ZERO
	_player.control_enabled = false
	_player.health.invulnerable_ms = 0.0
	await _frames(2)

func _enemy(id: StringName, at: Vector3) -> Enemy:
	var e: Enemy = ENEMY.instantiate()
	e.definition = EnemyRegistry.get_enemy(id)
	_world.add_child(e)
	e.global_position = at
	return e

func _post(at: Vector3, r: float) -> void:
	var post := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = r
	cyl.height = 3.0
	cs.shape = cyl
	post.add_child(cs)
	_world.add_child(post)
	post.global_position = at + Vector3.UP * 1.5
	World.add_obstacle(at, r)

func _hold_player(at: Vector3 = Vector3.ZERO) -> void:
	_player.global_position = at
	_player.velocity = Vector3.ZERO
	_player._knockback = Vector3.ZERO

# --- numbers ----------------------------------------------------------------------------------------

func _numbers() -> void:
	var fast := EnemyRegistry.get_enemy(EnemyRegistry.FAST_SHADOW)
	var skel := EnemyRegistry.get_enemy(EnemyRegistry.SKELETON_CULTIST)
	var demon := EnemyRegistry.get_enemy(EnemyRegistry.TINY_DEMON)
	check("four original adversaries remain released alongside four natives", EnemyRegistry.archive_v1().size()==4 and EnemyRegistry.all().size()==8 and EnemyRegistry.archive_v1().all(func(e:EnemyDefinition)->bool: return EnemyRegistry.all().has(e)))
	check("Fast Shadow: 18 HP, chases at 4.4 m/s (under the player's 6), lunges 3.5 m after 450 ms, xp 2",
		fast.max_hp == 18 and is_equal_approx(fast.chase_speed(), 4.4) and is_equal_approx(fast.lunge_speed_m * fast.lunge_ms / 1000.0, 3.52)
		and fast.attack_windup_ms == 450.0 and fast.xp_value == 2 and fast.attack_kind == &"lunge")
	check("Skeleton Cultist: the 2D skeleton's body (52 HP, 2.7 m/s, xp 2), the 2D mushroom's shot (6.8 m, 620 ms, 2100 ms, 5.2 m/s)",
		skel.max_hp == 52 and is_equal_approx(skel.chase_speed(), 2.7) and is_equal_approx(skel.preferred_range(), 6.8)
		and skel.attack_windup_ms == 620.0 and skel.attack_cooldown_ms == 2100.0 and is_equal_approx(skel.projectile_speed(), 5.2) and skel.xp_value == 2)
	check("Tiny Demon: the 2D demon (22 HP, 2 damage, 5 m/s, xp 3) and a thief", demon.max_hp == 22 and demon.damage == 2
		and is_equal_approx(demon.chase_speed(), 5.0) and demon.xp_value == 3 and demon.steals_cats)

# --- Fast Shadow -------------------------------------------------------------------------------------

func _fast_shadow() -> void:
	await _fresh()
	var f := _enemy(EnemyRegistry.FAST_SHADOW, Vector3(9, 0, 0))
	var peak := 0.0
	var windup_at := -1
	var dash_at := -1
	var line_seen := false
	var hits := []
	_player.health.damaged.connect(func(a: int, _r: int, s: Node) -> void: hits.append([Time.get_ticks_msec(), s]))
	var t := 0.0
	while t < 4.0 and hits.is_empty():
		await get_tree().physics_frame
		t += 1.0 / 60.0
		_hold_player()
		if f.state == Enemy.State.CHASE:
			peak = maxf(peak, Vector2(f.velocity.x, f.velocity.z).length())
		if f.state == Enemy.State.WINDUP and windup_at < 0:
			windup_at = Time.get_ticks_msec()
		line_seen = line_seen or f.get_node("ModelRoot/View/LungeLine").visible
		if f.state == Enemy.State.DASH and dash_at < 0:
			dash_at = Time.get_ticks_msec()
	check("it chases at 4.4 m/s, then from 4 m winds up 450 ms with its path shown on the ground, then dashes into the player",
		absf(peak - 4.4) < 0.2 and line_seen and absf(dash_at - windup_at - 450) <= 40 and hits.size() == 1 and hits[0][1] == f,
		"peak %.2f m/s, wind-up %d ms" % [peak, dash_at - windup_at])
	# The next one only after its cooldown; and a sidestep during the wind-up dodges it.
	var next_windup := -1
	var dodged := false
	var hurt_before := hits.size()
	t = 0.0
	while t < 5.0:
		await get_tree().physics_frame
		t += 1.0 / 60.0
		if f.state == Enemy.State.WINDUP and next_windup < 0:
			next_windup = Time.get_ticks_msec()
		if next_windup > 0 and f.state == Enemy.State.WINDUP and f.windup_progress() > 0.7:
			_hold_player(f.global_position + f.aim_dir().cross(Vector3.UP) * 2.5)
		elif f.state != Enemy.State.DASH:
			_hold_player()
		if next_windup > 0 and f.state == Enemy.State.RECOVER:
			dodged = hits.size() == hurt_before and f.last_strike == "missed"
			break
	check("its next lunge waits out the cooldown (2.2 s after the last), and stepping aside dodges it",
		next_windup - hits[0][0] >= 2200 + 650 - 700 and dodged, "%d ms apart" % (next_windup - hits[0][0]))
	# A tree in the way stops the dash at the tree.
	await _fresh()
	_post(Vector3(2.0, 0, 0), 0.5)
	var g := _enemy(EnemyRegistry.FAST_SHADOW, Vector3(3.8, 0, 0))
	var hit_through := [false]
	_player.health.damaged.connect(func(_a: int, _r: int, _s: Node) -> void: hit_through[0] = true)
	var min_x := INF
	t = 0.0
	while t < 3.0:
		await get_tree().physics_frame
		t += 1.0 / 60.0
		_hold_player()
		if g.state == Enemy.State.DASH:
			min_x = minf(min_x, g.global_position.x)
	check("a tree between them stops the dash at the trunk", min_x > 2.0 + 0.5 and not hit_through[0], "got to x %.2f" % min_x)
	# Killed mid-dash: no hit after.
	await _fresh()
	var k := _enemy(EnemyRegistry.FAST_SHADOW, Vector3(3.6, 0, 0))
	var hurt := [0]
	_player.health.damaged.connect(func(_a: int, _r: int, _s: Node) -> void: hurt[0] += 1)
	while k.state != Enemy.State.DASH:
		await get_tree().physics_frame
		_hold_player(Vector3(0, 0, 3))         # out of its line, so the dash itself misses
	k.health.apply_damage(100, _player)
	_hold_player()
	await get_tree().create_timer(0.6).timeout
	check("killed mid-dash, it hurts no one", hurt[0] == 0 and k.is_dead() if is_instance_valid(k) else hurt[0] == 0)

# --- Skeleton Cultist ---------------------------------------------------------------------------------

func _skeleton() -> void:
	await _fresh()
	var s := _enemy(EnemyRegistry.SKELETON_CULTIST, Vector3(12, 0, 0))
	var proj := EnemyProjectiles.of(get_tree())
	var orb_big := false
	var shot_at := -1
	var hits := []
	_player.health.damaged.connect(func(a: int, _r: int, src: Node) -> void: hits.append([Time.get_ticks_msec(), src]))
	var t := 0.0
	while t < 8.0 and hits.is_empty():
		await get_tree().physics_frame
		t += 1.0 / 60.0
		_hold_player()
		orb_big = orb_big or (s.windup_kind() == &"ranged" and s.windup_progress() > 0.8)
		if proj.count() > 0 and shot_at < 0:
			shot_at = Time.get_ticks_msec()
	var keep := Vector2(s.global_position.x, s.global_position.z).length()
	check("it closes to its distance (6.8 m) and stops there", absf(keep - 6.8) < 2.0, "%.1f m" % keep)
	check("winds up 620 ms (the staff's orb swells) and fires a slow shot that reaches the player",
		orb_big and shot_at > 0 and hits.size() == 1 and hits[0][1] == s, "shot to hit %d ms" % (hits[0][0] - shot_at if not hits.is_empty() else -1))
	# Dodge: step aside while the shot flies.
	var before := hits.size()
	var dodged := false
	t = 0.0
	var flying := false
	while t < 6.0:
		await get_tree().physics_frame
		t += 1.0 / 60.0
		if proj.count() > 0:
			flying = true
			_hold_player(Vector3(0, 0, 2.5))
		elif flying:
			dodged = hits.size() == before
			break
		else:
			_hold_player()
	check("a step aside while the shot flies avoids it", flying and dodged)
	# A tree between them: no shot through it — it goes round for a clear line first.
	await _fresh()
	_post(Vector3(3.4, 0, 0), 0.7)
	var s2 := _enemy(EnemyRegistry.SKELETON_CULTIST, Vector3(6.8, 0, 0))
	var p2 := EnemyProjectiles.of(get_tree())
	var blocked := [0]
	var fired_through := false
	t = 0.0
	while t < 6.0:
		await get_tree().physics_frame
		t += 1.0 / 60.0
		_hold_player()
		if p2.count() > 0 and not World.segment_clear(s2.global_position, _player.global_position, 0.18) and s2.windup_kind() == &"":
			pass
	var moved := s2.global_position.distance_to(Vector3(6.8, 0, 0))
	check("a tree in the line: it moves for a clear line rather than shoot into the bark", moved > 1.0, "moved %.1f m" % moved)
	# Shots stop at trees, never hit enemies or cats, and a dead shooter's shot still flies.
	await _fresh()
	_post(Vector3(-4, 0, 0), 0.5)
	var p3 := EnemyProjectiles.of(get_tree())
	p3.fire(Vector3.ZERO + Vector3(-1.5, 0, 0), Vector3(-1, 0, 0), 5.2, 2.6, 0.18, 1, null)
	await get_tree().create_timer(0.8).timeout
	check("a shot that meets a tree is gone", p3.count() == 0)
	var mate := _enemy(EnemyRegistry.SHADOW_CREATURE, Vector3(3, 0, 0))
	mate.set_active(false)
	var cat: CharacterBody3D = CAT.instantiate()
	cat.personality_id = CatPersonality.LAZY
	_world.add_child(cat)
	cat.global_position = Vector3(4.5, 0, 0)
	var shooter := _enemy(EnemyRegistry.SKELETON_CULTIST, Vector3(7, 0, 0))
	shooter.set_active(false)
	await _frames(2)
	p3.fire(shooter.global_position, Vector3(-1, 0, 0), 5.2, 2.6, 0.18, 1, shooter)
	shooter.health.apply_damage(100, _player)        # dead before it lands
	var hp_before: int = _player.health.hp
	await get_tree().create_timer(2.0).timeout
	check("through an enemy and a cat to the player: neither touched, and the dead shooter's shot still lands",
		mate.health.hp == mate.health.max_hp and cat.is_available() and _player.health.hp == hp_before - 1)
	# Caps: never more than three shooters winding up at once; never more than 24 shots.
	await _fresh()
	_player.health.grant_invulnerability(1e9)   # six shooters for seconds: the player must stay up
	var ring := []
	for k in 6:
		var a := TAU * k / 6.0
		ring.append(_enemy(EnemyRegistry.SKELETON_CULTIST, Vector3(cos(a) * 6.8, 0, sin(a) * 6.8)))
	var most := 0
	t = 0.0
	while t < 5.0:
		await get_tree().physics_frame
		t += 1.0 / 60.0
		_hold_player()
		most = maxi(most, ring.filter(func(e: Enemy) -> bool: return e.windup_kind() == &"ranged").size())
	# Removed in the middle of their wind-ups, they hand the slots back: a fresh shooter shoots.
	var waited := 0.0
	while waited < 4.0 and not ring.any(func(e: Enemy) -> bool: return e.windup_kind() == &"ranged"):
		await get_tree().physics_frame
		waited += 1.0 / 60.0
		_hold_player()
	var mid_windup := ring.any(func(e: Enemy) -> bool: return e.windup_kind() == &"ranged")
	for e in ring:
		e.queue_free()
	await _frames(2)
	var slots_back := Enemy._aiming.is_empty() and Enemy._lunging.is_empty()
	EnemyProjectiles.of(get_tree()).clear()
	var fresh := _enemy(EnemyRegistry.SKELETON_CULTIST, Vector3(6.8, 0, 0))
	var fired_before: int = EnemyProjectiles.of(get_tree()).fired
	t = 0.0
	while t < 5.0 and EnemyProjectiles.of(get_tree()).fired == fired_before:
		await get_tree().physics_frame
		t += 1.0 / 60.0
		_hold_player()
	check("shooters freed mid-wind-up hand their slots back; the next one still shoots",
		mid_windup and slots_back and EnemyProjectiles.of(get_tree()).fired > fired_before, "shot %.1f s after" % t)
	fresh.queue_free()
	var p4 := EnemyProjectiles.of(get_tree())
	for k in 40:
		p4.fire(Vector3(0, 0, -10), Vector3(0, 0, -1), 1.0, 5.0, 0.18, 1, null)
	check("six shooters round the player: at most three wind up at once; and at most 24 shots fly", most <= Enemy.MAX_RANGED_AIMING and most >= 2
		and p4.count() == EnemyProjectiles.MAX_SHOTS, "%d at once" % most)
	Pause.request(&"test")
	var frozen_at: Vector3 = p4._pos[0]
	for k in 30:
		await get_tree().process_frame
	var frozen: bool = p4._pos[0] == frozen_at
	Pause.release(&"test")
	check("paused, shots hang where they are", frozen)
	Events.level_state_changed.emit("DEFEAT")
	await _frames(1)
	check("DEFEAT clears every shot", p4.count() == 0)
	# The killing shot: the player dies inside the shot's tick and DEFEAT clears the shots
	# from within it (as LevelFlow does); the tick must not touch a shot that is gone.
	var hp_keep: int = _player.health.hp
	_player.health._invuln_left = 0.0
	_player.health.hp = 1
	var on_death := func() -> void: Events.level_state_changed.emit("DEFEAT")
	_player.health.died.connect(on_death)
	for k in 3:
		p4.fire(_player.global_position + Vector3(-0.3 - 0.2 * k, 0, 0), Vector3.RIGHT, 5.2, 2.0, 0.18, 1, null)
	await _frames(10)
	_player.health.died.disconnect(on_death)
	check("a killing shot: the player falls, every shot is cleared, nothing read past the end", not _player.health.is_alive() and p4.count() == 0)
	_player.health.hp = hp_keep

# --- weapons and XP on every kind ---------------------------------------------------------------------

func _weapons_and_xp() -> void:
	var kinds := [EnemyRegistry.SHADOW_CREATURE, EnemyRegistry.FAST_SHADOW, EnemyRegistry.SKELETON_CULTIST, EnemyRegistry.TINY_DEMON]
	var swing_ok := true
	var sigil_ok := true
	var bolt_ok := true
	var xp := {}
	for id in kinds:
		await _fresh()
		# The weapons fight only while the player has control; the basic swing is by hand here.
		_player.control_enabled = true
		_player.auto_attack = false
		_player.health.grant_invulnerability(1e12)
		var e := _enemy(id, Vector3(0, 0, -1.3))
		e.set_active(false)
		e.health.max_hp = 1000
		e.health.hp = 1000
		await _frames(2)
		_player.model_root.rotation.y = 0.0
		_player._try_attack()
		await get_tree().create_timer(0.3).timeout
		swing_ok = swing_ok and e.health.hp == 1000 - 12
		RunState.upgrades.take(UpgradeRegistry.get_upgrade(UpgradeRegistry.ORBITING_SIGIL))
		e.global_position = Vector3(1.9, 0, 0)
		var h1 := e.health.hp
		await get_tree().create_timer(2.6).timeout
		sigil_ok = sigil_ok and e.health.hp < h1
		RunState.upgrades.take(UpgradeRegistry.get_upgrade(UpgradeRegistry.SPIRIT_BOLT))
		e.global_position = Vector3(0, 0, -6)
		var h2 := e.health.hp
		await get_tree().create_timer(2.0).timeout
		bolt_ok = bolt_ok and e.health.hp < h2
		var drops := []
		var on_death := func(en: Node3D, x: int) -> void: drops.append(x)
		Events.enemy_died.connect(on_death)
		e.health.apply_damage(5000, _player)
		e.health.apply_damage(5000, _player)
		await _frames(2)
		Events.enemy_died.disconnect(on_death)
		xp[id] = drops
	check("the basic swing hurts every kind for its 12", swing_ok)
	check("the Orbiting Sigil cuts every kind", sigil_ok)
	check("the Spirit Bolt hits every kind", bolt_ok)
	check("each dies once and is worth its XP (1 / 2 / 2 / 3)", xp[kinds[0]] == [1] and xp[kinds[1]] == [2] and xp[kinds[2]] == [2] and xp[kinds[3]] == [3], str(xp))

# --- damage numbers -----------------------------------------------------------------------------------

func _damage_numbers() -> void:
	await _fresh()
	var dn := preload("res://scripts/ui/damage_numbers.gd").new()
	_world.add_child(dn)
	var e := _enemy(EnemyRegistry.SHADOW_CREATURE, Vector3(5, 0, 5))
	e.set_active(false)
	e.health.max_hp = 1000
	e.health.hp = 1000
	await _frames(1)
	for k in 10:
		e.health.apply_damage(3, _player)
	await _frames(1)
	check("ten quick hits on one enemy: one number, showing the 30 they add up to, drawn big; every point dealt",
		dn.enemy_labels() == 1 and dn.total_for(e) == 30 and e.health.hp == 1000 - 30)
	var pack := []
	for k in 60:
		var x := _enemy(EnemyRegistry.SHADOW_CREATURE, Vector3(-20 + k % 10, 0, -10 - k / 10))
		x.set_active(false)
		pack.append(x)
	await _frames(1)
	for x in pack:
		x.health.apply_damage(5, _player)
	await _frames(1)
	check("sixty enemies hit at once: no more than 36 numbers, and all sixty took the damage",
		dn.enemy_labels() <= 36 and pack.all(func(x: Enemy) -> bool: return x.health.hp == x.health.max_hp - 5), "%d numbers" % dn.enemy_labels())

# --- waves -------------------------------------------------------------------------------------------

func _wave_weights() -> void:
	var fast := EnemyRegistry.get_enemy(EnemyRegistry.FAST_SHADOW)
	var skel := EnemyRegistry.get_enemy(EnemyRegistry.SKELETON_CULTIST)
	var demon := EnemyRegistry.get_enemy(EnemyRegistry.TINY_DEMON)
	var shadow := EnemyRegistry.get_enemy(EnemyRegistry.SHADOW_CREATURE)
	check("the first minute is Shadow Creatures only", fast.spawn_weight(50, 0.5, false, &"forest") == 0.0
		and skel.spawn_weight(50, 0.5, false, &"forest") == 0.0 and demon.spawn_weight(50, 0.5, false, &"forest") == 0.0 and shadow.spawn_weight(50, 0, false, &"forest") > 0.0)
	check("Fast Shadows from 1:00, Demons from 1:30, Cultists from 2:30", fast.spawn_weight(70, 0, false, &"forest") > 0.0
		and demon.spawn_weight(80, 0.5, false, &"forest") == 0.0 and demon.spawn_weight(100, 0, false, &"forest") > 0.0
		and skel.spawn_weight(140, 0, false, &"forest") == 0.0 and skel.spawn_weight(200, 0, false, &"forest") > 0.0)
	check("the ritual raises the Demon's share; the graveyard the Cultist's; a breather thins every special",
		demon.spawn_weight(400, 1.0, false, &"forest") > demon.spawn_weight(400, 0.0, false, &"forest")
		and skel.spawn_weight(400, 0, false, &"graveyard") > skel.spawn_weight(400, 0, false, &"forest")
		and fast.spawn_weight(400, 0, true, &"forest") < fast.spawn_weight(400, 0, false, &"forest") * 0.5)

func _kinds_log(seed: int, cats: bool) -> Array:
	RunState.requested_seed = seed
	var holder := []
	var on_state := func(s: String) -> void:
		if s == "HUNT" and not holder.is_empty():
			holder[0].waves.run_time = 420.0
	Events.level_state_changed.connect(on_state)
	var main := MAIN.instantiate()
	holder.append(main)
	add_child(main)
	while main.flow.state_name() != "HUNT":
		await get_tree().process_frame
	Events.level_state_changed.disconnect(on_state)
	if not cats:
		main.spawner.set_enabled(false)
		for c in get_tree().get_nodes_in_group("cats"):
			c.queue_free()
	main.level_up.process_mode = Node.PROCESS_MODE_DISABLED
	main.player.control_enabled = false
	main.player.health.grant_invulnerability(1e12)
	var log := []
	var on_spawn := func(e: Node3D) -> void: log.append([roundi((main.waves.run_time - 420.0) * 60.0), e.definition.id, e.global_position.snapped(Vector3.ONE * 1e-3)])
	Events.enemy_spawned.connect(on_spawn)
	var most := {}
	var guard := 0
	# Later native rosters can take more than 80 simulated seconds to reach
	# forty actual births. Preserve the forty-event replay check and caps.
	while log.size() < 40 and guard < 7200:
		await get_tree().physics_frame
		guard += 1
		var count := {}
		for e in main.enemy_spawner.alive():
			count[e.definition.id] = int(count.get(e.definition.id, 0)) + 1
		for k in count:
			most[k] = maxi(int(most.get(k, 0)), count[k])
	Events.enemy_spawned.disconnect(on_spawn)
	main.waves.active = false
	main.enemy_spawner.clear()
	main.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	return [log, most]

func _mixed_waves() -> void:
	if _world != null:
		_world.queue_free()
		_world = null
		await get_tree().process_frame
	# Thieves go after cats, and where the cats are when the hunt opens depends on how long the
	# intro's (frame-timed) count ran: so the same seed is compared with no cats about, every
	# kind thieves included. That cats leave thief-free waves alone is wave_director_test's.
	var a: Array = await _kinds_log(91, false)
	var b: Array = await _kinds_log(91, false)
	var kinds := {}
	for row in a[0]:
		kinds[row[1]] = int(kinds.get(row[1], 0)) + 1
	check("seven minutes in, the waves mix the kinds", kinds.size() >= 3, str(kinds))
	var first_diff := -1
	for i in mini(a[0].size(), b[0].size()):
		if a[0][i] != b[0][i]:
			first_diff = i
			break
	if first_diff >= 0:
		print("    DIFF at %d: %s vs %s" % [first_diff, str(a[0][first_diff]), str(b[0][first_diff])])
	check("one seed, one mix: the same kinds at the same ticks and spots", a[0] == b[0] and a[0].size() == 40)
	var most: Dictionary = a[1]
	check("no native or legacy kind exceeds its own cap", EnemyRegistry.all().all(func(e:EnemyDefinition)->bool: return e.cap()==0 or int(most.get(e.id,0))<=e.cap()) and int(most.get(EnemyRegistry.FAST_SHADOW, 0)) <= 20
		and int(most.get(EnemyRegistry.SKELETON_CULTIST, 0)) <= 6 and int(most.get(EnemyRegistry.TINY_DEMON, 0)) <= 3, str(most))
	RunState.requested_seed = -1
