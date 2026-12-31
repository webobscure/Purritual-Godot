extends CanvasLayer
## A self-contained, silent title film. Its host alone decides what to launch,
## whether the player has seen it, and when to free it. It never pauses the tree.
signal finished(skipped: bool)

const Ornament := preload("res://scripts/presentation/intro_ornament.gd")
const Framing := preload("res://shaders/film/ash_frame.gdshader")
const Stage := preload("res://scripts/presentation/intro_stage.gd")
const DURATION := 16.8
var running := false
var elapsed := 0.0
var reduced_motion := false
var stage: Stage
var cinema: SubViewport
var chapter: Label
var skip_button: Button
var _screen: Control
var _plate := -1
var _ornament: Ornament
var _grade: ShaderMaterial

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	set_process(false)
	set_process_input(false)

func start(reduce: bool = false) -> void:
	if running: return
	reduced_motion = reduce
	if not is_instance_valid(stage): _build()
	_plate = -1
	elapsed = 0
	running = true
	visible = true
	cinema.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	set_process(true)
	set_process_input(true)
	_present()

func _process(delta: float) -> void:
	if not running: return
	elapsed = clampf(elapsed + delta, 0.0, DURATION)
	_present()
	if elapsed >= DURATION: _end(false)

func skip() -> void:
	if running: _end(true)

func _end(skipped: bool) -> void:
	running = false
	visible = false
	set_process(false)
	set_process_input(false)
	cinema.render_target_update_mode = SubViewport.UPDATE_DISABLED
	finished.emit(skipped)

func _input(event: InputEvent) -> void:
	if not running: return
	var key := event as InputEventKey
	var pad := event as InputEventJoypadButton
	var accepted := key != null and key.pressed and not key.echo and (
		key.keycode in [KEY_ESCAPE, KEY_ENTER, KEY_KP_ENTER] or key.physical_keycode in [KEY_ESCAPE, KEY_ENTER, KEY_KP_ENTER])
	accepted = accepted or (pad != null and pad.pressed and pad.button_index in [JOY_BUTTON_A, JOY_BUTTON_B, JOY_BUTTON_START])
	if accepted:
		get_viewport().set_input_as_handled()
		skip()

func _build() -> void:
	_build_screen()
	stage.assemble()
	_build_finish()

func prepare(owner:CanvasLayer) -> bool:
	if is_instance_valid(stage):return true
	_build_screen()
	# Paused presentation while partially assembled: no native idle clocks
	# advance in the hidden staging world before the authored first pose.
	stage.process_mode=Node.PROCESS_MODE_DISABLED
	await get_tree().process_frame
	if owner.cancelled:return false
	if not await stage.assemble_loading(owner):return false
	_build_finish()
	stage.process_mode=Node.PROCESS_MODE_INHERIT
	return true


func _build_screen() -> void:
	_screen = ColorRect.new()
	_screen.name = "Film"
	(_screen as ColorRect).color = Color("101321")
	add_child(_screen)
	_screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cinema = SubViewport.new()
	cinema.name = "CinematicWorld"
	cinema.own_world_3d = true
	cinema.audio_listener_enable_3d = false
	cinema.msaa_3d = Viewport.MSAA_2X
	cinema.handle_input_locally = false
	cinema.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_screen.add_child(cinema)
	stage = Stage.new()
	stage.name = "Procession"
	cinema.add_child(stage)

func _build_finish() -> void:
	var picture := TextureRect.new()
	picture.name = "Picture"
	picture.texture = cinema.get_texture()
	_grade = ShaderMaterial.new()
	_grade.shader = Framing
	picture.material = _grade
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_screen.add_child(picture)
	picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# Letterpress margins: keep scenery and the exit separate from one another.
	for top: bool in [true, false]:
		var bar := ColorRect.new()
		bar.color = Color("101018")
		bar.anchor_right = 1.0
		bar.anchor_top = 0.0 if top else 0.905
		bar.anchor_bottom = 0.055 if top else 1.0
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_screen.add_child(bar)
	_ornament = Ornament.new()
	_ornament.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_screen.add_child(_ornament)
	_ornament.anchor_right = 1.0
	_ornament.anchor_bottom = .055
	chapter = Label.new()
	chapter.name = "Chapter"
	chapter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chapter.add_theme_color_override("font_color", Color("e1c49b"))
	chapter.add_theme_font_size_override("font_size", 26)
	chapter.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_screen.add_child(chapter)
	chapter.anchor_left = .031
	chapter.anchor_right = .66
	chapter.anchor_top = .905
	chapter.anchor_bottom = 1
	skip_button = Button.new()
	skip_button.name = "Skip"
	skip_button.text = tr("Skip film")
	skip_button.flat = true
	skip_button.focus_mode = Control.FOCUS_NONE
	skip_button.add_theme_font_size_override("font_size", 26)
	skip_button.add_theme_color_override("font_color", Color("d7d4da"))
	_screen.add_child(skip_button)
	skip_button.anchor_left = .74
	skip_button.anchor_right = .98
	skip_button.anchor_top = .905
	skip_button.anchor_bottom = 1
	skip_button.pressed.connect(skip)
	_screen.resized.connect(_resize)
	_resize()

func _resize() -> void:
	if not is_instance_valid(cinema): return
	var area := _screen.size
	if area.x <= 0 or area.y <= 0: area = get_viewport().get_visible_rect().size
	# The parent backbuffer can still report a provisional 400x225 during
	# _ready (or a previous HiDPI scale). Use the stable layout aspect and
	# cap our offscreen footprint; do not lock an entire film to that buffer.
	var k := minf(1, minf(1024.0 / maxf(area.x, 1), 768.0 / maxf(area.y, 1)))
	cinema.size = Vector2i(maxi(2, roundi(area.x * k)), maxi(2, roundi(area.y * k)))

func _present() -> void:
	stage.pose(elapsed, reduced_motion)
	_grade.set_shader_parameter("curtain", 1.0 if reduced_motion else (1.0-.76*smoothstep(16.40,DURATION,elapsed)))
	var shot := 0 if elapsed < 5.65 else (1 if elapsed < 10.85 else 2)
	if shot != _plate:
		_plate = shot
		_ornament.plate = shot
		_ornament.queue_redraw()
		match shot:
			0: chapter.text = tr("I   /   Five demons stole the dawn.")
			1: chapter.text = tr("II   /   An offering draws one out.")
			2: chapter.text = tr("III   /   Break the seal. Free the cat.")
