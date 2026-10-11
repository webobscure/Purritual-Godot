extends Node3D
## RunState and StatBlock: the 2D build's stat rules, the 3D build's default numbers, and
## the player reading them live.

const PLAYER := preload("res://scenes/entities/player.tscn")
const CAT := preload("res://scenes/entities/cat.tscn")

var checks: int = 0
var failures: int = 0

func check(name: String, condition: bool, detail: String = "") -> void:
	checks += 1
	if not condition:
		failures += 1
	print("  [%s] %s%s" % ["PASS" if condition else "FAIL", name,
		("   " + detail) if detail != "" else ""])

func _ready() -> void:
	print("=== RUN STATE / STAT BLOCK ===")
	_stat_block()
	_defaults()
	await _player_live()
	print("\n=================================")
	print("checks: %d    failures: %d" % [checks, failures])
	print("RESULT: %s" % ("ALL PASS" if failures == 0 else "FAILURES PRESENT"))
	print("=================================")
	TestExit.quit(get_tree(), 0 if failures == 0 else 1)

# --- the rules ------------------------------------------------------------------------------

func _stat_block() -> void:
	var b := StatBlock.new({&"speed": 10.0, &"hp": 5.0})
	var heard: Array[StringName] = []
	b.changed.connect(func(s: StringName) -> void: heard.append(s))
	check("base value", is_equal_approx(b.value(&"speed"), 10.0))
	var flat := b.add_modifier(&"speed", StatBlock.FLAT, 2.0, &"boots")
	check("flat adds to the base", is_equal_approx(b.value(&"speed"), 12.0), "%.2f" % b.value(&"speed"))
	var m1 := b.add_modifier(&"speed", StatBlock.MULT, 0.5, &"wings")
	check("(base + flat) * (1 + mult)", is_equal_approx(b.value(&"speed"), 18.0), "%.2f" % b.value(&"speed"))
	b.add_modifier(&"speed", StatBlock.MULT, 0.2, &"wings")
	check("multipliers compound, as in 2D: +50 % and +20 % make 1.8x",
		is_equal_approx(b.value(&"speed"), 12.0 * 1.5 * 1.2), "%.2f" % b.value(&"speed"))
	check("other stats are untouched", is_equal_approx(b.value(&"hp"), 5.0))
	b.remove_modifier(m1)
	check("removing a modifier by id", is_equal_approx(b.value(&"speed"), 12.0 * 1.2), "%.2f" % b.value(&"speed"))
	b.remove_by_source(&"wings")
	b.remove_modifier(flat)
	check("removing by source, then the last one: back to base", is_equal_approx(b.value(&"speed"), 10.0))
	b.add_base(&"hp", 2.0)
	check("add_base moves the base", is_equal_approx(b.value(&"hp"), 7.0) and is_equal_approx(b.get_base(&"hp"), 7.0))
	b.add_modifier(&"speed", StatBlock.MULT, -0.5, &"slow", 300.0)
	check("a timed modifier applies", is_equal_approx(b.value(&"speed"), 5.0))
	var expired := b.update(200.0)
	check("and still applies before it runs out", expired.is_empty() and is_equal_approx(b.value(&"speed"), 5.0))
	expired = b.update(150.0)
	check("then expires, and is reported", expired.size() == 1 and is_equal_approx(b.value(&"speed"), 10.0))
	check("every change is announced", heard.count(&"speed") >= 7 and heard.has(&"hp"), str(heard))
	var snap := b.snapshot()
	check("snapshot holds every stat's current value", snap.size() == 2 and is_equal_approx(snap[&"hp"], 7.0))

# --- the 3D numbers, unchanged ----------------------------------------------------------------

func _defaults() -> void:
	RunState.begin_run()
	# The values the slice played with before RunState existed. Literal on purpose: if a
	# default drifts, this is where it shows.
	var want := {
		RunState.MAX_HP: 10.0,
		RunState.MOVE_SPEED: 6.0,
		RunState.ATTACK_DAMAGE: 12.0,
		RunState.ATTACK_SPEED: 2.2,
		RunState.ATTACK_RANGE: 1.92,
		RunState.DASH_COOLDOWN: 1000.0,
		RunState.DASH_DISTANCE: 5.2,
		RunState.CATCH_RANGE: 1.84,
		RunState.CATCH_SPEED: 1.0,
		RunState.CARRY_SPEED: 0.82,
		RunState.LUCK: 0.0,
		RunState.RITUAL_ENERGY_GAIN: 1.0,
		RunState.CAT_DETECTION: 1.0,
		# Stage C1: the XP magnet, the carry relief and the weapons' cooldown multiplier.
		RunState.XP_MAGNET: 3.0,
		RunState.CARRY_RELIEF: 0.0,
		RunState.WEAPON_COOLDOWN: 1.0,
	}
	var wrong := []
	for stat in want:
		if not is_equal_approx(RunState.value(stat), want[stat]):
			wrong.append("%s=%.3f want %.3f" % [stat, RunState.value(stat), want[stat]])
	check("every default is the 3D build's current value", wrong.is_empty() and RunState.stats.stat_ids().size() == want.size(),
		", ".join(wrong) if not wrong.is_empty() else "%d stats" % want.size())

# --- the player reads them, live ---------------------------------------------------------------

func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame

