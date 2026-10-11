extends Node3D
## The Tiny Demon and cat theft, with the real demon, cats, player, Health and physics: it
## finds a loose cat and claims it (one demon per cat), shows the grab, takes the cat (a
## single holder; the player cannot catch it, the pit never scores it), runs off with it;
## killing it or hitting it hard enough frees the cat (winded, on free ground, catchable),
## a hit breaks the grab; Golden is never taken, nor a cat by the pit or in flight; at most
## two cats are held at once; it knocks the player's cat loose (no damage, then a grace);
## and every way a demon leaves — despawn, being moved, DEFEAT, the ritual, a new run —
## lets its cat go.

const PLAYER := preload("res://scenes/entities/player.tscn")
const ENEMY := preload("res://scenes/entities/enemy.tscn")
const CAT := preload("res://scenes/entities/cat.tscn")
const MAIN := preload("res://scenes/world/ritual_clearing.tscn")

var checks: int = 0
var failures: int = 0
var _world: Node3D
var _player: CharacterBody3D
var _demon_def: EnemyDefinition

func check(name: String, condition: bool, detail: String = "") -> void:
	checks += 1
	if not condition:
		failures += 1
	print("  [%s] %s%s" % ["PASS" if condition else "FAIL", name, ("   " + detail) if detail != "" else ""])

func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame

func _ready() -> void:
	print("=== TINY DEMON ===")
	RunState.requested_mode = RunState.Mode.RUN
	_demon_def = EnemyRegistry.get_enemy(EnemyRegistry.TINY_DEMON)
	await _steal_and_rescue()
	await _hit_breaks()
	await _immune()
	await _snatch()
	await _exits()
	await _in_the_level()
	print("\n=================================")
	print("checks: %d    failures: %d" % [checks, failures])
	print("RESULT: %s" % ("ALL PASS" if failures == 0 else "FAILURES PRESENT"))
	print("=================================")
	TestExit.quit(get_tree(), 0 if failures == 0 else 1)

func _fresh() -> void:
	if _world != null:
		for e in get_tree().get_nodes_in_group("enemies"):
			e.release_cat()
		_world.queue_free()
		for c in get_tree().get_nodes_in_group("cats"):
			c.queue_free()
		for n in get_tree().get_nodes_in_group("cat_threats"):
			n.queue_free()
		await get_tree().process_frame
		await get_tree().process_frame
	RunState.begin_run(RunState.Mode.RUN, 61)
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
	_player.global_position = Vector3(-8, 0, 0)
	_player.control_enabled = false            # no swing unless a test makes one
	_player.health.grant_invulnerability(1e12)
	await _frames(2)

func _cat(id: StringName, at: Vector3) -> CharacterBody3D:
	var c: CharacterBody3D = CAT.instantiate()
	c.definition = CatRegistry.get_species(id)
	c.personality_id = CatPersonality.LAZY
	add_child(c)                                   # the current scene, as the spawner does
	c.global_position = at
	return c

func _demon(at: Vector3) -> Enemy:
	var e: Enemy = ENEMY.instantiate()
	e.definition = _demon_def
	_world.add_child(e)
	e.global_position = at
	return e

func _steal_and_rescue() -> void:
	await _fresh()
	var cat := _cat(CatRegistry.NORMAL, Vector3(4, 0, 0))
	var d1 := _demon(Vector3(0, 0, 3))
	var d2 := _demon(Vector3(0, 0, -3))
	var marks := 0
	var tether := false
	var t := 0.0
	while t < 6.0 and not cat.is_stolen():
		await get_tree().physics_frame
		t += 1.0 / 60.0
		marks = maxi(marks, CatThreats.of(get_tree()).mark_count())
		tether = tether or (d1.is_grabbing() and d1.get_node("ModelRoot/View/Tether").visible) or (d2.is_grabbing() and d2.get_node("ModelRoot/View/Tether").visible)
	var thief: Enemy = d1 if cat.holder == d1 else d2
	var other: Enemy = d2 if thief == d1 else d1
	check("a demon finds the loose cat and takes it, after a grab shown by a line and a mark over the cat",
		cat.is_stolen() and cat.holder == thief and tether and marks >= 1, "taken after %.1f s" % t)
	check("one demon per cat: the other goes for the player", other.goal != Enemy.Goal.LOOSE_CAT)
	check("a stolen cat has one holder: not available, not caught by the player", not cat.is_available()
		and not cat.can_be_caught() and cat.get_parent().get_parent().get_parent() == thief)
	var p0 := thief.global_position
	await get_tree().create_timer(1.5).timeout
	var ran := thief.global_position.distance_to(p0)
	var speed := Vector2(thief.velocity.x, thief.velocity.z).length()
	check("it runs off with it, slowed (5 m/s -> 2.75 m/s)", ran > 2.0 and speed < 3.0 and speed > 2.0,
		"%.1f m in 1.5 s, %.2f m/s" % [ran, speed])
	# Killed: the cat comes down where it was, winded, on free ground, and can be caught.
	var where := thief.global_position
	thief.health.apply_damage(100, _player)
	await _frames(2)
	check("killing the thief frees the cat: on the ground beside it, winded, loose again",
		not cat.is_stolen() and cat.holder == null and cat.is_available() and cat.is_tired()
		and cat.global_position.distance_to(where) < 1.5 and is_equal_approx(cat.global_position.y, 0.0)
		and World.is_free(cat.global_position, 0.3) and cat.get_parent() == get_tree().current_scene)
	_player.global_position = cat.global_position + Vector3(0.8, 0, 0)
	await _frames(2)
	_player._try_catch()
	await get_tree().create_timer(0.5).timeout
	check("and the player catches it", _player.is_carrying())

