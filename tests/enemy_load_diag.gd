extends Node3D
## D13-C3.2 diagnostics for ENEMY LOAD (not a test, not registered in run_all_tests.sh).
## The same scenario as tests/enemy_load_test.gd — shipped RUN scene, seed 2026, player at
## (0,0,20), waves/spawner off, cats removed, 120 warm-up ticks, 300 sampled ticks — but it
## keeps every tick's sample instead of the mean, adds a wall-clock interval and the
## process-frame count per tick, and, after the unchanged measurement, isolates parts of
## the cost at 100 enemies by switching things off for THIS diagnostic run only:
##   scripts_off   every enemy's _physics_process off (bodies stay, nothing moves)
##   views_hidden  every enemy's ModelRoot hidden (the headless dummy renderer's share)
##   both          both of the above
## Production code is not modified. Usage:
##   Godot --headless --path . --scene res://tests/enemy_load_diag.tscn -- --out=/abs/file.json
const MAIN := preload("res://scenes/world/ritual_clearing.tscn")
const FRAMES := 300
var _main: Node
var out := ""

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
	RunState.requested_mode = RunState.Mode.RUN
	RunState.requested_seed = 2026
	_main = MAIN.instantiate()
	add_child(_main)
	while _main.flow.state_name() != "HUNT":
		await get_tree().process_frame
	_main.spawner.set_enabled(false)
	_main.waves.active = false
	_main.enemy_spawner.clear()
	for c in get_tree().get_nodes_in_group("cats"):
		c.queue_free()
	_main.player.control_enabled = false
	_main.player.global_position = Vector3(0, 0, 20)
	_main.player.get_node("Health").grant_invulnerability(1e12)
	var shadow := EnemyRegistry.get_enemy(EnemyRegistry.SHADOW_CREATURE)
	var report := {"godot": Engine.get_version_info().string, "physics_tps": Engine.physics_ticks_per_second,
		"max_physics_steps_per_frame": Engine.max_physics_steps_per_frame, "headless": DisplayServer.get_name(),
		"runs": []}
	# 1. The unchanged scenario, every count, raw samples.
	for n in [0, 1, 20, 50, 100]:
		report.runs.append(await _measure(shadow, n, false, ""))
	report.runs.append(await _measure(shadow, 200, false, ""))
	report.runs.append(await _measure(shadow, 200, true, ""))
	# 2. Isolation at 100 (diagnostic only).
	for mode in ["scripts_off", "views_hidden", "both"]:
		report.runs.append(await _measure(shadow, 100, false, mode))
	for r in report.runs:
		print("DIAG n=%3d mutual=%s mode=%-12s mean %.2f p50 %.2f p95 %.2f max %.2f  ticks>8ms %d  frames/tick %.2f" % [
			r.n, r.mutual, r.mode, r.mean, r.p50, r.p95, r.max, r.over8, r.frames_per_tick])
	if not out.is_empty():
		var f := FileAccess.open(out, FileAccess.WRITE)
		f.store_string(JSON.stringify(report))
		f.close()
	print("DIAG_DONE")
	get_tree().quit(0)

func _measure(shadow: EnemyDefinition, n: int, mutual: bool, mode: String) -> Dictionary:
	_main.enemy_spawner.clear()
	await get_tree().physics_frame
	await get_tree().physics_frame
	var pack: Array = _main.enemy_spawner.spawn_group(shadow, n)
	if mutual:
		for e in pack:
			e.collision_mask = 1 | (1 << 6)
	for i in 120:
		await get_tree().physics_frame
	if mode in ["scripts_off", "both"]:
		for e in pack: e.set_physics_process(false)
	if mode in ["views_hidden", "both"]:
		for e in pack: e.model_root.visible = false
	await get_tree().physics_frame
	var samples := []
	var wall := []
	var frames_start := Engine.get_process_frames()
	var last := Time.get_ticks_usec()
	for i in FRAMES:
		await get_tree().physics_frame
		samples.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
		var now := Time.get_ticks_usec()
		wall.append((now - last) / 1000.0)
		last = now
	var frames := Engine.get_process_frames() - frames_start
	var sorted := samples.duplicate()
	sorted.sort()
	var mean := 0.0
	var over8 := 0
	for s in samples:
		mean += s
		if s > 8.0: over8 += 1
	mean /= samples.size()
	if mode in ["scripts_off", "both"]:
		for e in pack: e.set_physics_process(true)
	if mode in ["views_hidden", "both"]:
		for e in pack: e.model_root.visible = true
	return {"n": n, "mutual": mutual, "mode": mode, "mean": mean, "p50": sorted[FRAMES / 2], "p95": sorted[int(FRAMES * .95)],
		"max": sorted[-1], "over8": over8, "frames_per_tick": float(frames) / FRAMES, "alive": get_tree().get_nodes_in_group("enemies").size(),
		"samples": samples, "wall_ms": wall}
