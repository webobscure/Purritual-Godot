extends Control
const Hints := preload("res://scripts/ui/input_hints.gd")
## An insert within the pause menu, not a second pause owner. Direct keyboard shortcuts,
## native focus, chapter indices, textual stamps (never colour alone).
signal closed
const Catalog := preload("res://scripts/bestiary/catalog.gd")
const Profile := preload("res://scripts/bestiary/profile.gd")
const Emblem := preload("res://scripts/bestiary/engraving.gd")
const CatFacts := preload("res://scripts/bestiary/cat_folio_facts.gd")
const BossDiagram := preload("res://scripts/bestiary/boss_movement_diagram.gd")
const Roster := preload("res://scripts/bosses/boss_roster.gd")
const DistrictNames := preload("res://scripts/world/pilgrim_map_state.gd")
const FREED_NOTES := {
	"boss/great_one": "It folds its ears at the clink of a bowl. The paw that shook the earth now fits in your palm.",
	"boss/veiled_oracle": "The voices under the stone fall silent. The Sphynx curls up against a warm wrist.",
	"boss/briar_regent": "The Maine Coon sits still while you comb the last thorn from its ruff.",
	"boss/bengal_huntress": "Something stirs beneath a leaf. For once the Bengal watches without giving chase.",
	"boss/lunar_guardian": "The silver cat blinks. For the first time, its eyes hold an ordinary moon.",
}
const BONE := Color("f1e7d3")
const GOLD := Color("eccb8e")
const MUTED := Color("d0c0af")
var profile: Profile
## Bound only on actual ordinary book opening, never an in-memory layout/preview
## profile assigned later or a hidden page. Reading is a separate sidecar.
var _reading_owner: Profile
var shelf := 0
var folio := 0
var _regular := true
var panel := Panel.new()
var collection := Label.new()
var v2_summary := Label.new()
var mast := Label.new()
var tabs: Array[Button] = []
var rows: Array[Button] = []
var index_cap := Label.new()
var next_new := Button.new()
var chapter := Label.new()
var title := Label.new()
var tag := Label.new()
var cat_handling := Label.new()
var cat_gift := Label.new()
var boss_preference := Label.new()
var boss_prediction := Label.new()
var legend := Label.new()
var caution := Label.new()
var stats := Label.new()
var hint := Label.new()
var back := Button.new()
var art := Emblem.new()
var movement_diagram := BossDiagram.new()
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
	v2_summary.name = "AchievementV2Summary"
	_label(v2_summary, "", false, MUTED)
	v2_summary.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	v2_summary.hide()
	_label(index_cap, "INDEX  /  FIELD FOLIOS", false, GOLD)
	next_new.name = "NextUnreadFolio"
	_button(next_new)
	next_new.pressed.connect(_next_unread)
	next_new.hide()
	_label(chapter, "", false, GOLD)
	_label(title, "", true)
	_label(tag, "", false, MUTED)
	cat_handling.name = "CatHandling"
	cat_gift.name = "CatGift"
	_label(cat_handling, "", false, MUTED)
	_label(cat_gift, "", false, GOLD)
	cat_handling.hide()
	cat_gift.hide()
	boss_preference.name = "BossTerrainPreference"
	boss_prediction.name = "BossTerrainPrediction"
	_label(boss_preference, "", false, GOLD)
	_label(boss_prediction, "", false, MUTED)
	boss_preference.hide()
	boss_prediction.hide()
	_label(legend, "", true)
	_label(caution, "", false)
	_label(stats, "", false, GOLD)
	_label(hint, "", false, MUTED)
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(art)
	panel.add_child(movement_diagram)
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
	_reading_owner = p if regular else null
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
	if _reading_enabled(): profile.flush_reading()
	_reading_owner = null
	hide()
	remove_from_group("open_field_bestiary")
	closed.emit()

func _chapter_to(n: int) -> void:
	shelf = n
	folio = 0
	_refresh()
func _folio_to(n: int) -> void:
	if profile == null or n < 0 or n >= profile.catalog.shelves[shelf].size(): return
	folio = n
	_mark_opened()
	_refresh()

