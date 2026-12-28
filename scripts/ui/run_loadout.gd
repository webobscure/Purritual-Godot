extends PanelContainer
## Read-only folio. Resolve current managers on open; never retain an old run,
## draw an offer from its RNG, grant an item, or acquire/release a pause here.
signal closed

const PAGE_SIZE := 4
enum Section { WEAPONS, UPGRADES, BLESSINGS }

var _section := Section.WEAPONS
var _page := 0
var _tabs: Array[Button] = []
var _names: Array[Label] = []
var _icons: Array[UpgradeIcon] = []
var _values: Array[Label] = []
var _rank: Label
var _empty: Label
var _pages: Label
var _prev: Button
var _next: Button
var _back: Button
var _switch_blade: Button

func _ready() -> void:
	name = "RunLoadout"
	custom_minimum_size = Vector2(908, 0)
	add_theme_stylebox_override("panel", HudStyle.Plate.new(Vector4(30, 20, 30, 20), 12))
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 13)
	add_child(col)
	var heading := HBoxContainer.new()
	col.add_child(heading)
	var title := _label(HudStyle.EMBER_HOT, 34)
	title.text = "EQUIPMENT"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(title)
	_rank = _label(HudStyle.SOUL, 26)
	heading.add_child(_rank)
	var strip := HBoxContainer.new()
	strip.add_theme_constant_override("separation", 10)
	col.add_child(strip)
	var group := ButtonGroup.new()
	for caption in ["Weapons", "Upgrades", "Blessings"]:
		var id := _tabs.size()
		var b := _button(caption)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.toggle_mode = true
		b.button_group = group
		b.pressed.connect(_select.bind(id))
		strip.add_child(b)
		_tabs.append(b)
	var rows := VBoxContainer.new()
	rows.custom_minimum_size.y = 220
	rows.add_theme_constant_override("separation", 6)
	col.add_child(rows)
	for i in PAGE_SIZE:
		var row := HBoxContainer.new()
		row.custom_minimum_size.y = 47
		row.add_theme_constant_override("separation", 18)
		rows.add_child(row)
		var icon := UpgradeIcon.new()
		icon.name = "InventoryMark%d" % i
		icon.custom_minimum_size = Vector2(42,42)
		icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(icon)
		_icons.append(icon)
		var caption := _label(HudStyle.BONE, 25)
		caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row.add_child(caption)
		_names.append(caption)
		var value := _label(HudStyle.EMBER_HOT, 25)
		row.add_child(value)
		_values.append(value)
	_empty = _label(HudStyle.BONE_DIM, 25)
	rows.add_child(_empty)
	_switch_blade = _button("")
	_switch_blade.name = "SwitchBlade"
	_switch_blade.pressed.connect(_switch_primary)
	col.add_child(_switch_blade)
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 12)
	col.add_child(footer)
	_prev = _button("Previous")
	_prev.pressed.connect(_turn.bind(-1))
	footer.add_child(_prev)
	_pages = _label(HudStyle.BONE, 23)
	footer.add_child(_pages)
	_next = _button("Next")
	_next.pressed.connect(_turn.bind(1))
	footer.add_child(_next)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(spacer)
	_back = _button("RETURN TO PAUSE")
	_back.pressed.connect(func() -> void: closed.emit())
	footer.add_child(_back)
	Language.changed.connect(_refresh)
	hide()

func open() -> void:
	show()
	_select(Section.WEAPONS)
	_tabs[0].grab_focus()

func _select(section: int) -> void:
	_section = section
	_page = 0
	_tabs[section].set_pressed_no_signal(true)
	_refresh()

func _turn(offset: int) -> void:
	_page += offset
	_refresh()
	if _next.disabled and _next.has_focus(): _prev.grab_focus()
	elif _prev.disabled and _prev.has_focus(): _next.grab_focus()

