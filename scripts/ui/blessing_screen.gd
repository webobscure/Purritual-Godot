class_name BlessingScreen
extends CanvasLayer
const PadMenu := preload("res://scripts/ui/pad_menu.gd")
## The Ritual Blessing choice (Stage D1): the pit offers three tablets, the player takes one
## (click, or 1 / 2 / 3) and it falls into the pit. The game is paused (Pause, reason
## "ritual_blessing") from the moment it opens until the tablet has fallen; ESC does nothing.
##
## Not the level-up with another title: the world stays visible under a violet dusk with the
## pit's glow at the bottom, three tombstone tablets rise out of it in a fan (the middle one
## a little higher), and the chosen one drops back in while the others go dark.
##
## Stage D11-UI: the tablets are the grimoire's arched pages (RitualCard, Kind.BLESSING) —
## doubly framed in antique gold, ringed with sigils, faintly alight — under THE RITUAL
## ANSWERS and a slowly turning ritual circle. Arrows (or A / D) and ENTER choose as well as
## 1 / 2 / 3 and a click (not SPACE, the attack); any key or click during the fall finishes it
## at once, and that key or click is spent there.
##
## When it opens is the ModalDirector's call (wants_open() / open()); it never opens itself.
## A granted blessing that finds every blessing at its max opens nothing: it is closed at
## once, without a pause, and the skip is announced (Events.blessing_skipped).

signal chosen(id: StringName)

const TABLET_SIZE := RitualCard.BLESSING_SIZE  # tall enough for the longest text and its key
const SPACING := 336.0
const CONFIRM_GRACE_S := 0.25
const TITLE := "THE RITUAL ANSWERS"
const RISE_S := 0.42
const FALL_S := 0.38
const SUBTITLES := ["It burps politely.", "It wants seconds.", "Something purrs below."]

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
var _flavor_line: Label
var _tablets: Array[Button] = []
var _selected: int = -1
var _opened_usec: int = 0
var _circle_y: float = 0.0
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

func _refresh_pad_hint() -> void:
	_hint.text = "D-pad / LS · Choose a card    A · Take" if GamepadControls.pad_active else "a ritual blessing — not a level      1 · 2 · 3      ←  →  then  ENTER      or click a tablet"

func _input(event: InputEvent) -> void:
	if not _open:
		return
	if PadMenu.is_pad(event):
		get_viewport().set_input_as_handled() # spend the press before a synchronous handoff
		var cmd := PadMenu.command(event)
		if _closing:
			if cmd == PadMenu.Command.ACCEPT: skip_fall()
			return
		if cmd == PadMenu.Command.LEFT: _navigate(-1)
		elif cmd == PadMenu.Command.RIGHT: _navigate(1)
		elif cmd == PadMenu.Command.ACCEPT: _navigate(2)
		return
	GamepadControls.note_device(event)
	if _closing and event is InputEventMouseButton and event.pressed \
			and (event.button_index == MOUSE_BUTTON_LEFT or event.button_index == MOUSE_BUTTON_RIGHT):
		skip_fall()                              # a click during the fall finishes it…
		get_viewport().set_input_as_handled()    # …and is spent: it never picks the next offer
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var k := (event as InputEventKey).physical_keycode
		if _closing:
			if k != KEY_R and k != KEY_F10 and k != KEY_F1:
				skip_fall()
				get_viewport().set_input_as_handled()
			return
		if k == KEY_1 or k == KEY_KP_1:
			choose(0)
		elif k == KEY_2 or k == KEY_KP_2:
			choose(1)
		elif k == KEY_3 or k == KEY_KP_3:
			choose(2)
		else:
			_navigate(RitualCard.nav_of(k))
		if k != KEY_R and k != KEY_F10 and k != KEY_F1:
			get_viewport().set_input_as_handled()

## As on the level-up: arrows move, ENTER takes the highlighted tablet — a fresh press, not
## in the first CONFIRM_GRACE_S.
func _navigate(action: int) -> void:
	var n := offers.size()
	if n == 0 or action == 0:
		return
	if action == 2:
		if _selected < 0:
			_set_selected(int(n / 2.0))
		elif (Time.get_ticks_usec() - _opened_usec) / 1e6 >= CONFIRM_GRACE_S:
			choose(_selected)
		return
	if _selected < 0:
		_set_selected(0 if action > 0 else n - 1)
	else:
		_set_selected(wrapi(_selected + action, 0, n))