func _hit_breaks() -> void:
	await _fresh()
	var cat := _cat(CatRegistry.NORMAL, Vector3(3, 0, 0))
	var d := _demon(Vector3(0, 0, 0))
	while not d.is_grabbing():
		await get_tree().physics_frame
	d.health.apply_damage(1, _player)
	await _frames(3)
	check("a hit during the grab breaks it", not cat.is_stolen() and not d.is_grabbing())
	var t := 0.0
	while t < 6.0 and not cat.is_stolen():
		await get_tree().physics_frame
		t += 1.0 / 60.0
	d.health.max_hp = 1000
	d.health.hp = 1000
	d.health.apply_damage(6, _player)
	await _frames(2)
	var held_after_small: bool = cat.is_stolen()
	d.health.apply_damage(6, _player)
	await _frames(2)
	check("holding, it lets go after 12 damage (a basic swing), not before", held_after_small and not cat.is_stolen() and cat.is_available())

func _immune() -> void:
	await _fresh()
	var golden := _cat(CatRegistry.GOLDEN, Vector3(3, 0, 0))
	var d := _demon(Vector3(0, 0, 0))
	await get_tree().create_timer(3.0).timeout
	check("Golden is never taken", not golden.is_stolen() and d.goal != Enemy.Goal.LOOSE_CAT)
	# Three cats, three demons: no more than two held.
	await _fresh()
	var cats := [_cat(CatRegistry.NORMAL, Vector3(4, 0, 6)), _cat(CatRegistry.NORMAL, Vector3(4, 0, 0)), _cat(CatRegistry.FAT, Vector3(4, 0, -6))]
	for k in 3:
		_demon(Vector3(0, 0, -6 + 6 * k))
	await get_tree().create_timer(6.0).timeout
	var held := cats.filter(func(c) -> bool: return c.is_stolen()).size()
	check("three demons, three cats: two held at most", held == CatThreats.MAX_STOLEN, "%d held" % held)
	# In flight: a thrown cat is not up for theft.
	await _fresh()
	var thrown := _cat(CatRegistry.NORMAL, Vector3(3, 0, 0))
	await _frames(1)
	thrown.capture()
	thrown.attach_to(_player.carry_anchor)
	thrown.throw_from(Transform3D(Basis(), Vector3(3, 1.1, 0)), Vector3.RIGHT)
	check("a cat in flight cannot be claimed", not CatThreats.of(get_tree()).may_steal(thrown, 3))
	# Out of the player's sight: a loose cat 16 m or more from the player is not taken.
	var distant := _cat(CatRegistry.NORMAL, _player.global_position + Vector3(CatThreats.NEAR_PLAYER_M + 4.0, 0, 0))
	var watcher := _demon(distant.global_position + Vector3(0, 0, 2))
	await get_tree().create_timer(2.5).timeout
	check("a cat out past %.0f m from the player is left alone" % CatThreats.NEAR_PLAYER_M,
		not distant.is_stolen() and watcher.goal != Enemy.Goal.LOOSE_CAT and not CatThreats.of(get_tree()).may_steal(distant, 3))

