class_name PilgrimCenserJourneyTree
extends "res://tests/forest_rootsnarer_journey.gd"
## The configured F5 scene, actual first-run UI, card choice and walking controls.
## Fixtures: quiet waves, one frozen hostile and one tired cat for contact checks,
## wall to measure real blocked motion. No direct weapon placement or damage.
const CENSER := &"pilgrim_censer"

func _journey() -> void:
	if not expect(_isolated(), "isolated real F5 Censer journey"): return
	var seed_id := 42 if OS.get_cmdline_user_args().has("--run-seed=42") else 83
	root.size = Vector2i(850,480) if seed_id == 42 else Vector2i(1280,720)
	await ticks(3)
	_game = await arrival(MAIN)
	if not is_instance_valid(_game): return
	var guide := get_first_node_in_group("first_run_guide")
	var lng := root.get_node("Language")
	var lang := "ru" if seed_id == 42 else "en"
	if lng.current != lang and not await click(guide._language): return
	if not await click(guide._skip) or not await hunt(_game): return
	_p = _game.player
	_world = root.get_node("World")
	_registry = load("res://scripts/enemy/enemy_registry.gd")
	var run := root.get_node("RunState")
	var upgrades: Script = load("res://scripts/progression/upgrade_registry.gd")
	var card: Resource = upgrades.get_upgrade(CENSER)
	if not expect(card != null and upgrades.all().size() == 15 and not upgrades.all().has(card), "first functional rank registered without changing ordinary deck"): return
	_game.waves.active = false
	_game.enemy_spawner.clear()
	_game.spawner.set_enabled(false)
	for c: Node in get_nodes_in_group("cats"): c.queue_free()
	_p.auto_attack = false
	# Inject the XP threshold and a staged one-card pool for the test only.
	# Actual level-up screen and key choice take the real UpgradeDefinition.
	run.upgrades.pool = func() -> Array: return [card]
	run.experience.add_xp(run.experience.to_next())
	for i in 45:
		if _game.level_up.is_open(): break
		await ticks(1)
	if not expect(paused and _game.level_up.is_open() and _game.level_up.offers[0] == card, "actual level-up screen receives staged card"): return
	await key(KEY_1)
	var w: Node = _p.weapons.weapon(CENSER)
	if not expect(not paused and is_instance_valid(w) and run.upgrades.level_of(CENSER) == 1, "real choice installs first rank and resumes"): return
	run.upgrades.pool = upgrades.all
	await ticks(120)
	if not expect(w.active_count() == 0 and w.deployments == 0 and w.hits == 0, "standing cannot create a mark"): return
	var origin := _p.global_position
	var dir := Vector2.ZERO
	for candidate in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
		if _world.is_free(origin + xyz(candidate * 4.0), 0.65) and _world.segment_clear(origin, origin + xyz(candidate * 4.0), 0.65):
			dir = candidate
			break
	if not expect(dir != Vector2.ZERO, "clear stock starting walk chosen"): return
	movement(xyz(dir))
	await ticks(35)
	_stop_moving()
	var moved := _p.global_position.distance_to(origin)
	var deployed: int = w.deployments
	if not expect(deployed >= 2 and deployed == floori(moved + 0.002) and deployed <= 5, "real walking %.3fm makes %d marks" % [moved, deployed]): return
	var mark: Dictionary = {}
	for m in w.marks:
		if m.active and (mark.is_empty() or int(m.serial) < int(mark.serial)):
			mark = m
	if not expect(not mark.is_empty() and mark.node.is_visible_in_tree() and absf(origin.distance_to(mark.at) - 1.0) < 0.03, "first visible world-fixed ember exactly one metre along travelled path"): return
	await key(KEY_ESCAPE)
	var ttl: float = mark.life
	var pos: Vector3 = mark.node.global_position
	await ticks(50)
	if not expect(paused and mark.life == ttl and mark.node.global_position == pos and w.deployments == deployed, "actual ESC pause freezes life and visible world glyph"): return
	await key(KEY_ESCAPE)
	var enemy: Node3D = _game.enemy_spawner.spawn(_registry.get_enemy(&"shadow_creature"), mark.at)
	if not expect(is_instance_valid(enemy), "real hostile placed in path for contact"): return
	enemy.set_physics_process(false)
	var hp: int = enemy.health.hp
	var species: Script = load("res://scripts/cat/cat_registry.gd")
	var cat: Node3D = _game.spawner._spawn_at(mark.at, species.get_species(&"fat_cat"))
	cat.state = cat.State.TIRED
	cat._tired_ms = 100000
	cat.set_physics_process(false)
	var xp_before: int = run.experience.xp
	await ticks(3)
	if not expect(enemy.health.hp == hp - 7 and w.hits == 1 and not mark.active, "real Health accepts 7 and consumes that ember once"): return
	await ticks(20)
	if not expect(w.hits == 1 and enemy.health.hp == hp - 7 and cat.is_available() and run.experience.xp == xp_before, "same-target gap, cat and XP untouched"): return
	_game.enemy_spawner.remove(enemy)
	await ticks(100)
	if not expect(w.active_count() == 0 and w.deployments == deployed, "standing expires all previous marks; never refreshes them"): return
	# Real Shift without movement input cannot lay new marks.
	await key(KEY_SHIFT)
	await ticks(60)
	if not expect(w.deployments == deployed and w.active_count() == 0, "dash and post-dash overspeed produce no embers"): return
	# Catch the same ordinary fat cat through E, then measure carried motion.
	if not expect(await _walk(_p, PackedVector2Array([Vector2(cat.global_position.x, cat.global_position.z)]), false), "walk physically back to test cat"): return
	await key(KEY_E)
	for i in 120:
		if _p.is_carrying(): break
		await ticks(1)
	if not expect(_p.is_carrying() and cat.get_parent() == _p.carry_anchor, "actual E captures the same cat"): return
	await ticks(100)
	var before: int = w.deployments
	origin = _p.global_position
	movement(xyz(dir))
	await ticks(45)
	_stop_moving()
	moved = _p.global_position.distance_to(origin)
	if not expect(moved >= 1.0 and w.deployments - before == floori(moved + 0.002) and _p.is_carrying(), "same carried cat: marks follow actual shortened %.3fm walk" % moved): return
	# Terminal and replay clear the old context without carrying damage/gear over.
	_p.health._invuln_left = 0.0
	_p.health.apply_damage(1000)
	if not expect(_game.flow.state_name() == "DEFEAT" and w.active_count() == 0 and w.walked == 0.0, "actual defeat clears all marks and partial distance immediately"): return
	var old_run: int = run.run_number
	if not expect(run.replay_clearing(seed_id), "actual same-clearing replay accepted"): return
	await ticks(12)
	_game = await arrival(MAIN)
	if _game == null or not await hunt(_game): return
	if not expect(run.run_number != old_run and run.upgrades.level_of(CENSER) == 0 and _game.player.weapons.weapon(CENSER) == null, "new F5 hunt has no prior Censer, marks or upgrades"): return
	print("checks: %d    failures: 0\nRESULT: ALL PASS (%d)" % [checks, seed_id])
	quit(0)
