class_name LevelUpScreen
extends CanvasLayer
const PadMenu := preload("res://scripts/ui/pad_menu.gd")
## The choice at a level-up: the game pauses (Pause, reason "level_up"), three cards come
## up, the player takes one (click, 1 / 2 / 3, or the arrows / A / D and ENTER), it is
## applied, and the game goes on at once while the chosen card's afterglow fades (Stage
## D11-UI). ESC does nothing here: a choice cannot be skipped for free.
##
## When. A choice opens only in the hunt or the boss fight (the fight's first
## BOSS_OPEN_DELAY_S excepted, so the landing is seen), with the player alive and nothing
## else holding the game paused. Level-ups reached at any other moment — the frame the
## ritual completes, the summon — wait in RunState.experience's queue and open as soon as
## those rules allow. Several queued open one after another without unpausing. A run that
## ends (DEFEAT, VICTORY) drops whatever is still queued, and R starts a new run with an
## empty one; the pause never outlives its screen.

signal chosen(id: StringName)

const BOSS_OPEN_DELAY_S := 1.2
const RARITY_COLOURS := {
	UpgradeDefinition.Rarity.COMMON: Color(0.72, 0.68, 0.86),
	UpgradeDefinition.Rarity.UNCOMMON: Color(0.42, 0.9, 0.66),
	UpgradeDefinition.Rarity.RARE: Color(0.72, 0.45, 1.0),
	UpgradeDefinition.Rarity.EPIC: Color(1.0, 0.68, 0.28),
}
const RARITY_NAMES := ["COMMON", "UNCOMMON", "RARE", "EPIC"]
const CONFIRM_GRACE_S := 0.25

var offers: Array = []
## Who decides when it opens (Stage D1): with a ModalDirector bound, this screen never opens
## itself — the director asks wants_open() and calls open(), so it and the Ritual Blessing
## screen take turns under one rule. Without one it keeps its own C1 rule.
var director: Node = null
var _open: bool = false
var _state: String = ""
var _state_time: float = 0.0
var _root: Control
var _shade: Control
var _heading: Label
var _sub: Label
var _level_badge: Label
var _hint: Label
var _cards: Array[Button] = []
var _ghosts: Array[Button] = []
var _afterglow_layer: CanvasLayer
var _afterglow_on: bool = false
var _tween: Tween
var _ag_tween: Tween
var _shade_alpha: float = 1.0
var _selected: int = -1
var _opened_usec: int = 0
var _k: float = 1.0
var _t: float = 0.0
var _offered_level := 0
var _reroll_footer: Control
var _reroll_status: Label
var _reroll_button: Button
var _reroll_confirm: Control
var _reroll_prompt: Label
var _reroll_yes: Button
var _reroll_no: Button
var _confirming_reroll := false

func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	Events.level_state_changed.connect(_on_level_state)
	RunState.run_started.connect(_on_run_started)
	_build()
	_root.visible = false

func is_open() -> bool:
	return _open

func _on_run_started() -> void:
	if _open:
		_close()
	_hide_afterglow()

func _on_level_state(s: String) -> void:
	_state = s
	_state_time = 0.0
	if s in ["DEFEAT", "VICTORY"]:
		RunState.experience.drop_pending()
		if _open:
			_close()
		_hide_afterglow()

## Decided on a physics tick (Stage D0): the XP that queues a level-up lands on one, and the
## pause it opens then stops the very next tick — whatever the frame rate. This node runs
## while paused (PROCESS_MODE_ALWAYS), so it keeps its own guard below.
func _physics_process(delta: float) -> void:
	if get_tree().paused and not _open:
		return                                    # someone else's pause: wait it out
	_state_time += delta
	if director != null:
		return                                    # the director opens it
	if wants_open():
		_next()

## Whether a choice is queued and may open now (the rules above).
func wants_open() -> bool:
	return not _open and RunState.experience.pending > 0 and _may_open()

## Opens the next queued choice (the director's call); false if none could be shown.
func open() -> bool:
	_next()
	return _open

