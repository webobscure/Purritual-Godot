class_name RitualCard
extends Button
## A page of the cult's grimoire (Stage D11-UI): one card of the level-up choice or one
## tablet of the Ritual Blessing. Dark aged parchment in an antique gold frame, engraved
## corners, a ritual circle behind the mark; the blessing's tablet is arched, doubly framed
## and ringed with sigils. Everything is drawn here — no textures, no shaders — and the
## screens only say what is on it and where it stands.
##
## The screen owns the choice; the card owns how it looks. It moves by a handful of numbers
## the screen tweens (appear, highlight, flare, fade, drop, tilt_deg) and composes them into
## its own position, rotation, alpha and scale every frame, so a hover and a reveal can never
## fight over the same property. Tween those numbers, never position (unless follow_home is
## off), rotation, scale or modulate directly: they are overwritten each frame. Sizes and fonts come from `k`, set by the screen's layout: a small window
## gets larger cards, not smaller ones.

signal hovered(index: int)
signal unhovered(index: int)

enum Kind { UPGRADE, BLESSING }

const UPGRADE_SIZE := Vector2(330, 440)
const Guidance := preload("res://scripts/progression/upgrade_guidance.gd")
const BLESSING_SIZE := Vector2(300, 512)   # the arch takes room, and blessing texts are longer
const GOLD := Color(0.84, 0.66, 0.36)
const GOLD_BRIGHT := Color(1.0, 0.85, 0.52)
const GOLD_DIM := Color(0.52, 0.39, 0.21)
const PARCHMENT := Color(0.205, 0.145, 0.10)
const PARCHMENT_EDGE := Color(0.085, 0.058, 0.045)
const INK := Color(0.95, 0.89, 0.77)
const INK_SOFT := Color(0.79, 0.71, 0.60)
const EMBER := Color(1.0, 0.56, 0.22)

var kind: int = Kind.UPGRADE
var index: int = 0
## The card's own colour, used sparingly: a rarity's or a blessing kind's.
var accent: Color = GOLD
## Layout scale (1.0 = base_size() in logical pixels).
var k: float = 1.0

# Animation state, tweened by the screen and composed in _process.
var appear: float = 1.0       # 0 hidden below its place, 1 in place
var highlight: float = 0.0    # hovered or selected by keyboard
var flare: float = 0.0        # the moment it is chosen
var fade: float = 1.0         # dimmed when another is chosen
var drop: float = 0.0         # extra downward offset (the blessing's rise from the pit)
var tilt_deg: float = 0.0     # resting tilt (the blessing's fan)
var home := Vector2.ZERO
## While false the screen moves the card itself (the blessing's fall into the pit).
var follow_home: bool = true

var _t: float = 0.0
var _hl_tween: Tween
var _hl_target: float = 0.0
var _stains: Array = []     # [centre (fraction of size), radius] — the page's age, fixed
var _col: VBoxContainer
var _top: Label
var _icon_holder: CenterContainer
var _icon_base_h := 0.0
var _body_margin: MarginContainer
var _upgrade_icon: UpgradeIcon
var _rune: BlessingRune
var _title: Label
var _level: Label
var _rank_strip: HBoxContainer
var _direction: Label
var _guide_link: Dictionary = {}
var _guide_definition: UpgradeDefinition
var _guide_owned := 0
var _guide_rarity := ""
var _text: Label
var _flavor: Label
var _key: Label

static var _serif: Font
static var _serif_italic: Font

## A serif for titles, from the system (Palatino, Georgia, ... on a Mac); the engine's own
## font where none is found. No font files ship with the project.
static func serif(italic: bool = false) -> Font:
	if italic:
		if _serif_italic == null:
			var f := SystemFont.new()
			f.font_names = PackedStringArray(["Palatino", "Palatino Linotype", "Book Antiqua", "Georgia", "Times New Roman", "serif"])
			f.fallbacks = [ThemeDB.fallback_font]
			f.font_italic = true
			_serif_italic = f
		return _serif_italic
	if _serif == null:
		var f := SystemFont.new()
		f.font_names = PackedStringArray(["Cinzel", "Trajan Pro", "Palatino", "Palatino Linotype", "Book Antiqua", "Georgia", "Times New Roman", "serif"])
		f.fallbacks = [ThemeDB.fallback_font]
		f.font_weight = 600
		_serif = f
	return _serif

