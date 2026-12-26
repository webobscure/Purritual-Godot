extends PanelContainer
const Hints := preload("res://scripts/ui/input_hints.gd")
## Modal *subpage* of player_pause. It owns no pause token and changes a binding
## only after a complete keyboard/mouse press (not the release that opened it).
signal closed
const LABELS := {
	&"move_up": "Move up", &"move_down": "Move down", &"move_left": "Move left",
	&"move_right": "Move right", &"interact": "Catch / throw", &"attack": "Dagger",
	&"ritual_cast": "Ritual cast", &"dash": "Dash", &"spectral_leash": "Spectral leash",
	&"spectral_decoy": "Spectral decoy", &"pause": "Pause",
}
const PER_PAGE := 5
var page := 0
var listening := -1
var _panel: VBoxContainer
var _capture: VBoxContainer
var _confirm: VBoxContainer
var _rows: Array[Button] = []
var _prev: Button
var _next: Button
var _pages: Label
var _back: Button
var _reset: Button
var _status: Label
var _request: Label
var _problem: Label
var _cancel: Button
var _keep: Button

func _ready() -> void:
	name = "KeyBindings"
	custom_minimum_size = Vector2(740, 0)
	add_theme_stylebox_override("panel", HudStyle.Plate.new(Vector4(30, 20, 30, 20)))
	var sheet := _column(self)
	var heading := _label("CONTROLS", 32)
	sheet.add_child(heading)
	_panel = _column(sheet)
	for a: StringName in InputSetup.KEY_ACTIONS:
		_row(a, false)
	for a: StringName in InputSetup.MOUSE_DEFAULT:
		_row(a, true)
	var nav := HBoxContainer.new()
	_panel.add_child(nav)
	_prev = _button(nav, "BindPrevious", "Previous", _turn.bind(-1))
	_pages = _label("", 23)
	_pages.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nav.add_child(_pages)
	_next = _button(nav, "BindNext", "Next", _turn.bind(1))
	_status = _label("Esc always pauses or cancels.", 22)
	_panel.add_child(_status)
	var foot := HBoxContainer.new()
	_panel.add_child(foot)
	_reset = _button(foot, "BindReset", "Restore defaults", _ask_reset)
	_back = _button(foot, "BindBack", "Back to settings", func() -> void: closed.emit())
	_capture = _column(sheet)
	_request = _label("", 26)
	_capture.add_child(_request)
	_problem = _label("", 22)
	_capture.add_child(_problem)
	_cancel = _button(_capture, "BindCancel", "Cancel", _cancel_capture)
	_confirm = _column(sheet)
	_confirm.add_child(_label("Restore all keyboard and mouse controls?", 26))
	_keep = _button(_confirm, "BindKeep", "Keep my controls", _cancel_reset)
	_button(_confirm, "BindConfirm", "Restore defaults", _do_reset)
	InputSetup.bindings_changed.connect(_refresh)
	Language.changed.connect(_refresh)
	hide()

func _row(action: StringName, mouse: bool) -> void:
	var index := _rows.size()
	var b := _button(_panel, ("BindMouse_" if mouse else "BindKey_") + String(action), "", _listen.bind(index))
	b.set_meta("action", action)
	b.set_meta("mouse", mouse)
	b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED # Already formatted; key names are system strings.
	_rows.append(b)

func open() -> void:
	page = 0
	listening = -1
	_status.text = "Esc always pauses or cancels."
	_capture.hide()
	_confirm.hide()
	_panel.show()
	show()
	if not is_in_group("open_key_bindings"): add_to_group("open_key_bindings")
	_refresh()
	_rows[0].grab_focus()

func dismiss() -> void:
	if is_in_group("open_key_bindings"): remove_from_group("open_key_bindings")
	listening = -1
	hide()

func _turn(offset: int) -> void:
	page = clampi(page + offset, 0, (_rows.size()-1)/PER_PAGE)
	_refresh()
	_rows[page * PER_PAGE].grab_focus()

