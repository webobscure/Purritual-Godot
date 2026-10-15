extends Node3D
## Matched D3/D4 window load: 100 enemies, 8/11 cats, XP, two weapons, Leash, one decoy.
## Shared unchanged with archived D3; only --harmony=1 creates the instrumented effect.
## -- --flights=0 is the baseline. Flights=1/4 cycles flight clocks in this harness only
## to keep the measured population fixed; real arrivals are covered by integration tests.
const MAIN := preload("res://scenes/world/ritual_clearing.tscn")
var main: Node
var frame_ms: Array[float] = []
var physics_ms: Array[float] = []
var requested_flights := 0
var upgraded := false
var use_harmony := false
var cat_count := 8

func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--flights="):
			requested_flights = int(arg.get_slice("=", 1))
		if arg == "--upgrades=1": upgraded = true
		if arg == "--harmony=1": use_harmony = true
		if arg.begins_with("--cats="): cat_count = int(arg.get_slice("=", 1))
	RunState.requested_seed = 2026
	RunState.requested_mode = RunState.Mode.RUN
	main = MAIN.instantiate()
	add_child(main)
	while main.flow.state_name() != "HUNT":
		await get_tree().physics_frame
	main.waves.active = false
	main.spawner.set_enabled(false)
	main.enemy_spawner.clear()
	main.level_up.process_mode = Node.PROCESS_MODE_DISABLED
	main.blessing_screen.process_mode = Node.PROCESS_MODE_DISABLED
	main.modals.process_mode = Node.PROCESS_MODE_DISABLED
	main.player.global_position = Vector3(0, 0, 3)
	main.player.health.grant_invulnerability(1e12)
	for c in get_tree().get_nodes_in_group("cats"):
		c.queue_free()
	await get_tree().physics_frame
	for i in cat_count:
		main.spawner.spawn_one(CatRegistry.get_species(CatRegistry.NORMAL))
	var enemies: Array = main.enemy_spawner.spawn_group(EnemyRegistry.get_enemy(EnemyRegistry.SHADOW_CREATURE), 100)
	for e in enemies:
		e.health.grant_invulnerability(1e12)
	RunState.upgrades.take(UpgradeRegistry.get_upgrade(UpgradeRegistry.SPIRIT_BOLT))
	RunState.upgrades.take(UpgradeRegistry.get_upgrade(UpgradeRegistry.ORBITING_SIGIL))
	for i in 40:
		main.xp_field.drop(Vector3(cos(i * 2.4) * 10, 0, 20 + sin(i * 2.4) * 10), 1)
	for i in 180:
		await get_tree().physics_frame
	var leash: Node = main.get_node_or_null("SpectralLeash")
	if leash != null:
		leash.state.unlocked = true # instrumented inventory; gameplay unlock is tested separately
		leash.state.charges = 2
		if upgraded:
			# Worst-case config only, beyond the three post-unlock choices of a real run.
			RunState.blessings.take(BlessingRegistry.get_blessing(BlessingRegistry.SCENT_OF_THE_OFFERED))
			for id in [&"spectral_reach", &"soul_reservoir", &"phantom_current"]:
				var d := BlessingRegistry.get_blessing(id)
				if d != null:
					for level in d.max_level: RunState.blessings.take(d)
	if requested_flights > 0 and leash != null:
		for i in requested_flights:
			var c: Node3D = get_tree().get_nodes_in_group("cats")[i]
			c.global_position = Vector3(i * 0.6, 0, 38)
			c.state = c.State.TIRED
			var token := {"run": RunState.run_number, "serial": c.serial, "nonce": 1000 + i}
			if c.reserve_leash(token):
				leash._start_flight(c, token)
	# Two comparable near-pit actors; cooldowns keep the fixed-load spell alive.
	for i in 2:
		enemies[i].teleport_to(Vector3(4.5, 0, -2.0 + i))
		enemies[i]._cooldown = 1e12
	var harmony: Node = main.get("harmony") if "harmony" in main else null
	if use_harmony and harmony != null:
		harmony.state.unlocked = true
		harmony.state.ready = true # load inventory only; real Ledger path tested separately
		harmony.try_activate(Vector2.INF, Vector3.RIGHT)
	var memory_before := Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0
	var previous := Time.get_ticks_usec()
	for i in 600:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		frame_ms.append(float(now - previous) / 1000.0)
		if use_harmony and harmony != null:
			# Harness-only repeated inventory when struck: always one bounded live visual.
			if not harmony.decoy.is_active():
				harmony.state.ready = true
				harmony.try_activate(Vector2.INF, Vector3.RIGHT)
			harmony.decoy.left = 3.0
		previous = now
		physics_ms.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
		if leash != null:
			for f in leash.flights:
				if f["elapsed"] > f["duration"] * 0.8:
					f["elapsed"] = f["duration"] * 0.2
	frame_ms.sort()
	physics_ms.sort()
	var live_flights: int = leash.flights.size() if leash != null else 0
	var valid: bool = live_flights == requested_flights and main.enemy_spawner.alive_count() == 100 and get_tree().get_nodes_in_group("cats").size() == cat_count and main.xp_field.count() > 0
	print("HARMONY_LOAD flights=%d active=%d frames=%d p99_ms=%.3f physics_mean_ms=%.3f physics_p99_ms=%.3f memory_mb=%.3f memory_growth_mb=%.3f enemies=%d cats=%d xp=%d" % [requested_flights, live_flights, frame_ms.size(), frame_ms[593], _mean(physics_ms), physics_ms[593], Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0 - memory_before, main.enemy_spawner.alive_count(), get_tree().get_nodes_in_group("cats").size(), main.xp_field.count()])
	if use_harmony:
		valid = valid and harmony != null and harmony.decoy.is_active() and harmony.targets.size() <= 2
	print("checks: 1    failures: %d\nRESULT: %s" % [0 if valid else 1, "ALL PASS" if valid else "FAILURES PRESENT"])
	TestExit.quit(get_tree(), 0 if valid else 1)

func _mean(samples: Array[float]) -> float:
	var sum := 0.0
	for s in samples:
		sum += s
	return sum / samples.size()
