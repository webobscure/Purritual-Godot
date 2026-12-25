extends Node3D
## The two extra weapons on the real player, enemies, cats, Health and physics: the Sigil
## cuts what it passes, each enemy at most once per its cooldown, never a cat, the player or
## the summoned boss; the Bolt seeks the nearest, copes with its target vanishing, never flies
## more than its cap, hurts no cat or player; both pause, both stand down outside the hunt
## and the boss fight; and in the shipped scene the Bolt hits the boss in the fight while
## the Sigil does not, and DEFEAT puts them away.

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
	print("=== WEAPONS ===")
	RunState.requested_mode = RunState.Mode.RUN
	await _sigil()
	await _bolt()
	await _paused()
	await _in_the_level()
	print("\n=================================")
	print("checks: %d    failures: %d" % [checks, failures])
	print("RESULT: %s" % ("ALL PASS" if failures == 0 else "FAILURES PRESENT"))
	print("=================================")
	TestExit.quit(get_tree(), 0 if failures == 0 else 1)

func _fresh() -> void:
	if _world != null:
		_world.queue_free()
		await get_tree().process_frame
	RunState.begin_run(RunState.Mode.RUN, 21)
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
	# The weapons only: no basic swing, and nothing hurts the player.
	_player.auto_attack = false
	_player.get_node("Health").grant_invulnerability(1e12)
	await _frames(2)

func _dummy(at: Vector3, hp: int = 100000) -> Enemy:
	var e: Enemy = ENEMY.instantiate()
	_world.add_child(e)
	e.global_position = at
	e.set_active(false)
	e.health.max_hp = hp
	e.health.hp = hp
	return e

func _take(id: StringName, times: int = 1) -> void:
	for k in times:
		RunState.upgrades.take(UpgradeRegistry.get_upgrade(id))

func _sigil() -> void:
	await _fresh()
	var e := _dummy(Vector3(1.9, 0, 0))                # on the sigil's circle
	var cat: CharacterBody3D = CAT.instantiate()
	cat.personality_id = CatPersonality.LAZY
	_world.add_child(cat)
	cat.global_position = Vector3(-1.9, 0, 0)            # on it too
	var hits := []
	var on_hit := func(amount: int, _r: int, source: Node) -> void: hits.append([Time.get_ticks_msec(), amount, source])
	e.health.damaged.connect(on_hit)
	var php: int = _player.health.hp
	_take(UpgradeRegistry.ORBITING_SIGIL)
	await get_tree().create_timer(5.0).timeout
	e.health.damaged.disconnect(on_hit)
	var sigil: Node = _player.weapons.weapon(UpgradeRegistry.ORBITING_SIGIL)
	var gaps_ok := true
	for i in range(1, hits.size()):
		gaps_ok = gaps_ok and hits[i][0] - hits[i - 1][0] >= 700 - 20
	check("ORBITING SIGIL cuts an enemy on its circle for 8, from the player", hits.size() >= 2 and hits.all(func(h: Array) -> bool: return h[1] == 8 and h[2] == _player),
		"%d cuts in 5 s (a lap is 2.4 s)" % hits.size())
	check("never twice inside its 0.7 s cooldown on one enemy, however long it sits in it", gaps_ok)
	check("the cat on its circle and the player are untouched", cat.is_available() and _player.health.hp == php)
	_take(UpgradeRegistry.ORBITING_SIGIL, 2)
	await _frames(2)
	check("level 3: two sigils, opposite each other", sigil.sigil_positions().size() == 2
		and sigil.sigil_positions()[0].distance_to(sigil.sigil_positions()[1]) > 3.6)
	_take(UpgradeRegistry.ORBITING_SIGIL, 2)
	await _frames(2)
	check("level 5: three, on a wider circle", sigil.sigil_positions().size() == 3 and is_equal_approx(sigil.stats()["radius"], 2.3))