static func base_size(card_kind: int) -> Vector2:
	var base := BLESSING_SIZE if card_kind == Kind.BLESSING else UPGRADE_SIZE
	if Accessibility.large_text:
		return Vector2(328, base.y) if card_kind == Kind.BLESSING else Vector2(360, 450)
	return base

## -1 previous card, +1 next card, 2 confirm, 0 anything else. SPACE is not a confirm: it
## is the player's attack, and attacking is tapped all through a fight.
static func nav_of(keycode: int) -> int:
	match keycode:
		KEY_LEFT, KEY_A, KEY_KP_4:
			return -1
		KEY_RIGHT, KEY_D, KEY_KP_6:
			return 1
		KEY_ENTER, KEY_KP_ENTER:
			return 2
	return 0

func _init(card_kind: int = Kind.UPGRADE, card_index: int = 0) -> void:
	kind = card_kind
	index = card_index

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	focus_mode = Control.FOCUS_NONE
	flat = true
	for st in ["normal", "hover", "pressed", "disabled", "focus", "hover_pressed"]:
		add_theme_stylebox_override(st, StyleBoxEmpty.new())
	clip_contents = false
	_build()
	var rng := RandomNumberGenerator.new()
	rng.seed = 7919 * (index + 1) + kind * 31
	for s in 5:
		_stains.append([Vector2(rng.randf_range(0.15, 0.85), rng.randf_range(0.2, 0.9)), rng.randf_range(18.0, 46.0)])
	mouse_entered.connect(func() -> void: hovered.emit(index))
	mouse_exited.connect(func() -> void: unhovered.emit(index))
	set_layout_scale(k)
	Language.changed.connect(func() -> void:
		_refresh_upgrade_words()
		set_layout_scale(k))
	Accessibility.text_size_changed.connect(func() -> void: set_layout_scale(k))

# --- content ----------------------------------------------------------------------------------

func set_upgrade(d: UpgradeDefinition, owned: int, rarity_colour: Color, rarity_name: String, owned_abilities: Dictionary = {}) -> void:
	accent = rarity_colour
	_guide_definition = d
	_guide_owned = owned
	_guide_rarity = rarity_name
	_guide_link = Guidance.link_for(d.id, owned_abilities)
	_refresh_upgrade_words()
	_top.add_theme_color_override("font_color", Color(rarity_colour.lerp(GOLD_BRIGHT, 0.25), 0.95))
	_upgrade_icon.icon = d.icon
	_upgrade_icon.colour = rarity_colour.lerp(GOLD_BRIGHT, 0.45)
	_upgrade_icon.queue_redraw()
	_title.text = d.title
	_level.add_theme_color_override("font_color", EMBER if owned == 0 else INK_SOFT)
	_text.text = d.describe(owned)
	_key.text = str(index + 1)
	queue_redraw()

## Guidance uses a snapshot of the real offer-time ownership, also for the
## afterglow. Localizing an already open card cannot change a choice or its link.
func _refresh_upgrade_words() -> void:
	if kind != Kind.UPGRADE or _guide_definition == null:
		return
	_top.text = tr(_guide_rarity) + ("  ·  " + tr("WEAPON") if _guide_definition.category == UpgradeDefinition.Category.WEAPON else "")
	_level.text = tr("NEW") if _guide_owned == 0 else tr("LEVEL %d  →  %d") % [_guide_owned, _guide_owned + 1]
	var style := Guidance.direction(_guide_definition.id)
	_direction.text = tr(style) if style != &"" else ""
	_direction.visible = style != &""
	var tint := INK_SOFT
	match style:
		Guidance.MOVEMENT: tint = Color("#b4dfbd")
		Guidance.STRIKE: tint = Color("#ffd097")
		Guidance.RITUAL: tint = Color("#d7c6f7")
	_direction.add_theme_color_override("font_color", tint)
	var linked := UpgradeRegistry.get_upgrade(_guide_link.get("id", &""))
	_flavor.visible = linked != null
	_flavor.text = tr("With %s\n%s") % [tr(linked.title), tr(_guide_link.note)] if linked != null else ""

