extends Control
const Hints := preload("res://scripts/ui/input_hints.gd")
## An insert within the pause menu, not a second pause owner. Direct keyboard shortcuts,
## native focus, chapter indices, textual stamps (never colour alone).
signal closed
const Catalog := preload("res://scripts/bestiary/catalog.gd")
const Profile := preload("res://scripts/bestiary/profile.gd")
const Emblem := preload("res://scripts/bestiary/engraving.gd")
const BONE := Color("f1e7d3")
const GOLD := Color("eccb8e")
const MUTED := Color("d0c0af")
var profile: Profile
var shelf := 0
var folio := 0
var _regular := true
var panel := Panel.new()
var collection := Label.new()
var mast := Label.new()
var tabs: Array[Button] = []
var rows: Array[Button] = []
var index_cap := Label.new()
var chapter := Label.new()
var title := Label.new()
var tag := Label.new()
var legend := Label.new()
var caution := Label.new()
var stats := Label.new()
var hint := Label.new()
var back := Button.new()
var art := Emblem.new()
var rule := ColorRect.new()

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var shade := ColorRect.new()
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.color = Color("110e15ed")
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	add_child(panel)
	panel.add_theme_stylebox_override("panel", _box(Color("211a20"), Color("947458"), 2))
	_label(mast, "The Field Bestiary", true)
	_label(collection, "", false, GOLD)
	collection.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_label(index_cap, "INDEX  /  FIELD FOLIOS", false, GOLD)
	_label(chapter, "", false, GOLD)
	_label(title, "", true)
	_label(tag, "", false, MUTED)
	_label(legend, "", true)
	_label(caution, "", false)
	_label(stats, "", false, GOLD)
	_label(hint, "", false, MUTED)
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(art)
	rule.color = Color("6a554c")
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(rule)
	for i in Catalog.SHELVES.size():
		var b := Button.new()
		_button(b)
		b.pressed.connect(_chapter_to.bind(i))
		tabs.append(b)
	_button(back)
	back.text = "RETURN TO PAUSE"
	back.pressed.connect(close)
	get_viewport().size_changed.connect(_layout)
	Accessibility.text_size_changed.connect(_layout)
	Hints.watch_changes(func() -> void:
		if visible and profile != null: _refresh())
	Language.changed.connect(func() -> void:
		if visible and profile != null: _refresh())
	hide()

func open(p: Profile, regular: bool = true) -> void:
	if visible: return
	profile = p
	_regular = regular
	var required := 0
	for entries in profile.catalog.shelves: required = maxi(required, entries.size())
	while rows.size() < required:
		var b := Button.new()
		_button(b)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.pressed.connect(_folio_to.bind(rows.size()))
		rows.append(b)
	shelf = 0
	folio = 0
	# Start on a legible page when possible instead of a wall of undiscovered names.
	for i in profile.catalog.shelves[0].size():
		if profile.bits(profile.catalog.shelves[0][i]) & Catalog.SEEN:
			folio = i
			break
	show()
	add_to_group("open_field_bestiary")
	_refresh()
	tabs[0].grab_focus()

func close() -> void:
	if not visible: return
	hide()
	remove_from_group("open_field_bestiary")
	closed.emit()

func _chapter_to(n: int) -> void:
	shelf = n
	folio = 0
	_refresh()
func _folio_to(n: int) -> void:
	folio = n
	_refresh()

