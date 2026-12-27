extends Node3D
## The automatic basic attack (RUN), on the real player, AttackArea, Health and physics:
## it picks the nearest enemy in reach, turns the existing swing to it, keeps the existing
## cooldown, never swings at the air or at a cat, hits everything in the swing once, copes
## with its target vanishing mid-wind-up and with the player dying, stops while paused, and
## in the shipped scene goes for the summoned boss in the fight for exactly the old 12 a hit —
## and stays off in SLICE.

const PLAYER := preload("res://scenes/entities/player.tscn")
const ENEMY := preload("res://scenes/entities/enemy.tscn")
const CAT := preload("res://scenes/entities/cat.tscn")
const MAIN := preload("res://scenes/world/ritual_clearing.tscn")

var checks: int = 0
var failures: int = 0
var _world: Node3D
var _player: CharacterBody3D
var _swings: Array = []
var _game_ms: float = 0.0

# Player._tick_timers consumes scaled physics delta, not the scheduler's wall
# clock. Accumulate that same observed clock from this parent test node before
# each child tick; still record wall timestamps as diagnostics. Catch-up ticks
# and fixed-fps replay must not be mistaken for faster gameplay attacks.
func _physics_process(delta: float) -> void:
	_game_ms += delta * 1000.0

func check(name: String, condition: bool, detail: String = "") -> void:
	checks += 1
	if not condition:
		failures += 1
	print("  [%s] %s%s" % ["PASS" if condition else "FAIL", name, ("   " + detail) if detail != "" else ""])

func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame

func _ready() -> void:
	print("=== AUTO ATTACK ===")
	RunState.requested_mode = RunState.Mode.RUN
	await _nearest_and_turned()
	await _cooldown_and_air()
	await _not_cats()
	await _many_in_one_swing()
	await _target_gone()
	await _player_dies()
	await _paused()
	await _boss_and_states()
	await _slice()
	print("\n=================================")
	print("checks: %d    failures: %d" % [checks, failures])
	print("RESULT: %s" % ("ALL PASS" if failures == 0 else "FAILURES PRESENT"))
	print("=================================")
	TestExit.quit(get_tree(), 0 if failures == 0 else 1)

func _fresh() -> void:
	if _world != null:
		_world.queue_free()
		await get_tree().process_frame
	RunState.begin_run(RunState.Mode.RUN, 5)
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
	_player.get_node("Health").grant_invulnerability(1e12)
	_swings = []
	_game_ms = 0.0
	_player.attack_started.connect(func(yaw: float, target: Node3D) -> void: _swings.append([_game_ms, yaw, target, Time.get_ticks_msec()]))
	await _frames(2)

## An enemy that stands where it is put (its AI held), so the swing is what is measured.
func _dummy(at: Vector3) -> Enemy:
	var e: Enemy = ENEMY.instantiate()
	_world.add_child(e)
	e.global_position = at
	e.set_active(false)
	return e

func _yaw_to(p: Vector3) -> float:
	var to := p - _player.global_position
	return atan2(-to.x, -to.z)

# --- target and facing -------------------------------------------------------------------------

func _nearest_and_turned() -> void:
	await _fresh()
	var far := _dummy(Vector3(0, 0, -1.8))      # in reach, in front; the swing goes the other way
	var near := _dummy(Vector3(0, 0, 1.3))     # behind the player, who faces -Z
	await _frames(3)
	check("with two in reach it swings at the nearer — turned round to it", _swings.size() >= 1 and _swings[0][2] == near
		and absf(angle_difference(_swings[0][1], _yaw_to(near.global_position))) < 0.01,
		"%d swings" % _swings.size())
	await get_tree().create_timer(0.3).timeout
	check("and the existing swing lands on it for the existing 12", near.health.hp == 18 and far.health.hp == 30,
		"near %d, far %d" % [near.health.hp, far.health.hp])
	near.queue_free()
	await get_tree().create_timer(0.6).timeout
	check("the nearer one gone, it changes target", _swings.size() >= 2 and _swings[-1][2] == far and far.health.hp < 30)

func _cooldown_and_air() -> void:
	await _fresh()
	await get_tree().create_timer(2.0).timeout
	check("nothing in reach: it does not swing at the air", _swings.is_empty())
	var tough := _dummy(Vector3(0, 0, -1.2))
	tough.health.max_hp = 100000
	tough.health.hp = 100000
	await get_tree().create_timer(3.0).timeout
	var ok := _swings.size() >= 6
	var min_game := INF
	var min_wall := INF
	for i in range(1, _swings.size()):
		var game_gap: float = _swings[i][0] - _swings[i - 1][0]
		var wall_gap: float = float(_swings[i][3] - _swings[i - 1][3])
		min_game = minf(min_game, game_gap)
		min_wall = minf(min_wall, wall_gap)
		ok = ok and game_gap >= 1000.0 / Balance.PLAYER_ATTACK_SPEED - 20.0
	check("one in reach: swings at the existing attack speed, 2.2 a second, no faster",
		ok, "%d swings in 3 game s; min game %.2f ms, min wall %.2f ms" % [_swings.size(), min_game, min_wall])
	var dealt := 100000 - tough.health.hp
	check("each swing one hit of 12 (one hit per target per window)", dealt == 12 * _swings.size() or dealt == 12 * (_swings.size() - 1),
		"%d damage from %d swings" % [dealt, _swings.size()])