func build_direction() -> StringName:
	return Guidance.direction(_guide_definition.id) if _guide_definition != null else &""

func related_upgrade_id() -> StringName:
	return _guide_link.get("id", &"")

func set_blessing(d: BlessingDefinition, owned: int, level_line: String) -> void:
	accent = BlessingRune.colour_of(d.id)
	_rune.blessing = d.id
	_rune.level = owned + 1
	var tags := " · ".join(d.tags.map(func(t: int) -> String: return tr(BlessingDefinition.tag_name(t))))
	_top.text = tags
	_top.add_theme_color_override("font_color", Color(accent, 0.95))
	_title.text = d.title
	_level.text = level_line
	_level.add_theme_color_override("font_color", EMBER if owned == 0 else INK_SOFT)
	_text.text = d.text_for(owned)
	_flavor.visible = d.flavor != ""
	_flavor.text = d.flavor
	_key.text = str(index + 1)
	queue_redraw()

func title_text() -> String:
	return _title.text

func description_label() -> Label:
	return _text

func title_label() -> Label:
	return _title

# --- motion ----------------------------------------------------------------------------------

## Brightens or settles the card; short, and restarted from wherever it is.
func set_highlighted(on: bool) -> void:
	var target := 1.0 if on else 0.0
	if _hl_target == target and _hl_tween != null and _hl_tween.is_valid():
		return
	_hl_target = target
	if _hl_tween != null:
		_hl_tween.kill()
	_hl_tween = create_tween().set_ignore_time_scale(true)
	_hl_tween.tween_property(self, "highlight", 1.0 if on else 0.0, 0.12 if on else 0.18) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

## Back to rest at once: no highlight, no flare, nothing still tweening toward one. A screen
## calls it before showing the card again (the same card may have flared a moment ago).
func reset_motion() -> void:
	if _hl_tween != null:
		_hl_tween.kill()
	_hl_tween = null
	_hl_target = 0.0
	highlight = 0.0
	flare = 0.0
	fade = 1.0
	drop = 0.0
	follow_home = true

func is_highlighted() -> bool:
	return highlight > 0.5

func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_t += delta / maxf(Engine.time_scale, 0.001)        # real time: the game is paused
	_fit_decoration_spacing()
	if Accessibility.reduced:
		position = home
		rotation = 0.0
	elif follow_home:
		position = home + Vector2(0.0, ((1.0 - appear) * 38.0 - highlight * 12.0) * k + drop)
		rotation = deg_to_rad(tilt_deg * (1.0 - highlight))
	modulate.a = clampf(appear, 0.0, 1.0) * fade
	var s := 1.0 + 0.025 * highlight + 0.05 * flare
	scale = Vector2.ONE if Accessibility.reduced else Vector2(s, s)
	queue_redraw()

# --- layout ----------------------------------------------------------------------------------

