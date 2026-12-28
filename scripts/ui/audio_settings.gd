extends PanelContainer
## Child of the existing pause, never a new pause owner. The mixer changes now,
## not when the panel closes; channels at zero use a real bus mute.
signal closed
const GROUPS := [&"master", &"environment", &"effects", &"music"]
const CAPTIONS := ["Master volume", "Environment", "Sound effects", "Music"]
const STEP := 10
var _numbers: Array[Label] = []
var _first: Button
var _note: Label

func _ready() -> void:
	name = "AudioSettings"
	custom_minimum_size.x = 560
	add_theme_stylebox_override("panel", HudStyle.Plate.new(Vector4(28, 20, 28, 20), 11))
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 14)
	add_child(col)
	var title := Label.new()
	title.text = "Audio"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	HudStyle.label(title, HudStyle.EMBER, 38)
	col.add_child(title)
	for i in GROUPS.size(): _add_row(col, i)
	_note = Label.new()
	_note.text = "Volume changed for this session only."
	_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	HudStyle.label(_note, HudStyle.BONE, 22)
	col.add_child(_note)
	var back := Button.new()
	back.name = "AudioBack"
	back.text = "Back to settings"
	back.custom_minimum_size.y = 56
	back.add_theme_font_size_override("font_size", 26)
	col.add_child(back)
	back.pressed.connect(func() -> void: closed.emit())
	AudioManager.volume_changed.connect(_refresh)
	_refresh()
	hide()

func _add_row(col: VBoxContainer, index: int) -> void:
	var id: StringName = GROUPS[index]
	var row := HBoxContainer.new()
	row.name = String(id).capitalize()
	row.add_theme_constant_override("separation", 12)
	col.add_child(row)
	var title := Label.new()
	title.text = CAPTIONS[index]
	HudStyle.label(title, HudStyle.BONE, 28)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(title)
	var minus := _adjust_button(row, id, -STEP)
	if index == 0: _first = minus
	var number := Label.new()
	number.name = "Value"
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	number.custom_minimum_size.x = 98
	HudStyle.label(number, HudStyle.BONE, 28)
	row.add_child(number)
	_numbers.append(number)
	_adjust_button(row, id, STEP)

func _adjust_button(row: Control, id: StringName, delta: int) -> Button:
	var b := Button.new()
	b.name = "Lower" if delta < 0 else "Raise"
	b.text = "−" if delta < 0 else "+"
	b.tooltip_text = "Decrease volume" if delta < 0 else "Increase volume"
	b.custom_minimum_size = Vector2(70, 56)
	b.add_theme_font_size_override("font_size", 28)
	row.add_child(b)
	b.pressed.connect(func() -> void:
		AudioManager.choose_volume(id, clampi(AudioManager.volume(id) + delta, 0, 100)))
	return b

func open() -> void:
	show()
	_refresh()
	_first.grab_focus()

func _refresh() -> void:
	for i in GROUPS.size():
		_numbers[i].text = "%d%%" % AudioManager.volume(GROUPS[i])
	_note.visible = AudioManager.last_volume_save_error != OK
