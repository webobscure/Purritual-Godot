class_name BlessingScreen
extends CanvasLayer
## The Ritual Blessing choice (Stage D1): the pit offers three tablets, the player takes one
## (click, or 1 / 2 / 3) and it falls into the pit. The game is paused (Pause, reason
## "ritual_blessing") from the moment it opens until the tablet has fallen; ESC does nothing.
##
## Not the level-up with another title: the world stays visible under a violet dusk with the
## pit's glow at the bottom, three tombstone tablets rise out of it in a fan (the middle one
## a little higher), and the chosen one drops back in while the others go dark.
##
## When it opens is the ModalDirector's call (wants_open() / open()); it never opens itself.
## A granted blessing that finds every blessing at its max opens nothing: it is closed at
## once, without a pause, and the skip is announced (Events.blessing_skipped).

signal chosen(id: StringName)

const TABLET_SIZE := Vector2(300, 428)      # tall enough for the longest text and its key
const SPACING := 330.0
const RISE_S := 0.42
const FALL_S := 0.38
const SUBTITLES := ["It burps politely.", "It wants seconds.", "Something purrs below."]
const AMBER := Color(1.0, 0.64, 0.26)
const VIOLET := Color(0.74, 0.6, 1.0)
const STONE := Color(0.1, 0.06, 0.13, 0.97)

var director: Node = null
var offers: Array = []
var _open: bool = false
var _closing: bool = false
var _state: String = ""
var _root: Control
var _glow: Control
var _title: Label
var _subtitle: Label
var _hint: Label
var _tablets: Array[Button] = []
var _tween: Tween
var _t: float = 0.0
var _shown: int = 0

func _ready() -> void:
	layer = 21
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("blessing_screen")
	Events.level_state_changed.connect(func(s: String) -> void: _state = s)
	_build()
	_root.visible = false

func _exit_tree() -> void:
	if _open:
		Pause.release(&"ritual_blessing")

func is_open() -> bool:
	return _open

## A granted blessing is waiting and this is a moment for it: the hunt, the player alive,
## not the slice (DR-3).
func wants_open() -> bool:
	if _open or RunState.is_slice() or RunState.ledger == null or RunState.ledger.ready <= 0:
		return false
	if _state != "HUNT":
		return false
	var player := get_tree().get_first_node_in_group("player")
	return player != null and player.health.is_alive()

## Takes one granted blessing and shows its three tablets; false (and no pause) if there was
## nothing to offer — each such grant is closed and announced, not left waiting.
func open() -> bool:
	while RunState.ledger.take_ready():
		offers = RunState.blessings.offers(3)
		if offers.is_empty():
			RunState.ledger.journal.append(["skipped", "every blessing at its max"])
			Events.blessing_skipped.emit("every blessing at its max")
			continue
		_show()
		return true
	return false

## The run has moved on (DEFEAT, the ritual complete, a restart): shut at once.
func close_now() -> void:
	if not _open:
		return
	if _tween != null:
		_tween.kill()
	offers = []
	_closing = false
	_open = false
	_root.visible = false
	get_tree().call_group("hud", "set_hints_hidden", false)
	Pause.release(&"ritual_blessing")

## Takes tablet `index` (0-based). Ignored if there is none, the screen is shut, or a tablet
## is already falling.
func choose(index: int) -> void:
	if not _open or _closing or index < 0 or index >= offers.size():
		return
	var d: BlessingDefinition = offers[index]
	if not RunState.blessings.take(d):
		return # Keep this same offer snapshot and its pause; no hidden reroll on refusal.
	offers = []
	_closing = true
	chosen.emit(d.id)
	_fall(index)

func _finish() -> void:
	_closing = false
	_open = false
	_root.visible = false
	get_tree().call_group("hud", "set_hints_hidden", false)
	if director != null:
		# Several ritual grants may already be queued. Reopening this same screen keeps
		# its existing pause reason; releasing it would unpause the newly shown choice.
		if director.handoff(self) == self:
			return
	Pause.release(&"ritual_blessing")

func _input(event: InputEvent) -> void:
	if not _open:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var k := (event as InputEventKey).physical_keycode
		if k == KEY_1 or k == KEY_KP_1:
			choose(0)
		elif k == KEY_2 or k == KEY_KP_2:
			choose(1)
		elif k == KEY_3 or k == KEY_KP_3:
			choose(2)
		if k != KEY_R and k != KEY_F10 and k != KEY_F1:
			get_viewport().set_input_as_handled()

func _process(delta: float) -> void:
	if not _open:
		return
	# Real time while paused: the tablets sway like candle flames, the pit breathes.
	_t += delta / maxf(Engine.time_scale, 0.001)
	if not _closing:
		for i in _tablets.size():
			var b := _tablets[i]
			if b.visible and not b.is_hovered():
				b.rotation = deg_to_rad(_base_tilt(i) + sin(_t * 1.6 + i * 1.3) * 0.6)
	_glow.queue_redraw()

# --- showing ---------------------------------------------------------------------------------