func _set_selected(i: int) -> void:
	_selected = i
	for b in _tablets:
		var card: RitualCard = b
		card.set_highlighted(card.index == i and card.visible and not _closing)

## The highlighted tablet's index, -1 for none. For tests.
func selected() -> int:
	return _selected

## The chosen tablet's fall ends now: the choice is already made, only the picture is cut.
func skip_fall() -> void:
	if not _closing:
		return
	if _tween != null:
		_tween.kill()
	_finish()

func _process(delta: float) -> void:
	if not _open:
		return
	# Real time while paused: the tablets sway like candle flames, the pit breathes.
	_t += delta / maxf(Engine.time_scale, 0.001)
	if not _closing:
		for i in _tablets.size():
			var card: RitualCard = _tablets[i]
			card.tilt_deg = 0.0 if Accessibility.large_text else _base_tilt(i) + sin(_t * 1.6 + i * 1.3) * 0.6
	_glow.queue_redraw()

# --- showing ---------------------------------------------------------------------------------

func _show() -> void:
	_open = true
	_closing = false
	Pause.request(&"ritual_blessing")
	get_tree().call_group("hud", "set_hints_hidden", true)
	_flavor_line.text = SUBTITLES[_shown % SUBTITLES.size()]
	_shown += 1
	_opened_usec = Time.get_ticks_usec()
	_root.visible = true
	_selected = -1
	for i in _tablets.size():
		var b := _tablets[i]
		b.visible = i < offers.size()
		b.disabled = false
		if b.visible:
			_fill(b, offers[i], i)
	_layout()
	if _tween != null:
		_tween.kill()
	_tween = create_tween().set_parallel(true).set_ignore_time_scale(true)
	for l in [_title, _subtitle, _flavor_line, _hint]:
		(l as Control).modulate.a = 0.0
	_tween.tween_property(_title, "modulate:a", 1.0, 0.3)
	_tween.tween_property(_subtitle, "modulate:a", 1.0, 0.3).set_delay(0.12)
	_tween.tween_property(_flavor_line, "modulate:a", 1.0, 0.4).set_delay(0.3)
	_tween.tween_property(_hint, "modulate:a", 1.0, 0.4).set_delay(0.45)
	for i in _tablets.size():
		var card: RitualCard = _tablets[i]
		if not card.visible:
			continue
		card.reset_motion()
		card.appear = 0.0
		card.drop = 520.0
		card.rotation = 0.0
		_tween.tween_property(card, "drop", 0.0, RISE_S).set_delay(0.05 + i * 0.07) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_tween.tween_property(card, "appear", 1.0, RISE_S * 0.6).set_delay(0.05 + i * 0.07)

	if GamepadControls.pad_active and not offers.is_empty(): _set_selected(offers.size() / 2)

