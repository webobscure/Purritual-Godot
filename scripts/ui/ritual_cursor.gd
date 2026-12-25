class_name RitualCursor
extends RefCounted
## The pointer while a choice is up (Stage D14-A): a bone-white blade of an arrow with a dark
## outline, a copper edge down its spine and a violet spark in the tail. The click is its tip,
## the HOTSPOT point. Drawn once, supersampled: its SIZE-unit design at DISPLAY_SCALE pixels
## per unit, times the screen's scale (Stage D14-A1: 25 px, 50 px on a Retina screen — a fifth
## smaller than the first 32, so it covers less of a card's words); the system's pointer
## is swapped for it while the Ritual Blessing or the level-up is open and given back when it
## closes. It is the real pointer — the OS draws it and clicks go where it points.

const SIZE := 32
const HOTSPOT := Vector2(2, 2)        # in SIZE units: the tip
const DISPLAY_SCALE := 0.78           # pixels per unit on a 1x screen
## The blade's outline in SIZE units, tip first.
const SHAPE := [Vector2(2, 2), Vector2(2, 24), Vector2(8, 18.5), Vector2(12.5, 28), Vector2(16.5, 26.2), Vector2(12.2, 17), Vector2(20, 17)]
const OUTLINE_W := 1.3
const EDGE_W := 1.1                 # copper along the spine (tip to the bottom of the shaft)
const SPARK := Vector2(7.2, 15.2)
const SPARK_R := 1.7
const SAMPLES := 4

static var _texture: ImageTexture
static var _texture_scale: int = 0

## The click's pixel in image(screen): the tip.
static func hotspot(screen: int = 1) -> Vector2i:
	return Vector2i((HOTSPOT * DISPLAY_SCALE * screen).floor())
static var _active: bool = false
static var _mode_before: Input.MouseMode = Input.MOUSE_MODE_VISIBLE

## The pointer for a screen of `screen` pixels per point (1: 25 x 25, 2: 50 x 50).
static func image(screen: int = 1) -> Image:
	var scale := DISPLAY_SCALE * screen
	var px := ceili(SIZE * scale)
	var img := Image.create(px, px, false, Image.FORMAT_RGBA8)
	for y in px:
		for x in px:
			var acc := Color(0, 0, 0, 0)
			for sy in SAMPLES:
				for sx in SAMPLES:
					var p := Vector2(x + (sx + 0.5) / SAMPLES, y + (sy + 0.5) / SAMPLES) / float(scale)
					var c := _sample(p)
					acc += Color(c.r * c.a, c.g * c.a, c.b * c.a, c.a)
			var n := float(SAMPLES * SAMPLES)
			var a := acc.a / n
			img.set_pixel(x, y, Color(acc.r / acc.a, acc.g / acc.a, acc.b / acc.a, a) if acc.a > 0.0 else Color(0, 0, 0, 0))
	return img

static func _sample(p: Vector2) -> Color:
	var d := INF
	for i in SHAPE.size():
		d = minf(d, _segment_distance(p, SHAPE[i], SHAPE[(i + 1) % SHAPE.size()]))
	var inside := Geometry2D.is_point_in_polygon(p, PackedVector2Array(SHAPE))
	if not inside:
		return HudStyle.OUTLINE if d <= OUTLINE_W * 0.5 else Color(0, 0, 0, 0)
	if d <= OUTLINE_W:
		return Color(0.04, 0.02, 0.03, 1.0)
	if p.distance_to(SPARK) <= SPARK_R:
		return HudStyle.VIOLET
	if _segment_distance(p, SHAPE[0], SHAPE[1]) <= OUTLINE_W + EDGE_W:
		return HudStyle.COPPER
	return HudStyle.BONE

static func _segment_distance(p: Vector2, a: Vector2, b: Vector2) -> float:
	return p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b))

## Pixels per SIZE unit on the screen the game is on: 2 on a Retina display.
static func screen_scale() -> int:
	return clampi(roundi(DisplayServer.screen_get_scale()), 1, 4)

static func texture() -> ImageTexture:
	var k := screen_scale()
	if _texture == null or _texture_scale != k:
		_texture = ImageTexture.create_from_image(image(k))
		_texture_scale = k
	return _texture

## The ritual pointer on (a choice is up) or the system's back (it closed).
static func set_active(on: bool) -> void:
	if on == _active:
		return
	_active = on
	if on:
		_mode_before = Input.mouse_mode
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		for shape in [Input.CURSOR_ARROW, Input.CURSOR_POINTING_HAND]:
			Input.set_custom_mouse_cursor(texture(), shape, Vector2(hotspot(screen_scale())))
	else:
		for shape in [Input.CURSOR_ARROW, Input.CURSOR_POINTING_HAND]:
			Input.set_custom_mouse_cursor(null, shape)
		Input.mouse_mode = _mode_before

static func is_active() -> bool:
	return _active