func _refresh() -> void:
	var entries: Array = profile.catalog.shelves[shelf]
	var entry: Dictionary = profile.catalog.pages[entries[folio]]
	var flags := profile.bits(entry.id)
	var discovered := bool(flags & Catalog.SEEN)
	collection.text = tr("%02d / %02d   ENCOUNTERED") % [profile.seen_count(), profile.catalog.pages.size()]
	if not _regular: collection.text = "PREVIEW   /   NOT RECORDING"
	elif profile.read_only: collection.text = "NEWER SAVE   /   READ ONLY"
	for i in tabs.size():
		tabs[i].text = "%s   %d/%d" % [tr(Catalog.SHELVES[i]), profile.seen_count(i), profile.catalog.shelves[i].size()]
		if not _regular or profile.read_only:
			tabs[i].text = "%s   ·   %d" % [tr(Catalog.SHELVES[i]), profile.catalog.shelves[i].size()]
		_highlight(tabs[i], i == shelf)
	for i in rows.size():
		rows[i].visible = i < entries.size()
		if not rows[i].visible: continue
		var id: String = entries[i]
		var label: String = profile.catalog.pages[id].title if profile.bits(id) & Catalog.SEEN else "Sealed folio"
		rows[i].text = "%s  %02d   %s" % ["›" if i == folio else " ", i + 1, tr(label)]
		_highlight(rows[i], i == folio)
	chapter.text = tr("%s   /   FOLIO %02d") % [tr(Catalog.SHELVES[shelf]).to_upper(), folio + 1]
	title.text = entry.title if discovered else "A sealed folio"
	tag.text = entry.tag if discovered else "Unrecorded"
	if discovered and shelf == 0:
		var species := CatRegistry.get_species(StringName(entry.raw))
		tag.text = tr("%s   ·   %d base energy") % [tr(String(CatDefinition.Rarity.keys()[species.rarity]).capitalize()), species.ritual_energy]
	legend.text = entry.lore if discovered else "Pressed between these leaves is a blank slip. There is room for a name."
	caution.text = entry.hint if discovered else "Encounter this creature during a regular run to make its entry legible."
	if discovered:
		if shelf == 0:
			stats.text = tr("Caught: %s     Offered: %s") % [_yes(flags & Catalog.CAUGHT), _yes(flags & Catalog.OFFERED)]
		else:
			stats.text = tr("Defeated: %s") % _yes(flags & Catalog.DEFEATED)
	else: stats.text = "No field marks yet"
	art.key = entry.raw if discovered else ""
	art.queue_redraw()
	hint.text = tr("D-pad / LS · Move    A · Select    B / Start · Back") if Hints.using_pad() else Hints.text("Tab / Enter   Select     ·     {pause}   Return")
	if not _regular: hint.text = "Preview only. Discoveries are saved in regular runs."
	elif profile.read_only: hint.text = "Newer save format. This edition cannot write to it."
	elif profile.last_error != OK: hint.text = "Progress is in memory only. Check local storage."
	# Explicit native focus cycle, including hidden rows after a shelf change.
	var order: Array = []
	order.append_array(tabs)
	for row in rows:
		if row.visible: order.append(row)
	order.append(back)
	for i in order.size():
		order[i].focus_next = order[(i+1) % order.size()].get_path()
		order[i].focus_previous = order[posmod(i-1, order.size())].get_path()
	_layout()

func _yes(flag: int) -> String:
	return tr("Yes") if flag else tr("No")

func _input(e: InputEvent) -> void:
	if not is_visible_in_tree(): return
	if e is InputEventKey or e is InputEventMouseButton: GamepadControls.note_device(e)
	if e is InputEventKey:
		if e.keycode in [KEY_TAB, KEY_ENTER, KEY_KP_ENTER, KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT]: return
		if (e.is_action_pressed("pause") or e.keycode == KEY_ESCAPE) and e.pressed and not e.echo: close()
		get_viewport().set_input_as_handled()
	elif e is InputEventAction:
		if e.is_action_pressed("pause"): close()
		elif e.action in [&"ui_accept", &"ui_focus_next", &"ui_focus_prev", &"ui_up", &"ui_down", &"ui_left", &"ui_right"]: return
		get_viewport().set_input_as_handled()

func _label(l: Label, words: String, serif := false, ink := BONE) -> void:
	l.text = words
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_color_override("font_color", ink)
	if serif: l.add_theme_font_override("font", RitualCard.serif())
	panel.add_child(l)