func _reading_enabled() -> bool:
	return _regular and is_instance_valid(profile) and profile == _reading_owner and profile.reading_available()

## Only explicit row activation (mouse/native keyboard/pad release) or the new
## shortcut consumes an already discovered page. Opening the book, selecting a
## shelf, hover, focus, layout or language refresh never consumes unread state.
func _mark_opened() -> void:
	if is_visible_in_tree() and _reading_enabled():
		profile.mark_read(profile.catalog.shelves[shelf][folio])

func _next_unread() -> void:
	if not is_visible_in_tree() or not _reading_enabled(): return
	var ids := profile.unread_ids()
	if ids.is_empty(): return
	var id: String = ids[0]
	shelf = int(profile.catalog.pages[id].shelf)
	folio = profile.catalog.shelves[shelf].find(id)
	_mark_opened()
	_refresh()
	if next_new.disabled or not next_new.visible: rows[folio].grab_focus()

func _refresh() -> void:
	var entries: Array = profile.catalog.shelves[shelf]
	var entry: Dictionary = profile.catalog.pages[entries[folio]]
	var flags := profile.bits(entry.id)
	var discovered := bool(flags & Catalog.SEEN)
	collection.text = tr("%02d / %02d   ENCOUNTERED") % [profile.seen_count(), profile.catalog.pages.size()]
	if not _regular: collection.text = "PREVIEW   /   NOT RECORDING"
	elif profile.read_only: collection.text = "NEWER SAVE   /   READ ONLY"
	v2_summary.visible = _regular and profile.v2_available()
	v2_summary.text = ""
	if v2_summary.visible:
		var counts := profile.v2_progress()
		# All five were rescued, including on an older compatible save. Later
		# runs are echoes, not a second capture of a freed guardian.
		if shelf == 2 and counts.defeated == counts.pantheon_total:
			collection.text = tr("Dawn restored · Hunt the echoes")
		var regions: String = "%d/%d" % [counts.districts, counts.district_total] if counts.regions_available else "—/%d" % counts.district_total
		v2_summary.text = tr("Seen %d/%d · Freed %d/%d · Regions %s") % [counts.seen, counts.pantheon_total, counts.defeated, counts.pantheon_total, regions]
	for i in tabs.size():
		tabs[i].text = "%s   %d/%d" % [tr(Catalog.SHELVES[i]), profile.seen_count(i), profile.catalog.shelves[i].size()]
		if not _regular or profile.read_only:
			tabs[i].text = "%s   ·   %d" % [tr(Catalog.SHELVES[i]), profile.catalog.shelves[i].size()]
		_highlight(tabs[i], i == shelf)
	var reading_enabled := _reading_enabled()
	var unread: Array[String] = []
	if reading_enabled: unread = profile.unread_ids()
	next_new.visible = reading_enabled
	index_cap.visible = not reading_enabled
	next_new.disabled = unread.is_empty()
	next_new.text = tr("✓ No new entries") if unread.is_empty() else tr("✦ Next new (%d)") % unread.size()
	next_new.tooltip_text = tr("✦ New · ✓ Read. Open a discovered folio to mark it read.") if reading_enabled else ""
	for i in rows.size():
		rows[i].visible = i < entries.size()
		rows[i].tooltip_text = ""
		if not rows[i].visible: continue
		var id: String = entries[i]
		var revealed := bool(profile.bits(id) & Catalog.SEEN)
		var label: String = profile.catalog.pages[id].title if revealed else "Sealed folio"
		var mark := " "
		if reading_enabled and revealed:
			var already := profile.is_read(id)
			mark = "✓" if already else "✦"
			rows[i].tooltip_text = tr("Read entry" if already else "New entry")
		rows[i].text = "%s%s %02d   %s" % ["›" if i == folio else " ", mark, i + 1, tr(label)]
		_highlight(rows[i], i == folio)
	chapter.text = tr("%s   /   FOLIO %02d") % [tr(Catalog.SHELVES[shelf]).to_upper(), folio + 1]
	title.text = entry.title if discovered else "A sealed folio"
	tag.text = entry.tag if discovered else "Unrecorded"
	# Clear even hidden contents on every selection: neither a sealed folio
	# nor an adversary can retain the previously discovered cat's values.
	cat_handling.text = ""
	cat_gift.text = ""
	cat_handling.hide()
	cat_gift.hide()
	# Preference is authored metadata, not a remembered cause of this encounter.
	# Clear hidden contents as well as visibility so a sealed folio, other shelf,
	# or non-recording preview cannot disclose the previous boss or terrain.
	boss_preference.text = ""
	boss_prediction.text = ""
	boss_preference.hide()
	boss_prediction.hide()
	if discovered and shelf == 2 and _regular:
		_show_boss_preference(StringName(entry.raw))
	if discovered and shelf == 0:
		var species := CatRegistry.get_species(StringName(entry.raw))
		var facts := CatFacts.from_species(species)
		tag.text = tr("%s · RUN base energy: %d (no bonuses)") % [tr(String(CatDefinition.Rarity.keys()[species.rarity]).capitalize()), facts.base_energy]
		cat_handling.text = tr("Base speeds vs normal cat: carry walk %d%% · throw %d%%") % [facts.carry_walk_percent, facts.throw_speed_percent]
		cat_gift.text = tr("Gift: %s") % facts.gift
		cat_handling.show()
		cat_gift.show()
	legend.text = entry.lore if discovered else "Pressed between these leaves is a blank slip. There is room for a name."
	if discovered and _regular and shelf == 2 and profile.guardian_freed(entry.id):
		var breed: String = Roster.definition(StringName(entry.raw)).get("breed", "")
		tag.text = tr("Freed guardian · %s") % tr(breed)
		legend.text = FREED_NOTES[entry.id]
	caution.text = entry.hint if discovered else "Encounter this creature during a regular run to make its entry legible."
	if discovered:
		if shelf == 0:
			stats.text = tr("Caught: %s     Offered: %s") % [_yes(flags & Catalog.CAUGHT), _yes(flags & Catalog.OFFERED)]
		elif shelf == 2:
			stats.text = tr("Seal broken: %s") % _yes(flags & Catalog.DEFEATED)
		else:
			stats.text = tr("Defeated: %s") % _yes(flags & Catalog.DEFEATED)
	else: stats.text = "No field marks yet"
	art.key = entry.raw if discovered else ""
	art.queue_redraw()
	movement_diagram.set_folio(StringName(entry.raw), discovered and shelf == 2)
	hint.text = tr("D-pad / LS · Move    A · Select    B / Start · Back") if Hints.using_pad() else Hints.text("Tab / Enter   Select     ·     {pause}   Return")
	if not _regular: hint.text = "Preview only. Discoveries are saved in regular runs."
	elif profile.read_only: hint.text = "Newer save format. This edition cannot write to it."
	elif profile.reading.read_only: hint.text = "Reading marks unavailable. This edition cannot write to them."
	elif profile.last_error != OK or profile.reading.last_error != OK: hint.text = "Progress is in memory only. Check local storage."
	# Explicit native focus cycle, including hidden rows after a shelf change.
	var order: Array = []
	order.append_array(tabs)
	if next_new.visible and not next_new.disabled: order.append(next_new)
	for row in rows:
		if row.visible: order.append(row)
	order.append(back)
	for i in order.size():
		order[i].focus_next = order[(i+1) % order.size()].get_path()
		order[i].focus_previous = order[posmod(i-1, order.size())].get_path()
	_layout()

