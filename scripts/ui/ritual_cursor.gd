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
		return Palette.HUD_OUTLINE if d <= OUTLINE_W * 0.5 else Color(0, 0, 0, 0)
	if d <= OUTLINE_W:
		return Color(0.04, 0.02, 0.03, 1.0)
	if p.distance_to(SPARK) <= SPARK_R:
		return Palette.HUD_VIOLET
	if _segment_distance(p, SHAPE[0], SHAPE[1]) <= OUTLINE_W + EDGE_W:
		return Palette.HUD_COPPER
	return Palette.HUD_BONE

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

# The optional accessibility pointer is a platform cursor, not a second HUD or
# synthetic reticle. Scale only its bitmap AND hotspot; never warp the mouse or
# scale any input event. Neutral near-black and white remain distinct in grayscale.
const LARGE_SIZE := 48
const MAX_NATIVE_SIZE := 128
const LARGE_TIP := Vector2(3, 3)
const DARK := Color("#121212")
const LIGHT := Color("#fafafa")
const BLADE := [Vector2(0,0), Vector2(0,31), Vector2(8,24), Vector2(14,38),
	Vector2(22,34), Vector2(15,21), Vector2(27,21)]
const INSET := [Vector2(2,4.7), Vector2(2,26), Vector2(8.9,20.6), Vector2(15.3,34.9),
	Vector2(18.6,33.2), Vector2(11.8,18.3), Vector2(21.4,18.3)]
static var _large := false
static var _large_textures: Dictionary = {}
static var _applied_scale := 0

static func _native_px(screen: int) -> int:
	return mini(LARGE_SIZE * clampi(screen, 1, 4), MAX_NATIVE_SIZE)

static func large_hotspot(screen: int = 1, text_pointer := false) -> Vector2i:
	var px := _native_px(screen)
	if text_pointer: return Vector2i(px / 2, px / 2)
	return Vector2i((LARGE_TIP * (float(px) / LARGE_SIZE)).round())

## Fill an ordered simple polygon in the supersampled image, one span per row.
## With these two small shapes the CPU work is linear in height, even at 4x DPI.
static func _fill_shape(dst: Image, vertices: Array, k: float, origin: Vector2, colour: Color) -> void:
	for y in dst.get_height():
		var at := (float(y) + 0.5 - origin.y) / k
		var cuts := PackedFloat32Array()
		for i in vertices.size():
			var a: Vector2 = vertices[i]
			var b: Vector2 = vertices[(i + 1) % vertices.size()]
			if (a.y > at) == (b.y > at): continue
			cuts.append(origin.x + k * (a.x + (b.x-a.x) * (at-a.y) / (b.y-a.y)))
		cuts.sort()
		for i in range(0, cuts.size()-1, 2):
			var x0 := clampi(ceili(cuts[i] - 0.5), 0, dst.get_width())
			var x1 := clampi(ceili(cuts[i+1] - 0.5), 0, dst.get_width())
			if x1 > x0: dst.fill_rect(Rect2i(x0,y,x1-x0,1), colour)

## Same texture generator used for real installation and contrast tests. The
## I-beam preserves its insertion-point center rather than becoming an arrow.
static func large_image(screen: int = 1, text_pointer := false) -> Image:
	var px := _native_px(screen)
	var hs := large_hotspot(screen, text_pointer)
	var img := Image.create(px * 2, px * 2, false, Image.FORMAT_RGBA8)
	var k := float(px * 2) / float(LARGE_SIZE)
	if text_pointer:
		var outer := [Vector2(-9,-18), Vector2(9,-18), Vector2(9,-12), Vector2(3,-12),
			Vector2(3,12), Vector2(9,12), Vector2(9,18), Vector2(-9,18),
			Vector2(-9,12), Vector2(-3,12), Vector2(-3,-12), Vector2(-9,-12)]
		var inner := [Vector2(-7,-16), Vector2(7,-16), Vector2(7,-14), Vector2(1,-14),
			Vector2(1,14), Vector2(7,14), Vector2(7,16), Vector2(-7,16),
			Vector2(-7,14), Vector2(-1,14), Vector2(-1,-14), Vector2(-7,-14)]
		_fill_shape(img, outer, k, Vector2(hs * 2), DARK)
		_fill_shape(img, inner, k, Vector2(hs * 2), LIGHT)
	else:
		_fill_shape(img, BLADE, k, Vector2(hs * 2), DARK)
		_fill_shape(img, INSET, k, Vector2(hs * 2), LIGHT)
	img.resize(px, px, Image.INTERPOLATE_BILINEAR)
	if not text_pointer: img.set_pixelv(hs, LIGHT) # The first marked pixel is the exact click.
	return img

static func _large_texture(screen: int, beam: bool) -> ImageTexture:
	var key := _native_px(screen) * 2 + int(beam)
	if not _large_textures.has(key):
		_large_textures[key] = ImageTexture.create_from_image(large_image(screen, beam))
	return _large_textures[key]

static func uses_large_cursor() -> bool:
	return _large

## Prepare the original ritual blade before an animated choice is opened. Its
## exact supersampling is relatively expensive on a cold frame; changing mouse
## appearance or visibility is not part of this warm-up.
static func prepare_regular_cursor() -> void:
	if not _large: texture()

static func set_large_cursor(on: bool) -> void:
	if _large == on: return
	_large = on
	prepare_regular_cursor()
	_apply()

static func refresh_scale() -> void:
	prepare_regular_cursor()
	if (_active or _large) and _applied_scale != screen_scale(): _apply()

static func _apply() -> void:
	var k := screen_scale()
	_applied_scale = k
	for shape in [Input.CURSOR_ARROW, Input.CURSOR_POINTING_HAND]:
		if _large:
			Input.set_custom_mouse_cursor(_large_texture(k, false), shape, Vector2(large_hotspot(k)))
		elif _active:
			Input.set_custom_mouse_cursor(texture(), shape, Vector2(hotspot(k)))
		else:
			Input.set_custom_mouse_cursor(null, shape)
	if _large:
		Input.set_custom_mouse_cursor(_large_texture(k, true), Input.CURSOR_IBEAM, Vector2(large_hotspot(k, true)))
	else:
		Input.set_custom_mouse_cursor(null, Input.CURSOR_IBEAM)

## Card choices still own mouse visibility. The user preference only selects a
## skin. In particular leaving a card, practice or a scene cannot clear the
## preference, or force a gameplay mouse mode to visible or captured.
static func set_active(on: bool) -> void:
	if on == _active: return
	_active = on
	if on:
		_mode_before = Input.mouse_mode
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	else:
		Input.mouse_mode = _mode_before
	if not _large: _apply()

static func is_active() -> bool:
	return _active

## Release the platform's cursor images before the renderer is destroyed.
## Without this, closing from a live large-cursor menu leaves both native
## images referenced until after RenderingServer shutdown on OpenGL.
static func release_window() -> void:
	for shape in [Input.CURSOR_ARROW, Input.CURSOR_POINTING_HAND, Input.CURSOR_IBEAM]:
		Input.set_custom_mouse_cursor(null, shape)
	_large_textures.clear()
	_texture = null
	_texture_scale = 0
	_applied_scale = 0
	_active = false
	_large = false
