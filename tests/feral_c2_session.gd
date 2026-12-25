extends Node
## D13-C2 combat session: wraps the existing D13-C dev scene unchanged and drives the
## real player ONLY through Input actions (move / dash / attack toggle via auto_attack),
## then records per-tick telemetry of every Feral presentation. It never moves bodies,
## schedules damage, or edits AI. Player death -> the standard RunState.restart_run().
##   -- --count=1|6 --session-seconds=N --out=/abs/telemetry.json [--measure] [--probe-r]
## (not --seconds: the wrapped scene reads that itself and would quit each life early.)
## --measure: per-frame CPU timings for transitions (no MovieWriter in that run).
## --respawn-immediate: the first D13-C2 scenario (a cleared pack is replaced at once,
##   cutting the last death clips short); the A/B close-ups were found and taken in it.
## --probe-r: at 3 s presses the dev scene's R key once (D13-C2 restart check).
## --closeup=serial:t0:t1:dir --closeup-out=/abs/dir: a second camera (its own SubViewport on
##   the same world; the game camera is untouched) frames that enemy from the side and saves
##   one PNG per physics tick in [t0, t1] (session time), named by tick time.
## --closeup-rig=ox:oy:oz:fov --closeup-size=WxH: D13-C3.5 3/4 view for that close-up camera,
##   a fixed world offset from the enemy (no turning with the body), the project's 3D MSAA.
##   Without them the close-up is the D13-C3 side view, unchanged.
const PREVIEW := preload("res://scenes/dev/feral_combat_preview.tscn")
const RUN_SPEED := 1.3953488372093024
const FEET := ["FL", "FR", "HL", "HR"]

## Survives RunState.restart_run() (a scene reload): the session's clock and records.
static var session := {}

var preview: Node3D
var count := 6
var seconds := 60.0
var out := ""
var measure := false
var probe_r := false
var respawn_immediate := false
## D13-C3 A/B switches on the dev layer: c2 (both off), hitfix, turnfix, both.
var variant := ""
var local_t := 0.0
var _dead_for := 0.0
var _dash_release := false
var _prev := {}          # adapter instance id -> last tick snapshot
var _last_us := 0
var _r_done := false
var close_serial := -1
var close_t0 := 0.0
var close_t1 := 0.0
var close_dir := "./"
var _close_vp: SubViewport
var _close_cam: Camera3D
var close_offset := Vector3(0, 0.9, 2.6)
var close_fov := 32.0
var close_size := Vector2i(640, 400)
var close_rig := false