func _show() -> void:
	_open = true
	_closing = false
	Pause.request(&"ritual_blessing")
	get_tree().call_group("hud", "set_hints_hidden", true)
	_subtitle.text = SUBTITLES[_shown % SUBTITLES.size()]
	_shown += 1
	_root.visible = true
	_layout()
	if _tween != null:
		_tween.kill()
	_tween = create_tween().set_parallel(true).set_ignore_time_scale(true)
	_title.modulate.a = 0.0
	_subtitle.modulate.a = 0.0
	_tween.tween_property(_title, "modulate:a", 1.0, 0.3)
	_tween.tween_property(_subtitle, "modulate:a", 1.0, 0.3).set_delay(0.12)
	for i in _tablets.size():
		var b := _tablets[i]
		b.visible = i < offers.size()
		b.disabled = false
		if not b.visible:
			continue
		_fill(b, offers[i], i)
		var home: Vector2 = b.get_meta("home")
		b.position = home + Vector2(0, 520)
		b.modulate.a = 1.0
		b.scale = Vector2.ONE * float(b.get_meta("fit"))
		_tween.tween_property(b, "position", home, RISE_S).set_delay(0.05 + i * 0.07) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

## The chosen tablet drops into the pit at the bottom; the others go dark.
func _fall(index: int) -> void:
	if _tween != null:
		_tween.kill()
	_tween = create_tween().set_parallel(true).set_ignore_time_scale(true)
	var vp := _root.get_viewport_rect().size
	for i in _tablets.size():
		var b := _tablets[i]
		b.disabled = true
		if not b.visible:
			continue
		if i == index:
			var mouth := Vector2(vp.x * 0.5 - b.size.x * 0.5, vp.y + 40.0)
			_tween.tween_property(b, "position", mouth, FALL_S).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			_tween.tween_property(b, "scale", Vector2.ONE * 0.35, FALL_S)
			_tween.tween_property(b, "rotation", deg_to_rad(18.0), FALL_S)
		else:
			_tween.tween_property(b, "modulate:a", 0.0, 0.2)
	_tween.tween_property(_title, "modulate:a", 0.0, FALL_S)
	_tween.tween_property(_subtitle, "modulate:a", 0.0, FALL_S * 0.6)
	_tween.chain().tween_callback(_finish)

func _base_tilt(i: int) -> float:
	var n := mini(offers.size(), 3) if not offers.is_empty() else 3
	return (float(i) - float(n - 1) * 0.5) * 5.0

## Places the tablets in their fan, scaled to the window: down when the window is short of
## room, up when it is small on screen. The canvas is stretched (1600 x 900 at least, keeping
## the aspect), so an 800 x 600 window draws it at half size — the tablets then take more of
## the room they have (up to x1.45) so their text stays readable on the actual screen.
func _layout() -> void:
	var vp := _root.get_viewport_rect().size
	var on_screen: float = _root.get_viewport().get_final_transform().get_scale().x
	var wanted := clampf(0.85 / maxf(on_screen, 0.01), 1.0, 1.45)
	var fit := clampf(minf(minf(vp.x / 1060.0, vp.y / 780.0), wanted), 0.55, 1.45)
	var n := offers.size()
	for i in _tablets.size():
		var b := _tablets[i]
		b.size = TABLET_SIZE
		b.pivot_offset = TABLET_SIZE * 0.5
		var x := vp.x * 0.5 + (float(i) - float(n - 1) * 0.5) * SPACING * fit - TABLET_SIZE.x * 0.5
		var lift := 26.0 if (n == 3 and i == 1) or n == 1 else 0.0
		var y := vp.y * 0.56 - TABLET_SIZE.y * 0.5 - lift * fit
		b.set_meta("home", Vector2(x, y))
		b.set_meta("fit", fit)
		b.rotation = deg_to_rad(_base_tilt(i))
	_title.add_theme_font_size_override("font_size", int(54 * fit))
	_subtitle.add_theme_font_size_override("font_size", maxi(15, int(21 * fit)))
	_hint.add_theme_font_size_override("font_size", int(15 * maxf(fit, wanted)))

# --- look --------------------------------------------------------------------------------------------

func _build() -> void:
	_root = Control.new()
	_root.name = "RitualBlessing"
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)
	var dusk := ColorRect.new()
	dusk.set_anchors_preset(Control.PRESET_FULL_RECT)
	dusk.color = Color(0.07, 0.02, 0.12, 0.62)          # the world stays visible under it
	dusk.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(dusk)
	_glow = Control.new()
	_glow.set_anchors_preset(Control.PRESET_FULL_RECT)
	_glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_glow.draw.connect(_draw_glow)
	_root.add_child(_glow)
	var head := VBoxContainer.new()
	head.set_anchors_preset(Control.PRESET_TOP_WIDE)
	head.offset_top = 40
	head.alignment = BoxContainer.ALIGNMENT_BEGIN
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(head)
	_title = Label.new()
	_title.text = "THE PIT IS PLEASED"
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_color_override("font_color", AMBER)
	_title.add_theme_color_override("font_outline_color", Color(0.2, 0.05, 0.3, 0.95))
	_title.add_theme_constant_override("outline_size", 12)
	_title.add_theme_constant_override("line_spacing", 0)
	head.add_child(_title)
	_subtitle = Label.new()
	_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_subtitle.add_theme_color_override("font_color", Color(VIOLET, 0.9))
	_subtitle.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	_subtitle.add_theme_constant_override("outline_size", 6)
	head.add_child(_subtitle)
	var hint := Label.new()
	_hint = hint
	hint.text = "a ritual blessing — not a level  ·  choose with 1 / 2 / 3"
	hint.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	hint.offset_top = -40
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 15)
	hint.add_theme_color_override("font_color", Color(0.85, 0.75, 1.0, 0.7))
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(hint)
	for i in 3:
		var b := _make_tablet(i)
		_root.add_child(b)
		_tablets.append(b)

