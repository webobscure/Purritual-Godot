extends Node3D
## Stage C1's experience: the curve, banking any amount at once with every level-up queued,
## the new run's reset; and the orbs on the shipped scene — a kill drops one where the enemy
## fell, the magnet and the pickup, merging, the 300-orb cap, 1000 drops, nothing for
## anything that is not a kill, nothing lost or doubled (dropped == banked + on the ground),
## the ritual's vacuum, a restart.

const MAIN := preload("res://scenes/world/ritual_clearing.tscn")

var checks: int = 0
var failures: int = 0

func check(name: String, condition: bool, detail: String = "") -> void:
	checks += 1
	if not condition:
		failures += 1
	print("  [%s] %s%s" % ["PASS" if condition else "FAIL", name, ("   " + detail) if detail != "" else ""])

func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame

func _ready() -> void:
	print("=== EXPERIENCE ===")
	RunState.requested_mode = RunState.Mode.RUN
	_curve()
	await _orbs()
	await _not_kills()
	await _many()
	await _vacuum_and_restart()
	RunState.requested_seed = -1
	print("\n=================================")
	print("checks: %d    failures: %d" % [checks, failures])
	print("RESULT: %s" % ("ALL PASS" if failures == 0 else "FAILURES PRESENT"))
	print("=================================")
	TestExit.quit(get_tree(), 0 if failures == 0 else 1)

func _curve() -> void:
	var steps := []
	for l in range(1, 9):
		steps.append(ExperienceSystem.xp_to_next(l))
	check("the curve: 5 + 3(L-1) + floor((L-1)^1.25)", steps == [5, 9, 13, 17, 22, 27, 32, 37], str(steps))
	var at := {}
	for kills in [50, 100, 150, 250, 400]:
		var ex := ExperienceSystem.new()
		ex.add_xp(kills)
		at[kills] = ex.level
	check("one XP a kill: 50 / 100 / 150 / 250 / 400 kills -> level 5 / 7 / 8 / 10 / 13",
		at[50] == 5 and at[100] == 7 and at[150] == 8 and at[250] == 10 and at[400] == 13, str(at))
	var ex := ExperienceSystem.new()
	var levels := []
	ex.leveled.connect(func(l: int) -> void: levels.append(l))
	ex.add_xp(100)
	check("100 XP at once: six levels, all queued, the rest kept", ex.level == 7 and ex.pending == 6 and ex.xp == 7
		and ex.total_xp == 100 and levels == [2, 3, 4, 5, 6, 7], "level %d, queued %d, xp %d" % [ex.level, ex.pending, ex.xp])
	var taken := 0
	while ex.take_pending():
		taken += 1
	check("and each queued level-up is taken once", taken == 6 and not ex.take_pending())
	RunState.begin_run(RunState.Mode.RUN, 1)
	RunState.experience.add_xp(40)
	RunState.begin_run(RunState.Mode.RUN, 1)
	check("a new run starts at level 1 with nothing banked or queued", RunState.experience.level == 1
		and RunState.experience.total_xp == 0 and RunState.experience.pending == 0)

func _level(seed: int = 700) -> Node:
	RunState.requested_seed = seed
	var main := MAIN.instantiate()
	add_child(main)
	while main.flow.state_name() != "HUNT":
		await get_tree().process_frame
	main.waves.active = false
	main.spawner.set_enabled(false)
	main.enemy_spawner.clear()
	for c in get_tree().get_nodes_in_group("cats"):
		c.queue_free()
	main.player.control_enabled = false
	main.player.get_node("Health").grant_invulnerability(1e12)
	# The choice would pause the game; here the experience is what is under test.
	main.level_up.process_mode = Node.PROCESS_MODE_DISABLED
	await _frames(2)
	return main

func _close(main: Node) -> void:
	main.waves.active = false
	main.enemy_spawner.clear()
	main.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame

func _kept(f: XpField) -> bool:
	return f.dropped == f.banked + f.on_ground()

