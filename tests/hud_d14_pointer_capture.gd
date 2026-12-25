extends Node
## D14-A pointer check on the real screen (not a test). The shipped main scene, RUN. A still
## of the fight with the system pointer; at 1.5 s the experience for a level is given (the
## tests' add_xp) so the level-up choice opens; then three cats are delivered to the pit (the
## tests' pit._swallow) so the Ritual Blessing opens. On each choice the system pointer itself
## is moved (Input.warp_mouse) onto every card in turn, and the middle one is clicked — a
## mouse-button event pushed into the viewport at the pointer (a script cannot press the OS
## button); after each, the pointer goes back out over the world. At every stop macOS
## screencapture saves the game window's region with the pointer drawn (-C); a video of the
## same region runs throughout. Each stop notes what was under the pointer and whether the
## fight's control hints showed.
##   -- --out=/abs/dir
const MAIN := preload("res://scenes/world/ritual_clearing.tscn")
const CAT := preload("res://scenes/entities/cat.tscn")
const STOP_S := 1.0
## The screen video's length. The game stays open past its end (VIDEO_S + 1.5 s), so the
## recording never outlives the window and shows nothing of the desktop behind it.
const VIDEO_S := 18

var out := ""
var _main: Node
var _region := ""
var _plan: Array = []          # [seconds to wait, Callable]
var _wait := 0.0
var _started := false
var log_lines: Array = []
var _video_from := 0

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(out)
	get_window().always_on_top = true
	process_mode = Node.PROCESS_MODE_ALWAYS
	RunState.requested_mode = RunState.Mode.RUN
	RunState.requested_seed = 2026
	_main = MAIN.instantiate()
	add_child(_main)

func _process(delta: float) -> void:
	if not _started:
		if _main.flow.state_name() != "HUNT":
			return
		_started = true
		_begin()
		return
	if _plan.is_empty():
		return
	_wait -= delta
	if _wait > 0.0:
		return
	var step: Array = _plan.pop_front()
	var ok = step[1].call()
	if ok == false:
		_plan.push_front(step)             # not ready yet: try again next frame
		return
	if not _plan.is_empty():
		_wait = _plan[0][0]

func _begin() -> void:
	_main.waves.active = false
	_main.player.get_node("Health").grant_invulnerability(1e12)
	var scale := DisplayServer.screen_get_scale()
	var pos := DisplayServer.window_get_position()
	var size := DisplayServer.window_get_size()
	# screencapture -R is in points; the window's position and size are in pixels.
	_region = "%d,%d,%d,%d" % [int(pos.x / scale), int(pos.y / scale), int(size.x / scale), int(size.y / scale)]
	_note("window px pos %s size %s, screen scale %.2f, region (points) %s; ritual pointer image %d px, hotspot %s" % [
		pos, size, scale, _region, RitualCursor.image(RitualCursor.screen_scale()).get_width(), RitualCursor.hotspot(RitualCursor.screen_scale())])
	OS.create_process("/usr/sbin/screencapture", ["-v", "-C", "-V", str(VIDEO_S), "-R", _region, out.path_join("pointer_screen.mov")])
	_video_from = Time.get_ticks_msec()
	var world := func() -> void: _point_at(Vector2(get_window().size) * Vector2(0.62, 0.45))
	_plan = [
		[0.6, world],
		[0.6, func() -> void: _shot("1_fight", "fight")],
		[0.3, func() -> void: RunState.experience.add_xp(RunState.experience.to_next())],
		[0.0, func() -> bool: return _main.level_up.is_open()],
		[1.0, func() -> void: _stop(0)],
		[STOP_S, func() -> void: _stop(1)],
		[STOP_S, func() -> void: _stop(2)],
		[STOP_S, func() -> void: _click(1)],
		[0.4, world],
		[0.6, func() -> void: _shot("2_fight_after_level_up", "back in the fight")],
		[0.3, func() -> void: _deliver()],
		[0.0, func() -> bool: return _main.blessing_screen.is_open()],
		[1.1, func() -> void: _stop(0)],
		[STOP_S, func() -> void: _stop(1)],
		[STOP_S, func() -> void: _stop(2)],
		[STOP_S, func() -> void: _click(1)],
		[0.2, func() -> bool: return not _main.blessing_screen.is_open()],
		[0.3, world],
		[0.6, func() -> void: _shot("3_fight_after_blessing", "back in the fight")],
		[0.0, func() -> bool: return Time.get_ticks_msec() - _video_from >= (VIDEO_S + 1.5) * 1000.0],
		[0.0, func() -> void: _finish()],
	]
	_wait = _plan[0][0]

func _screen() -> Node:
	return _main.blessing_screen if _main.blessing_screen.is_open() else _main.level_up

func _cards() -> Array:
	var s := _screen()
	var all: Array = s._tablets if s == _main.blessing_screen else s._cards
	return all.filter(func(b: Button) -> bool: return b.visible)

func _kind() -> String:
	return "blessing" if _screen() == _main.blessing_screen else "level_up"

func _stop(i: int) -> void:
	var kind := _kind()
	_point_at(_screen_of(_cards()[i]))
	await get_tree().process_frame
	await get_tree().process_frame
	_shot("%s_card%d" % [kind, i], "%s: pointer on card %d, selected %d" % [kind, i, _screen().selected()])

func _click(i: int) -> void:
	var kind := _kind()
	var at := _screen_of(_cards()[i])
	_point_at(at)
	for pressed in [true, false]:
		var b := InputEventMouseButton.new()
		b.button_index = MOUSE_BUTTON_LEFT
		b.pressed = pressed
		b.position = at
		b.global_position = at
		get_viewport().push_input(b)
	_note("%s: clicked card %d at %s" % [kind, i, at])

func _deliver() -> void:
	for id in [CatRegistry.FAT, CatRegistry.BLACK, CatRegistry.GHOST]:
		var c: Node3D = CAT.instantiate()
		c.definition = CatRegistry.get_species(id)
		c.serial = RunState.next_serial(&"cat")
		_main.add_child(c)
		c.global_position = _main.pit.global_position
		_main.pit._swallow(c)

func _screen_of(c: Control) -> Vector2:
	return get_viewport().get_final_transform() * c.get_global_rect().get_center()

func _point_at(at: Vector2) -> void:
	Input.warp_mouse(at)
	var m := InputEventMouseMotion.new()
	m.position = at
	m.global_position = at
	get_viewport().push_input(m)

func _shot(name: String, what: String) -> void:
	var path := out.path_join("%s.png" % name)
	var code := OS.execute("/usr/sbin/screencapture", ["-x", "-C", "-R", _region, path])
	var hud: Node = _main.get_node("HUD")
	_note("%s | ritual pointer %s | fight hints shown %s | paused %s -> %s (exit %d)" % [what, RitualCursor.is_active(),
		hud.hints.visible, get_tree().paused, path.get_file(), code])

func _note(s: String) -> void:
	print("POINTER ", s)
	log_lines.append(s)

func _finish() -> void:
	set_process(false)
	var f := FileAccess.open(out.path_join("pointer_notes.txt"), FileAccess.WRITE)
	f.store_string("\n".join(log_lines) + "\n")
	f.close()
	get_tree().quit(0)