## The chosen tablet drops into the pit at the bottom; the others go dark.
func _fall(index: int) -> void:
	if _tween != null:
		_tween.kill()
	_tween = create_tween().set_parallel(true).set_ignore_time_scale(true)
	var vp := _root.get_viewport_rect().size
	for i in _tablets.size():
		var card: RitualCard = _tablets[i]
		card.disabled = true
		if not card.visible:
			continue
		if i == index and Accessibility.reduced:
			# Same confirmation duration and pause owner, without flying or spinning.
			card.set_highlighted(true)
			_tween.tween_property(card, "fade", 0.0, FALL_S).set_delay(0.12)
		elif i == index:
			# It flares where it stands, then drops into the pit.
			card.set_highlighted(true)
			_tween.tween_property(card, "flare", 1.0, 0.12)
			_tween.tween_property(card, "drop", 18.0, 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			_tween.tween_callback(func() -> void: card.follow_home = false).set_delay(0.12)
			var mouth := Vector2(vp.x * 0.5 - card.size.x * 0.5, vp.y + 40.0)
			_tween.tween_property(card, "position", mouth, FALL_S).set_delay(0.12) \
				.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			_tween.tween_property(card, "rotation", deg_to_rad(18.0), FALL_S).set_delay(0.12)
		else:
			card.set_highlighted(false)
			_tween.tween_property(card, "fade", 0.0, 0.2)
	for l in [_title, _subtitle, _flavor_line, _hint]:
		_tween.tween_property(l, "modulate:a", 0.0, FALL_S)
	_tween.chain().tween_callback(_finish)

func _base_tilt(i: int) -> float:
	var n := mini(offers.size(), 3) if not offers.is_empty() else 3
	return (float(i) - float(n - 1) * 0.5) * 5.0

## Places the tablets in their fan, sized for the window: larger when the window is small on
## screen (the canvas is stretched from 1600 x 900, so an 800 x 600 window draws it at half
## size), and closer together when it is short of room.
func _layout() -> void:
	var vp := _root.get_viewport_rect().size
	var on_screen: float = _root.get_viewport().get_final_transform().get_scale().x
	var wanted := clampf(0.9 / maxf(on_screen, 0.01), 1.0, 1.5)
	var n := offers.size()
	var head_h := 170.0
	var foot_h := 60.0
	var card_size := RitualCard.base_size(RitualCard.Kind.BLESSING)
	var spacing := card_size.x + 16.0 if Accessibility.large_text else SPACING
	var fit_w := (vp.x - 80.0) / (card_size.x + spacing * maxf(0.0, n - 1.0))
	var fit_h := (vp.y - 30.0) / (TABLET_SIZE.y + head_h + foot_h)
	var fit := clampf(minf(wanted, minf(fit_w, fit_h)), 0.6, 1.5)
	var block_h := (head_h + TABLET_SIZE.y + foot_h) * fit
	var top := maxf(16.0, (vp.y - block_h) * 0.5)
	var row_y := top + head_h * fit
	for i in _tablets.size():
		var card: RitualCard = _tablets[i]
		card.set_layout_scale(fit)
		var x := vp.x * 0.5 + (float(i) - float(n - 1) * 0.5) * spacing * fit - card.size.x * 0.5
		var lift := 26.0 if (n == 3 and i == 1) or n == 1 else 0.0
		card.home = Vector2(x, row_y + (26.0 - lift) * fit)
		card.set_meta("home", card.home)
		card.set_meta("fit", fit)
		card.tilt_deg = 0.0 if Accessibility.large_text else _base_tilt(i)
	_title.add_theme_font_size_override("font_size", int(54 * fit))
	_subtitle.add_theme_font_size_override("font_size", Accessibility.type_px(22 * fit))
	_flavor_line.add_theme_font_size_override("font_size", Accessibility.type_px(16 * fit))
	_hint.add_theme_font_size_override("font_size", Accessibility.type_px(15 * fit))
	for l in [_title, _subtitle, _flavor_line, _hint]:
		(l as Control).size = Vector2(vp.x, 0)
	_title.position = Vector2(0, top)
	_subtitle.position = Vector2(0, top + 70.0 * fit)
	_flavor_line.position = Vector2(0, top + 104.0 * fit)
	_hint.position = Vector2(0, row_y + (26.0 + TABLET_SIZE.y + 22.0) * fit)
	_circle_y = row_y + (26.0 + TABLET_SIZE.y * 0.5) * fit

# --- look --------------------------------------------------------------------------------------------

func _build() -> void:
	_root = Control.new()
	_root.name = "RitualBlessing"
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)
	var dusk := ColorRect.new()
	dusk.set_anchors_preset(Control.PRESET_FULL_RECT)
	dusk.color = Color(0.06, 0.02, 0.08, 0.66)          # the world stays visible under it
	dusk.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(dusk)
	_glow = Control.new()
	_glow.set_anchors_preset(Control.PRESET_FULL_RECT)
	_glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_glow.draw.connect(_draw_glow)
	_root.add_child(_glow)
	_title = _line("Title", RitualCard.GOLD_BRIGHT, RitualCard.serif())
	_title.text = TITLE
	_title.add_theme_color_override("font_outline_color", Color(0.12, 0.03, 0.06, 0.95))
	_title.add_theme_constant_override("outline_size", 12)
	_subtitle = _line("Subtitle", RitualCard.INK, RitualCard.serif(true))
	_subtitle.text = "Choose a blessing from beyond."
	_flavor_line = _line("Flavor", Color(RitualCard.INK_SOFT, 0.8), RitualCard.serif(true))
	_hint = _line("Hint", Color(RitualCard.INK_SOFT, 0.75), null)
	_refresh_pad_hint()
	GamepadControls.device_changed.connect(_refresh_pad_hint)
	for i in 3:
		var card := RitualCard.new(RitualCard.Kind.BLESSING, i)
		card.name = "Tablet%d" % (i + 1)
		card.pressed.connect(func() -> void: choose(i))
		card.hovered.connect(func(idx: int) -> void:
			if not _closing and not GamepadControls.pad_active:
				_set_selected(idx))
		card.unhovered.connect(func(idx: int) -> void:
			if _selected == idx and not _closing and not GamepadControls.pad_active:
				_set_selected(-1))
		_root.add_child(card)
		_tablets.append(card)
	get_viewport().size_changed.connect(func() -> void:
		if _open and not _closing:
			_layout())

