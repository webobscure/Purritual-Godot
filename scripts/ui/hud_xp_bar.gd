class_name HudXpBar
extends Control
## Experience, under the ritual's energy (Stage D14-A): "XP" on the left, a recessed track
## filled in the soul orbs' green with notches every tenth, the count on the right. The fill's
## leading edge glows as the level comes close. When a level is gained the strip flares —
## the bar shows full, the count reads LEVEL n — then the fill runs down to what is left over;
## while the level-up choice holds the game, the flare waits for play to resume.
## Reads RunState.experience; never changes it.

const FLASH_S := 1.1
const ROLL_S := 0.35
const NEAR := 0.85                 # from here the leading edge glows
const FONT := 16.0

var k: float = 1.0:
	set(v):
		k = v
		custom_minimum_size = Vector2(0, 20.0 * k)
		queue_redraw()
var _shown: float = 0.0            # the fill on screen, 0..1
var _level: int = -1
var _flash: float = 0.0
var _t: float = 0.0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(0, 20.0 * k)

## The fraction toward the next level, 0..1.
func fraction() -> float:
	var ex := RunState.experience
	if ex == null:
		return 0.0
	return clampf(float(ex.xp) / float(maxi(1, ex.to_next())), 0.0, 1.0)

## Whether the level-up flare is showing. For tests.
func flaring() -> bool:
	return _flash > 0.0

func _process(delta: float) -> void:
	var ex := RunState.experience
	if ex == null:
		return
	_t += delta
	var target := fraction()
	if _level < 0:
		_level = ex.level
		_shown = target
	elif ex.level > _level:
		_level = ex.level
		_flash = FLASH_S
		_shown = 1.0
	# The level-up choice pauses the game the moment the level comes: the flare waits behind it
	# and plays when play resumes, where it can be seen.
	if get_tree().paused:
		queue_redraw()
		return
	if _flash > 0.0:
		_flash = maxf(0.0, _flash - delta)
		if _flash < FLASH_S - 0.45:        # hold full a moment, then run down
			_shown = move_toward(_shown, target, delta / ROLL_S)
	else:
		_shown = move_toward(_shown, target, delta * 2.5) if target < _shown else target
	queue_redraw()

func _draw() -> void:
	var ex := RunState.experience
	if ex == null:
		return
	var font := RitualCard.serif()
	var fs := int(round(FONT * k))
	var h := size.y
	var caption_w := maxf(28.0 * k, font.get_string_size(tr("XP"), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 5.0 * k)
	var count := tr("LEVEL %d") % ex.level if _flash > 0.0 else "%d / %d" % [ex.xp, ex.to_next()]
	var count_w := maxf(64.0 * k, font.get_string_size(count, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x)
	var flare := _flash / FLASH_S if _flash > 0.0 else 0.0
	_text(font, Vector2(0, h * 0.5), tr("XP"), fs, HudStyle.SOUL.lerp(HudStyle.BONE, flare))
	var track := Rect2(Vector2(caption_w, h * 0.5 - 3.0 * k), Vector2(size.x - caption_w - count_w - 8.0 * k, 6.0 * k))
	draw_rect(track.grow(1.0), HudStyle.COPPER_DIM.lerp(HudStyle.BONE, flare * 0.8), false, 1.0)
	draw_rect(track, HudStyle.TRACK)
	var fill := Rect2(track.position, Vector2(track.size.x * _shown, track.size.y))
	if fill.size.x > 0.5:
		draw_rect(fill, HudStyle.SOUL_DEEP.lerp(HudStyle.SOUL, 0.55).lerp(HudStyle.BONE, flare * 0.7))
		draw_rect(Rect2(fill.position, Vector2(fill.size.x, maxf(1.0, 2.0 * k))), HudStyle.SOUL.lerp(Color.WHITE, 0.25 + flare * 0.5))
		if _shown >= NEAR and _flash <= 0.0:
			var pulse := 0.5 + 0.5 * sin(_t * 7.0)
			var tip := Vector2(fill.end.x, track.get_center().y)
			draw_circle(tip, 4.5 * k, Color(HudStyle.SOUL, 0.25 + 0.25 * pulse))
			draw_line(tip + Vector2(0, -track.size.y * 0.5), tip + Vector2(0, track.size.y * 0.5), Color(HudStyle.BONE, 0.9), maxf(1.0, k))
	for i in range(1, 5):
		var x := track.position.x + track.size.x * i / 5.0
		var over_fill := x <= fill.end.x
		draw_line(Vector2(x, track.position.y + 1), Vector2(x, track.end.y - 1), Color(0, 0, 0, 0.45) if over_fill else Color(HudStyle.BONE, 0.14), 1.0)
	if flare > 0.0:
		draw_rect(track.grow(3.0 * k), Color(HudStyle.BONE, 0.35 * flare), false, maxf(1.0, 2.0 * k))
	_text(font, Vector2(size.x - count_w, h * 0.5), count, fs, HudStyle.BONE if flare > 0.0 else HudStyle.BONE_DIM, count_w)

func _text(font: Font, at: Vector2, s: String, fs: int, colour: Color, width: float = -1.0) -> void:
	var align := HORIZONTAL_ALIGNMENT_RIGHT if width > 0.0 else HORIZONTAL_ALIGNMENT_LEFT
	var base := at + Vector2(0, font.get_ascent(fs) * 0.5 - font.get_descent(fs) * 0.3)
	draw_string_outline(font, base, s, align, width, fs, maxi(3, int(fs * 0.25)), HudStyle.OUTLINE)
	draw_string(font, base, s, align, width, fs, colour)