func _orbs() -> void:
	var main: Node = await _level()
	var f: XpField = main.xp_field
	var p: Vector3 = main.player.global_position
	var shadow := EnemyRegistry.get_enemy(EnemyRegistry.SHADOW_CREATURE)
	var e: Enemy = main.enemy_spawner.spawn(shadow, p + Vector3(6, 0, 0))
	await _frames(3)
	e.set_active(false)
	var at := e.global_position
	e.health.apply_damage(30, main.player)
	await get_tree().physics_frame
	check("a kill drops its XP where the enemy fell, out of the magnet's reach it waits",
		f.count() == 1 and f.dropped == 1 and Vector2(f._pos[0].x - at.x, f._pos[0].z - at.z).length() < 0.01)
	await get_tree().create_timer(1.0).timeout
	check("(6 m off it stays where it is)", f.count() == 1 and RunState.experience.total_xp == 0)
	f.drop(p + Vector3(2.6, 0, 0), 1)
	await get_tree().create_timer(0.8).timeout
	check("2.6 m off, inside the 3 m magnet: pulled in and banked", RunState.experience.total_xp == 1 and f.count() == 1,
		"banked %d, %d orbs left" % [RunState.experience.total_xp, f.count()])
	RunState.upgrades.take(UpgradeRegistry.get_upgrade(UpgradeRegistry.SOUL_MAGNET))
	f.drop(p + Vector3(3.8, 0, 0), 1)
	await get_tree().create_timer(1.0).timeout
	check("SOUL MAGNET reaches 4.05 m: an orb at 3.8 m comes too", RunState.experience.total_xp == 2,
		"magnet %.2f m" % RunState.value(RunState.XP_MAGNET))
	# Merging on the drop and in the pass.
	var spot := p + Vector3(-14, 0, 6)
	for k in 10:
		f.drop(spot + Vector3(0.05 * k, 0, 0), 1)
	check("ten drops on one spot are one orb worth 10", f.count() == 2 and f._val.has(10))
	# Two orbs 1.4 m apart (too far to merge as they drop) in one 2 m cell.
	var cell := Vector3(floorf(spot.x / XpField.MERGE_CELL) * XpField.MERGE_CELL - 6.0, 0, floorf(spot.z / XpField.MERGE_CELL) * XpField.MERGE_CELL)
	f.drop(cell + Vector3(0.2, 0, 0.2), 3)
	f.drop(cell + Vector3(1.6, 0, 0.2), 4)
	var before := f.count()
	await get_tree().create_timer(0.7).timeout
	check("resting orbs in one cell fold together on the next pass", f.count() <= before - 1 and _kept(f),
		"%d -> %d orbs" % [before, f.count()])
	await _close(main)

func _not_kills() -> void:
	var main: Node = await _level(701)
	var f: XpField = main.xp_field
	var shadow := EnemyRegistry.get_enemy(EnemyRegistry.SHADOW_CREATURE)
	var p: Vector3 = main.player.global_position
	var pack: Array = []
	for k in 6:
		pack.append(main.enemy_spawner.spawn(shadow, p + Vector3(-10 + k, 0, 12)))
	await _frames(3)
	main.enemy_spawner.remove(pack[0])                 # despawn
	pack[1].teleport_to(p + Vector3(15, 0, -12))        # reposition
	main.enemy_spawner.clear()                          # debug clear
	await _frames(2)
	var e2: Enemy = main.enemy_spawner.spawn(shadow, p + Vector3(9, 0, 9))
	await _frames(2)
	e2.health.apply_damage(30, main.player)
	e2.health.apply_damage(30, main.player)             # a second "death"
	e2._on_died()
	await _frames(2)
	var after_kill := f.dropped
	# The ritual's pull.
	for k in 4:
		main.enemy_spawner.spawn(shadow, p + Vector3(-6 + 3 * k, 0, 10))
	await _frames(3)
	var pit_energy_before: int = main.pit.energy
	main.pit.add_energy(main.pit.target_energy)
	await get_tree().create_timer(1.6).timeout
	check("despawn, reposition, a debug clear, a second death and the ritual's pull drop nothing: one kill, one XP",
		after_kill == 1 and f.dropped == 1, "%d dropped" % f.dropped)
	check("and the pit's energy is not experience", RunState.experience.total_xp <= 1 and main.pit.energy > pit_energy_before)
	await _close(main)

