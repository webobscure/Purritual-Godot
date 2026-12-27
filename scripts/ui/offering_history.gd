extends PanelContainer
## Three immutable accepted ritual receipts from this run's ledger, newest first.
## Pure presentation: no RNG, reward rolls, energy changes, signal dedupe or
## second pause. Rows show what the pit actually credited, not catalogue values.
signal closed
const ROW_LIMIT := 3
var _rows: Array[Dictionary] = []
var _shown: Array[Dictionary] = []
var _empty: Label
var _back: Button

func _ready() -> void:
	name = "OfferingHistory"
	custom_minimum_size = Vector2(940, 0)
	add_theme_stylebox_override("panel", HudStyle.Plate.new(Vector4(30, 18, 30, 20), 12))
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	add_child(col)
	var title := _label(HudStyle.EMBER_HOT, 36)
	title.text = "LAST OFFERINGS"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(title)
	var hint := _label(HudStyle.BONE_DIM, 24)
	hint.text = "Latest accepted gifts in this run"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(hint)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 8)
	col.add_child(list)
	for i in ROW_LIMIT:
		var plate := PanelContainer.new()
		plate.name = "Receipt%d" % i
		var trim := HudStyle.Plate.new(Vector4(16, 8, 16, 8), 6, false)
		trim.fill = HudStyle.TRACK
		plate.add_theme_stylebox_override("panel", trim)
		list.add_child(plate)
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 18)
		plate.add_child(line)
		var identity := VBoxContainer.new()
		identity.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		identity.add_theme_constant_override("separation", 3)
		line.add_child(identity)
		var species := _label(HudStyle.BONE, 29)
		species.name = "Species"
		species.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		identity.add_child(species)
		var source := _label(HudStyle.BONE_DIM, 23)
		source.name = "Source"
		identity.add_child(source)
		var value := VBoxContainer.new()
		value.custom_minimum_size.x = 390
		value.add_theme_constant_override("separation", 3)
		line.add_child(value)
		var credit := _label(HudStyle.EMBER_HOT, 34)
		credit.name = "Credited"
		credit.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		value.add_child(credit)
		var range_label := _label(HudStyle.BONE, 23)
		range_label.name = "EnergyRange"
		range_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		value.add_child(range_label)
		var cap := _label(HudStyle.VIOLET, 21)
		cap.name = "Capped"
		cap.text = "Capped at ritual limit"
		cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		value.add_child(cap)
		_rows.append({"panel": plate, "species": species, "source": source,
			"credit": credit, "range": range_label, "cap": cap})
	_empty = _label(HudStyle.BONE_DIM, 27)
	_empty.name = "Empty"
	_empty.text = "No offerings accepted yet."
	_empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_empty.custom_minimum_size.y = 95
	_empty.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	list.add_child(_empty)
	_back = Button.new()
	_back.name = "OfferingHistoryBack"
	_back.text = "RETURN TO PAUSE"
	_back.custom_minimum_size = Vector2(310, 54)
	_back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_back.add_theme_font_size_override("font_size", 25)
	_back.add_theme_color_override("font_focus_color", HudStyle.EMBER_HOT)
	_back.pressed.connect(func() -> void: closed.emit())
	col.add_child(_back)
	Language.changed.connect(_refresh)
	RunState.run_started.connect(_reset)
	hide()

func _label(ink: Color, px: int) -> Label:
	var l := Label.new()
	HudStyle.label(l, ink, px)
	return l

func open() -> void:
	show()
	_refresh()
	Accessibility.fit_static_text(self)
	_back.grab_focus()

func _reset() -> void:
	_shown.clear()
	if is_visible_in_tree():
		_refresh()

func _refresh() -> void:
	if not is_visible_in_tree():
		return
	_shown = RunState.ledger.recent_offerings() if RunState.ledger != null else []
	for i in ROW_LIMIT:
		var row: Dictionary = _rows[i]
		var used := i < _shown.size()
		row.panel.visible = used
		if not used:
			continue
		var receipt := _shown[i]
		var species := CatRegistry.get_species(receipt.species)
		row.species.text = tr(species.display_name) if species != null else tr("Unknown cat")
		match StringName(receipt.source):
			&"manual_throw": row.source.text = tr("Hand throw")
			&"spectral_leash": row.source.text = tr("Spectral leash")
			_: row.source.text = tr("Unknown source")
		row.credit.text = "+%d" % int(receipt.credit)
		row.range.text = tr("Energy %d → %d / %d") % [receipt.before, receipt.after, receipt.target]
		row.cap.visible = bool(receipt.clipped)
	_empty.visible = _shown.is_empty()

## Copy-only readout for integration tests, independent of stored ledger arrays.
func displayed_receipts() -> Array[Dictionary]:
	return _shown.duplicate(true)
