class_name BlessingRune
extends Control
## A Ritual Blessing's mark, drawn (Stage D1): one simple glyph per blessing, coloured by its
## kind — HUNT teal, CARRY amber, RITUAL violet, PROTECT bone. Empty draws an unlit socket.

const TAG_COLOURS := {
	BlessingDefinition.Tag.HUNT: Color(0.45, 0.95, 0.85),
	BlessingDefinition.Tag.CARRY: Color(1.0, 0.68, 0.3),
	BlessingDefinition.Tag.RITUAL: Color(0.78, 0.55, 1.0),
	BlessingDefinition.Tag.PROTECT: Color(0.95, 0.9, 0.78),
	BlessingDefinition.Tag.LEASH: Color("c77cba"),
}

var blessing: StringName = &"":
	set(v):
		blessing = v
		_refresh_tooltip()
		queue_redraw()
var level: int = 0:
	set(v):
		level = v
		_refresh_tooltip()
		queue_redraw()

func _ready() -> void:
	Language.changed.connect(_refresh_tooltip)
	_refresh_tooltip()

## Keep the gameplay socket mouse-ignoring; the same wording is also present
## in the interactive paused equipment list and the actual blessing tablet.
func _refresh_tooltip() -> void:
	var d := BlessingRegistry.get_blessing(blessing)
	tooltip_text = "" if d == null or level <= 0 else tr(d.title) + "\n" + tr(d.level_text[mini(level, d.max_level)])

static func colour_of(id: StringName) -> Color:
	var d := BlessingRegistry.get_blessing(id)
	if d == null or d.tags.is_empty():
		return Color(0.6, 0.55, 0.7)
	return TAG_COLOURS[d.tags[0]]