func set_layout_scale(scale_k: float) -> void:
	k = scale_k
	if _col == null:
		return
	custom_minimum_size = base_size(kind) * k     # first: a smaller size is refused below the old minimum
	size = base_size(kind) * k
	pivot_offset = size * 0.5
	var blessing := kind == Kind.BLESSING
	# Longer Cyrillic prose gets space from margins and decoration, never smaller type.
	var ru := Language.current == "ru"
	var large := Accessibility.large_text
	_col.offset_left = (13.0 if large else (20.0 if ru else 30.0)) * k
	_col.offset_right = -_col.offset_left
	_col.offset_top = ((38.0 if blessing else 15.0) if large else (50.0 if blessing else 26.0)) * k
	_col.offset_bottom = (-10.0 if large else -20.0) * k
	# Large text keeps its compact section gaps for long owned-combination notes.
	var section_gap := 2.0 if large else (4.0 if blessing and ru else 7.0)
	_col.add_theme_constant_override("separation", int(section_gap * k))
	# Upgrade guidance gets its room from decoration, not reduced text sizes.
	var holder_h := (36.0 if large else (73.0 if ru else 92.0)) if blessing else (30.0 if large else (58.0 if ru else 68.0))
	_icon_base_h = holder_h * k
	_icon_holder.custom_minimum_size = Vector2(0, _icon_base_h)
	var icon_size := Vector2.ONE * ((32.0 if large else (63.0 if ru else 78.0)) if blessing else (28.0 if large else (50.0 if ru else 60.0))) * k
	_upgrade_icon.custom_minimum_size = icon_size
	_upgrade_icon.size = icon_size
	_rune.custom_minimum_size = icon_size
	_rune.size = icon_size
	_top.add_theme_font_size_override("font_size", Accessibility.type_px(13.0 * k))
	_title.add_theme_font_size_override("font_size", Accessibility.type_px((24.0 if blessing else 25.0) * k))
	_level.add_theme_font_size_override("font_size", Accessibility.type_px(14.0 * k))
	if not blessing:
		_rank_strip.add_theme_constant_override("separation", int(13.0 * k))
		_direction.add_theme_font_size_override("font_size", Accessibility.type_px(16.0 * k))
	var body_px := Accessibility.type_px((17.0 if blessing else 20.0) * k)
	_text.add_theme_font_size_override("font_size", body_px)
	# Give wrapped effects a quarter-em of leading at the actual text size.
	# The arched blessings use their own, denser treatment for longer lore.
	_text.add_theme_constant_override("line_spacing", 1 if blessing else maxi(2, roundi(body_px * 0.25)))
	_flavor.add_theme_font_size_override("font_size", Accessibility.type_px((14.0 if blessing else 16.0) * k))
	_key.add_theme_font_size_override("font_size", Accessibility.type_px(17.0 * k))
	_key.custom_minimum_size = Vector2(0, 30.0 * k)

## Spend only spare text-column height on the two ornamental gaps. Wrapped label
## minima depend on the resolved width, locale and font, so measure live minima
## rather than predict line counts from the copy. A densely populated card may
## keep its compact fit, without clipping a rank or reducing any type size.
func _fit_decoration_spacing() -> void:
	if _body_margin == null:
		return # Blessing tablets have their own arched layout.
	var room := size.y - _col.offset_top + _col.offset_bottom
	var required := 0.0
	var rows := 0
	for child: Control in _col.get_children():
		if not child.visible:
			continue
		rows += 1
		if child == _icon_holder:
			required += _icon_base_h
		elif child == _body_margin:
			required += _text.get_combined_minimum_size().y
		else:
			required += child.get_combined_minimum_size().y
	required += maxi(0, rows - 1) * _col.get_theme_constant("separation")
	var spare := maxi(0, floori(room - required - 3.0 * k))
	var icon_goal := roundi(24.0 * k)
	var divider_goal := roundi(16.0 * k)
	var fraction := minf(1.0, float(spare) / (icon_goal + divider_goal))
	var icon_pad := floori(icon_goal * fraction)
	var divider_pad := floori(divider_goal * fraction)
	var holder_size := Vector2(0, _icon_base_h + icon_pad)
	if _icon_holder.custom_minimum_size != holder_size:
		_icon_holder.custom_minimum_size = holder_size
	if _body_margin.get_theme_constant("margin_top") != divider_pad:
		_body_margin.add_theme_constant_override("margin_top", divider_pad)