func _may_open() -> bool:
	var player := get_tree().get_first_node_in_group("player")
	if player == null or not player.health.is_alive():
		return false
	if _state == "HUNT":
		return true
	return _state == "BOSS_FIGHT" and _state_time >= BOSS_OPEN_DELAY_S

## The next queued choice; closes when there is none (or nothing left to offer).
func _next() -> void:
	while RunState.experience.take_pending():
		offers = RunState.upgrades.offers(3)
		if offers.is_empty():
			continue                               # every upgrade is maxed: nothing to choose
		_show(RunState.experience.level - RunState.experience.pending)
		return
	_close()

func _show(level: int) -> void:
	var first := not _open
	if first:
		_open = true
		Pause.request(&"level_up")
		# Stage D14-A1: the fight's control hints stay out from behind the cards, as on the
		# Ritual Blessing; they come back when the choice goes.
		get_tree().call_group("hud", "set_hints_hidden", true)
	_opened_usec = Time.get_ticks_usec()
	_reveal(first)
	_root.visible = true
	_offered_level = level
	_reset_reroll_confirmation()
	_level_badge.text = tr("LEVEL %d") % level
	_set_selected(-1)
	for i in _cards.size():
		var card: RitualCard = _cards[i]
		card.visible = i < offers.size()
		if card.visible:
			_fill(card, offers[i], i)
	if GamepadControls.pad_active and not offers.is_empty(): _set_selected(offers.size() / 2)
	_refresh_reroll_footer()
	_layout()

func _close() -> void:
	var was_open := _open
	_open = false
	offers = []
	_reset_reroll_confirmation()
	_release_footer_focus()
	_root.visible = false
	# Before the handoff: a Ritual Blessing opening next hides them again itself.
	if was_open:
		get_tree().call_group("hud", "set_hints_hidden", false)
	# The next window, if one is waiting, opens before this one lets go of the pause: no
	# tick of play between two choices.
	if was_open and director != null:
		director.handoff(self)
	Pause.release(&"level_up")

## Takes card `index` (0-based). Ignored if there is no such card or the screen is shut.
func choose(index: int) -> void:
	if not _open or _confirming_reroll or index < 0 or index >= offers.size():
		return
	var d: UpgradeDefinition = offers[index]
	_afterglow(index)
	offers = []
	RunState.upgrades.take(d)
	chosen.emit(d.id)
	_next()

func _refresh_pad_hint() -> void:
	if _confirming_reroll:
		_hint.text = "← → · Select    A · Confirm    B · Back" if GamepadControls.pad_active else "← → · Select    ENTER · Confirm    ESC · Back"
	elif is_instance_valid(_reroll_button) and _reroll_button.visible and _reroll_footer.visible:
		_hint.text = "D-pad / LS · Choose    A · Take    ↓ · Reroll" if GamepadControls.pad_active else "1 · 2 · 3    ← → · Choose    ENTER · Take    ↓ · Reroll"
	else:
		_hint.text = "D-pad / LS · Choose a card    A · Take" if GamepadControls.pad_active else "1 · 2 · 3      ←  →  then  ENTER      or click a card"