func _not_cats() -> void:
	await _fresh()
	var cat: CharacterBody3D = CAT.instantiate()
	cat.personality_id = CatPersonality.LAZY
	_world.add_child(cat)
	cat.global_position = Vector3(0.9, 0, 0)
	await get_tree().create_timer(1.5).timeout
	check("a cat at its feet: no swing", _swings.is_empty() and cat.is_available())

func _many_in_one_swing() -> void:
	await _fresh()
	var a := _dummy(Vector3(-0.6, 0, -1.2))
	var b := _dummy(Vector3(0.0, 0, -1.4))
	var c := _dummy(Vector3(0.6, 0, -1.2))
	await _frames(2)
	await get_tree().create_timer(0.3).timeout
	check("three side by side in front: one swing hits all three, once each",
		_swings.size() == 1 and a.health.hp == 18 and b.health.hp == 18 and c.health.hp == 18,
		"%d / %d / %d after %d swing" % [a.health.hp, b.health.hp, c.health.hp, _swings.size()])

func _target_gone() -> void:
	await _fresh()
	var e := _dummy(Vector3(0, 0, -1.2))
	await _frames(2)
	var started: bool = _swings.size() == 1 and _player.is_swinging()
	e.free()
	await get_tree().create_timer(0.5).timeout
	check("its target freed mid-wind-up: the swing finishes harmlessly, no swing at the air after",
		started and _swings.size() == 1 and not _player.is_swinging())

func _player_dies() -> void:
	await _fresh()
	var hp: Health = _player.get_node("Health")
	var e := _dummy(Vector3(0, 0, -1.2))
	await _frames(2)
	var mid: bool = _player.is_swinging()
	hp._invuln_left = 0.0
	hp.hp = 1
	hp.apply_damage(1)
	await get_tree().create_timer(0.8).timeout
	check("the player dying mid-swing: the swing never lands and no other starts", mid and e.health.hp == 30 and _swings.size() == 1)

func _paused() -> void:
	await _fresh()
	Pause.request(&"test")
	var e := _dummy(Vector3(0, 0, -1.2))
	for i in 40:
		await get_tree().process_frame
	var paused_swings := _swings.size()
	Pause.release(&"test")
	await get_tree().create_timer(0.3).timeout
	check("paused, it waits; unpaused, it swings", paused_swings == 0 and _swings.size() >= 1 and e.health.hp < 30)

# --- in the shipped scene ------------------------------------------------------------------------

func _boss_and_states() -> void:
	if _world != null:
		_world.queue_free()
		_world = null
		await get_tree().process_frame
	var main := MAIN.instantiate()
	add_child(main)
	while main.flow.state_name() != "HUNT":
		await get_tree().process_frame
	main.spawner.set_enabled(false)
	var player: CharacterBody3D = main.player
	player.get_node("Health").grant_invulnerability(1e12)
	var swings := []
	player.attack_started.connect(func(_y: float, t: Node3D) -> void: swings.append([main.flow.state_name(), t]))
	main.flow.debug_force_summon()
	while main.flow.state_name() != "BOSS_FIGHT":
		await get_tree().process_frame
	var hunt_or_cinema := swings.filter(func(s: Array) -> bool: return s[0] in ["RITUAL_COMPLETE", "BOSS_SUMMON"]).size()
	check("no swings while the ritual completes or the god rises (the player has no control)", hunt_or_cinema == 0)
	var boss: Node3D = main.flow.boss
	var radius := (boss.get_node("Collision").shape as CylinderShape3D).radius
	var bh: Health = boss.get_node("Health")
	boss.set_fight_active(false)
	player.global_position = boss.global_position + Vector3(0, 0, radius + 1.0)
	var hits := []
	var on_hit := func(amount: int, _r: int, _s: Node) -> void: hits.append(amount)
	bh.damaged.connect(on_hit)
	await get_tree().create_timer(2.5).timeout
	bh.damaged.disconnect(on_hit)
	var on_boss := swings.filter(func(s: Array) -> bool: return s[0] == "BOSS_FIGHT" and s[1] == boss).size()
	check("in the boss fight it goes for the summoned boss, for the old 12 a hit, one hit a swing",
		on_boss >= 4 and hits.size() >= on_boss - 1 and hits.size() <= on_boss and hits.all(func(a: int) -> bool: return a == 12),
		"%d swings, hits %s" % [on_boss, str(hits)])
	# The run lost: no more swings.
	var ph: Health = player.get_node("Health")
	ph._invuln_left = 0.0
	ph.hp = 1
	ph.apply_damage(1)
	await get_tree().process_frame
	var after_defeat := swings.size()
	await get_tree().create_timer(1.5).timeout
	check("DEFEAT: no swings after it", main.flow.state_name() == "DEFEAT" and swings.size() == after_defeat)
	main.queue_free()
	await get_tree().process_frame

func _slice() -> void:
	RunState.requested_mode = RunState.Mode.SLICE
	var main := MAIN.instantiate()
	add_child(main)
	while main.flow.state_name() != "HUNT":
		await get_tree().process_frame
	var player: CharacterBody3D = main.player
	var e: Enemy = ENEMY.instantiate()
	main.add_child(e)
	e.global_position = player.global_position + Vector3(0, 0, -1.2)
	e.set_active(false)
	var swings := []
	player.attack_started.connect(func(_y: float, _t: Node3D) -> void: swings.append(1))
	await get_tree().create_timer(1.5).timeout
	check("SLICE keeps the hand-swung attack: nothing automatic", not player.auto_attack and swings.is_empty())
	main.queue_free()
	RunState.requested_mode = RunState.Mode.RUN
	await get_tree().process_frame