func _draw_glow() -> void:
	# The pit's mouth at the bottom: a breathing amber glow the tablets rise out of.
	var vp := _glow.size
	var breath := 0.85 + 0.15 * sin(_t * 2.2)
	for i in 6:
		var rr := (vp.x * 0.42) * (1.0 - i * 0.14)
		_glow.draw_circle(Vector2(vp.x * 0.5, vp.y + rr * 0.55), rr, Color(1.0, 0.45, 0.15, 0.05 * breath))
	_glow.draw_circle(Vector2(vp.x * 0.5, vp.y + 30), vp.x * 0.09, Color(0.02, 0.0, 0.03, 0.9))

func _make_tablet(index: int) -> Button:
	var b := Button.new()
	b.name = "Tablet%d" % (index + 1)
	b.focus_mode = Control.FOCUS_NONE
	b.size = TABLET_SIZE
	b.custom_minimum_size = TABLET_SIZE
	for st in ["normal", "hover", "pressed", "disabled"]:
		var box := StyleBoxFlat.new()
		box.bg_color = STONE if st != "hover" else Color(0.16, 0.09, 0.2, 0.98)
		box.border_color = Color(AMBER, 0.55 if st == "normal" or st == "disabled" else 1.0)
		box.set_border_width_all(3 if st == "hover" else 2)
		box.corner_radius_top_left = 140
		box.corner_radius_top_right = 140
		box.corner_radius_bottom_left = 10
		box.corner_radius_bottom_right = 10
		box.shadow_color = Color(1.0, 0.5, 0.15, 0.35 if st == "hover" else 0.18)
		box.shadow_size = 14 if st == "hover" else 8
		b.add_theme_stylebox_override(st, box)
	b.pressed.connect(func() -> void: choose(index))
	b.mouse_entered.connect(func() -> void:
		if not _closing:
			b.rotation = 0.0)
	var col := VBoxContainer.new()
	col.set_anchors_preset(Control.PRESET_FULL_RECT)
	col.offset_left = 26
	col.offset_right = -26
	col.offset_top = 34
	col.offset_bottom = -18
	col.add_theme_constant_override("separation", 8)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(col)
	var rune := BlessingRune.new()
	rune.name = "Rune"
	rune.custom_minimum_size = Vector2(76, 76)
	rune.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	rune.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(rune)
	for n in ["Title", "Level", "Text", "Flavor", "Key"]:
		var l := Label.new()
		l.name = n
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_child(l)
	var title: Label = col.get_node("Title")
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", Color(1.0, 0.93, 0.8))
	var lv: Label = col.get_node("Level")
	lv.add_theme_font_size_override("font_size", 15)
	var text: Label = col.get_node("Text")
	text.add_theme_font_size_override("font_size", 18)
	text.add_theme_color_override("font_color", Color(0.92, 0.88, 0.96))
	text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var flavor: Label = col.get_node("Flavor")
	flavor.add_theme_font_size_override("font_size", 15)
	flavor.add_theme_color_override("font_color", Color(VIOLET, 0.85))
	var key: Label = col.get_node("Key")
	key.add_theme_font_size_override("font_size", 17)
	key.add_theme_color_override("font_color", Color(AMBER, 0.8))
	return b

func _fill(b: Button, d: BlessingDefinition, index: int) -> void:
	var col := b.get_child(0)
	var owned: int = RunState.blessings.level_of(d.id)
	var rune: BlessingRune = col.get_node("Rune")
	rune.blessing = d.id
	rune.level = owned + 1
	(col.get_node("Title") as Label).text = d.title
	var lv: Label = col.get_node("Level")
	var tags := " · ".join(d.tags.map(func(t: int) -> String: return BlessingDefinition.tag_name(t)))
	if owned == 0:
		lv.text = "%s  ·  NEW" % tags if d.max_level == 1 else "%s  ·  NEW  ·  I of %s" % [tags, _roman(d.max_level)]
	else:
		lv.text = "%s  ·  %s -> %s" % [tags, _roman(owned), _roman(owned + 1)]
	lv.add_theme_color_override("font_color", BlessingRune.colour_of(d.id))
	(col.get_node("Text") as Label).text = d.text_for(owned)
	(col.get_node("Flavor") as Label).text = d.flavor
	(col.get_node("Key") as Label).text = "[ %d ]" % (index + 1)

static func _roman(n: int) -> String:
	return ["", "I", "II", "III", "IV"][clampi(n, 0, 4)]