func _input(event: InputEvent) -> void:
	if not _open:
		return
	if PadMenu.is_pad(event):
		# Confirmation and footer use native focus and device-bound press/release
		# capture, just like Settings. A held A cannot confirm a different button.
		if _confirming_reroll:
			PadMenu.route(event, _reroll_confirm, _cancel_reroll)
			return
		var cmd := PadMenu.command(event)
		if _reroll_button.has_focus():
			if cmd in [PadMenu.Command.UP, PadMenu.Command.LEFT, PadMenu.Command.RIGHT, PadMenu.Command.BACK]:
				get_viewport().set_input_as_handled()
				_focus_cards()
			elif event is InputEventJoypadButton and event.button_index == JOY_BUTTON_A:
				PadMenu.route(event, _reroll_footer, _focus_cards)
			else:
				get_viewport().set_input_as_handled()
			return
		get_viewport().set_input_as_handled() # spend the press before a synchronous handoff
		if cmd == PadMenu.Command.DOWN: _focus_reroll()
		elif cmd == PadMenu.Command.LEFT: _navigate(-1)
		elif cmd == PadMenu.Command.RIGHT: _navigate(1)
		elif cmd == PadMenu.Command.ACCEPT: _navigate(2)
		return
	GamepadControls.note_device(event)
	if event is InputEventKey and event.pressed and not event.echo:
		var k := (event as InputEventKey).physical_keycode
		if k in [KEY_R, KEY_F10, KEY_F1]: return # retain existing restart/debug gestures
		get_viewport().set_input_as_handled()
		if _confirming_reroll:
			_clear_pad_capture(_reroll_confirm)
			if k == KEY_ESCAPE: _cancel_reroll()
			elif k in [KEY_LEFT, KEY_RIGHT, KEY_A, KEY_D, KEY_TAB, KEY_KP_4, KEY_KP_6]:
				if _reroll_no.has_focus(): _reroll_yes.grab_focus()
				else: _reroll_no.grab_focus()
			elif k in [KEY_ENTER, KEY_KP_ENTER]:
				if _reroll_yes.has_focus(): _commit_reroll()
				else: _cancel_reroll()
			return
		if _reroll_button.has_focus():
			if k in [KEY_UP, KEY_LEFT, KEY_RIGHT, KEY_A, KEY_D, KEY_ESCAPE, KEY_KP_8]: _focus_cards()
			elif k in [KEY_ENTER, KEY_KP_ENTER]: _ask_reroll()
			elif k in [KEY_1, KEY_KP_1]: choose(0)
			elif k in [KEY_2, KEY_KP_2]: choose(1)
			elif k in [KEY_3, KEY_KP_3]: choose(2)
			return
		if k == KEY_DOWN:
			_focus_reroll()
		elif k == KEY_1 or k == KEY_KP_1:
			choose(0)
		elif k == KEY_2 or k == KEY_KP_2:
			choose(1)
		elif k == KEY_3 or k == KEY_KP_3:
			choose(2)
		else:
			_navigate(RitualCard.nav_of(k))
	elif event is InputEventKey and (_confirming_reroll or _reroll_button.has_focus()):
		# In the footer, do not let an echo/release become native UI acceptance.
		get_viewport().set_input_as_handled()

## Arrows (or A / D) move the highlight; ENTER takes the highlighted card — not SPACE, the
## attack, which is tapped all through a fight. ENTER takes nothing in the first
## CONFIRM_GRACE_S of the screen, and a held ENTER only repeats (echo), which is ignored.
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
	if _confirming_reroll: return
	if i >= 0: _release_footer_focus()
	_selected = i
	for c in _cards:
		var card: RitualCard = c
		card.set_highlighted(card.index == i and card.visible)

# --- one run-local refusal --------------------------------------------------------------------
func _clear_pad_capture(page: Control) -> void:
	if is_instance_valid(page) and page.has_meta(&"pad_accept_owner"):
		page.remove_meta(&"pad_accept_owner")

func _release_footer_focus() -> void:
	for b in [_reroll_button, _reroll_yes, _reroll_no]:
		if is_instance_valid(b) and b.has_focus(): b.release_focus()
	_clear_pad_capture(_reroll_footer)
	_clear_pad_capture(_reroll_confirm)

func _focus_reroll() -> void:
	if not _open or _confirming_reroll or not _reroll_button.is_visible_in_tree() or _reroll_button.disabled:
		return
	_set_selected(-1)
	_reroll_button.grab_focus()

func _focus_cards() -> void:
	_release_footer_focus()
	if not offers.is_empty(): _set_selected(int(offers.size() / 2.0))

func _reset_reroll_confirmation() -> void:
	_confirming_reroll = false
	_release_footer_focus()
	if is_instance_valid(_reroll_confirm): _reroll_confirm.hide()
	for card: RitualCard in _cards:
		card.disabled = false
		card.fade = 1.0