## Waypoints round the start, in the arena (x, z), with what to do on arrival.
## stop: seconds standing still; dash: dash on the way; fight: auto attack on.
const ROUTE := [
	{"to": Vector2(-12, 7), "fight": false},                 # straight flight: pursuit in a line
	{"to": Vector2(-12, 1), "fight": false},                 # 90 deg turn
	{"to": Vector2(-6, 1), "fight": false, "stop": 1.2},     # stop, pack brakes
	{"to": Vector2(-12, 3), "fight": false, "dash": true},   # re-accelerate + reverse + dash through
	{"to": Vector2(-4, 8), "fight": true},                   # turn and engage
	{"to": Vector2(-4, 8), "fight": true, "stop": 3.0},      # stand and trade (dense contact)
	{"to": Vector2(-9, 4), "fight": true, "dash": true},     # dash out of the pack
	{"to": Vector2(-3, 3), "fight": true},
	{"to": Vector2(-3, 3), "fight": true, "stop": 2.5},
	{"to": Vector2(-8, 9), "fight": true},
]

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--count="): count = int(a.get_slice("=", 1))
		if a.begins_with("--session-seconds="): seconds = float(a.get_slice("=", 1))
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
		if a == "--measure": measure = true
		if a == "--probe-r": probe_r = true
		if a == "--respawn-immediate": respawn_immediate = true
		if a.begins_with("--variant="): variant = a.get_slice("=", 1)
		if a.begins_with("--closeup="):
			var c := a.get_slice("=", 1).split(":")
			close_serial = int(c[0])
			close_t0 = float(c[1])
			close_t1 = float(c[2])
		if a.begins_with("--closeup-out="): close_dir = a.trim_prefix("--closeup-out=")
		if a.begins_with("--closeup-rig="):
			var r := a.get_slice("=", 1).split(":")
			close_offset = Vector3(float(r[0]), float(r[1]), float(r[2]))
			close_fov = float(r[3])
			close_rig = true
		if a.begins_with("--closeup-size="):
			var z := a.get_slice("=", 1).split("x")
			close_size = Vector2i(int(z[0]), int(z[1]))
	# A covered window is not redrawn on macOS: captures and close-ups would freeze.
	get_window().always_on_top = true
	if variant != "": Engine.set_meta(&"feral_c3_variant", variant)
	if session.is_empty():
		session = {"t": 0.0, "lives": 0, "route": 0, "route_t": 0.0, "arrive_t": 0.0, "dashed": {}, "ticks": [],
			"events": [], "frames": [], "lives_log": [], "packs": 0, "r_probe": {}}
	session.lives += 1
	preview = PREVIEW.instantiate()
	add_child(preview)
	process_physics_priority = 1000          # after every enemy has moved and posed
	if measure:
		RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	_last_us = Time.get_ticks_usec()
	if close_serial >= 0:
		DirAccess.make_dir_recursive_absolute(close_dir)
		_close_vp = SubViewport.new()
		_close_vp.size = close_size
		if close_rig:
			_close_vp.msaa_3d = get_viewport().msaa_3d
		_close_vp.world_3d = get_viewport().world_3d
		_close_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		add_child(_close_vp)
		_close_cam = Camera3D.new()
		_close_cam.fov = close_fov
		_close_vp.add_child(_close_cam)
		_close_cam.current = true
	session.lives_log.append({"life": session.lives, "start_t": session.t})
	print("C2_LIFE %d start_t %.2f" % [session.lives, session.t])

func _player() -> CharacterBody3D:
	return preview.player

func _physics_process(delta: float) -> void:
	if preview == null or not preview.ready_for_combat:
		return
	local_t += delta
	session.t = float(session.t) + delta
	var p := _player()
	if p.health.is_alive():
		_drive(delta)
	else:
		_release_all()
		_dead_for += delta
		if _dead_for > 2.0:
			session.events.append({"event": "restart_run", "t": session.t})
			_flush_life()
			RunState.restart_run()            # the standard restart (pause menu / R in game)
			return
	# A cleared pack is replaced, as the dev scene's own "6"/"1" key does.
	# ...but only once the last death clips have finished (spawn_pack frees corpses).
	var corpses: int = preview.adapters.filter(func(a) -> bool: return is_instance_valid(a) and a.corpse).size()
	if p.health.is_alive() and preview.spawner.alive_count() == 0 and (corpses == 0 or respawn_immediate) and local_t > 1.0:
		session.packs = int(session.packs) + 1
		session.events.append({"event": "new_pack", "t": session.t})
		preview.spawn_pack(count)
	if probe_r and session.r_probe.is_empty() and float(session.t) > 3.0:
		var ev := InputEventKey.new()
		ev.physical_keycode = KEY_R
		ev.pressed = true
		session.r_probe = {"t": session.t, "pressed": true}
		Input.parse_input_event(ev)
	_record(delta)
	if _close_cam != null:
		_closeup()
	if float(session.t) >= seconds:
		_finish()