func _build() -> void:
	_col = VBoxContainer.new()
	_col.name = "Box"
	_col.set_anchors_preset(Control.PRESET_FULL_RECT)
	_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_col)
	_top = _label("Top", INK_SOFT)
	_icon_holder = CenterContainer.new()
	_icon_holder.name = "IconHolder"
	_icon_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_col.add_child(_icon_holder)
	_upgrade_icon = UpgradeIcon.new()
	_upgrade_icon.name = "Icon"
	_icon_holder.add_child(_upgrade_icon)
	_rune = BlessingRune.new()
	_rune.name = "Rune"
	_rune.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_icon_holder.add_child(_rune)
	_upgrade_icon.visible = kind == Kind.UPGRADE
	_rune.visible = kind == Kind.BLESSING
	_title = _label("Title", GOLD_BRIGHT)
	_title.add_theme_font_override("font", serif())
	_title.add_theme_color_override("font_outline_color", Color(0.06, 0.03, 0.02, 0.9))
	_title.add_theme_constant_override("outline_size", 4)
	if kind == Kind.UPGRADE:
		_rank_strip = HBoxContainer.new()
		_rank_strip.name = "RankAndDirection"
		_rank_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_rank_strip.alignment = BoxContainer.ALIGNMENT_CENTER
		_col.add_child(_rank_strip)
		_level = _label("Level", INK_SOFT, _rank_strip)
		_direction = _label("Direction", INK_SOFT, _rank_strip)
		_level.autowrap_mode = TextServer.AUTOWRAP_OFF
		_direction.autowrap_mode = TextServer.AUTOWRAP_OFF
	else:
		_level = _label("Level", INK_SOFT)
	if kind == Kind.UPGRADE:
		_body_margin = MarginContainer.new()
		_body_margin.name = "Effect"
		_body_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_body_margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_col.add_child(_body_margin)
		_text = _label("Text", INK, _body_margin)
	else:
		_text = _label("Text", INK)
	_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_text.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_flavor = _label("Flavor", INK_SOFT)
	if kind == Kind.BLESSING:
		_flavor.add_theme_font_override("font", serif(true))
	else:
		_flavor.name = "OwnedConnection"
		_flavor.add_theme_constant_override("line_spacing", 1)
		_flavor.add_theme_color_override("font_color", Color("#dcdbbd"))
	_key = _label("Key", GOLD_BRIGHT)
	_key.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_key.add_theme_font_override("font", serif())

func _label(n: String, colour: Color, parent: Control = null) -> Label:
	var l := Label.new()
	l.name = n
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_color_override("font_color", colour)
	(parent if parent != null else _col).add_child(l)
	return l

# --- drawing -----------------------------------------------------------------------------------

## The card's outline, inset by `inset` logical pixels: a chamfered page, or a tablet whose
## top is a round arch.
func _outline(inset: float) -> PackedVector2Array:
	var w := size.x
	var h := size.y
	var i := inset * k
	var pts := PackedVector2Array()
	var cut := 16.0 * k
	if kind == Kind.BLESSING:
		var r := w * 0.5 - i
		var cy := r + i
		for s in 21:
			var a := PI + PI * float(s) / 20.0
			pts.append(Vector2(w * 0.5 + cos(a) * r, cy + sin(a) * r))
		pts.append(Vector2(w - i, h - i - cut))
		pts.append(Vector2(w - i - cut, h - i))
		pts.append(Vector2(i + cut, h - i))
		pts.append(Vector2(i, h - i - cut))
	else:
		pts.append(Vector2(i + cut, i))
		pts.append(Vector2(w - i - cut, i))
		pts.append(Vector2(w - i, i + cut))
		pts.append(Vector2(w - i, h - i - cut))
		pts.append(Vector2(w - i - cut, h - i))
		pts.append(Vector2(i + cut, h - i))
		pts.append(Vector2(i, h - i - cut))
		pts.append(Vector2(i, i + cut))
	return pts

func _closed(pts: PackedVector2Array) -> PackedVector2Array:
	var out := pts.duplicate()
	out.append(pts[0])
	return out