# Each entry is [translated title, value, optional tooltip, optional mark/rarity]. The dagger and ritual cast have
# damage, not invented item levels. Other entries correspond to actual cards.
func _entries() -> Array:
	var entries := []
	if _section == Section.BLESSINGS:
		for id in RunState.blessings.order:
			var d := BlessingRegistry.get_blessing(id)
			if d != null:
				var level := RunState.blessings.level_of(id)
				entries.append([tr(d.title), _level(level, d.max_level), tr(d.level_text[mini(level, d.max_level)])])
		return entries
	if _section == Section.WEAPONS:
		var player := get_tree().get_first_node_in_group("player")
		if is_instance_valid(player) and is_instance_valid(player.attack_area):
			var base_damage := RunState.value(RunState.ATTACK_DAMAGE)
			entries.append([tr("Ritual dagger"), tr("%d damage") % roundi(base_damage), "", &"base_dagger", -1])
			if is_instance_valid(player.katana) and player.katana.owned:
				entries.append([tr("Ash katana · Ultra-rare"),tr("%d damage") % roundi(base_damage * Balance.KATANA_DAMAGE_MULT),tr("Heavy stroke, slower recovery, narrower arc."), &"ash_katana", -1])
		if is_instance_valid(player) and is_instance_valid(player.ritual_cast):
			entries.append([tr("Ritual staff"), tr("%d damage") % Balance.RITUAL_CAST_DAMAGE, "", &"base_staff", -1])
	# all() only enumerates definitions; offers() would consume the live RNG.
	for d: UpgradeDefinition in UpgradeRegistry.all():
		var own := RunState.upgrades.level_of(d.id)
		if own > 0 and (d.weapon != &"") == (_section == Section.WEAPONS):
			entries.append([tr(d.title), _level(own, d.max_level), "", d.icon, d.rarity])
	return entries

func _switch_primary() -> void:
	var p := get_tree().get_first_node_in_group("player")
	if is_instance_valid(p) and is_instance_valid(p.katana) and p.katana.owned:
		p.katana.choose(not p.katana.selected)
		_refresh()

func _level(current: int, maximum: int) -> String:
	return tr("Rank %d/%d") % [current, maximum]

func _refresh() -> void:
	if not is_visible_in_tree(): return
	_rank.text = tr("LEVEL %d") % RunState.experience.level
	var player := get_tree().get_first_node_in_group("player")
	_switch_blade.visible = _section == Section.WEAPONS and is_instance_valid(player) and is_instance_valid(player.katana) and player.katana.owned
	if _switch_blade.visible: _switch_blade.text = tr("Equip ritual dagger") if player.katana.selected else tr("Equip ash katana")
	var entries := _entries()
	var count := maxi(1, ceili(float(entries.size()) / PAGE_SIZE))
	_page = clampi(_page, 0, count - 1)
	for i in PAGE_SIZE:
		var index := _page * PAGE_SIZE + i
		var used := index < entries.size()
		var row := _names[i].get_parent() as Control
		row.visible = used
		row.tooltip_text = entries[index][2] if used and entries[index].size() > 2 else ""
		var marked: bool = used and entries[index].size() > 3
		_icons[i].visible = marked
		_icons[i].icon = entries[index][3] if marked else &""
		_icons[i].colour = LevelUpScreen.RARITY_COLOURS.get(entries[index][4],RitualCard.GOLD_BRIGHT).lerp(RitualCard.GOLD_BRIGHT,.45) if marked else RitualCard.GOLD_BRIGHT
		_names[i].text = entries[index][0] if used else ""
		_values[i].text = entries[index][1] if used else ""
	_empty.text = "No blessings chosen yet." if _section == Section.BLESSINGS else "No upgrades chosen yet."
	_empty.visible = entries.is_empty()
	_prev.visible = count > 1
	_next.visible = count > 1
	_pages.visible = count > 1
	_prev.disabled = _page == 0
	_next.disabled = _page == count - 1
	_pages.text = "%d / %d" % [_page + 1, count]

func _label(ink: Color, font_size: int) -> Label:
	var label := Label.new()
	HudStyle.label(label, ink, font_size)
	return label

func _button(caption: String) -> Button:
	var b := Button.new()
	b.text = caption
	b.custom_minimum_size = Vector2(90, 50)
	b.add_theme_font_size_override("font_size", 23)
	b.add_theme_color_override("font_pressed_color", HudStyle.EMBER_HOT)
	b.add_theme_color_override("font_focus_color", HudStyle.EMBER_HOT)
	return b
