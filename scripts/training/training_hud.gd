extends CanvasLayer
const PadMenu := preload("res://scripts/ui/pad_menu.gd")
const Hints := preload("res://scripts/ui/input_hints.gd")
## One line of coaching, not a stream of pop-ups. The menu owns only its own pause.
const REASON := &"practice_menu"
var instruction: Label
var _panel: PanelContainer
var _menu: Button
var _shade: ColorRect
var _resume: Button
var _error: Label
var _leaving := false
var _choices: VBoxContainer
var _encounters: VBoxContainer
var _pick: Button
var _back: Button
var _stage: StringName = &"start"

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
	title.text = "ENCOUNTER REHEARSAL" if get_parent().is_rehearsal() else "PRACTICE CLEARING"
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
	_menu.text = Hints.text("{pause} · Practice menu")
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
	_choices = VBoxContainer.new()
	_choices.custom_minimum_size.x = 440
	_choices.add_theme_constant_override("separation", 14)
	center.add_child(_choices)
	var header := Label.new()
	header.text = title.text
	header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	HudStyle.label(header, HudStyle.EMBER_HOT, 30)
	_choices.add_child(header)
	_resume = _choice(_choices, "PracticeResume", "KEEP PRACTISING", _close)
	if get_parent().is_rehearsal():
		_choice(_choices, "RepeatEncounter", "REHEARSE AGAIN", _repeat)
		_choice(_choices, "BackToPractice", "BACK TO PRACTICE CLEARING", _back_to_practice)
	else:
		_pick = _choice(_choices, "RehearseEncounter", "REHEARSE AN ENCOUNTER", _show_encounters)
	_choice(_choices, "PracticeExit", "LEAVE · START A NEW RUN", _exit_to_run)
	_error = Label.new()
	_error.text = "The clearing could not be opened."
	_error.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_choices.add_child(_error)
	_error.hide()
	_encounters = VBoxContainer.new()
	_encounters.custom_minimum_size.x = 500
	_encounters.add_theme_constant_override("separation", 12)
	center.add_child(_encounters)
	_encounters.hide()
	_shade.hide()
	Language.changed.connect(_refresh_hints)
	Hints.watch_changes(_refresh_hints)
	Accessibility.text_size_changed.connect(_fit_text)
	_fit_text()

func _fit_text() -> void:
	Accessibility.fit_static_text(self)
	_panel.offset_top = -210 if Accessibility.large_text else -150
	_menu.offset_left = -375 if Accessibility.large_text else -282

func _refresh_hints() -> void:
	_menu.text = Hints.text("{pause} · Practice menu")
	show_stage(_stage)

func _show_encounters() -> void:
	if not _shade.visible or _leaving or get_parent().is_rehearsal(): return
	for child in _encounters.get_children():
		_encounters.remove_child(child)
		child.queue_free()
	var known: Array[Dictionary] = get_parent().seen_encounters()
	var heading := Label.new()
	heading.text = "ENCOUNTER REHEARSAL"
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	HudStyle.label(heading, HudStyle.EMBER_HOT, 30)
	_encounters.add_child(heading)
	var note := Label.new()
	note.text = "Choose a god you have seen in a run." if not known.is_empty() else "Meet a god in a run to rehearse its first attack here."
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	HudStyle.label(note, HudStyle.BONE, 23)
	_encounters.add_child(note)
	for row in known:
		_choice(_encounters, "Boss_" + String(row.id), row.name, _launch.bind(row.id))
	_back = _choice(_encounters, "RehearsalBack", "BACK", _hide_encounters)
	_choices.hide()
	Accessibility.fit_static_text(_encounters)
	_encounters.show()
	_back.grab_focus()

func _hide_encounters() -> void:
	_encounters.hide()
	_choices.show()
	_pick.grab_focus()

func _repeat() -> void:
	_launch(get_parent().selection)

func _launch(id: StringName) -> void:
	if not _shade.visible or _leaving: return
	_leaving = true
	if not get_parent().change_practice(get_parent().REHEARSAL, id):
		_leaving = false
		if _encounters.visible: _hide_encounters()
		_error.show()

func _back_to_practice() -> void:
	if not _shade.visible or _leaving: return
	_leaving = true
	if not get_parent().change_practice(get_parent().YARD):
		_leaving = false
		_error.show()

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
	_stage = stage
	match stage:
		&"sealed":
			instruction.text = "Meet a god in a run to rehearse its first attack here."
		&"watch":
			instruction.text = "Watch the ground. Leave the marked area before the strike lands."
		&"hit":
			instruction.text = Hints.text("The strike hit you. Press {pause} to try again from the same spot.")
		&"clear":
			instruction.text = Hints.text("The strike missed you. Press {pause} to repeat or return to the clearing.")
		&"interrupted":
			instruction.text = Hints.text("The encounter ended early. Press {pause} to rehearse again.")
		&"carry":
			instruction.text = Hints.text("Aim at the pit with the right stick. Press {interact} to throw along the dotted arc.") if Hints.using_pad() else Hints.text("Turn with {move}. Face the pit, then press {interact} to throw along the dotted arc.")
		&"flight":
			instruction.text = "Watch where the cat lands."
		&"miss":
			instruction.text = Hints.text("Miss! The cat is safe. Walk to where it landed and catch it again with {interact}.")
		&"landed":
			instruction.text = Hints.text("In the pit! Another cat is waiting at the chalk line. Practise again or leave with {pause}.")
		_:
			instruction.text = Hints.text("Walk up to the cat by the chalk line. Press {interact} to catch it.")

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
	if _shade.visible and PadMenu.is_pad(event):
		if _encounters.visible: PadMenu.route(event, _encounters, _hide_encounters)
		else: PadMenu.route(event, _choices, _close)
		return
	if event.is_action_pressed("pause") and not event.is_echo():
		GamepadControls.note_device(event)
		get_viewport().set_input_as_handled()
		if _shade.visible and _encounters.visible: _hide_encounters()
		elif _shade.visible: _close()
		else: _open()

func _exit_to_run() -> void:
	if not _shade.visible or _leaving or Pause.reasons().size() != 1 or not Pause.holds(REASON): return
	_leaving = true
	if get_tree().change_scene_to_file(RunState.MAIN_CLEARING) != OK:
		_leaving = false
		_error.show()

func _exit_tree() -> void:
	if Pause.holds(REASON): Pause.release(REASON)
