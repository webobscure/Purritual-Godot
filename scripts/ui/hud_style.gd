class_name HudStyle
extends RefCounted
## The HUD's look (Stage D14-A): dark ritual plates with cut corners and a thin copper edge,
## bone-white words, copper for the ritual (energy, its thresholds, the sockets), the soul
## orbs' green for experience, violet for what comes next, blood red for health. The same
## grimoire serif as the choice cards for the captions, with a dark outline so the words hold
## over the fight. Presentation only.

const PLATE := Color(0.032, 0.024, 0.038, 0.82)
const PLATE_INNER := Color(0.0, 0.0, 0.0, 0.35)
const COPPER := Color(0.78, 0.50, 0.25)
const COPPER_DIM := Color(0.42, 0.27, 0.14)
const EMBER := Color(1.0, 0.60, 0.24)
const EMBER_HOT := Color(1.0, 0.80, 0.50)
const BONE := Color(0.93, 0.88, 0.78)
const BONE_DIM := Color(0.68, 0.63, 0.56)
const VIOLET := Color(0.74, 0.56, 1.0)
const VIOLET_DIM := Color(0.50, 0.38, 0.70)
const SOUL := Color(0.42, 1.0, 0.72)          # the experience orbs' colour
const SOUL_DEEP := Color(0.10, 0.36, 0.26)
const BLOOD := Color(0.95, 0.40, 0.38)
const TRACK := Color(0.075, 0.058, 0.085, 0.95)   # a shade lighter than the plate: an empty slot reads
const OUTLINE := Color(0.03, 0.015, 0.02, 0.9)

## A plate: the fill with its corners cut, a copper edge, a faint inner line, and a small
## copper diamond on the top edge's middle (studs = false: none).
class Plate extends StyleBox:
	var cut: float = 7.0
	var fill: Color = PLATE
	var edge: Color = COPPER_DIM
	var studs: bool = true

	func _init(pad: Vector4 = Vector4(12, 6, 12, 6), corner: float = 7.0, with_studs: bool = true) -> void:
		content_margin_left = pad.x
		content_margin_top = pad.y
		content_margin_right = pad.z
		content_margin_bottom = pad.w
		cut = corner
		studs = with_studs

	func _draw(to: RID, rect: Rect2) -> void:
		var outer := HudStyle.chamfer(rect, cut)
		RenderingServer.canvas_item_add_polygon(to, outer, PackedColorArray([fill]))
		var ring := outer.duplicate()
		ring.append(outer[0])
		RenderingServer.canvas_item_add_polyline(to, ring, PackedColorArray([edge]), 1.0, true)
		var inner := HudStyle.chamfer(rect.grow(-3.0), maxf(1.0, cut - 2.0))
		inner.append(inner[0])
		RenderingServer.canvas_item_add_polyline(to, inner, PackedColorArray([PLATE_INNER]), 1.0, true)
		if studs:
			var c := Vector2(rect.get_center().x, rect.position.y)
			var s := clampf(cut * 0.55, 2.5, 5.0)
			RenderingServer.canvas_item_add_polygon(to, PackedVector2Array([c + Vector2(0, -s), c + Vector2(s, 0), c + Vector2(0, s), c + Vector2(-s, 0)]),
				PackedColorArray([COPPER]))

## The rectangle `r` with its four corners cut by `c`, clockwise from the top left.
static func chamfer(r: Rect2, c: float) -> PackedVector2Array:
	c = minf(c, minf(r.size.x, r.size.y) * 0.5)
	var a := r.position
	var b := r.end
	return PackedVector2Array([Vector2(a.x + c, a.y), Vector2(b.x - c, a.y), Vector2(b.x, a.y + c), Vector2(b.x, b.y - c),
		Vector2(b.x - c, b.y), Vector2(a.x + c, b.y), Vector2(a.x, b.y - c), Vector2(a.x, a.y + c)])

## A caption or readout in the HUD's type: the grimoire serif, outlined.
static func label(l: Label, colour: Color, font_size: int) -> void:
	l.add_theme_font_override("font", RitualCard.serif())
	l.add_theme_color_override("font_color", colour)
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_outline_color", OUTLINE)
	l.add_theme_constant_override("outline_size", maxi(3, int(font_size * 0.2)))

## A recessed track with a copper rim, and a fill of `colour` with a lit top edge.
static func bar_styles(colour: Color, lit: Color) -> Array[StyleBoxFlat]:
	var bg := StyleBoxFlat.new()
	bg.bg_color = TRACK
	bg.border_color = COPPER_DIM
	bg.set_border_width_all(1)
	bg.set_corner_radius_all(2)
	var fg := StyleBoxFlat.new()
	fg.bg_color = colour
	fg.border_color = lit
	fg.border_width_top = 2
	fg.set_corner_radius_all(2)
	return [bg, fg]
