extends RefCounted
## Field Liturgy: shared native surfaces for interactive folios. The HUD, guide,
## reward cards and emblem keep their current identities. A button's focus is a
## light hollow outline, never an opaque second panel. Checked/selected state
## has a distinct heavier left edge, independent of temporary focus.
const INK := Color("#17181b")
const WELL := Color("#101518")
const FIELD := Color("#202426")
const ACTIVE := Color("#352c25")
const EDGE := Color("#6f6253")
const BRASS := Color("#c29b6c")
const KEY := HudStyle.BONE
const QUIET := HudStyle.BONE_DIM

static func surface(tone: Color, edge: Color, width: int, pad: Vector4, accent := false) -> StyleBoxFlat:
	var p := StyleBoxFlat.new()
	p.bg_color = tone
	p.border_color = edge
	p.set_border_width_all(width)
	if accent: p.border_width_left = maxi(4, width)
	p.content_margin_left = pad.x
	p.content_margin_top = pad.y
	p.content_margin_right = pad.z
	p.content_margin_bottom = pad.w
	return p

static func panel(pad: Vector4) -> StyleBoxFlat:
	return surface(INK, EDGE, 1, pad)

static func rest(pad: Vector4, active := false) -> StyleBoxFlat:
	return surface(ACTIVE if active else FIELD, BRASS if active else EDGE, 1, pad, active)

## Capture the real original minimum insets; settings controls retain their
## native checked/radio icons, semantics and exact text layout.
static func padding(b: BaseButton) -> Vector4:
	var box := b.get_theme_stylebox("normal")
	return Vector4(box.get_margin(SIDE_LEFT), box.get_margin(SIDE_TOP),
		box.get_margin(SIDE_RIGHT), box.get_margin(SIDE_BOTTOM))

static func paint(b: BaseButton, pad: Vector4, primary := false) -> void:
	b.add_theme_stylebox_override("normal", rest(pad, primary))
	b.add_theme_stylebox_override("hover", surface(Color("#30312e"), BRASS, 1, pad, primary))
	b.add_theme_stylebox_override("pressed", rest(pad, true))
	b.add_theme_stylebox_override("hover_pressed", surface(ACTIVE, KEY, 1, pad, true))
	b.add_theme_stylebox_override("disabled", surface(WELL, EDGE, 1, pad))
	var focus := surface(Color.TRANSPARENT, KEY, 2, pad)
	focus.draw_center = false
	b.add_theme_stylebox_override("focus", focus)
	b.add_theme_color_override("font_color", KEY)
	b.add_theme_color_override("font_focus_color", KEY)
	b.add_theme_color_override("font_hover_color", KEY)
	b.add_theme_color_override("font_hover_pressed_color", KEY)
	b.add_theme_color_override("font_pressed_color", KEY)
	b.add_theme_color_override("font_disabled_color", QUIET)

## Local styling for a particular explicitly chosen settings page, not a global
## theme. Leave controls with authored styles, e.g. a destructive confirmation,
## intact and use shared surfaces only on the ordinary native controls.
static func native_settings(page: Control) -> void:
	for child: BaseButton in page.find_children("*", "BaseButton", true, false):
		if not child is Button or child.name == &"BindConfirm": continue
		if child.has_theme_stylebox_override("normal"): continue
		paint(child, padding(child))