func _player_live() -> void:
	# SLICE: the cat used below is the slice's Common Cat, whose wind-up factor is an even 1,
	# so the catch-speed stat is all that moves it.
	RunState.requested_mode = RunState.Mode.SLICE
	RunState.begin_run()
	var floor_body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(200, 1, 200)
	shape.shape = box
	floor_body.add_child(shape)
	add_child(floor_body)
	floor_body.position = Vector3(0, -0.5, 0)
	var player: CharacterBody3D = PLAYER.instantiate()
	add_child(player)
	await _frames(2)
	var health: Health = player.get_node("Health")
	check("the player starts with the default max HP", health.max_hp == 10 and health.hp == 10)
	check("and the default attack", player.attack_area.damage == 12)

	Input.action_press("move_right")
	await _frames(40)
	var v1 := Vector2(player.velocity.x, player.velocity.z).length()
	var mod := RunState.stats.add_modifier(RunState.MOVE_SPEED, StatBlock.MULT, 0.5, &"test")
	await _frames(20)
	var v2 := Vector2(player.velocity.x, player.velocity.z).length()
	check("move speed: default 6 m/s, and +50 % applies while moving", is_equal_approx(snappedf(v1, 0.01), 6.0)
		and is_equal_approx(snappedf(v2, 0.01), 9.0), "%.2f -> %.2f m/s" % [v1, v2])
	RunState.stats.remove_modifier(mod)
	player._carried_cat = Node3D.new()
	await _frames(20)
	var v3 := Vector2(player.velocity.x, player.velocity.z).length()
	check("carrying uses the carry_speed stat (0.82)", is_equal_approx(snappedf(v3, 0.01), 4.92), "%.2f m/s" % v3)
	player._carried_cat.free()
	player._carried_cat = null
	Input.action_release("move_right")
	await _frames(20)

	RunState.stats.add_modifier(RunState.ATTACK_DAMAGE, StatBlock.FLAT, 8.0, &"test")
	var reach_before: float = (player.attack_area.get_node("CollisionShape3D").shape as BoxShape3D).size.z
	RunState.stats.add_modifier(RunState.ATTACK_RANGE, StatBlock.MULT, 0.5, &"test")
	var reach_after: float = (player.attack_area.get_node("CollisionShape3D").shape as BoxShape3D).size.z
	check("attack damage and range are pushed to the attack area at once",
		player.attack_area.damage == 20 and is_equal_approx(reach_after, reach_before * 1.5),
		"damage %d, reach %.2f -> %.2f m" % [player.attack_area.damage, reach_before, reach_after])
	RunState.stats.add_modifier(RunState.ATTACK_SPEED, StatBlock.MULT, 1.0, &"test")
	player._try_attack()
	check("attack speed sets the cooldown (2.2/s doubled: 227 ms)",
		absf(player._attack_cooldown - 1000.0 / 4.4) < 0.01, "%.1f ms" % player._attack_cooldown)

	player.model_root.rotation.y = 0.0
	RunState.stats.add_modifier(RunState.DASH_COOLDOWN, StatBlock.MULT, -0.5, &"test")
	player._try_dash()
	check("dash cooldown comes from the stat", is_equal_approx(player._dash_cooldown, 500.0),
		"%.0f ms" % player._dash_cooldown)
	check("dash speed from dash_distance (5.2 m in 170 ms)", is_equal_approx(player._dash_speed(), 5.2 / 0.17),
		"%.2f m/s" % player._dash_speed())

	var cat: Node3D = CAT.instantiate()
	add_child(cat)
	cat.global_position = player.global_position + Vector3(1.0, 0, 0)
	await _frames(1)
	RunState.stats.add_modifier(RunState.CATCH_SPEED, StatBlock.MULT, 1.0, &"test")
	player._try_catch()
	check("catch speed shortens the wind-up (180 ms at 2x: 90 ms)", is_equal_approx(player._catch_windup, 90.0),
		"%.1f ms" % player._catch_windup)
	cat.global_position = player.global_position + Vector3(2.5, 0, 0)
	player._catch_windup = 0.0
	player._catch_target = null
	var out_of_reach: bool = player._nearest_catchable() == null
	RunState.stats.add_modifier(RunState.CATCH_RANGE, StatBlock.FLAT, 1.0, &"test")
	check("catch range from the stat: 2.5 m is out of reach at 1.84 m, in reach at 2.84 m",
		out_of_reach and player._nearest_catchable() == cat)

	health.hp = 7                           # (the dash above left i-frames; set it directly)
	RunState.stats.add_base(RunState.MAX_HP, 2.0)
	check("raising max HP raises Health's and heals by as much", health.max_hp == 12 and health.hp == 9,
		"%d / %d" % [health.hp, health.max_hp])
	RunState.stats.add_base(RunState.MAX_HP, -6.0)
	check("lowering it trims current HP to fit", health.max_hp == 6 and health.hp == 6, "%d / %d" % [health.hp, health.max_hp])

	RunState.stats.add_modifier(RunState.MOVE_SPEED, StatBlock.MULT, 1.0, &"potion", 150.0)
	check("a timed modifier applies through RunState", is_equal_approx(player.move_speed(), 12.0))
	await get_tree().create_timer(0.3).timeout
	check("and RunState ticks it away", is_equal_approx(player.move_speed(), 6.0), "%.2f m/s" % player.move_speed())

	RunState.begin_run()
	await _frames(1)
	check("a new run puts everything back on this player", health.max_hp == 10 and player.attack_area.damage == 12
		and is_equal_approx(player.move_speed(), 6.0) and is_equal_approx(
			(player.attack_area.get_node("CollisionShape3D").shape as BoxShape3D).size.z, 1.92),
		"max HP %d, damage %d" % [health.max_hp, player.attack_area.damage])
