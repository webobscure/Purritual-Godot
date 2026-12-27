extends CanvasLayer
const PadMenu := preload("res://scripts/ui/pad_menu.gd")
## Optional terminal-only view. Does not reload, pause, or take ownership of gameplay input.
const RecapSnapshot := preload("res://scripts/level/run_recap_snapshot.gd")
const ReportCard := preload("res://scripts/ui/run_report_card.gd")
const Roster := preload("res://scripts/bosses/boss_roster.gd")
const StagedBosses := preload("res://scripts/bosses/staged_bosses.gd")
const Signs := preload("res://scripts/world/district_waymarks.gd")

var _new_run: Button
var _replay: Button
var _result: RecapSnapshot
var _root: Control
var _open: Button
var _card: PanelContainer
var _title: Label
var _restart_hint: Label
var _close: Button
var _language: Button
var _rows: GridContainer
var _values: Array[Label] = []
const CAPTIONS := ["Active time", "Last seal district", "Cats offered", "Delivered by hand", "Boss encountered", "Last hit"]

func _ready() -> void:
	hide()
	set_process_input(false)
	get_node("../LevelFlow").run_finished.connect(_on_finished)
	Events.victory_beat.connect(_on_victory_beat)
	RunState.run_started.connect(_reset)
	Language.changed.connect(_refresh)
	GamepadControls.device_changed.connect(_refresh)

func _exit_tree() -> void:
	if is_instance_valid(_card): GamepadControls.live_menu(_card, false)

func _reset() -> void:
	if is_instance_valid(_card): GamepadControls.live_menu(_card, false)
	_result = null
	hide()
	set_process_input(false)
	if _card != null: _card.hide()

func _on_finished(result: RecapSnapshot) -> void:
	_result = result
	if result.outcome == &"DEFEAT": _reveal_link()

func _on_victory_beat(beat: String) -> void:
	# Leave the kitten and final reveal unobscured; the snapshot is already frozen.
	if beat == "end" and _result != null and _result.outcome == &"VICTORY": _reveal_link()

func _reveal_link() -> void:
	if _root == null: _build()
	_card.hide()
	_open.show()
	_refresh()
	show()
	set_process_input(true)

func _input(event: InputEvent) -> void:
	if not visible or _result == null: return
	if PadMenu.is_pad(event):
		if _card.visible:
			PadMenu.route(event, _card, _set_open.bind(false))
		elif event is InputEventJoypadButton and event.button_index == JOY_BUTTON_START:
			GamepadControls.note_device(event)
			get_viewport().set_input_as_handled()
			if event.pressed: _set_open(true)
		elif event is InputEventJoypadButton and event.pressed and _open.has_focus():
			_open.release_focus()
		# Victory leaves the clearing playable. Don't steal other buttons until
		# the player explicitly opens the recap with Start.
		return
	if event is InputEventKey and event.pressed and not event.echo:
		GamepadControls.note_device(event)
		if event.keycode == KEY_TAB or event.physical_keycode == KEY_TAB:
			_set_open(not _card.visible)
			get_viewport().set_input_as_handled()
		elif _card.visible and (event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel")):
			_set_open(false)
			get_viewport().set_input_as_handled()

func _set_open(on: bool) -> void:
	GamepadControls.live_menu(_card, on)
	_card.visible = on
	_open.visible = not on
	if on: _close.grab_focus()
	elif not GamepadControls.pad_active: _open.grab_focus()

func _build() -> void:
	_root = Control.new()
	add_child(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_open = _make_button("OpenRecap")
	_root.add_child(_open)
	_open.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_open.offset_left = -192
	_open.offset_right = 192
	_open.offset_top = 96
	_open.offset_bottom = 156
	_open.pressed.connect(func() -> void: _set_open(true))
	var center := CenterContainer.new()
	_root.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card = PanelContainer.new()
	_card.name = "RecapCard"
	_card.custom_minimum_size.x = 560
	var paper := HudStyle.Plate.new(Vector4(30, 20, 30, 20), 11)
	paper.fill = Color("201a25") # The old centre banner should not bleed through the recap.
	_card.add_theme_stylebox_override("panel", paper)
	center.add_child(_card)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 13)
	_card.add_child(col)
	_title = _label(32, HudStyle.BONE)
	col.add_child(_title)
	var line := HSeparator.new()
	col.add_child(line)
	_rows = GridContainer.new()
	_rows.columns = 2
	_rows.add_theme_constant_override("h_separation", 26)
	_rows.add_theme_constant_override("v_separation", 7)
	col.add_child(_rows)
	for _caption: String in CAPTIONS:
		var key := _label(24, HudStyle.COPPER)
		key.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_rows.add_child(key)
		var value := _label(25, HudStyle.BONE)
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_rows.add_child(value)
		_values.append(value)
	_restart_hint = _label(22, HudStyle.BONE_DIM)
	col.add_child(_restart_hint)
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 16)
	col.add_child(footer)
	_close = _make_button("CloseRecap")
	_close.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(_close)
	_close.pressed.connect(func() -> void: _set_open(false))
	_language = _make_button("Language")
	_language.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	footer.add_child(_language)
	_language.pressed.connect(func() -> void: Language.choose("ru" if Language.current == "en" else "en"))
	_close.focus_neighbor_right = _language.get_path()
	_language.focus_neighbor_left = _close.get_path()
	_replay = _make_button("ReplayClearing")
	col.add_child(_replay)
	_replay.pressed.connect(func() -> void:
		if _result != null: RunState.replay_clearing(_result.run_seed))
	_close.focus_neighbor_bottom = _replay.get_path()
	_language.focus_neighbor_bottom = _replay.get_path()
	_replay.focus_neighbor_top = _close.get_path()
	_new_run = _make_button("NewRun")
	_new_run.text = "NEW RUN"
	_new_run.pressed.connect(RunState.restart_run)
	col.add_child(_new_run)
	var report := ReportCard.new()
	col.add_child(report)
	report.setup(func() -> String: return _result.report_line if _result != null else "")
	_replay.focus_neighbor_bottom = report._button.get_path()
	report._button.focus_neighbor_top = _replay.get_path()
	_fit_text()
	Accessibility.text_size_changed.connect(_fit_text)

