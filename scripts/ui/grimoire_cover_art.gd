extends Control
## Original vector ornamentation for the Moonbound binding. The instruction
## page, text/art, input rectangles, and original StyleBox remain intact. Draw
## only behind them; no bitmap, external asset, timer, random number or animation.
const LEATHER := Color("#171321")
const FIELD := Color("#211b29")
const SPINE := Color("#110e18")
const SPINE_EDGE := Color("#34283d")
const BRASS := Color("#9f7748")
const GILT := Color("#d2ab67")
const LIT_GILT := Color("#f0d69a")
const EMBOSS := Color("#58432e")
const INLAY := Color("#7faaa5")
const PLATE := Color("#151523")

var _scale := 1.0
var _plate := Rect2()
var _page := Rect2()

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE

## Coordinates authored in physical window pixels, then transformed to the
## stretched guide canvas. On compact Large type the page emblem stays small;
## the decorative panel yields entirely to the existing action text.
func configure(scale: float, engraving: Rect2) -> void:
	_scale = maxf(scale, 0.001)
	_page = Rect2(Vector2.ZERO, size / _scale)
	var art := Rect2(engraving.position / _scale, engraving.size / _scale)
	_plate = art.grow(3) if minf(art.size.x, art.size.y) >= 90.0 else Rect2()
	queue_redraw()

func plate_rect() -> Rect2:
	return Rect2(_plate.position * _scale, _plate.size * _scale)

func design_size() -> Vector2:
	return _page.size

## Not simply a recoloured border: this is a layered dark indigo leather case,
## oxidized brass page edges, double stamped gold frame, raised spine ribs,
## four inlaid moon clasps and a recessed panel for the original engraving.
func _draw() -> void:
	var w := _page.size.x
	var h := _page.size.y
	if w < 60 or h < 60: return
	draw_set_transform(Vector2.ZERO, 0, Vector2.ONE * _scale)
	draw_rect(_page, LEATHER)
	draw_rect(_page.grow(-17.0), FIELD)
	# Subtle bevel and gold stamp. All binding ornaments stay in the margin,
	# which is narrower than the guide's original 28px minimum content inset.
	draw_rect(_page.grow(-2.0), Color("#09080e"), false, 2.0)
	draw_rect(_page.grow(-4.0), BRASS, false, 1.5)
	draw_rect(_page.grow(-8.0), EMBOSS, false, 2.5)
	draw_rect(_page.grow(-10.0), GILT, false, 1.25)
	draw_rect(_page.grow(-15.0), EMBOSS, false, 1.0)
	draw_line(Vector2(18, 18), Vector2(w - 18, 18), Color(GILT, .50), 1.0, true)
	draw_line(Vector2(18, h - 18), Vector2(w - 18, h - 18), Color(GILT, .50), 1.0, true)
	# Raised leather spine, stitched and ribbed; gilded page edges on opposite
	# rim. The central page is deliberately quiet for maximum text contrast.
	draw_rect(Rect2(1, 21, 14, h - 42), SPINE)
	draw_line(Vector2(3, 21), Vector2(3, h - 21), SPINE_EDGE, 2, true)
	draw_line(Vector2(14, 21), Vector2(14, h - 21), BRASS, 1, true)
	for i in 7:
		var y := lerpf(30.0, h - 30.0, float(i) / 6.0)
		draw_rect(Rect2(2, y - 3.0, 11, 6), SPINE_EDGE)
		draw_line(Vector2(3, y - 1), Vector2(12, y - 1), BRASS, 1, true)
		draw_line(Vector2(3, y + 3), Vector2(12, y + 3), Color("#090810"), 1, true)
		draw_circle(Vector2(7.5, y), 1.2, GILT)
	for i in range(26, int(h - 22), 6):
		var lean := sin(float(i) * .17) * 1.25
		draw_line(Vector2(5, i), Vector2(8 + lean, i + 2.5), Color(BRASS, .36), 1, true)
	draw_rect(Rect2(w - 13, 21, 9, h - 42), Color("#2f2220"))
	for offset in [4.5, 6.5, 8.5, 10.5, 12.5]:
		draw_line(Vector2(w - offset, 21), Vector2(w - offset, h - 21), Color(BRASS, .48), 1, true)
	# Hand-authored corner inlays and a three-bead lunar emblem, distinct
	# from encounter/UI status markers and never drawn over the text.
	_corner(Vector2(3, 3), Vector2.ONE)
	_corner(Vector2(w - 3, 3), Vector2(-1, 1))
	_corner(Vector2(3, h - 3), Vector2(1, -1))
	_corner(Vector2(w - 3, h - 3), Vector2(-1, -1))
	for y in [6.5, h - 6.5]:
		for d in [-12.0, 12.0]:
			_diamond(Vector2(w * .5 + d, y), 2.2, BRASS)
		_crescent(Vector2(w * .5, y), 3.4, GILT, LEATHER)
	if _plate.has_area():
		# An inset embossed bookplate behind the original instructional art.
		# It does not replace the authored page symbol or its accessible caption.
		draw_rect(_plate.grow(1), Color("#100c16"))
		draw_rect(_plate, EMBOSS, false, 1.5)
		draw_rect(_plate.grow(-2.0), PLATE)
		draw_rect(_plate.grow(-4.0), BRASS, false, 1)
		draw_rect(_plate.grow(-7.0), Color(GILT, .50), false, 1)
		for y in [_plate.position.y + 7, _plate.end.y - 7]:
			for x in [_plate.position.x + 7, _plate.end.x - 7]:
				_diamond(Vector2(x, y), 3.5, GILT)
				_diamond(Vector2(x, y), 1.6, INLAY)
		# Recessed foil accents hold the plate's edges; the original engraved
		# cat, pit, blade and ritual symbols remain the dominant illustrations.
		for x in [_plate.position.x + 9, _plate.end.x - 9]:
			var c := Vector2(x, _plate.get_center().y)
			_crescent(c, 3.4, Color(GILT, .80), PLATE)
	draw_set_transform(Vector2.ZERO)