func _line(n: String, colour: Color, font: Font) -> Label:
	var l := Label.new()
	l.name = n
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_color_override("font_color", colour)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	l.add_theme_constant_override("outline_size", 6)
	if font != null:
		l.add_theme_font_override("font", font)
	_root.add_child(l)
	return l

func _draw_glow() -> void:
	# The pit's mouth at the bottom: a breathing amber glow the tablets rise out of.
	var vp := _glow.size
	var breath := 0.85 + 0.15 * sin(_t * 2.2)
	# Deeper dusk behind the title, so the HUD's toasts (an offering's effect, just before
	# the blessing) do not show through the words.
	_glow.draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(vp.x, 0), Vector2(vp.x, vp.y * 0.3), Vector2(0, vp.y * 0.3)]),
		PackedColorArray([Color(0.03, 0.01, 0.04, 0.72), Color(0.03, 0.01, 0.04, 0.72), Color(0.03, 0.01, 0.04, 0.0), Color(0.03, 0.01, 0.04, 0.0)]))
	for i in 6:
		var rr := (vp.x * 0.42) * (1.0 - i * 0.14)
		_glow.draw_circle(Vector2(vp.x * 0.5, vp.y + rr * 0.55), rr, Color(1.0, 0.45, 0.15, 0.05 * breath))
	_glow.draw_circle(Vector2(vp.x * 0.5, vp.y + 30), vp.x * 0.09, Color(0.02, 0.0, 0.03, 0.9))
	# A ritual circle turning slowly behind the tablets.
	var c := Vector2(vp.x * 0.5, _circle_y if _circle_y > 0.0 else vp.y * 0.58)
	var r := minf(vp.x, vp.y) * 0.44
	var gold := Color(RitualCard.GOLD, 0.13 * breath)
	_glow.draw_arc(c, r, 0.0, TAU, 96, gold, 2.0, true)
	_glow.draw_arc(c, r * 0.9, 0.0, TAU, 96, Color(gold, gold.a * 0.6), 1.0, true)
	var spin := 0.0 if Accessibility.reduced else _t * 0.06
	var star := PackedVector2Array()
	for i in 8:
		var a := spin + TAU * float(i * 3 % 7) / 7.0 - PI * 0.5
		star.append(c + Vector2(cos(a), sin(a)) * r * 0.9)
	_glow.draw_polyline(star, Color(gold, gold.a * 0.8), 1.5, true)
	for i in 14:
		var a := -spin + TAU * i / 14.0
		var p := c + Vector2(cos(a), sin(a)) * r * 1.06
		_glow.draw_circle(p, 3.0, gold)

func _fill(b: Button, d: BlessingDefinition, _index: int) -> void:
	var card: RitualCard = b
	var owned: int = RunState.blessings.level_of(d.id)
	var line: String
	if owned == 0:
		line = "NEW" if d.max_level == 1 else tr("NEW  ·  I of %s") % _roman(d.max_level)
	else:
		line = "%s  →  %s" % [_roman(owned), _roman(owned + 1)]
	card.set_blessing(d, owned, line)

static func _roman(n: int) -> String:
	return ["", "I", "II", "III", "IV"][clampi(n, 0, 4)]