func _drive(delta: float) -> void:
	var p := _player()
	var i: int = int(session.route) % ROUTE.size()
	var leg: Dictionary = ROUTE[i]
	session.route_t = float(session.route_t) + delta
	p.auto_attack = bool(leg.get("fight", false))
	var to: Vector2 = leg.to
	var here := Vector2(p.global_position.x, p.global_position.z)
	var d := to - here
	var desired := Vector2.ZERO
	if d.length() >= 0.6:
		desired = d.normalized()
		session.arrive_t = 0.0
	else:
		session.arrive_t = float(session.arrive_t) + delta
		if float(session.arrive_t) >= float(leg.get("stop", 0.0)):
			_next_leg()
			return
	var dash_key := "%d:%d" % [session.lives, session.route]
	if desired != Vector2.ZERO and leg.get("dash", false) and float(session.route_t) > 0.35 and not session.dashed.has(dash_key):
		session.dashed[dash_key] = true
		var e := InputEventAction.new()
		e.action = &"dash"
		e.pressed = true
		Input.parse_input_event(e)
		_dash_release = true
		session.events.append({"event": "player_dash", "t": session.t})
	elif _dash_release:
		var e := InputEventAction.new()
		e.action = &"dash"
		e.pressed = false
		Input.parse_input_event(e)
		_dash_release = false
	if float(session.route_t) > 9.0:            # stuck on an obstacle: next leg
		_next_leg()
	Input.action_press("move_right", maxf(desired.x, 0))
	Input.action_press("move_left", maxf(-desired.x, 0))
	Input.action_press("move_down", maxf(desired.y, 0))
	Input.action_press("move_up", maxf(-desired.y, 0))
	for a in ["move_right", "move_left", "move_down", "move_up"]:
		if Input.get_action_strength(a) <= 0.0: Input.action_release(a)

func _next_leg() -> void:
	session.route = int(session.route) + 1
	session.route_t = 0.0
	session.arrive_t = 0.0
	session.events.append({"event": "leg", "t": session.t, "leg": int(session.route) % ROUTE.size()})

func _release_all() -> void:
	for a in ["move_left", "move_right", "move_up", "move_down", "attack", "dash"]:
		Input.action_release(a)

static func _yaw_of(v: Vector3) -> float:
	return atan2(-v.x, -v.z)

func _record(delta: float) -> void:
	var p := _player()
	var row := {"t": session.t, "life": session.lives, "player": [p.global_position.x, p.global_position.z],
		"alive": preview.spawner.alive_count(), "f": []}
	var us_by_state := {}
	for adapter in preview.adapters:
		if not is_instance_valid(adapter):
			continue
		var pose = adapter.pose
		var id: int = adapter.get_instance_id()
		var enemy: Enemy = adapter.actor if is_instance_valid(adapter.actor) else null
		var fwd: Vector3 = -pose.global_basis.z
		var feet := {}
		for prefix in FEET:
			var w: Vector3 = pose.foot_world(prefix)
			var lock: Vector3 = pose._locks.get(prefix, Vector3.INF)
			feet[prefix] = [w.x, w.y, w.z, pose._locks.has(prefix), pose._stance(prefix),
				[lock.x, lock.y, lock.z] if lock != Vector3.INF else null,
				("dyn" if pose._steps[prefix].get("dynamic", false) else "static %.2f/%.2f" % [pose._steps[prefix].age, pose._steps[prefix].duration]) if pose._steps.has(prefix) else ""]
		var snap := {"id": id, "serial": enemy.serial if enemy != null else -1, "corpse": adapter.corpse,
			"game": enemy.state_name() if enemy != null and not adapter.corpse else "DEAD",
			"visual": String(pose.state), "speed": pose.measured_speed, "yaw": _yaw_of(fwd), "feet": feet,
			"us": pose.sample_us, "overlay": pose.overlay_age, "age": pose.age,
			"clip_pos": pose.player.current_animation_position, "hits_seen": pose.hit_events}
		if enemy != null and not adapter.corpse:
			snap["pos"] = [enemy.global_position.x, enemy.global_position.z]
			snap["aim"] = _yaw_of(enemy.aim_dir())
			snap["strikes"] = enemy.strike_count()
			snap["last_strike"] = enemy.last_strike
			snap["hp"] = enemy.health.hp
			snap["knock"] = enemy._knockback.length()
			if enemy.state == Enemy.State.WINDUP:
				snap["windup"] = enemy.windup_progress()
		row.f.append(snap)
		var key := String(pose.state)
		us_by_state[key] = int(us_by_state.get(key, 0)) + int(pose.sample_us)
	row["us_by_state"] = us_by_state
	session.ticks.append(row)