func _diamond(center: Vector2, radius: float, ink: Color) -> void:
	draw_colored_polygon(PackedVector2Array([center + Vector2.UP * radius, center + Vector2.RIGHT * radius, center + Vector2.DOWN * radius, center + Vector2.LEFT * radius]), ink)

func _crescent(center: Vector2, radius: float, ink: Color, recess: Color) -> void:
	draw_circle(center, radius, ink)
	draw_circle(center + Vector2(radius * .38, -radius * .14), radius * .78, recess)

func _corner(origin: Vector2, inward: Vector2) -> void:
	var patch := PackedVector2Array()
	for pt: Vector2 in [Vector2(0,0), Vector2(22,0), Vector2(22,6), Vector2(16,6), Vector2(6,16), Vector2(6,22), Vector2(0,22)]:
		patch.append(origin + pt * inward)
	draw_colored_polygon(patch, SPINE_EDGE)
	var rim := patch.duplicate()
	rim.append(patch[0])
	draw_polyline(rim, BRASS, 1.1, true)
	var chain := PackedVector2Array()
	for pt: Vector2 in [Vector2(3,19),Vector2(3,8),Vector2(8,3),Vector2(19,3)]:
		chain.append(origin + pt * inward)
	draw_polyline(chain, GILT, 1.3, true)
	var seal := origin + Vector2(8, 8) * inward
	draw_circle(seal, 5.3, Color("#231a29"))
	draw_arc(seal, 5.3, 0, TAU, 28, LIT_GILT, 1.0, true)
	_crescent(seal, 3.2, INLAY, Color("#231a29"))
	for pt: Vector2 in [Vector2(3,18), Vector2(18,3)]:
		_diamond(origin + pt * inward, 1.8, GILT)
