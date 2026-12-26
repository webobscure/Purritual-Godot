extends PanelContainer
## Optional folio inside the existing pause. No separate pause token or reserved input.
signal closed
signal page_opened
# Resolve locally: Project Manager Run can reuse a pre-update class cache.
const PilgrimJournal := preload("res://scripts/world/pilgrim_map_state.gd")
const Sheet := preload("res://scripts/ui/pilgrim_map_drawing.gd")
const CAPTION := "Only paths you have walked appear here."

var _caption: Label
var _chart: Sheet
var _slot: VBoxContainer
var _back: Button

func _ready() -> void:
	name = "PilgrimMapPage"
	custom_minimum_size = Vector2(1020, 670)
	var cover := StyleBoxFlat.new()
	cover.bg_color = Color("#241f28")
	cover.border_color = Color("#a38655")
	cover.set_border_width_all(3)
	cover.set_corner_radius_all(8)
	for side in [SIDE_LEFT, SIDE_RIGHT]: cover.set_content_margin(side, 34)
	for side in [SIDE_TOP, SIDE_BOTTOM]: cover.set_content_margin(side, 20)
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
	_chart = Sheet.new()
	_chart.name = "Chart"
	_chart.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_chart.custom_minimum_size.y = 260
	_chart.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(_chart)
	var legend := HBoxContainer.new()
	legend.alignment = BoxContainer.ALIGNMENT_CENTER
	legend.add_theme_constant_override("separation", 32)
	column.add_child(legend)
	_legend_item(legend, 0, "Your position")
	_legend_item(legend, 1, "Ritual pit")
	_legend_item(legend, 2, "Visited junction")
	_slot = VBoxContainer.new()
	_slot.name = "WaypointControls"
	column.add_child(_slot)
	_back = Button.new()
	_back.name = "MapBack"
	_back.text = "FOLD MAP"
	_back.custom_minimum_size = Vector2(290, 52)
	_back.add_theme_font_size_override("font_size", 25)
	_back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_back.pressed.connect(func() -> void: closed.emit())
	column.add_child(_back)
	hide()

func _label(key: String, px: int) -> Label:
	var l := Label.new()
	l.text = key
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", Sheet.BONE)
	return l

func _legend_item(row: HBoxContainer, symbol: int, key: String) -> void:
	var pair := HBoxContainer.new()
	pair.add_theme_constant_override("separation", 7)
	row.add_child(pair)
	var icon := Control.new()
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.custom_minimum_size.x = 28
	icon.draw.connect(_paint_icon.bind(icon, symbol))
	pair.add_child(icon)
	pair.add_child(_label(key, 24))

func _paint_icon(icon: Control, symbol: int) -> void:
	Sheet.glyph(icon, icon.size * 0.5, symbol, 10.0)

func open(state: PilgrimJournal) -> void:
	_chart.state = state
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
