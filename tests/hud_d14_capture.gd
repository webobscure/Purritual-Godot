extends Node
## D14-A review capture (not a test): the shipped main scene as it is played — RUN, seed 2026,
## HUD, game camera, waves — for the HUD's before/after. The player moves on a loop through
## Input actions and fights with the game's auto attack. At 4 s three cats are delivered to
## the pit (the tests' pit._swallow), so the energy, its thresholds and a blessing show and
## the Ritual Blessing choice opens; the run goes on to its first level-up choice. On each
## choice the pointer is moved over every card in turn and the middle one is clicked — GUI
## events through the viewport, as a mouse sends them; the OS pointer itself is not moved.
##   -- --seconds=N --out=/abs/file.json [--frames=/abs/dir]
## --frames: every drawn frame from the hunt's start, as the window shows it (the root
## viewport's texture after the draw, at the window's size; --write-movie records the
## 1600 x 900 base canvas instead, which crops a 4:3 window). Run with --fixed-fps 60.
const MAIN := preload("res://scenes/world/ritual_clearing.tscn")
const CAT := preload("res://scenes/entities/cat.tscn")
## A square loop round the start, the arena's (x, z).
const LOOP := [Vector2(-4, 6), Vector2(4, 6), Vector2(4, 12), Vector2(-4, 12)]
const HOVER_S := 0.55          # per card, then the click

var seconds := 40.0
var out := ""
var frames_dir := ""
var _shot := 0
var _main: Node
var _t := -1.0
var _frame0 := 0
var _leg := 0
var _delivered := false
var _choice_t := -1.0
var _choice_kind := ""
var _clicked := false
var _level_ups := 0
var events: Array = []

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--seconds="): seconds = float(a.get_slice("=", 1))
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
		if a.begins_with("--frames="): frames_dir = a.trim_prefix("--frames=")
	if not frames_dir.is_empty():
		DirAccess.make_dir_recursive_absolute(frames_dir)
		RenderingServer.frame_post_draw.connect(_save_frame)
	# A covered window is not redrawn on macOS: the capture would freeze.
	get_window().always_on_top = true
	process_mode = Node.PROCESS_MODE_ALWAYS
	RunState.requested_mode = RunState.Mode.RUN
	RunState.requested_seed = 2026
	_main = MAIN.instantiate()
	add_child(_main)
	_main.level_up.chosen.connect(func(id: StringName) -> void:
		events.append({"event": "level_up_chosen", "id": String(id), "t": _t, "frame": Engine.get_process_frames()}))

func _process(delta: float) -> void:
	if _t < 0.0:
		if _main.flow.state_name() == "HUNT":
			_t = 0.0
			_frame0 = Engine.get_process_frames()
			events.append({"event": "hunt", "t": 0.0, "frame": _frame0})
		return
	var screen = _open_screen()
	if screen != null:
		_drive_choice(screen, delta)
		return
	if _choice_t >= 0.0:
		events.append({"event": "choice_closed", "kind": _choice_kind, "t": _t, "frame": Engine.get_process_frames()})
		_choice_t = -1.0
	if get_tree().paused:
		return
	_t += delta
	_walk()
	if not _delivered and _t >= 4.0:
		_delivered = true
		var pit: Node3D = _main.pit
		for id in [CatRegistry.FAT, CatRegistry.BLACK, CatRegistry.GHOST]:
			var c: Node3D = CAT.instantiate()
			c.definition = CatRegistry.get_species(id)
			c.serial = RunState.next_serial(&"cat")
			_main.add_child(c)
			c.global_position = pit.global_position
			pit._swallow(c)
		events.append({"event": "cats_delivered", "t": _t, "frame": Engine.get_process_frames(), "energy": pit.energy})
	if _t >= seconds or (_level_ups > 0 and _t >= _level_ups_done_t + 2.5):
		_finish()

var _level_ups_done_t := 0.0

func _save_frame() -> void:
	if _t < 0.0 or not is_processing():
		return
	var img := get_viewport().get_texture().get_image()
	img.save_jpg(frames_dir.path_join("f%05d.jpg" % _shot), 0.92)
	_shot += 1

func _open_screen():
	if _main.blessing_screen.is_open(): return _main.blessing_screen
	if _main.level_up.is_open(): return _main.level_up
	return null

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

## Each card under the pointer for HOVER_S, then a click on the middle one.
func _drive_choice(screen, delta: float) -> void:
	for a in ["move_right", "move_left", "move_down", "move_up"]:
		Input.action_release(a)
	if _choice_t < 0.0:
		_choice_t = 0.0
		_clicked = false
		_choice_kind = "blessing" if screen == _main.blessing_screen else "level_up"
		events.append({"event": "choice_open", "kind": _choice_kind, "t": _t, "frame": Engine.get_process_frames()})
		return
	_choice_t += delta
	var cards: Array = (screen._tablets if _choice_kind == "blessing" else screen._cards).filter(func(b: Button) -> bool: return b.visible)
	if cards.is_empty():
		return
	var settle := 0.9                      # the cards rise first
	if _choice_t < settle:
		return
	var i := int((_choice_t - settle) / HOVER_S)
	if i < cards.size():
		_pointer(cards[i], false)
	elif not _clicked:
		_clicked = true
		var mid: int = cards.size() / 2
		_pointer(cards[mid], true)
		events.append({"event": "choice_click", "kind": _choice_kind, "card": mid, "t": _t, "frame": Engine.get_process_frames()})
		if _choice_kind == "level_up":
			_level_ups += 1
			_level_ups_done_t = _t

func _pointer(card: Control, click: bool) -> void:
	var vp := get_viewport()
	var at: Vector2 = vp.get_final_transform() * card.get_global_rect().get_center()
	var m := InputEventMouseMotion.new()
	m.position = at
	m.global_position = at
	vp.push_input(m)
	if click:
		for pressed in [true, false]:
			var b := InputEventMouseButton.new()
			b.button_index = MOUSE_BUTTON_LEFT
			b.pressed = pressed
			b.position = at
			b.global_position = at
			vp.push_input(b)

func _finish() -> void:
	set_process(false)
	for a in ["move_right", "move_left", "move_down", "move_up"]:
		Input.action_release(a)
	var report := {"frame0": _frame0, "frames_saved": _shot, "viewport": get_viewport().get_visible_rect().size, "window": get_window().size,
		"godot": Engine.get_version_info().string, "events": events}
	if not out.is_empty():
		var f := FileAccess.open(out, FileAccess.WRITE)
		f.store_string(JSON.stringify(report))
		f.close()
	print("D14_CAPTURE_DONE frame0=%d events=%d" % [_frame0, events.size()])
	get_tree().quit(0)