## Only an already-seen, released boss's *declared* terrain affinities. Names
## come from the normal map legend; don't surface unchosen/sealed route IDs,
## a staged trial or the current district as evidence of what caused a summon.
func _show_boss_preference(id: StringName) -> void:
	var definition := Roster.definition(id)
	if definition.is_empty() or bool(definition.get("trial_only", true)):
		return
	var names := PackedStringArray()
	for zone in definition.get("zones", []):
		if DistrictNames.DISTRICT_NAMES.has(zone):
			var terrain_name := tr(String(DistrictNames.DISTRICT_NAMES[zone]))
			if not names.has(terrain_name): names.append(terrain_name)
	if names.is_empty(): return
	boss_preference.text = tr("Favoured omen terrain: %s") % " · ".join(names)
	boss_prediction.text = tr("More likely, never guaranteed.")
	boss_preference.show()
	boss_prediction.show()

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
	var cat_page := cat_handling.visible
	var boss_page := boss_preference.visible
	var detail_page := cat_page or boss_page
	var w := minf(1050.0, screen.x - (18 if detail_page else 26))
	# Give the short, large-type guardian sheet four extra pixels at each
	# outer edge rather than shrinking text or crowding its final field mark.
	var inset_y := 8 if boss_page and Accessibility.large_text and screen.y < 536.0 else (16 if detail_page else 24)
	var h := minf(626.0, screen.y - inset_y)
	var short := h < 520
	var compact := w < 850 or h < 570
	var p := 18.0 if short else (21.0 if compact else 36.0)
	panel.position = (screen - Vector2(w, h)) * k * 0.5
	panel.size = Vector2(w, h) * k
	# Eight adversaries share the index. On smaller displays, give their longer
	# names more width and use the vertical space won above and below the tabs.
	var left := floorf((w - p * 2.0) * ((0.31 if compact else 0.30) if detail_page else (0.36 if compact else 0.32)))
	var right := left + p + (22.0 if short else 26.0)
	var rw := w - right - p
	var middle := (100.0 if detail_page else 112.0) if short else (130.0 if Accessibility.large_text else 140.0)
	var footer := h - (50.0 if short else 67.0)
	for control in [mast, collection, v2_summary, index_cap, chapter, title, tag, cat_handling, cat_gift, boss_preference, boss_prediction, legend, caution, stats, hint, back] + tabs + rows:
		var fs := 15.0
		if control in [collection,v2_summary,index_cap,chapter,tag,hint]: fs = 13
		elif control == mast: fs = 29 if short else (31 if compact else 37)
		elif control == title: fs = 25 if compact else 32
		elif control == legend: fs = (15 if compact else 18) if cat_page else (18 if compact else 21)
		elif control in [cat_handling, cat_gift, boss_preference]: fs = 14 if compact else 16
		elif control == boss_prediction: fs = 13 if compact else 15
		elif control == caution or control == stats: fs = (14 if compact else 17) if cat_page else (16 if compact else 18)
		control.add_theme_font_size_override("font_size", maxi(1, roundi(fs * k * (1.18 if Accessibility.large_text else 1.0))))
	if v2_summary.visible:
		var status_width := minf(340.0, floorf((w-p*2)*0.46))
		var mast_width := w-p*2-status_width-8.0
		_fit_line(mast, mast_width*k)
		_put(mast,p,8 if short else 14,mast_width,45 if short else 51,k)
		_fit_line(collection, status_width*k)
		_put(collection,w-p-status_width,5 if short else 15,status_width,23 if short else 25,k)
		_fit_line(v2_summary, status_width*k)
		_put(v2_summary,w-p-status_width,30 if short else 41,status_width,25,k)
	else:
		_put(mast,p,8 if short else 14,w-2*p-230,45 if short else 51,k)
		_put(collection,w-p-222,18 if short else 25,222,30,k)
	var tw := (w - p * 2 - 16) / 3.0
	for i in tabs.size(): _put(tabs[i],p + i*(tw+8),58 if short else 73,tw,38 if short else 43,k)
	_put(index_cap,p,middle,left,22,k)
	# Same index header footprint: no right-page/diagram width or extra row.
	next_new.add_theme_font_size_override("font_size", maxi(1, roundi(13.0 * k * (1.18 if Accessibility.large_text else 1.0))))
	if next_new.visible: _fit_line(next_new, left * k - 18.0)
	_put(next_new,p,middle,left,24 if short else 27,k)
	var row_start := middle + (27.0 if short else 32.0)
	var gap := 3.0 if short else 4.0
	var rh := minf(44.0, (footer-row_start-8.0+gap)/maxi(rows.size(),1)-gap)
	for i in rows.size():
		# The numbered row must show the entire localized name, not just its start.
		if rows[i].visible: _fit_line(rows[i], left * k - 18.0)
		_put(rows[i],p,row_start+i*(rh+gap),left,rh,k)
	# Five boss rows leave the unused index slots below. Put the small
	# movement sketches there, retaining all original prose and the emblem
	# in the right column; the index/header remains normal keyboard UI.
	if movement_diagram.visible:
		var last_row: Control = rows[profile.catalog.shelves[shelf].size()-1]
		var diagram_top := ceilf((last_row.position.y+last_row.size.y)/k)+6.0
		_put(movement_diagram,p,diagram_top,left,maxf(1.0,footer-diagram_top-5.0),k)
		movement_diagram.arrange(k,Accessibility.large_text)
	_put(rule,right-11,middle,1,footer-middle-4,k)
	var seal := 58.0 if short else 64.0
	var title_width := rw - seal - 10.0
	_put(chapter,right,middle,title_width,22,k)
	# Only the title is single-line: retain room for the emblem, then keep the
	# whole translated title visible. The actual lore/hint remain wrapped.
	_fit_line(title, title_width * k)
	_put(art,w-p-seal,middle+6,seal,seal,k)
	var stats_top := footer-(28.0 if short and detail_page else (36.0 if short else 38.0))
	if detail_page:
		# Both cat and seen boss folios keep the old prose while their facts
		# get measured wrapped heights. Borrow space from decoration, not
		# by clipping the actual tactical or preference text.
		var title_y := middle + ceilf(chapter.size.y / k) + 2.0
		_put(title,right,title_y,title_width,1,k)
		var title_h := ceilf(title.get_minimum_size().y/k)
		_put(title,right,title_y,title_width,title_h,k)
		var cursor := title_y+title_h+(2.0 if short else 3.0)
		var gap_detail := 2.0 if short else 5.0
		var facts: Array = [tag, cat_handling, cat_gift] if cat_page else [tag, boss_preference, boss_prediction]
		facts.append_array([legend, caution])
		for label: Label in facts:
			var line_width := title_width if boss_page and cursor < middle+6.0+seal else rw
			_put(label,right,cursor,line_width,1,k)
			var line_h := ceilf(label.get_minimum_size().y / k)
			_put(label,right,cursor,line_width,line_h,k)
			cursor += line_h + gap_detail
	else:
		_put(title,right,middle+24,title_width,39.0 if short else 54.0,k)
		_put(tag,right,middle+(66.0 if short else 79.0),rw,28,k)
		var prose_top := middle + (95.0 if short else 117.0)
		var usable := stats_top-prose_top-12.0
		var first := floorf(usable * 0.49)
		# First arrange with the final widths so the label's minimum height can
		# report its true wrapped extent. The deferred arrangement also settles a
		# locale change or text-size change while the opened book remains visible.
		_put(legend,right,prose_top,rw,first,k)
		_put(caution,right,prose_top+first+8.0,rw,usable-first,k)
		var need_legend := ceilf(legend.get_minimum_size().y / k)
		var need_caution := ceilf(caution.get_minimum_size().y / k)
		first = clampf(first, need_legend, maxf(need_legend, usable-need_caution))
		_put(legend,right,prose_top,rw,first,k)
		_put(caution,right,prose_top+first+8.0,rw,usable-first,k)
	_put(stats,right,stats_top,rw,28 if short and detail_page else 36,k)
	var back_w := 213.0 if Accessibility.large_text else 185.0
	var hint_w := w-p*2-back_w-8
	_put(hint,p,footer+(7.0 if short else 11.0),hint_w,38,k)
	_put(back,w-p-back_w,footer+3.0,back_w,42,k)

func _fit_line(control: Control, width: float) -> void:
	# The authored font sizes fit ordinary titles. Reduce a long name only as
	# much as that individual line needs at the smallest supported window.
	var font := control.get_theme_font("font")
	var fs := control.get_theme_font_size("font_size")
	var words := tr(control.text) if control is Label else String(control.text)
	while fs > 1 and font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > width:
		fs -= 1
	control.add_theme_font_size_override("font_size", fs)
