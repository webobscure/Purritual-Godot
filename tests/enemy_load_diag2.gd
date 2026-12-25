extends Node3D
## D13-C3.2 diagnostics, part 2 (not a test). Same ENEMY LOAD scenario and seed.
## A. True per-tick cost: two bracket nodes, the first and the last to run _physics_process
##    each tick, time the window in which every node's _physics_process runs (enemy
##    scripts, their move_and_slide queries, views, player, camera...). Measured for every
##    tick, not Performance's once-a-second value.
## B. Parts of one enemy's tick, each timed by calling the same production function
##    directly many times on the live pack (scripts paused for the duration): World.steer,
##    _separation (with its grid rebuild), EnemyView.update, move_and_slide.
## Usage: Godot --headless --path . --scene res://tests/enemy_load_diag2.tscn -- --out=/abs.json
const MAIN := preload("res://scenes/world/ritual_clearing.tscn")
const FRAMES := 300
var _main: Node
var out := ""
var _first: Node
var _last: Node
var _t0 := 0
var window_us: Array = []

class Bracket extends Node:
	var on_tick: Callable
	func _physics_process(_d: float) -> void:
		on_tick.call()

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
	_first = Bracket.new()
	_first.process_physics_priority = -1000000
	_first.on_tick = func() -> void: _t0 = Time.get_ticks_usec()
	add_child(_first)
	_last = Bracket.new()
	_last.process_physics_priority = 1000000
	_last.on_tick = func() -> void: window_us.append(Time.get_ticks_usec() - _t0)
	add_child(_last)
	var shadow := EnemyRegistry.get_enemy(EnemyRegistry.SHADOW_CREATURE)
	var report := {"godot": Engine.get_version_info().string, "runs": [], "parts": {}}
	for n in [0, 20, 50, 100, 200]:
		report.runs.append(await _measure(shadow, n))
	report.parts = await _parts(shadow)
	for r in report.runs:
		print("DIAG2 n=%3d callbacks window per tick: mean %.3f p50 %.3f p95 %.3f p99 %.3f max %.3f ms; ticks>8ms %d; monitor(mean of 1/s values) %.2f" % [
			r.n, r.mean, r.p50, r.p95, r.p99, r.max, r.over8, r.monitor_mean])
	for k in report.parts:
		print("DIAG2 part %-26s %s" % [k, report.parts[k]])
	if not out.is_empty():
		var f := FileAccess.open(out, FileAccess.WRITE)
		f.store_string(JSON.stringify(report))
		f.close()
	print("DIAG2_DONE")
	get_tree().quit(0)

func _measure(shadow: EnemyDefinition, n: int) -> Dictionary:
	_main.enemy_spawner.clear()
	await get_tree().physics_frame
	await get_tree().physics_frame
	_main.enemy_spawner.spawn_group(shadow, n)
	for i in 120:
		await get_tree().physics_frame
	window_us.clear()
	var monitor := []
	for i in FRAMES:
		await get_tree().physics_frame
		monitor.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
	var ms: Array = window_us.slice(window_us.size() - FRAMES).map(func(u: int) -> float: return u / 1000.0)
	var s := ms.duplicate()
	s.sort()
	var mean := 0.0
	var over8 := 0
	for v in ms:
		mean += v
		if v > 8.0: over8 += 1
	var mm := 0.0
	for v in monitor: mm += v
	return {"n": n, "mean": mean / ms.size(), "p50": s[s.size() / 2], "p95": s[int(s.size() * .95)], "p99": s[int(s.size() * .99)],
		"max": s[-1], "over8": over8, "monitor_mean": mm / monitor.size(), "ticks_ms": ms, "monitor": monitor}

## Each production function the enemy tick calls, timed on the live pack of 100.
func _parts(shadow: EnemyDefinition) -> Dictionary:
	_main.enemy_spawner.clear()
	await get_tree().physics_frame
	var pack: Array = _main.enemy_spawner.spawn_group(shadow, 100)
	for i in 120:
		await get_tree().physics_frame
	for e in pack: e.set_physics_process(false)
	await get_tree().physics_frame
	var player: Node3D = _main.player
	var res := {}
	var reps := 20
	var t := Time.get_ticks_usec()
	for r in reps:
		for e: Enemy in pack:
			var to: Vector3 = player.global_position - e.global_position
			to.y = 0.0
			World.steer(e.global_position, to, e.definition.body_radius(), 1.8)
	res["World.steer"] = _per(t, reps * pack.size())
	t = Time.get_ticks_usec()
	for r in reps:
		Enemy._crowd_frame = -1
		for e: Enemy in pack:
			e._push_frame = -1
			e._ticks = 2 * r + (e.serial % 2)      # the parity that recomputes
			e._separation()
	res["_separation (+grid)"] = _per(t, reps * pack.size())
	t = Time.get_ticks_usec()
	for r in reps:
		for e: Enemy in pack:
			e._view.update(e, 1.0 / 60.0)
	res["EnemyView.update"] = _per(t, reps * pack.size())
	t = Time.get_ticks_usec()
	for r in reps:
		for e: Enemy in pack:
			e.velocity = Vector3.ZERO
			e.move_and_slide()
	res["move_and_slide (still)"] = _per(t, reps * pack.size())
	t = Time.get_ticks_usec()
	for r in reps:
		for e: Enemy in pack:
			e._ticks += 1
			e._physics_process(1.0 / 60.0)
	res["whole _physics_process"] = _per(t, reps * pack.size())
	res["steer calls per enemy tick"] = 1.0 / maxf(1, shadow.steer_every_frames)
	res["separation recomputes per enemy tick"] = 0.5
	for e in pack: e.set_physics_process(true)
	return res

func _per(t: int, calls: int) -> String:
	var us := Time.get_ticks_usec() - t
	return "%.1f us per call (%d calls, %.2f ms total)" % [float(us) / calls, calls, us / 1000.0]