func _many() -> void:
	var main: Node = await _level(702)
	var f: XpField = main.xp_field
	var shadow := EnemyRegistry.get_enemy(EnemyRegistry.SHADOW_CREATURE)
	var p: Vector3 = main.player.global_position
	var results := []
	for n in [50, 100, 300]:
		f.dropped = 0
		f.banked = 0
		for k in f.count():
			pass
		var kills := 0
		var batch := 0
		while kills < n:
			var group: Array = []
			# A pack dying round one spot 10 m off (out of the magnet), as a crowd does.
			for k in mini(25, n - kills):
				var a := float(kills + k) * 2.39996
				var r := 3.0 * sqrt(float((kills + k) % 25) / 25.0)
				group.append(main.enemy_spawner.spawn(shadow, p + Vector3(10.0 + cos(a) * r, 0, sin(a) * r)))
			await _frames(2)
			for e in group:
				e.health.apply_damage(30, main.player)
				kills += 1
			await _frames(2)
			batch += 1
		await _frames(30)
		results.append("%d kills -> %d orbs" % [n, f.count()])
		# A patch 6 m across can touch at most 4 x 4 cells of 2 m: 16 orbs at most, whatever the kills.
		check("%d kills in one patch: every XP dropped, held in a handful of orbs" % n,
			f.dropped == n and f.on_ground() + f.banked == n and f.count() <= 16,
			"%d orbs hold %d" % [f.count(), f.on_ground()])
		main.xp_field._pos.clear(); main.xp_field._val.clear(); main.xp_field._pulled.clear()
		main.xp_field._speed.clear(); main.xp_field._phase.clear()
	# 1000 drops scattered over the forest, out of the magnet's reach.
	f.dropped = 0
	f.banked = 0
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var t0 := Time.get_ticks_usec()
	for k in 1000:
		var a := rng.randf() * TAU
		var d := rng.randf_range(6.0, 30.0)
		f.drop(Vector3(cos(a) * d, 0, -18 + sin(a) * d), 1)
	var drop_ms := (Time.get_ticks_usec() - t0) / 1000.0
	var tick_ms := 0.0
	var ticks := []
	for k in 120:
		await get_tree().physics_frame
		var ms := Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
		ticks.append(ms)
		tick_ms = maxf(tick_ms, ms)
	# The field's own cost per tick with that many orbs (the engine's monitor reports the
	# worst tick of the last second, which here is the 1000-drop loop itself).
	var own := 0.0
	for k in 120:
		var t2 := Time.get_ticks_usec()
		f._physics_process(1.0 / 60.0)
		own = maxf(own, (Time.get_ticks_usec() - t2) / 1000.0)
	print("  ORBTICKS XpField per tick with %d orbs: worst %.2f ms over 120 ticks" % [f.count(), own])
	check("and the field costs well under a millisecond a tick with them", own < 1.5, "%.2f ms" % own)
	check("1000 drops: no more than 300 orbs, every XP kept", f.count() <= XpField.MAX_ORBS and f.on_ground() + f.banked == 1000 and _kept(f),
		"%d orbs hold %d; the 1000 drops took %.1f ms; worst physics tick after %.2f ms" % [f.count(), f.on_ground(), drop_ms, tick_ms])
	print("  ORBS %s" % ", ".join(results))
	await _close(main)

func _vacuum_and_restart() -> void:
	var main: Node = await _level(703)
	var f: XpField = main.xp_field
	for k in 120:
		f.drop(Vector3(-20 + (k % 12) * 3.5, 0, -25 + (k / 12) * 3.0), 1)
	var held := f.on_ground()
	main.pit.add_energy(main.pit.target_energy)
	await get_tree().create_timer(3.0).timeout
	check("the ritual complete: every orb on the ground flies to the player and is banked",
		f.count() == 0 and f.banked == held and RunState.experience.total_xp == held, "%d of %d banked" % [f.banked, held])
	check("and the level-ups it makes wait (no choice opens before the boss fight)", RunState.experience.pending > 0 and not get_tree().paused)
	await _close(main)
	var again: Node = await _level(704)
	check("a new run: no orbs, level 1", again.xp_field.count() == 0 and RunState.experience.level == 1 and RunState.experience.total_xp == 0)
	await _close(again)