func _refresh_reroll_footer() -> void:
	var status := RunState.upgrades.reroll_status(offers)
	_reroll_footer.visible = status != &"hidden"
	_reroll_button.visible = status == &"ready" and not _confirming_reroll
	_reroll_button.disabled = status != &"ready"
	_reroll_status.visible = status != &"ready" and not _confirming_reroll
	match status:
		&"locked": _reroll_status.text = tr("Throw a cat into the pit to unlock one reroll this run.")
		&"used": _reroll_status.text = tr("Reroll used this run.")
		&"unavailable": _reroll_status.text = tr("No different cards available. Reroll kept.")
		_: _reroll_status.text = ""
	_refresh_pad_hint()

func _ask_reroll() -> void:
	if not _open or _confirming_reroll or RunState.upgrades.reroll_status(offers) != &"ready": return
	_set_selected(-1)
	_release_footer_focus()
	_confirming_reroll = true
	for card: RitualCard in _cards:
		card.disabled = true
		card.fade = 0.62
	_refresh_reroll_footer()
	_reroll_confirm.show()
	_reroll_no.grab_focus() # safe default for keyboard/pad, no inherited press

func _cancel_reroll() -> void:
	if not _confirming_reroll: return
	_reset_reroll_confirmation()
	_refresh_reroll_footer()
	_focus_reroll()

func _commit_reroll() -> void:
	if not _open or not _confirming_reroll: return
	# Refuse repeated signals/gesture releases before drawing, even if a
	# callback reaches this method twice in the same frame.
	_reset_reroll_confirmation()
	var replacement: Array = RunState.upgrades.reroll(offers)
	if replacement.is_empty():
		_refresh_reroll_footer()
		_focus_cards()
		return
	offers = replacement
	_show(_offered_level) # same level, no XP change, still holds level_up pause

## The selected card's index, -1 for none. For tests.
func selected() -> int:
	return _selected

# --- look ---------------------------------------------------------------------------------------
## Stage D11-UI: three pages of the cult's grimoire on a darkened clearing, under a slowly
## turning ritual circle. The cards come up one after another; under the hand (or the
## arrows) a card lifts and its gold brightens; the chosen one flares as the game resumes,
## while the others fade — an afterglow that never holds the game back.

func _build() -> void:
	# Its own layer, under the pause panel (15) and the choice screens (20, 21): an ESC right
	# after a choice, or the next choice, covers it.
	_afterglow_layer = CanvasLayer.new()
	_afterglow_layer.name = "Afterglow"
	_afterglow_layer.layer = 12
	add_child(_afterglow_layer)
	for i in 3:
		var g := RitualCard.new(RitualCard.Kind.UPGRADE, i)
		g.mouse_filter = Control.MOUSE_FILTER_IGNORE
		g.disabled = true
		g.visible = false
		_afterglow_layer.add_child(g)
		_ghosts.append(g)
	_root = Control.new()
	_root.name = "LevelUp"
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)
	_shade = Control.new()
	_shade.name = "Shade"
	_shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shade.draw.connect(_draw_shade)
	_root.add_child(_shade)
	_level_badge = _head_label("Level", 17, RitualCard.EMBER, false)
	_heading = _head_label("Title", 50, RitualCard.GOLD_BRIGHT, true)
	_heading.text = "CHOOSE YOUR POWER"
	_heading.add_theme_color_override("font_outline_color", Color(0.08, 0.03, 0.02, 0.95))
	_heading.add_theme_constant_override("outline_size", 10)
	_sub = _head_label("Subtitle", 21, RitualCard.INK_SOFT, false)
	_sub.text = "The ritual grows stronger."
	_sub.add_theme_font_override("font", RitualCard.serif(true))
	_hint = _head_label("Hint", 15, Color(RitualCard.INK_SOFT, 0.8), false)
	_refresh_pad_hint()
	GamepadControls.device_changed.connect(_refresh_pad_hint)
	for i in 3:
		var card := RitualCard.new(RitualCard.Kind.UPGRADE, i)
		card.name = "Card%d" % (i + 1)
		card.pressed.connect(func() -> void: choose(i))
		card.hovered.connect(func(idx: int) -> void:
			if not _confirming_reroll and not GamepadControls.pad_active: _set_selected(idx))
		card.unhovered.connect(func(idx: int) -> void:
			if not _confirming_reroll and _selected == idx and not GamepadControls.pad_active:
				_set_selected(-1))
		_root.add_child(card)
		_cards.append(card)
	_build_reroll_footer()
	Language.changed.connect(func() -> void:
		if _open:
			_refresh_reroll_footer()
			_layout())
	Accessibility.text_size_changed.connect(func() -> void:
		if _open: _layout())
	get_viewport().size_changed.connect(func() -> void:
		if _open:
			_layout())

