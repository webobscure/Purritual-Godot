extends CanvasLayer
## One line of coaching, not a stream of pop-ups. The menu owns only its own pause.
const REASON := &"practice_menu"
var instruction: Label
var _panel: PanelContainer
var _menu: Button
var _shade: ColorRect
var _resume: Button
var _error: Label
var _leaving := false

func _ready() -> void:
	layer = 12
	process_mode = Node.PROCESS_MODE_ALWAYS
	_panel = PanelContainer.new()
	add_child(_panel)
	_panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_panel.offset_left = 22
	_panel.offset_top = -150
	_panel.offset_right = 782
	_panel.offset_bottom = -22
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_theme_stylebox_override("panel", HudStyle.Plate.new(Vector4(20, 10, 20, 12)))
	var words := VBoxContainer.new()
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(words)
	var title := Label.new()
	title.text = "PRACTICE CLEARING"
	HudStyle.label(title, HudStyle.EMBER_HOT, 23)
	words.add_child(title)
	instruction = Label.new()
	instruction.name = "Instruction"
	instruction.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	HudStyle.label(instruction, HudStyle.BONE, 25)
	words.add_child(instruction)
	show_stage(&"start")
	_menu = Button.new()
	_menu.name = "PracticeMenu"
	_menu.text = "Esc · Practice menu"
	_menu.focus_mode = Control.FOCUS_NONE # Space is a weapon here, not a menu accelerator.
	_menu.add_theme_font_size_override("font_size", 23)
	_menu.pressed.connect(_open)
	add_child(_menu)
	_menu.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_menu.offset_left = -282
	_menu.offset_right = -22
	_menu.offset_top = 18
	_menu.offset_bottom = 70
	_shade = ColorRect.new()
	_shade.color = Color(0.035, 0.02, 0.06, 0.83)
	add_child(_shade)
	_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	_shade.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var choices := VBoxContainer.new()
	choices.custom_minimum_size.x = 440
	choices.add_theme_constant_override("separation", 14)
	center.add_child(choices)
	var header := Label.new()
	header.text = "PRACTICE CLEARING"
	header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	HudStyle.label(header, HudStyle.EMBER_HOT, 30)
	choices.add_child(header)
	_resume = _choice(choices, "PracticeResume", "KEEP PRACTISING", _close)
	_choice(choices, "PracticeExit", "LEAVE · START A NEW RUN", _exit_to_run)
	_error = Label.new()
	_error.text = "The clearing could not be opened."
	_error.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	choices.add_child(_error)
	_error.hide()
	_shade.hide()

func _choice(parent: Control, id: String, caption: String, action: Callable) -> Button:
	var button := Button.new()
	button.name = id
	button.text = caption
	button.custom_minimum_size.y = 58
	button.add_theme_font_size_override("font_size", 24)
	button.pressed.connect(action)
	parent.add_child(button)
	return button

func show_stage(stage: StringName) -> void:
	match stage:
		&"carry":
			instruction.text = "Turn with WASD. Face the pit, then press E to throw along the dotted arc."
		&"flight":
			instruction.text = "Watch where the cat lands."
		&"miss":
			instruction.text = "Miss! The cat is safe. Walk to where it landed and catch it again with E."
		&"landed":
			instruction.text = "In the pit! Another cat is waiting at the chalk line. Practise again or leave with Esc."
		_:
			instruction.text = "Walk up to the cat by the chalk line. Press E to catch it."

func _open() -> void:
	if _shade.visible or get_tree().paused: return
	Pause.request(REASON)
	_panel.hide()
	_menu.hide()
	_shade.show()
	_resume.grab_focus()

func _close() -> void:
	if not _shade.visible or _leaving: return
	_shade.hide()
	_error.hide()
	_panel.show()
	_menu.show()
	Pause.release(REASON)

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") and not event.is_echo():
		get_viewport().set_input_as_handled()
		if _shade.visible: _close()
		else: _open()

func _exit_to_run() -> void:
	if not _shade.visible or _leaving or Pause.reasons().size() != 1 or not Pause.holds(REASON): return
	_leaving = true
	if get_tree().change_scene_to_file(RunState.MAIN_CLEARING) != OK:
		_leaving = false
		_error.show()

func _exit_tree() -> void:
	if Pause.holds(REASON): Pause.release(REASON)