func _draw() -> void:
	var c := size * 0.5
	var r := minf(size.x, size.y) * 0.5
	draw_circle(c, r * 0.95, Color(0.06, 0.03, 0.09, 0.85))
	if blessing == &"":
		# Stage D14-A: an unlit socket of the ritual circle — a dull copper ring, four marks
		# round it, a faint violet point waiting at its heart.
		var rim := maxf(1.0, r * 0.07)
		draw_arc(c, r * 0.8, 0.0, TAU, 32, Color(HudStyle.COPPER_DIM, 0.9), rim)
		for i in 4:
			var d := Vector2.from_angle(TAU * i / 4.0 - PI * 0.5)
			draw_line(c + d * r * 0.58, c + d * r * 0.7, Color(HudStyle.COPPER_DIM, 0.8), rim)
		draw_circle(c, r * 0.08, Color(HudStyle.VIOLET_DIM, 0.6))
		return
	var col := colour_of(blessing)
	draw_arc(c, r * 0.86, 0.0, TAU, 40, Color(col, 0.9), maxf(1.5, r * 0.08))
	var w := maxf(1.5, r * 0.11)
	match blessing:
		BlessingRegistry.SCENT_OF_THE_OFFERED:
			for i in 3:
				var y := c.y + r * (0.35 - 0.3 * i)
				draw_arc(Vector2(c.x + r * 0.12 * (i % 2 * 2 - 1), y), r * 0.18, PI * 0.2, PI * 1.2, 10, col, w)
		BlessingRegistry.PURRING_SNARE:
			var pts := PackedVector2Array()
			for i in 28:
				var a := float(i) * 0.42
				var rr := r * (0.08 + 0.022 * i)
				pts.append(c + Vector2(cos(a), sin(a)) * rr)
			draw_polyline(pts, col, w)
		BlessingRegistry.GHOST_WHISPERER:
			draw_arc(c + Vector2(0, -r * 0.05), r * 0.38, PI, TAU, 16, col, w)
			draw_line(c + Vector2(-r * 0.38, -r * 0.05), c + Vector2(-r * 0.38, r * 0.4), col, w)
			draw_line(c + Vector2(r * 0.38, -r * 0.05), c + Vector2(r * 0.38, r * 0.4), col, w)
			draw_circle(c + Vector2(-r * 0.14, -r * 0.08), r * 0.07, col)
			draw_circle(c + Vector2(r * 0.14, -r * 0.08), r * 0.07, col)
		BlessingRegistry.HEAVY_DEVOTION:
			draw_circle(c + Vector2(0, r * 0.12), r * 0.32, col)
			draw_line(c + Vector2(0, -r * 0.5), c + Vector2(0, -r * 0.12), col, w)
			draw_arc(c + Vector2(0, -r * 0.5), r * 0.12, 0.0, TAU, 12, col, w)
		BlessingRegistry.THE_PIT_REMEMBERS:
			draw_arc(c, r * 0.2, 0.0, TAU, 16, col, w)
			draw_arc(c, r * 0.42, -PI * 0.75, PI * 0.25, 16, col, w)
			draw_arc(c, r * 0.62, PI * 0.25, PI * 1.25, 16, Color(col, 0.7), w)
		BlessingRegistry.CONSECRATED_GROUND:
			var tri := PackedVector2Array([c + Vector2(0, -r * 0.55), c + Vector2(r * 0.5, r * 0.35), c + Vector2(-r * 0.5, r * 0.35), c + Vector2(0, -r * 0.55)])
			draw_polyline(tri, col, w)
			draw_circle(c + Vector2(0, r * 0.05), r * 0.1, col)
		BlessingRegistry.SALT_CIRCLE:
			for i in 10:
				var a := TAU * i / 10.0
				draw_circle(c + Vector2(cos(a), sin(a)) * r * 0.5, r * 0.07, col)
			draw_circle(c, r * 0.1, col)
		BlessingRegistry.WARDING_BELL:
			var bell := PackedVector2Array([c + Vector2(-r * 0.4, r * 0.3), c + Vector2(-r * 0.28, -r * 0.25), c + Vector2(0, -r * 0.45),
				c + Vector2(r * 0.28, -r * 0.25), c + Vector2(r * 0.4, r * 0.3), c + Vector2(-r * 0.4, r * 0.3)])
			draw_polyline(bell, col, w)
			draw_circle(c + Vector2(0, r * 0.42), r * 0.09, col)
		BlessingRegistry.PATIENT_PILGRIM:
			# An hourglass opening with one remaining grain, distinct from snare / scent.
			var hour := PackedVector2Array([c + r * Vector2(-0.43, -0.5), c + r * Vector2(0.43, -0.5),
				c + r * Vector2(0.30, -0.23), c, c + r * Vector2(-0.30, 0.23), c + r * Vector2(-0.43, 0.5),
				c + r * Vector2(0.43, 0.5), c + r * Vector2(0.30, 0.23), c, c + r * Vector2(-0.30, -0.23), c + r * Vector2(-0.43, -0.5)])
			draw_polyline(hour, col, w)
			draw_circle(c + r * Vector2(0, 0.31), r * 0.09, col)
		BlessingRegistry.SPECTRAL_REACH:
			# An open loop reaching between two ends.
			draw_arc(c, r * 0.35, PI * 0.2, PI * 1.8, 20, col, w)
			for side in [-1.0, 1.0]:
				var end := c + Vector2(side * r * 0.65, 0)
				draw_line(c + Vector2(side * r * 0.35, 0), end, col, w)
				draw_line(end, end + Vector2(-side * r * 0.2, -r * 0.2), col, w)
				draw_line(end, end + Vector2(-side * r * 0.2, r * 0.2), col, w)
		BlessingRegistry.SOUL_RESERVOIR:
			# A vessel containing three spectral beads.
			draw_arc(c + Vector2(0, -r * 0.05), r * 0.48, 0.0, PI, 20, col, w)
			draw_line(c + Vector2(-r * 0.48, -r * 0.05), c + Vector2(-r * 0.48, -r * 0.45), col, w)
			draw_line(c + Vector2(r * 0.48, -r * 0.05), c + Vector2(r * 0.48, -r * 0.45), col, w)
			for x in [-0.24, 0.0, 0.24]: draw_circle(c + Vector2(x * r, -r * 0.1), r * 0.09, col)
		BlessingRegistry.PHANTOM_CURRENT:
			# Three flowing threads, unlike the spiral of PURRING SNARE.
			for i in 3:
				var y := c.y + r * (i - 1) * 0.32
				draw_line(Vector2(c.x - r * 0.5, y + r * 0.12), Vector2(c.x + r * 0.5, y - r * 0.12), col, w)
				draw_line(Vector2(c.x + r * 0.5, y - r * 0.12), Vector2(c.x + r * 0.28, y - r * 0.26), col, w)
	for i in level:
		draw_circle(c + Vector2((i - (level - 1) * 0.5) * r * 0.3, r * 0.82), r * 0.08, Color(1.0, 0.85, 0.5))