func _footer_button(caption: String) -> Button:
	var b := Button.new()
	b.text = caption
	b.focus_mode = Control.FOCUS_ALL
	for st in ["normal", "hover", "pressed", "focus"]:
		var box := StyleBoxFlat.new()
		box.bg_color = Color("302233") if st == "normal" else Color("563a45")
		box.border_color = Color(RitualCard.GOLD_BRIGHT, 0.65 if st == "normal" else 1.0)
		box.set_border_width_all(2 if st == "normal" else 3)
		box.set_corner_radius_all(7)
		b.add_theme_stylebox_override(st, box)
	b.add_theme_color_override("font_color", RitualCard.INK)
	b.add_theme_color_override("font_focus_color", RitualCard.GOLD_BRIGHT)
	return b

func _build_reroll_footer() -> void:
	_reroll_footer = Control.new()
	_reroll_footer.name = "RerollFooter"
	_reroll_footer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_reroll_footer)
	_reroll_status = Label.new()
	_reroll_status.name = "RerollStatus"
	_reroll_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_reroll_status.add_theme_color_override("font_color", RitualCard.INK_SOFT)
	_reroll_status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reroll_footer.add_child(_reroll_status)
	_reroll_button = _footer_button("Reroll cards · 1 left")
	_reroll_button.name = "RerollCards"
	_reroll_button.pressed.connect(_ask_reroll)
	_reroll_button.focus_exited.connect(func() -> void: _clear_pad_capture(_reroll_footer))
	_reroll_footer.add_child(_reroll_button)
	_reroll_confirm = Control.new()
	_reroll_confirm.name = "ConfirmReroll"
	_reroll_confirm.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reroll_footer.add_child(_reroll_confirm)
	_reroll_prompt = Label.new()
	_reroll_prompt.text = "Replace these cards? One reroll per run."
	_reroll_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_reroll_prompt.add_theme_color_override("font_color", RitualCard.GOLD_BRIGHT)
	_reroll_prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reroll_confirm.add_child(_reroll_prompt)
	_reroll_no = _footer_button("Cancel")
	_reroll_no.name = "CancelReroll"
	_reroll_no.pressed.connect(_cancel_reroll)
	_reroll_no.focus_exited.connect(func() -> void: _clear_pad_capture(_reroll_confirm))
	_reroll_confirm.add_child(_reroll_no)
	_reroll_yes = _footer_button("Replace cards")
	_reroll_yes.name = "ReplaceCards"
	_reroll_yes.pressed.connect(_commit_reroll)
	_reroll_yes.focus_exited.connect(func() -> void: _clear_pad_capture(_reroll_confirm))
	_reroll_confirm.add_child(_reroll_yes)
	_reroll_confirm.hide()
	_reroll_footer.hide()

func _layout_reroll_footer(vp: Vector2, y: float, kk: float) -> void:
	if not _reroll_footer.visible: return
	_reroll_footer.position = Vector2(0, y)
	_reroll_footer.size = Vector2(vp.x, 78 * kk)
	_reroll_confirm.size = _reroll_footer.size
	var font_px := Accessibility.type_px(20.0 * kk)
	for l in [_reroll_status, _reroll_prompt]:
		l.add_theme_font_size_override("font_size", font_px)
		l.position = Vector2.ZERO
		l.size = Vector2(vp.x, 0)
	for b in [_reroll_button, _reroll_yes, _reroll_no]:
		b.add_theme_font_size_override("font_size", font_px)
	var h := 34.0 * kk
	var width := 258.0 * kk
	_reroll_button.position = Vector2((vp.x - width) * 0.5, 0)
	_reroll_button.size = Vector2(width, h)
	var confirm_width := 202.0 * kk
	var gap := 18.0 * kk
	# Confirm controls are a different row than the invoking button, so a
	# rapid second click on that button can't accidentally confirm anything.
	_reroll_no.position = Vector2(vp.x * 0.5 - gap * 0.5 - confirm_width, 40.0 * kk)
	_reroll_yes.position = Vector2(vp.x * 0.5 + gap * 0.5, 40.0 * kk)
	for b in [_reroll_yes, _reroll_no]: b.size = Vector2(confirm_width, h)

