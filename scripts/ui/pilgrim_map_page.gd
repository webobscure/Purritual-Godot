extends PanelContainer
## Optional folio inside the existing pause. No separate pause token or reserved input.
signal closed
signal page_opened
const PilgrimJournal := preload("res://scripts/world/pilgrim_map_state.gd")
const Sheet := preload("res://scripts/ui/pilgrim_map_drawing.gd")
const CAPTION := "Discover paths and leave your own trail."

var _caption: Label
var _chart: Sheet
var _slot: VBoxContainer
var _back: Button
var _district_labels: Array[Label] = []
var _district_icons: Array[Control] = []
var _districts: Array[Dictionary] = []

func _ready() -> void:
	name = "PilgrimMapPage"
	var cover := StyleBoxFlat.new()
	cover.bg_color = Color("#241f28")
	cover.border_color = Color("#a38655")
	cover.set_border_width_all(3)
	cover.set_corner_radius_all(8)
	for side in [SIDE_LEFT, SIDE_RIGHT]: cover.set_content_margin(side, 26)
	for side in [SIDE_TOP, SIDE_BOTTOM]: cover.set_content_margin(side, 18)
	add_theme_stylebox_override("panel", cover)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	add_child(column)
	var title := _label("PILGRIM MAP", 40)
	title.add_theme_font_override("font", RitualCard.serif())
	title.add_theme_color_override("font_color", Sheet.GOLD)
	column.add_child(title)
	_caption = _label(CAPTION, 23)
	_caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_caption)
	var spread := HBoxContainer.new()
	spread.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spread.add_theme_constant_override("separation", 22)
	column.add_child(spread)
	_chart = Sheet.new()
	_chart.name = "Chart"
	_chart.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_chart.custom_minimum_size = Vector2(700, 420)
	_chart.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_chart.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spread.add_child(_chart)
	var rail := VBoxContainer.new()
	rail.name = "MapLegend"
	rail.custom_minimum_size.x = 365
	rail.alignment = BoxContainer.ALIGNMENT_CENTER
	rail.add_theme_constant_override("separation", 6)
	spread.add_child(rail)
	var heading := _label("DISTRICTS", 26)
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	heading.add_theme_color_override("font_color", Sheet.GOLD)
	rail.add_child(heading)
	for i in 4:
		var pair := _legend_pair(rail)
		var icon := _icon(pair)
		icon.draw.connect(_paint_district.bind(icon, i))
		_district_icons.append(icon)
		var district := _label("", 25)
		district.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		pair.add_child(district)
		_district_labels.append(district)
	var separator := HSeparator.new()
	separator.add_theme_constant_override("separation", 10)
	rail.add_child(separator)
	_legend_item(rail, 0, "Your position")
	_legend_item(rail, 1, "Ritual pit")
	_legend_item(rail, 2, "Visited junction")
	_legend_item(rail, 3, "Main roads")
	_legend_item(rail, 4, "Walked roads")
	_legend_item(rail, 5, "Explored ground")
	_slot = VBoxContainer.new()
	_slot.name = "WaypointControls"
	_slot.custom_minimum_size.y = 48
	column.add_child(_slot)
	_back = Button.new()
	_back.name = "MapBack"
	_back.text = "FOLD MAP"
	_back.custom_minimum_size = Vector2(290, 52)
	_back.add_theme_font_size_override("font_size", 25)
	_back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_back.pressed.connect(func() -> void: closed.emit())
	column.add_child(_back)
	get_viewport().size_changed.connect(_layout)
	Language.changed.connect(_sync_districts)
	_layout()
	hide()

func _layout() -> void:
	# Leave equal margins at both supported aspect ratios, using the extra
	# logical height of a 4:3 window for the chart rather than dead parchment.
	var available := get_viewport_rect().size
	custom_minimum_size = Vector2(minf(1430.0, available.x - 56.0), minf(1160.0, available.y - 44.0))

func _label(key: String, px: int) -> Label:
	var l := Label.new()
	l.text = key
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", Sheet.BONE)
	return l

func _legend_pair(rail: VBoxContainer) -> HBoxContainer:
	var pair := HBoxContainer.new()
	pair.add_theme_constant_override("separation", 12)
	rail.add_child(pair)
	return pair

func _icon(row: HBoxContainer) -> Control:
	var icon := Control.new()
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.custom_minimum_size = Vector2(40, 35)
	row.add_child(icon)
	return icon

func _legend_item(rail: VBoxContainer, symbol: int, key: String) -> void:
	var pair := _legend_pair(rail)
	var icon := _icon(pair)
	icon.draw.connect(_paint_icon.bind(icon, symbol))
	var line := _label(key, 24)
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	pair.add_child(line)

func _paint_icon(icon: Control, symbol: int) -> void:
	Sheet.glyph(icon, icon.size * 0.5, symbol, 11.0)

func _paint_district(icon: Control, index: int) -> void:
	if index < _districts.size():
		Sheet.district_sigil(icon, icon.size * 0.5, index, 15.0, _districts[index]["tone"])

func _sync_districts() -> void:
	if not is_instance_valid(_chart.state): return
	_districts = _chart.state.overview_districts()
	for i in _district_labels.size():
		var known := i < _districts.size()
		_district_labels[i].text = _districts[i]["name"] if known else ""
		_district_icons[i].queue_redraw()

func open(state: PilgrimJournal) -> void:
	_chart.state = state
	_sync_districts()
	_layout()
	show()
	Accessibility.fit_static_text(self)
	_chart.queue_redraw()
	_back.grab_focus()
	page_opened.emit()

func waypoint_host() -> VBoxContainer:
	return _slot

func set_waypoint(id: StringName) -> void:
	if not is_instance_valid(_chart.state): return
	_chart.marked = id if _chart.state.discovered_junctions().has(id) else &""
	_chart.queue_redraw()

func set_waypoint_hint(text: String) -> void:
	_caption.text = CAPTION if text.is_empty() else text