func _draw() -> void:
	var glow := maxf(highlight * 0.7, flare * Accessibility.flash_gain())
	var blessing := kind == Kind.BLESSING
	var breath := 0.5 if Accessibility.reduced else 0.5 + 0.5 * sin(_t * 1.8 + index)
	# A faint candle-warm aura: always a little for a blessing, more when lit.
	var aura := glow * 0.9 + (0.25 + 0.1 * breath if blessing else 0.0)
	if aura > 0.01:
		for g in 4:
			var o := _outline(-4.0 - g * 5.0)
			draw_colored_polygon(o, Color(EMBER.lerp(GOLD_BRIGHT, 0.4), 0.05 * aura * (4 - g) / 4.0))
	# Parchment: lighter at the heart, burnt toward the edge.
	var shape := _outline(0.0)
	var centre := size * Vector2(0.5, 0.45)
	var fan := PackedVector2Array([centre])
	var cols := PackedColorArray([PARCHMENT.lerp(Color(0.26, 0.19, 0.13), 0.35 * glow)])
	for p in _closed(shape):
		fan.append(p)
		cols.append(PARCHMENT_EDGE)
	draw_polygon(fan, cols)
	# Age: a few soft stains, the same on every draw of this card.
	for s in _stains:
		draw_circle(Vector2(s[0]) * size, float(s[1]) * k, Color(0.04, 0.025, 0.015, 0.10))
	# Frame: an outer gold line, an inner engraved one.
	var gold := GOLD.lerp(GOLD_BRIGHT, glow)
	draw_polyline(_closed(_outline(3.0)), gold, maxf(1.5, 2.6 * k), true)
	draw_polyline(_closed(_outline(10.0)), Color(GOLD_DIM.lerp(GOLD, glow), 0.9), maxf(1.0, 1.2 * k), true)
	if blessing:
		draw_polyline(_closed(_outline(15.0)), Color(GOLD_DIM, 0.55), maxf(1.0, 1.0 * k), true)
	_draw_corners(gold)
	_draw_medallion(gold, glow, breath)
	_draw_divider(gold)
	_draw_key_seal(gold, glow)
	if blessing:
		_draw_sigils(gold, breath)
	if flare > 0.01:
		draw_polyline(_closed(_outline(-2.0)), Color(GOLD_BRIGHT, flare * Accessibility.flash_gain()), maxf(2.0, 4.0 * k), true)

func _draw_corners(gold: Color) -> void:
	var w := size.x
	var h := size.y
	var d := 22.0 * k
	var corners: Array = [Vector2(d, h - d), Vector2(w - d, h - d)]
	if kind == Kind.UPGRADE:
		corners.append(Vector2(d, d))
		corners.append(Vector2(w - d, d))
	for c in corners:
		var r := 5.0 * k
		draw_colored_polygon(PackedVector2Array([c + Vector2(0, -r), c + Vector2(r, 0), c + Vector2(0, r), c + Vector2(-r, 0)]), gold)
		draw_arc(c, r * 2.0, 0.0, TAU, 16, Color(gold, 0.45), maxf(1.0, 0.9 * k), true)
	# The rarity's or the blessing kind's gem, at the top of the page.
	var top := Vector2(w * 0.5, 10.0 * k)
	var g := 6.0 * k
	draw_colored_polygon(PackedVector2Array([top + Vector2(0, -g), top + Vector2(g, 0), top + Vector2(0, g), top + Vector2(-g, 0)]), accent)
	draw_polyline(PackedVector2Array([top + Vector2(0, -g), top + Vector2(g, 0), top + Vector2(0, g), top + Vector2(-g, 0), top + Vector2(0, -g)]), gold, maxf(1.0, 1.2 * k), true)