func _bolt() -> void:
	await _fresh()
	var near := _dummy(Vector3(0, 0, -4))
	var far := _dummy(Vector3(5.5, 0, 0))
	var cat: CharacterBody3D = CAT.instantiate()
	cat.personality_id = CatPersonality.LAZY
	_world.add_child(cat)
	cat.global_position = Vector3(0, 0, -2)               # in the line of fire
	var php: int = _player.health.hp
	_take(UpgradeRegistry.SPIRIT_BOLT)
	var bolt: Node = _player.weapons.weapon(UpgradeRegistry.SPIRIT_BOLT)
	var first: Array = bolt.pick_targets(_player, 1)
	await get_tree().create_timer(1.2).timeout
	check("SPIRIT BOLT seeks the nearest enemy and hits it for 10", first == [near] and near.health.hp == 100000 - 10 and far.health.hp == 100000,
		"near %d, far %d" % [100000 - near.health.hp, 100000 - far.health.hp])
	check("through a cat and past the player: neither is touched", cat.is_available() and _player.health.hp == php)
	# The target vanishes mid-flight: a lone enemy 9 m off (0.7 s of flight), freed the
	# moment the volley leaves.
	await _fresh()
	var lone := _dummy(Vector3(0, 0, -9))
	_take(UpgradeRegistry.SPIRIT_BOLT)
	var b1: Node = _player.weapons.weapon(UpgradeRegistry.SPIRIT_BOLT)
	b1._timer = 100.0
	b1._volley(_player)
	var flying: int = b1.in_flight()
	lone.free()
	await get_tree().create_timer(2.0).timeout
	check("its target freed in flight: the bolt flies on and expires, nothing breaks", flying == 1 and b1.in_flight() == 0)
	# The cap: many volleys at once.
	await _fresh()
	for k in 30:
		_dummy(Vector3(cos(k * 0.21) * 8.0, 0, sin(k * 0.21) * 8.0))
	_take(UpgradeRegistry.SPIRIT_BOLT, 5)
	var b2: Node = _player.weapons.weapon(UpgradeRegistry.SPIRIT_BOLT)
	for k in 10:
		b2._volley(_player)
	check("never more than 12 bolts in flight", b2.in_flight() == SpiritBoltCap.MAX)
	await get_tree().create_timer(2.0).timeout
	check("and every one is gone again after its life (pooled, not leaked)", b2.in_flight() <= 3 and b2.get_child_count() <= 12)

func _paused() -> void:
	await _fresh()
	var e := _dummy(Vector3(1.9, 0, 0))
	_take(UpgradeRegistry.ORBITING_SIGIL)
	_take(UpgradeRegistry.SPIRIT_BOLT)
	Pause.request(&"test")
	var hp := e.health.hp
	for k in 90:
		await get_tree().process_frame
	var paused_ok: bool = e.health.hp == hp
	Pause.release(&"test")
	await get_tree().create_timer(1.6).timeout
	check("paused, neither weapon moves or hurts; unpaused they go on", paused_ok and e.health.hp < hp)

func _in_the_level() -> void:
	if _world != null:
		_world.queue_free()
		_world = null
		await get_tree().process_frame
	RunState.requested_seed = 77
	var main := MAIN.instantiate()
	add_child(main)
	while main.flow.state_name() != "HUNT":
		await get_tree().process_frame
	main.level_up.process_mode = Node.PROCESS_MODE_DISABLED
	main.spawner.set_enabled(false)
	var player: CharacterBody3D = main.player
	player.auto_attack = false
	player.get_node("Health").grant_invulnerability(1e12)
	_take(UpgradeRegistry.ORBITING_SIGIL, 3)
	_take(UpgradeRegistry.SPIRIT_BOLT, 3)
	main.flow.debug_force_summon()
	var sigil: Node = player.weapons.weapon(UpgradeRegistry.ORBITING_SIGIL)
	var bolt: Node = player.weapons.weapon(UpgradeRegistry.SPIRIT_BOLT)
	var hid := false
	while main.flow.state_name() != "BOSS_FIGHT":
		await get_tree().process_frame
		hid = hid or (main.flow.state_name() == "BOSS_SUMMON" and not sigil.visible)
	var boss: Node3D = main.flow.boss
	var radius := (boss.get_node("Collision").shape as CylinderShape3D).radius
	boss.set_fight_active(false)
	var bh: Health = boss.get_node("Health")
	var hits := []
	bh.damaged.connect(func(a: int, _r: int, s: Node) -> void: hits.append(a))
	# Close enough that the sigils pass through the boss's body as well.
	player.global_position = boss.global_position + Vector3(0, 0, radius + 1.0)
	await get_tree().create_timer(4.0).timeout
	check("put away through the summon", hid)
	check("in the boss fight the Bolt hits the summoned boss (14 a bolt at level 3); the Sigil, passing through it, does not",
		hits.size() >= 3 and hits.all(func(a: int) -> bool: return a == 14), "hits %s" % str(hits))
	var ph: Health = player.get_node("Health")
	ph._invuln_left = 0.0
	ph.hp = 1
	ph.apply_damage(1)
	await get_tree().process_frame
	var n := hits.size()
	await get_tree().create_timer(2.0).timeout
	check("DEFEAT: both put away, no more hits", not sigil.visible and bolt.in_flight() == 0 and hits.size() == n)
	main.queue_free()
	RunState.requested_seed = -1
	await get_tree().process_frame

class SpiritBoltCap:
	const MAX := 12
