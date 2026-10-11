extends Node3D
## Load: Shadow Creatures converging on the player in the shipped RUN scene, out in the
## forest where the obstacles are, measuring the engine's physics step (which includes
## every enemy's _physics_process) per tick. 0, 1, 20, 50 and 100 enemies; and 200 with
## and without enemy-enemy body collisions, printed for comparison only. Because the pack
## already keeps apart by steering, its bodies seldom touch, and switching their mutual
## collisions on costs 1-2 ms at 200 — the same size as run-to-run noise, so it is not a
## pass/fail check. (The audit's stand-ins, which did not steer apart, cost 13-27 ms at
## 300 with mutual collisions.) Enemies stay out of each other's bodies for the design's
## sake as much as the cost: a pack must not shove itself, the player or the cats about.
##
## The brief's figure is "about 4 ms per tick for 100", in a real window. This gate runs
## headless, where the number is higher for a reason that is not the enemies' logic:
## measured on an M4, 100 enemies held still with their scripts off cost 3.0-3.5 ms of
## "physics" headless but 1.4 ms in a window, and 0.7-1.1 ms either way with their models
## hidden — headless, the dummy renderer's work for every mesh instance lands inside the
## physics step. So headless 100 enemies measure ~6 ms where a window measures ~2.7 ms.
## The gate is 8 ms headless: it catches a regression in what enemies do each tick
## without failing on that fixed headless overhead or on a busy machine's jitter.

const MAIN := preload("res://scenes/world/ritual_clearing.tscn")
const FRAMES := 300

var checks: int = 0
var failures: int = 0
var _main: Node

func check(name: String, condition: bool, detail: String = "") -> void:
	checks += 1
	if not condition:
		failures += 1
	print("  [%s] %s%s" % ["PASS" if condition else "FAIL", name, ("   " + detail) if detail != "" else ""])

func _ready() -> void:
	print("=== ENEMY LOAD ===")
	RunState.requested_mode = RunState.Mode.RUN
	RunState.requested_seed = 2026
	_main = MAIN.instantiate()
	add_child(_main)
	while _main.flow.state_name() != "HUNT":
		await get_tree().process_frame
	_main.spawner.set_enabled(false)
	# The count is set by hand here: no waves (Stage B's WaveDirector would add its own).
	_main.waves.active = false
	_main.enemy_spawner.clear()
	for c in get_tree().get_nodes_in_group("cats"):
		c.queue_free()
	_main.player.control_enabled = false
	_main.player.global_position = Vector3(0, 0, 20)
	_main.player.get_node("Health").grant_invulnerability(1e12)
	var shadow := EnemyRegistry.get_enemy(EnemyRegistry.SHADOW_CREATURE)
	var results := {}
	for n in [0, 1, 20, 50, 100]:
		results[n] = await _measure(shadow, n, false)
	var apart: Array = await _measure(shadow, 200, false)
	var mutual: Array = await _measure(shadow, 200, true)
	for n in results:
		print("  LOAD %3d enemies: physics %.2f ms/tick (p95 %.2f), alive %d" % [n, results[n][0], results[n][1], results[n][2]])
	print("  LOAD 200 enemies apart: physics %.2f ms/tick (p95 %.2f)" % [apart[0], apart[1]])
	print("  LOAD 200 enemies colliding with each other: physics %.2f ms/tick (p95 %.2f)" % [mutual[0], mutual[1]])
	check("100 Shadow Creatures stay within the headless physics gate (8 ms; ~2.7 ms in a window)",
		results[100][0] <= 8.0, "%.2f ms against %.2f with none" % [results[100][0], results[0][0]])
	check("every enemy measured was alive and in the world", results[100][2] == 100 and results[50][2] == 50)
	RunState.requested_seed = -1
	print("\n=================================")
	print("checks: %d    failures: %d" % [checks, failures])
	print("RESULT: %s" % ("ALL PASS" if failures == 0 else "FAILURES PRESENT"))
	print("=================================")
	TestExit.quit(get_tree(), 0 if failures == 0 else 1)

func _measure(shadow: EnemyDefinition, n: int, mutual: bool) -> Array:
	_main.enemy_spawner.clear()
	await get_tree().physics_frame
	await get_tree().physics_frame
	var pack: Array = _main.enemy_spawner.spawn_group(shadow, n)
	if mutual:
		for e in pack:
			e.collision_mask = 1 | (1 << 6)
	# Let them rise, notice and close in before measuring.
	for i in 120:
		await get_tree().physics_frame
	var samples := []
	for i in FRAMES:
		await get_tree().physics_frame
		samples.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
	samples.sort()
	var avg := 0.0
	for s in samples:
		avg += s
	avg /= samples.size()
	return [avg, samples[int(samples.size() * 0.95)], get_tree().get_nodes_in_group("enemies").size()]