func _closeup() -> void:
	var target: Node3D = null
	for adapter in preview.adapters:
		if is_instance_valid(adapter) and is_instance_valid(adapter.actor) and adapter.actor.serial == close_serial:
			target = adapter.pose
	if target == null or float(session.t) < close_t0 - 0.2 or float(session.t) > close_t1:
		if target == null and float(session.t) >= close_t0 and float(session.t) <= close_t1:
			print("C2_CLOSEUP_LOST t=%.3f" % float(session.t))
		return
	var at := target.global_position + Vector3(0, 0.35, 0)
	_close_cam.global_position = at + close_offset
	_close_cam.look_at(at)
	if float(session.t) >= close_t0:
		var tick_t := float(session.t)
		var frame := Engine.get_process_frames()
		await RenderingServer.frame_post_draw
		var err := _close_vp.get_texture().get_image().save_png(close_dir.path_join("t%07.3f.png" % tick_t))
		if err != OK or Engine.get_process_frames() != frame + 1:
			print("C2_CLOSEUP_NOTE t=%.3f save=%d frames_waited=%d" % [tick_t, err, Engine.get_process_frames() - frame])

func _process(_delta: float) -> void:
	if not measure or preview == null or not preview.ready_for_combat:
		return
	var now := Time.get_ticks_usec()
	var vp := get_viewport().get_viewport_rid()
	var states := {}
	var corpses := 0
	for adapter in preview.adapters:
		if not is_instance_valid(adapter): continue
		states[String(adapter.pose.state)] = int(states.get(String(adapter.pose.state), 0)) + 1
		if adapter.corpse: corpses += 1
	session.frames.append({"t": session.t, "frame_ms": (now - _last_us) / 1000.0,
		"physics_ms": Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
		"process_ms": Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
		"render_cpu_ms": RenderingServer.viewport_get_measured_render_time_cpu(vp) + RenderingServer.get_frame_setup_time_cpu(),
		"render_gpu_ms": RenderingServer.viewport_get_measured_render_time_gpu(vp),
		"states": states, "corpses": corpses, "alive": preview.spawner.alive_count()})
	_last_us = now

func _flush_life() -> void:
	session.events.append_array(preview.combat_events.map(func(e: Dictionary) -> Dictionary:
		var c := e.duplicate()
		c["life"] = session.lives
		return c))
	var traces := []
	for h in preview.adapter_history:
		traces.append({"life": session.lives, "serial": h.serial, "events": h.events})
	session["adapter_traces"] = session.get("adapter_traces", []) + traces

func _finish() -> void:
	set_physics_process(false)
	set_process(false)
	_release_all()
	_flush_life()
	if not out.is_empty():
		var f := FileAccess.open(out, FileAccess.WRITE)
		f.store_string(JSON.stringify({"count": count, "seconds": session.t, "measure": measure,
			"movie": OS.has_feature("movie"), "input": "automated Input actions (route + dash + auto-attack toggle); not human play",
			"viewport": str(get_viewport().get_visible_rect().size), "lives": session.lives, "packs": session.packs,
			"r_probe": session.r_probe, "events": session.events, "lives_log": session.lives_log,
			"adapter_traces": session.get("adapter_traces", []), "ticks": session.ticks, "frames": session.frames}))
		f.close()
	print("C2_DONE t=%.1f lives=%d packs=%d ticks=%d" % [session.t, session.lives, session.packs, session.ticks.size()])
	TestExit.quit(get_tree(), 0)