func _draw_medallion(gold: Color, glow: float, breath: float) -> void:
	if _icon_holder == null:
		return
	var c := _col.position + _icon_holder.position + _icon_holder.size * 0.5
	var r := _icon_base_h * 0.5
	var limit := r * 1.2
	if kind == Kind.UPGRADE:
		# On an exceptionally dense card the available halo can be narrower.
		# Keep the glyph/ring, shortening only the outer engraving if necessary.
		var top_end := _col.position.y + _top.position.y + _top.size.y
		var title_start := _col.position.y + _title.position.y
		limit = maxf(r, minf(limit, minf(c.y - top_end, title_start - c.y) - maxf(1.0, k)))
	draw_circle(c, r, Color(0.05, 0.03, 0.03, 0.55))
	draw_arc(c, r, 0.0, TAU, 48, Color(gold, 0.85), maxf(1.0, 1.6 * k), true)
	draw_arc(c, minf(r * 1.12, limit), 0.0, TAU, 48, Color(GOLD_DIM, 0.6 + 0.3 * glow), maxf(1.0, 1.0 * k), true)
	# Twelve ticks turning slowly, a little faster under the hand.
	var spin := _t * (0.12 + 0.35 * glow)
	for i in 12:
		var a := spin + TAU * i / 12.0
		var dir := Vector2(cos(a), sin(a))
		var tip := minf(limit, r * (1.2 if i % 3 == 0 else 1.12))
		if tip > r * 1.04:
			draw_line(c + dir * r * 1.04, c + dir * tip, Color(gold, 0.75), maxf(1.0, 1.2 * k), true)
	if kind == Kind.BLESSING:
		draw_circle(c, r * 0.9, Color(accent, 0.06 + 0.06 * breath + 0.1 * glow))

func _draw_divider(gold: Color) -> void:
	if _level == null:
		return
	var row: Control = _rank_strip if kind == Kind.UPGRADE else _level
	var row_end := _col.position.y + row.position.y + row.size.y
	var y := row_end + 3.0 * k
	var d := 4.0 * k
	if _body_margin != null:
		# Center the engraving in the actual gap instead of anchoring it to the
		# bottom of the rank. Even with tight Large Text it never overlaps prose.
		var gap := maxf(0.0, _col.position.y + _body_margin.position.y + _text.position.y - row_end)
		y = row_end + gap * 0.5
		d = minf(d, gap * 0.4)
	var cx := size.x * 0.5
	var half := size.x * 0.28
	draw_line(Vector2(cx - half, y), Vector2(cx - 7.0 * k, y), Color(gold, 0.6), maxf(1.0, 1.0 * k), true)
	draw_line(Vector2(cx + 7.0 * k, y), Vector2(cx + half, y), Color(gold, 0.6), maxf(1.0, 1.0 * k), true)
	draw_colored_polygon(PackedVector2Array([Vector2(cx, y - d), Vector2(cx + d, y), Vector2(cx, y + d), Vector2(cx - d, y)]), Color(gold, 0.85))

func _draw_key_seal(gold: Color, glow: float) -> void:
	if _key == null:
		return
	var c := _col.position + _key.position + _key.size * 0.5
	var r := 15.0 * k
	draw_circle(c, r, Color(0.07, 0.04, 0.03, 0.9))
	draw_arc(c, r, 0.0, TAU, 28, gold.lerp(GOLD_BRIGHT, glow), maxf(1.0, (1.4 + 1.2 * glow) * k), true)

## Small runes along the tablet's arch.
func _draw_sigils(gold: Color, breath: float) -> void:
	var w := size.x
	var r := w * 0.5 - 22.0 * k
	var cy := w * 0.5
	for s in 9:
		var a := PI + PI * (float(s) + 0.5) / 9.0
		var p := Vector2(w * 0.5 + cos(a) * r, cy + sin(a) * r)
		var d := 3.0 * k
		var col := Color(gold, 0.35 + 0.25 * breath * float((s + index) % 2))
		match s % 3:
			0: draw_line(p + Vector2(-d, -d), p + Vector2(d, d), col, maxf(1.0, k), true)
			1: draw_arc(p, d, 0.0, TAU, 8, col, maxf(1.0, k), true)
			_: draw_line(p + Vector2(0, -d), p + Vector2(0, d), col, maxf(1.0, k), true)