func _head_label(n: String, font_size: int, colour: Color, title: bool) -> Label:
	var l := Label.new()
	l.name = n
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_color_override("font_color", colour)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.75))
	l.add_theme_constant_override("outline_size", 5)
	if title:
		l.add_theme_font_override("font", RitualCard.serif())
	l.set_meta("base_size", font_size)
	_root.add_child(l)
	return l

func _process(delta: float) -> void:
	if _open or _afterglow_on:
		_t += delta / maxf(Engine.time_scale, 0.001)
		if _open:
			_shade.queue_redraw()

## A dark veil over the clearing, deeper at the edges, with a faint ritual circle turning
## behind the cards.
func _draw_shade() -> void:
	var vp := _shade.size
	var a := _shade_alpha
	_shade.draw_rect(Rect2(Vector2.ZERO, vp), Color(0.03, 0.015, 0.03, 0.72 * a))
	var c := Vector2(vp.x * 0.5, vp.y * 0.56)
	var r := minf(vp.x, vp.y) * 0.42
	var gold := Color(RitualCard.GOLD, 0.10 * a)
	_shade.draw_circle(c, r * 1.25, Color(0.0, 0.0, 0.0, 0.18 * a))
	_shade.draw_arc(c, r, 0.0, TAU, 96, gold, 2.0, true)
	_shade.draw_arc(c, r * 0.93, 0.0, TAU, 96, Color(gold, gold.a * 0.7), 1.0, true)
	var spin := 0.0 if Accessibility.reduced else _t * 0.05
	var pts := PackedVector2Array()
	for i in 6:
		var ang := spin + TAU * float(i * 2 % 5) / 5.0 - PI * 0.5
		pts.append(c + Vector2(cos(ang), sin(ang)) * r * 0.93)
	_shade.draw_polyline(pts, Color(gold, gold.a * 0.8), 1.5, true)
	for i in 24:
		var ang := -spin * 1.5 + TAU * i / 24.0
		var d := Vector2(cos(ang), sin(ang))
		_shade.draw_line(c + d * r * 1.0, c + d * r * (1.05 if i % 2 == 0 else 1.025), gold, 1.5, true)

