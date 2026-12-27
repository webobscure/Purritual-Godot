class_name UpgradeIcon
extends Control
## An upgrade's icon, drawn: a few strokes per upgrade in the card's rarity colour, on a
## dark disc. No textures to load, crisp at any size.

var icon: StringName = &""
var colour := Color(0.9, 0.8, 1.0)

func _ready() -> void:
	custom_minimum_size = Vector2(96, 96)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _draw() -> void:
	var c := size * 0.5
	var r := minf(size.x, size.y) * 0.46
	draw_circle(c, r, Color(0.06, 0.03, 0.1, 0.95))
	draw_arc(c, r, 0.0, TAU, 48, Color(colour, 0.85), 2.5, true)
	var k := r * 0.55
	var w := 5.0
	var col := colour
	match icon:
		&"blade":
			draw_colored_polygon(PackedVector2Array([c + Vector2(0, -k * 1.2), c + Vector2(k * 0.28, k * 0.5), c + Vector2(-k * 0.28, k * 0.5)]), col)
			draw_line(c + Vector2(-k * 0.6, k * 0.55), c + Vector2(k * 0.6, k * 0.55), col, w)
			draw_line(c + Vector2(0, k * 0.55), c + Vector2(0, k * 1.05), col, w)
		&"frenzy":
			var pts := PackedVector2Array([c + Vector2(-k, -k * 0.2), c + Vector2(-k * 0.35, -k * 0.8), c + Vector2(0, k * 0.1),
				c + Vector2(k * 0.4, -k * 0.6), c + Vector2(k, k * 0.6)])
			draw_polyline(pts, col, w, true)
		&"feet":
			for dx in [-k * 0.45, k * 0.35]:
				draw_polyline(PackedVector2Array([c + Vector2(dx - k * 0.35, -k * 0.6), c + Vector2(dx + k * 0.15, 0), c + Vector2(dx - k * 0.35, k * 0.6)]), col, w, true)
		&"heart":
			draw_circle(c + Vector2(-k * 0.38, -k * 0.2), k * 0.42, col)
			draw_circle(c + Vector2(k * 0.38, -k * 0.2), k * 0.42, col)
			draw_colored_polygon(PackedVector2Array([c + Vector2(-k * 0.78, -k * 0.05), c + Vector2(k * 0.78, -k * 0.05), c + Vector2(0, k * 0.85)]), col)
		&"arc":
			draw_arc(c + Vector2(0, k * 0.5), k * 1.1, -PI * 0.85, -PI * 0.15, 24, col, w, true)
			draw_line(c + Vector2(0, k * 0.5), c + Vector2(0, -k * 0.3), Color(col, 0.6), 3.0)
		&"hourglass":
			draw_colored_polygon(PackedVector2Array([c + Vector2(-k * 0.6, -k * 0.9), c + Vector2(k * 0.6, -k * 0.9), c]), col)
			draw_colored_polygon(PackedVector2Array([c, c + Vector2(k * 0.6, k * 0.9), c + Vector2(-k * 0.6, k * 0.9)]), Color(col, 0.55))
		&"paw":
			draw_circle(c + Vector2(0, k * 0.35), k * 0.48, col)
			for a in [-2.3, -1.8, -1.35, -0.85]:
				draw_circle(c + Vector2(cos(a), sin(a)) * k * 0.95 + Vector2(0, k * 0.25), k * 0.2, col)
		&"hand":
			draw_arc(c + Vector2(0, k * 0.2), k * 0.75, 0.2, PI - 0.2, 20, col, w, true)
			for dx in [-0.5, -0.17, 0.17, 0.5]:
				draw_line(c + Vector2(dx * k, k * 0.1), c + Vector2(dx * k, -k * 0.75), col, 4.0)
		&"arms":
			draw_arc(c + Vector2(-k * 0.35, 0), k * 0.55, PI * 0.5, PI * 1.5, 16, col, w, true)
			draw_arc(c + Vector2(k * 0.35, 0), k * 0.55, -PI * 0.5, PI * 0.5, 16, col, w, true)
			draw_circle(c, k * 0.28, Color(col, 0.7))
		&"magnet":
			draw_arc(c + Vector2(0, -k * 0.05), k * 0.65, 0.0, PI, 20, col, w * 1.6, true)
			draw_line(c + Vector2(-k * 0.65, -k * 0.05), c + Vector2(-k * 0.65, -k * 0.8), col, w * 1.6)
			draw_line(c + Vector2(k * 0.65, -k * 0.05), c + Vector2(k * 0.65, -k * 0.8), col, w * 1.6)
			draw_circle(c + Vector2(0, -k * 0.9), k * 0.14, Color(0.42, 1.0, 0.72))
		&"sigil":
			draw_arc(c, k * 0.9, 0.0, TAU, 32, col, w, true)
			for i in 4:
				var a := TAU * i / 4.0 + PI * 0.25
				draw_line(c + Vector2(cos(a), sin(a)) * k * 0.15, c + Vector2(cos(a), sin(a)) * k * 0.75, col, 4.0)
		&"bolt":
			draw_colored_polygon(PackedVector2Array([c + Vector2(k * 0.9, -k * 0.5), c + Vector2(k * 0.15, -k * 0.2), c + Vector2(k * 0.55, k * 0.15)]), col)
			draw_line(c + Vector2(-k * 0.9, k * 0.65), c + Vector2(k * 0.3, -k * 0.05), Color(col, 0.6), 4.0)
			draw_line(c + Vector2(-k * 0.7, k * 0.25), c + Vector2(k * 0.2, -k * 0.2), Color(col, 0.35), 3.0)
		&"pulse":
			draw_arc(c, k * 0.5, 0.0, TAU, 24, col, w, true)
			draw_arc(c, k * 0.9, 0.0, TAU, 28, Color(col, 0.55), w * 0.8, true)
			for a in [0.0, PI * 0.5, PI, PI * 1.5]:
				draw_line(c + Vector2(cos(a), sin(a)) * k * 0.95, c + Vector2(cos(a), sin(a)) * k * 1.25, col, w * 0.8)
		&"grave_seal":
			# Broken stone ring and spindle: a fixed mark, not a homing bolt.
			for a in [0.0, TAU / 3.0, TAU * 2.0 / 3.0]:
				draw_arc(c, k * 0.94, a + 0.15, a + TAU / 3.0 - 0.15, 12, col, 4.0, true)
			draw_colored_polygon(PackedVector2Array([c + Vector2(0, -k * 0.78), c + Vector2(k * 0.27, 0),
				c + Vector2(0, k * 0.78), c + Vector2(-k * 0.27, 0)]), col)
		&"oathfang":
			# A small marked diamond crossed by two ritual-fang cuts.
			draw_polyline(PackedVector2Array([c + Vector2(0, -k * 0.92), c + Vector2(k * 0.76, 0),
				c + Vector2(0, k * 0.92), c + Vector2(-k * 0.76, 0), c + Vector2(0, -k * 0.92)]), Color(col, 0.62), 3.0, true)
			for s in [-1.0, 1.0]:
				draw_colored_polygon(PackedVector2Array([c + Vector2(s * k * 0.88, -k * 0.65), c + Vector2(s * k * 0.35, k * 0.20),
					c + Vector2(-s * k * 0.10, k * 0.72)]), col)
		&"pilgrim_censer":
			# Incense bowl and a curling plume; not another weapon slash.
			draw_arc(c + Vector2(0, -k * 0.02), k * 0.60, 0.15, PI - 0.15, 20, col, 4.0, true)
			draw_line(c + Vector2(-k * 0.66, 0), c + Vector2(k * 0.66, 0), col, 3.0)
			draw_polyline(PackedVector2Array([c + Vector2(-k * 0.12, -k * 0.18), c + Vector2(k * 0.25, -k * 0.40), c + Vector2(-k * 0.24, -k * 0.65), c + Vector2(k * 0.03, -k * 0.95)]), col, 3.0, true)
		_:
			draw_circle(c, k * 0.5, col)
