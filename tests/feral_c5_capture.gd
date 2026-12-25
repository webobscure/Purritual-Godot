extends Node
## D13-C5 review capture (not a test): the shipped main scene as it is played — RUN, seed 2026,
## HUD, game camera, the ordinary waves (Shadow Creatures, drawn as the Feral). The player
## walks a loop through Input actions and fights with the game's auto attack; a level-up
## choice is answered with its first card, as the survivors bot does. Records every spawn
## (kind, time), death, player damage and each Shadow Creature's game/visual states, so the
## same run on the pre-C5 code compares spawn for spawn.
##   -- --seconds=N --out=/abs/file.json [--frames=/abs/dir]
## --frames: every drawn frame of the hunt as the window shows it (root viewport after the
## draw, window size). Run with --fixed-fps 60.
const MAIN := preload("res://scenes/world/ritual_clearing.tscn")
const LOOP := [Vector2(-4, 6), Vector2(4, 6), Vector2(4, 12), Vector2(-4, 12)]

var seconds := 20.0
var out := ""
var frames_dir := ""
var _main: Node
var _t := -1.0
var _frame0 := 0
var _leg := 0
var _shot := 0
var events: Array = []
var states: Dictionary = {}       # serial -> [[t, game, visual], ...] on change

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--seconds="): seconds = float(a.get_slice("=", 1))
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
		if a.begins_with("--frames="): frames_dir = a.trim_prefix("--frames=")
	get_window().always_on_top = true          # a covered window is not redrawn on macOS
	process_mode = Node.PROCESS_MODE_ALWAYS
	RunState.requested_mode = RunState.Mode.RUN
	RunState.requested_seed = 2026
	_main = MAIN.instantiate()
	add_child(_main)
	if not frames_dir.is_empty():
		DirAccess.make_dir_recursive_absolute(frames_dir)
		RenderingServer.frame_post_draw.connect(_save_frame)
	Events.enemy_spawned.connect(func(e: Node3D) -> void:
		events.append({"event": "spawn", "kind": String(e.definition.id), "serial": e.serial, "t": _t, "frame": Engine.get_process_frames(),
			"view": e._view.get_script().resource_path.get_file()}))
	Events.enemy_died.connect(func(e: Node3D, _xp: int) -> void:
		events.append({"event": "death", "kind": String(e.definition.id), "serial": e.serial, "t": _t, "frame": Engine.get_process_frames()}))
	_main.player.health.damaged.connect(func(amount: int, hp: int, src: Node) -> void:
		events.append({"event": "player_damage", "t": _t, "frame": Engine.get_process_frames(), "hp": hp,
			"by": String(src.definition.id) if src is Enemy else ""}))

func _save_frame() -> void:
	if _t < 0.0 or not is_processing():
		return
	get_viewport().get_texture().get_image().save_jpg(frames_dir.path_join("f%05d.jpg" % _shot), 0.92)
	_shot += 1

func _process(delta: float) -> void:
	if _t < 0.0:
		if _main.flow.state_name() == "HUNT":
			_t = 0.0
			_frame0 = Engine.get_process_frames()
		return
	if _main.level_up.is_open():
		events.append({"event": "level_up_choice", "t": _t, "frame": Engine.get_process_frames()})
		_main.level_up.choose(0)
	if get_tree().paused:
		return
	_t += delta
	_walk()
	for e in _main.enemy_spawner.alive():
		if e.definition.id != EnemyRegistry.SHADOW_CREATURE or not e._view.has_method("die"):
			continue
		var visual: String = String(e._view.pose.state) if "pose" in e._view else "blob"
		var row := [snappedf(_t, 0.001), e.state_name(), visual]
		var seq: Array = states.get(e.serial, [])
		if seq.is_empty() or seq[-1][1] != row[1] or seq[-1][2] != row[2]:
			seq.append(row)
			states[e.serial] = seq
	if _t >= seconds:
		_finish()

func _walk() -> void:
	var p: Node3D = _main.player
	var here := Vector2(p.global_position.x, p.global_position.z)
	if here.distance_to(LOOP[_leg]) < 0.6:
		_leg = (_leg + 1) % LOOP.size()
	var d: Vector2 = (LOOP[_leg] - here).normalized()
	Input.action_press("move_right", maxf(d.x, 0))
	Input.action_press("move_left", maxf(-d.x, 0))
	Input.action_press("move_down", maxf(d.y, 0))
	Input.action_press("move_up", maxf(-d.y, 0))
	for a in ["move_right", "move_left", "move_down", "move_up"]:
		if Input.get_action_strength(a) <= 0.0: Input.action_release(a)

func _finish() -> void:
	set_process(false)
	for a in ["move_right", "move_left", "move_down", "move_up"]:
		Input.action_release(a)
	var report := {"frame0": _frame0, "frames_saved": _shot, "seconds": seconds, "window": get_window().size,
		"spawned_by_kind": _main.waves.spawned_by_kind, "events": events, "states": states}
	if not out.is_empty():
		var f := FileAccess.open(out, FileAccess.WRITE)
		f.store_string(JSON.stringify(report))
		f.close()
	print("C5_CAPTURE_DONE spawned=%s" % [_main.waves.spawned_by_kind])
	get_tree().quit(0)