## Sizes and places everything for this window. The canvas is stretched from 1600 x 900, so
## a small window shows it small: the cards then take more of the room (up to x1.5) so their
## text stays readable on the actual screen, and they close up when room is short.
func _layout() -> void:
	var vp := _root.get_viewport_rect().size
	var on_screen: float = _root.get_viewport().get_final_transform().get_scale().x
	var readable := clampf(0.9 / maxf(on_screen, 0.01), 1.0, 1.5)
	var n := maxi(1, offers.size())
	var gap_base := 16.0 if Accessibility.large_text else 36.0
	var base := RitualCard.base_size(RitualCard.Kind.UPGRADE)
	# Taller future card copy (rank details / build guidance) can use spare
	# decorative header and footer space without overlapping actual controls.
	var compact := base.y > 400 and _reroll_footer.visible
	var head_h := 132.0 if compact else 150.0
	var foot_h := (124.0 if compact else 134.0) if _reroll_footer.visible else 60.0
	var fit_w := (vp.x - 80.0) / (base.x * n + gap_base * (n - 1))
	var fit_h := (vp.y - 40.0) / (base.y + head_h + foot_h)
	var kk := clampf(minf(readable, minf(fit_w, fit_h)), 0.6, 1.5)
	var size := base * kk
	var gap := gap_base * kk
	var block_h := (head_h + base.y + foot_h) * kk
	var top := maxf(20.0, (vp.y - block_h) * 0.5)
	var cards_y := top + head_h * kk
	var row_w := size.x * n + gap * (n - 1)
	for i in _cards.size():
		var card: RitualCard = _cards[i]
		card.set_layout_scale(kk)
		card.home = Vector2((vp.x - row_w) * 0.5 + i * (size.x + gap), cards_y)
	for l in [_level_badge, _heading, _sub, _hint]:
		var lab: Label = l
		lab.add_theme_font_size_override("font_size", Accessibility.type_px(float(lab.get_meta("base_size")) * kk) if lab in [_hint, _sub] else int(float(lab.get_meta("base_size")) * kk))
		lab.size = Vector2(vp.x, 0)
		lab.position.x = 0
	_level_badge.position.y = top
	_heading.position.y = top + 22.0 * kk
	_sub.position.y = top + 86.0 * kk
	_hint.position.y = cards_y + size.y + (18.0 if compact else 22.0) * kk
	_layout_reroll_footer(vp, cards_y + size.y + (44.0 if compact else 48.0) * kk, kk)
	_k = kk

## The cards rise one after another; on the first choice the veil and the title come first.
func _reveal(first: bool) -> void:
	if _tween != null:
		_tween.kill()
	_tween = create_tween().set_parallel(true).set_ignore_time_scale(true)
	if first:
		_shade_alpha = 0.0
		_tween.tween_property(self, "_shade_alpha", 1.0, 0.18)
		for l in [_level_badge, _heading, _sub, _hint]:
			(l as Control).modulate.a = 0.0
		_tween.tween_property(_level_badge, "modulate:a", 1.0, 0.2)
		_tween.tween_property(_heading, "modulate:a", 1.0, 0.24)
		_tween.tween_property(_sub, "modulate:a", 1.0, 0.24).set_delay(0.08)
		_tween.tween_property(_hint, "modulate:a", 1.0, 0.3).set_delay(0.3)
	for i in _cards.size():
		var card: RitualCard = _cards[i]
		card.reset_motion()
		card.appear = 0.0
		_tween.tween_property(card, "appear", 1.0, 0.28).set_delay(0.06 + i * 0.07) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

func _fill(card: RitualCard, d: UpgradeDefinition, _index: int) -> void:
	card.set_upgrade(d, RunState.upgrades.level_of(d.id), RARITY_COLOURS[d.rarity], RARITY_NAMES[d.rarity], RunState.upgrades.owned())

## The chosen card flares and the others fade, drawn over the resumed game for a moment.
func _afterglow(index: int) -> void:
	_hide_afterglow()
	if _ag_tween != null:
		_ag_tween.kill()
	_ag_tween = create_tween().set_parallel(true).set_ignore_time_scale(true)
	for i in _cards.size():
		var src: RitualCard = _cards[i]
		if not src.visible or i >= offers.size():
			continue
		var g: RitualCard = _ghosts[i]
		g.reset_motion()
		g.set_layout_scale(_k)
		_fill(g, offers[i], i)
		g.home = src.home
		g.appear = 1.0
		g.highlight = src.highlight
		g.visible = true
		_afterglow_on = true
		if i == index:
			_ag_tween.tween_property(g, "flare", 1.0, 0.1)
			_ag_tween.tween_property(g, "highlight", 1.0, 0.1)
			_ag_tween.tween_property(g, "fade", 0.0, 0.3).set_delay(0.16)
		else:
			_ag_tween.tween_property(g, "fade", 0.0, 0.14)
	_ag_tween.chain().tween_callback(_hide_afterglow)

func _hide_afterglow() -> void:
	if _ag_tween != null and _ag_tween.is_running():
		_ag_tween.kill()
	_afterglow_on = false
	for g in _ghosts:
		(g as Control).visible = false

## Whether the afterglow of the last choice is still on screen. For tests.
func afterglow_visible() -> bool:
	return _afterglow_on
