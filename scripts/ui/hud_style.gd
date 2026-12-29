class_name HudStyle
extends RefCounted
## The HUD's look (Stage D14-A): dark ritual plates with cut corners and a thin copper edge,
## bone-white words, copper for the ritual (energy, its thresholds, the sockets), the soul
## orbs' green for experience, violet for what comes next, blood red for health. The same
## grimoire serif as the choice cards for the captions, with a dark outline so the words hold
## over the fight. Presentation only.

const PLATE := Color(0.046, 0.034, 0.059, 0.91)
const PLATE_INNER := Color(0.93, 0.71, 0.46, 0.08)
const COPPER := Palette.HUD_COPPER
const COPPER_DIM := Color(0.40, 0.31, 0.27, 0.86)
const EMBER := Color(1.0, 0.60, 0.24)
const EMBER_HOT := Color(1.0, 0.80, 0.50)
const BONE := Palette.HUD_BONE
const BONE_DIM := Color(0.76, 0.70, 0.66)
const VIOLET := Palette.HUD_VIOLET
const VIOLET_DIM := Color(0.50, 0.38, 0.70)
const SOUL := Color(0.42, 1.0, 0.72)          # the experience orbs' colour
const SOUL_DEEP := Color(0.10, 0.36, 0.26)
const BLOOD := Color(0.95, 0.40, 0.38)
const TRACK := Color(0.11, 0.085, 0.13, 0.97)   # a shade lighter than the plate: an empty slot reads
const OUTLINE := Palette.HUD_OUTLINE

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
		# Only the altar and boss get an extra inlay; the peripheral plates are deliberately quiet.
		if studs:
			var inner := HudStyle.chamfer(rect.grow(-3.0), maxf(1.0, cut - 2.0))
			inner.append(inner[0])
			RenderingServer.canvas_item_add_polyline(to, inner, PackedColorArray([PLATE_INNER]), 1.0, true)
			var c := Vector2(rect.get_center().x, rect.position.y)
			var s := clampf(cut * 0.5, 2.5, 4.0)
			RenderingServer.canvas_item_add_line(to, c - Vector2(24, 0), c + Vector2(24, 0), COPPER, 1.0, true)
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
	fg.border_width_top = 1
	fg.set_corner_radius_all(2)
	return [bg, fg]

## The ability dock is quiet when there is no progress to read. A completed
## seal is a fine copper rule ending in a diamond; a barred action is only a
## blind incision. These are native shapes, not a texture with baked-in text.
class AbilityEtching extends StyleBox:
	var sealed: bool
	func _init(complete := false) -> void:
		sealed = complete

	func _draw(to: RID, rect: Rect2) -> void:
		if rect.size.x < 10.0 or rect.size.y < 2.0: return
		var c := rect.get_center()
		var weight := clampf(rect.size.y * 0.18, 1.0, 1.5)
		if not sealed:
			RenderingServer.canvas_item_add_line(to, Vector2(rect.position.x + 1.0, c.y),
				Vector2(minf(rect.end.x - 1.0, rect.position.x + 12.0), c.y), HudStyle.COPPER_DIM, weight, true)
			return
		var r := minf(4.0, rect.size.y * 0.48)
		var seal := Vector2(rect.end.x - r - 1.0, c.y)
		RenderingServer.canvas_item_add_line(to, Vector2(rect.position.x + 1.0, c.y),
			seal - Vector2(r, 0), HudStyle.COPPER_DIM, weight, true)
		RenderingServer.canvas_item_add_polygon(to, PackedVector2Array([seal - Vector2(0, r),
			seal + Vector2(r, 0), seal + Vector2(0, r), seal - Vector2(r, 0)]), PackedColorArray([HudStyle.COPPER]))

## Still a real ProgressBar: the model, fill fraction and timing never change.
## Allocate styles only once, not every physics tick. No pulsing or new nodes.
class AbilityMeter extends ProgressBar:
	enum Mark { LOCKED, RECOVERING, READY }
	var mark := -1
	var _charge: Array[StyleBoxFlat]
	var _sealed := AbilityEtching.new(true)
	var _barred := AbilityEtching.new(false)
	var _no_fill := StyleBoxEmpty.new()

	func configure(fill: Color, lit: Color) -> void:
		_charge = HudStyle.bar_styles(fill, lit)
		show_percentage = false
		max_value = 1.0
		step = 0.0
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		reflect(0.0, 1.0, false)

	func reflect(remaining: float, total: float, available: bool) -> void:
		value = clampf(1.0 - remaining / maxf(total, 0.001), 0.0, 1.0)
		var next := Mark.READY if available else (Mark.RECOVERING if remaining > 0 else Mark.LOCKED)
		if next == mark: return
		mark = next
		if mark == Mark.RECOVERING:
			add_theme_stylebox_override("background", _charge[0])
			add_theme_stylebox_override("fill", _charge[1])
		else:
			add_theme_stylebox_override("background", _sealed if mark == Mark.READY else _barred)
			add_theme_stylebox_override("fill", _no_fill)

## Tiny etched emblems, distinct at the actual 800px game window.
## No font/texture dependency, no gameplay state of their own.
class Sigil extends Control:
	var kind := &"cast"
	var ink := HudStyle.BONE

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		resized.connect(queue_redraw)

	func _draw() -> void:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.44
		if r <= 0.0: return
		var w := maxf(1.3, r * 0.12)
		if kind == &"dash":
			for i in 2:
				var x := c.x + (float(i) - 0.5) * r * 0.68
				draw_polyline(PackedVector2Array([Vector2(x - r * 0.22, c.y - r * 0.5),
					Vector2(x + r * 0.30, c.y), Vector2(x - r * 0.22, c.y + r * 0.5)]), ink, w, true)
		else:
			draw_arc(c, r * 0.87, 0, TAU, 28, Color(ink, 0.44), w, true)
			var points := PackedVector2Array()
			for i in 8:
				var a := -PI * 0.5 + float(i) * PI * 0.25
				points.append(c + Vector2.from_angle(a) * r * (0.78 if i % 2 == 0 else 0.26))
			draw_colored_polygon(points, ink)