func _button(b: Button) -> void:
	panel.add_child(b)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_color_override("font_color", BONE)
	b.add_theme_color_override("font_hover_color", GOLD)
	b.add_theme_color_override("font_focus_color", GOLD)
	for st in ["hover", "pressed"]:
		b.add_theme_stylebox_override(st, _box(Color("44303a"), GOLD, 1))
	var focus := _box(Color.TRANSPARENT, GOLD, 2)
	focus.draw_center = false
	b.add_theme_stylebox_override("focus", focus)
	_highlight(b, false)

func _box(fill: Color, edge: Color, width: int) -> StyleBoxFlat:
	var st := StyleBoxFlat.new()
	st.bg_color = fill
	st.border_color = edge
	st.set_border_width_all(width)
	st.content_margin_left = 8.0
	st.content_margin_right = 8.0
	return st

func _highlight(b: Button, on: bool) -> void:
	b.add_theme_stylebox_override("normal", _box(Color("3b2b30") if on else Color("262027"),
		GOLD if on else Color("695751"), 2 if on else 1))

func _put(c: Control, x: float, y: float, w: float, h: float, k: float) -> void:
	c.position = Vector2(x, y) * k
	c.size = Vector2(w, h) * k

func _layout() -> void:
	_arrange()
	# Wrapped labels can initially retain their narrow, pre-layout minimum height.
	# Apply requested heights again once their final width has shaped the text.
	_arrange.call_deferred()

func _arrange() -> void:
	if not is_inside_tree() or not visible or profile == null: return
	var k := 1.0 / maxf(get_viewport().get_final_transform().get_scale().x, 0.01)
	var screen := get_viewport().get_visible_rect().size / k
	var w := minf(1050.0, screen.x - 26)
	var h := minf(626.0, screen.y - 24)
	var compact := w < 850 or h < 570
	var p := 21.0 if compact else 36.0
	panel.position = (screen - Vector2(w, h)) * k * 0.5
	panel.size = Vector2(w, h) * k
	var left := floorf((w - p * 2.0) * 0.32)
	var right := left + p + 26
	var rw := w - right - p
	var middle := 130.0 if Accessibility.large_text else 140.0
	var footer := h - 67.0
	for control in [mast, collection, index_cap, chapter, title, tag, legend, caution, stats, hint, back] + tabs + rows:
		var fs := 15.0
		if control in [collection,index_cap,chapter,tag,hint]: fs = 13
		elif control == mast: fs = 31 if compact else 37
		elif control == title: fs = 26 if compact else 32
		elif control == legend: fs = 18 if compact else 21
		elif control == caution or control == stats: fs = 16 if compact else 18
		control.add_theme_font_size_override("font_size", maxi(1, roundi(fs * k * (1.18 if Accessibility.large_text else 1.0))))
	_put(mast,p,14,w-2*p-230,51,k)
	_put(collection,w-p-222,25,222,30,k)
	var tw := (w - p * 2 - 16) / 3.0
	for i in tabs.size(): _put(tabs[i],p + i*(tw+8),73,tw,43,k)
	_put(index_cap,p,middle,left,22,k)
	var rh := minf(44, (footer-middle-38)/maxi(rows.size(),1)-4)
	for i in rows.size(): _put(rows[i],p,middle+32+i*(rh+4),left,rh,k)
	_put(rule,right-14,middle,1,footer-middle-4,k)
	_put(chapter,right,middle,rw-76,22,k)
	_put(title,right,middle+29,rw-72,47,k)
	_put(tag,right,middle+77,rw,28,k)
	_put(art,w-p-67,middle+6,64,64,k)
	var usable := footer - (middle + 122) - 48
	var first := floorf(usable * 0.49)
	_put(legend,right,middle+117,rw,first,k)
	_put(caution,right,middle+124+first,rw,usable-first,k)
	_put(stats,right,footer-38,rw,36,k)
	var back_w := 213.0 if Accessibility.large_text else 185.0
	_put(hint,p,footer+11,w-p*2-back_w-8,38,k)
	_put(back,w-p-back_w,footer+6,back_w,42,k)