func _refresh() -> void:
	if not is_visible_in_tree(): return
	for i in _rows.size():
		var b := _rows[i]
		var a: StringName = b.get_meta("action")
		var mouse: bool = b.get_meta("mouse")
		var key := Hints.mouse_name(a) if mouse else InputSetup.key_name(a)
		var pattern := tr("%s (aim)  ·  %s") if mouse else tr("%s  ·  %s")
		b.text = pattern % [tr(LABELS[a]), key]
		b.visible = i / PER_PAGE == page
	_pages.text = "%d / %d" % [page+1, 1 + (_rows.size()-1)/PER_PAGE]
	_prev.disabled = page == 0
	_next.disabled = (page+1)*PER_PAGE >= _rows.size()

func _listen(index: int) -> void:
	listening = index
	_panel.hide()
	_capture.show()
	_request.text = "Press a mouse button." if _rows[index].get_meta("mouse") else "Press a physical key."
	_problem.text = "Esc cancels without changing anything."
	_cancel.grab_focus()

func _cancel_capture() -> void:
	var old := listening
	listening = -1
	_capture.hide()
	_panel.show()
	_status.text = "Esc always pauses or cancels."
	_refresh()
	if old >= 0: _rows[old].grab_focus()

func _ask_reset() -> void:
	_panel.hide()
	_confirm.show()
	_keep.grab_focus()

func _cancel_reset() -> void:
	_confirm.hide()
	_panel.show()
	_reset.grab_focus()

func _do_reset() -> void:
	var error := InputSetup.reset_bindings()
	_cancel_reset()
	_status.text = "Default controls restored." if error == OK else "Could not save. Your controls are unchanged."

func pad_back() -> void:
	if listening >= 0: _cancel_capture()
	elif _confirm.visible: _cancel_reset()
	else: closed.emit()

func _input(e: InputEvent) -> void:
	if not is_visible_in_tree(): return
	if e is InputEventKey or e is InputEventMouseButton: GamepadControls.note_device(e)
	if listening < 0:
		if _confirm.visible and e.is_action_pressed("pause") and not e.is_echo():
			get_viewport().set_input_as_handled()
			_cancel_reset()
		return
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and _cancel.get_global_rect().has_point(_cancel.get_global_mouse_position()):
		return # Allow a deliberate click on Cancel, including during mouse capture.
	if not (e is InputEventKey or e is InputEventMouseButton): return
	get_viewport().set_input_as_handled()
	if not e.pressed or e.is_echo(): return
	if e is InputEventKey and (e.physical_keycode == KEY_ESCAPE or e.keycode == KEY_ESCAPE):
		_cancel_capture()
		return
	var mouse: bool = _rows[listening].get_meta("mouse")
	if (e is InputEventMouseButton) != mouse: return
	var a: StringName = _rows[listening].get_meta("action")
	var error: Error
	if mouse:
		error = InputSetup.rebind_mouse(a, e.button_index)
	elif e.alt_pressed or e.ctrl_pressed or e.meta_pressed or (e.shift_pressed and e.physical_keycode != KEY_SHIFT):
		error = ERR_INVALID_PARAMETER
	else:
		error = InputSetup.rebind_key(a, e.physical_keycode)
	if error == OK:
		_cancel_capture()
		_status.text = "Binding saved."
	elif error == ERR_ALREADY_IN_USE:
		_problem.text = "Already in use. Choose another input or cancel."
	elif error == ERR_INVALID_PARAMETER:
		_problem.text = "Reserved or unsupported. Choose another input or cancel."
	else:
		_problem.text = "Could not save. Your controls are unchanged."

func _column(parent: Control) -> VBoxContainer:
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	parent.add_child(col)
	return col

func _label(words: String, size_px: int) -> Label:
	var label := Label.new()
	label.text = words
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	HudStyle.label(label, HudStyle.BONE, size_px)
	return label

func _button(parent: Control, id: String, words: String, callback: Callable) -> Button:
	var b := Button.new()
	b.name = id
	b.text = words
	b.custom_minimum_size = Vector2(0, 52)
	b.add_theme_font_size_override("font_size", 24)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.pressed.connect(callback)
	parent.add_child(b)
	return b