func _fit_text() -> void:
	Accessibility.fit_static_text(_root)

func _make_button(id: String) -> Button:
	var button := Button.new()
	button.name = id
	button.add_theme_font_size_override("font_size", 25)
	button.custom_minimum_size.y = 56
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	return button

func _label(point_size: int, colour: Color) -> Label:
	var label := Label.new()
	HudStyle.label(label, colour, point_size)
	return label

func _refresh() -> void:
	if _result == null or _root == null: return
	_new_run.visible = GamepadControls.pad_active
	_replay.visible = _result.run_mode == RunState.Mode.RUN and RunState.can_replay_clearing()
	if _replay.visible:
		_replay.text = tr("REPLAY THIS CLEARING")
		_replay.tooltip_text = tr("Same paths and seals. Start again with full health and no upgrades.")
	for i in CAPTIONS.size():
		(_rows.get_child(2*i) as Label).text = tr(CAPTIONS[i])
	_open.text = tr("Start · Run recap") if GamepadControls.pad_active else tr("Tab · Run recap")
	_title.text = tr("Ritual fulfilled") if _result.outcome == &"VICTORY" else tr("Ritual broken")
	var secs := floori(_result.elapsed_ms / 1000.0)
	_values[0].text = "%d:%02d" % [floori(secs / 60.0), secs % 60]
	_values[1].text = tr(Signs.SHORT.get(_result.district_id, "No seal chosen"))
	_values[2].text = str(_result.offerings)
	_values[3].text = str(_result.manual_deliveries)
	_values[4].text = _boss_name(_result.boss_id, "Not summoned")
	_values[5].text = _wound_text(_result.last_attacker, _result.last_wound)
	_restart_hint.text = tr("D-pad / LS · Move    A · Select    B / Start · Back") if GamepadControls.pad_active else tr("R — restart")
	_close.text = tr("BACK") if GamepadControls.pad_active else tr("Tab · Back")
	_language.text = "Русский" if Language.current == "en" else "English"

## Exact staged encounter names are known to the terminal recap but not
## the released roster or archive. Once 064 releases it, catalog wins.
func _boss_name(id: StringName, fallback: String) -> String:
	var entry := Roster.definition(id)
	if not entry.is_empty(): return tr(entry["name"])
	entry = StagedBosses.definition(id)
	if not entry.is_empty(): return tr(entry["name"])
	return tr(fallback)

## Keep the source and the actual move on separate lines so even the longest Russian
## enemy and move names fit the compact card. No translated strings in the frozen result.
func _wound_text(attacker: StringName, kind: StringName) -> String:
	if kind == &"": return tr("No hits taken")
	var enemy := EnemyRegistry.get_enemy(attacker)
	var who := _boss_name(attacker, "Unknown source")
	if enemy != null: who = tr(enemy.display_name)
	var move: String
	match kind:
		&"melee": move = tr("Melee strike")
		&"root_snare": move = tr("Root snare")
		&"lunge": move = tr("Lunge")
		&"bolt": move = tr("Magic bolt")
		&"marsh_island": move = tr("Marsh ember")
		&"paw": move = tr("Paw swipe")
		&"disc": move = tr("Disc pulse")
		&"ring": move = tr("Ring pulse")
		&"trample": move = tr("Trampling charge")
		&"pounce": move = tr("Pounce landing")
		&"counter_pounce": move = tr("Counterpounce landing")
		&"lunar_arc": move = tr("Lunar crescent")
		_: move = tr("Unknown attack")
	if kind == &"unattributed" and attacker == &"": return tr("Unidentified hit")
	return who + "\n" + move