func _snatch() -> void:
	await _fresh()
	var cat := _cat(CatRegistry.NORMAL, Vector3(-13, 0, 0))
	await _frames(1)
	cat.capture()
	cat.attach_to(_player.carry_anchor)
	_player._carried_cat = cat
	var hp: int = _player.health.hp
	var d := _demon(Vector3(-10, 0, 0))
	var snatched := [0]
	Events.cat_snatched.connect(func(_c: Node3D, _b: Node3D) -> void: snatched[0] += 1)
	var t := 0.0
	var saw_windup := false
	while t < 6.0 and _player.is_carrying():
		_player.global_position = Vector3(-14, 0, 0)
		await get_tree().physics_frame
		t += 1.0 / 60.0
		saw_windup = saw_windup or d.windup_kind() == &"snatch"
	check("a demon after the player's cat winds up a swipe, and knocks the cat loose — no damage",
		saw_windup and not _player.is_carrying() and snatched[0] == 1 and _player.health.hp == hp and cat.is_available(),
		"after %.1f s" % t)
	check("the cat lands beside the player, loose", cat.global_position.distance_to(_player.global_position) < 2.0 and cat.get_parent() == get_tree().current_scene)
	# A grace: caught again at once, it cannot be knocked loose for 9 s.
	_player.global_position = cat.global_position + Vector3(0.6, 0, 0)
	await _frames(1)
	cat.state = cat.State.IDLE
	cat.capture()
	cat.attach_to(_player.carry_anchor)
	_player._carried_cat = cat
	await get_tree().create_timer(3.0).timeout
	check("caught again, it cannot be knocked loose inside the 9 s grace", _player.is_carrying() and snatched[0] == 1 and not _player.can_be_snatched())

func _exits() -> void:
	# Despawn, being moved, DEFEAT-style freeze, the ritual's pull: each lets the cat go.
	for way in ["remove", "teleport", "freeze", "pull", "hold_timeout"]:
		await _fresh()
		var cat := _cat(CatRegistry.NORMAL, Vector3(3, 0, 0))
		var d := _demon(Vector3(0, 0, 0))
		var spawner := EnemySpawner.new()
		_world.add_child(spawner)
		var t := 0.0
		while t < 6.0 and not cat.is_stolen():
			await get_tree().physics_frame
			t += 1.0 / 60.0
		var was: bool = cat.is_stolen()
		match way:
			"remove": spawner.remove(d)
			"teleport": d.teleport_to(Vector3(20, 0, 20))
			"freeze": d.set_active(false)
			"pull": d.pull_into(Vector3.ZERO, 1.0)
			"hold_timeout":
				_player.global_position = d.global_position + Vector3(-1.5, 0, 0)
				await get_tree().create_timer(_demon_def.hold_max_s + 0.5).timeout
		await _frames(3)
		check("a thief that is %s lets its cat go, alive and loose in the world" % way, was and is_instance_valid(cat)
			and not cat.is_stolen() and cat.holder == null and cat.is_inside_tree() and cat.get_parent() == get_tree().current_scene)

func _in_the_level() -> void:
	await _fresh()
	_world.queue_free()
	_world = null
	await get_tree().process_frame
	RunState.requested_seed = 62
	var main := MAIN.instantiate()
	add_child(main)
	while main.flow.state_name() != "HUNT":
		await get_tree().process_frame
	main.waves.active = false
	main.spawner.set_enabled(false)
	main.level_up.process_mode = Node.PROCESS_MODE_DISABLED
	for c in get_tree().get_nodes_in_group("cats"):
		c.queue_free()
	var player: CharacterBody3D = main.player
	player.control_enabled = false
	player.health.grant_invulnerability(1e12)
	player.global_position = Vector3(8, 0, -2)   # the theft happens near the player
	var pit_side := _cat(CatRegistry.NORMAL, Vector3(2.5, 0, 0))   # right by the pit
	var far := _cat(CatRegistry.NORMAL, Vector3(14, 0, -10))
	var d: Enemy = main.enemy_spawner.spawn(_demon_def, Vector3(10, 0, -6))
	var t := 0.0
	while t < 8.0 and not far.is_stolen():
		await get_tree().physics_frame
		t += 1.0 / 60.0
	check("in the level: it takes the cat out in the forest, never the one by the pit", far.is_stolen() and not pit_side.is_stolen())
	# Walking it over the pit does not sacrifice it.
	d.global_position = main.pit.global_position
	await _frames(10)
	check("a stolen cat carried over the pit is not counted", main.pit.energy == 0 and far.is_stolen())
	var deaths := []
	Events.enemy_died.connect(func(_e: Node3D, xp: int) -> void: deaths.append(xp))
	main.pit.add_energy(main.pit.target_energy)
	await get_tree().process_frame
	check("the ritual complete: the thief lets go before it is drawn in, and no reward for it",
		not far.is_stolen() and far.is_inside_tree() and deaths.is_empty())
	while main.flow.state_name() != "BOSS_SUMMON":
		await get_tree().process_frame
	check("and the summon starts on its beat with the cat safe on the ground", far.is_inside_tree() and far.holder == null)
	main.queue_free()
	await get_tree().process_frame
	RunState.requested_seed = -1
