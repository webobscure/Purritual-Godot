extends VBoxContainer
## Only the explicit copy action touches the clipboard. No profile, disk, device or network.
## The two hosts supply the level's live or frozen one-line report; both reuse the same UI.
var _source: Callable
var _button: Button
var _line: LineEdit
var _copied := false

func setup(source: Callable) -> void:
	_source = source
	name = "RunReport"
	_button = Button.new()
	_button.name = "CopyReport"
	_button.custom_minimum_size.y = 48
	_button.add_theme_font_size_override("font_size", 22)
	_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	add_child(_button)
	_button.pressed.connect(_copy)
	_line = LineEdit.new()
	_line.name = "ReportText"
	_line.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_line.editable = false
	_line.add_theme_font_size_override("font_size", 20)
	add_child(_line)
	_line.hide()
	visibility_changed.connect(_on_visibility_changed)
	Language.changed.connect(_refresh)
	_refresh()

func _on_visibility_changed() -> void:
	if not is_visible_in_tree():
		_copied = false
		_line.clear()
		_line.hide()
		_refresh()

func _refresh() -> void:
	_button.tooltip_text = tr("Copy only the game version, seed, mode, district and phase. Nothing is sent.")
	if not _line.visible: _button.text = tr("Copy run report")
	elif _copied: _button.text = tr("Report copied")
	else: _button.text = tr("Select and copy the report below")

func _copy() -> void:
	var report: String = _source.call()
	if report.is_empty(): return
	_line.text = report
	_line.show()
	_copied = DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD)
	if _copied:
		DisplayServer.clipboard_set(report)
	else:
		_line.grab_focus()
		_line.select_all()
	_refresh()
