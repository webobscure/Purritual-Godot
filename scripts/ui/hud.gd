extends CanvasLayer
## The real HUD. Debug lives on F1 in a separate overlay.
##
## Everything here listens to Events; it holds no references to the player, the pit or the
## boss, so it cannot break when they are created or destroyed mid-run.

@onready var hp_label: Label = $TopLeft/HP
@onready var boss_panel: PanelContainer = $TopCentre/BossPanel
@onready var boss_name: Label = $TopCentre/BossPanel/Rows/Name
@onready var boss_bar: ProgressBar = $TopCentre/BossPanel/Rows/Bar
@onready var energy_label: Label = $BottomCentre/Rows/Energy
@onready var energy_bar: ProgressBar = $BottomCentre/Rows/Bar
@onready var carry_label: Label = $BottomCentre/Rows/Carry
@onready var hints: Label = $Hints
@onready var banner: Label = $Banner

var _hint_left: float = 7.0
## While a choice screen covers the world, the control hints stay out from behind it.
var _hints_suppressed: bool = false
var _toast: Label
var _toast_tween: Tween
## A rare cat's arrival gets its own line, high up: the centre banner would sit on the
## player and the beacon that points the way.
var _announce: Label
var _announce_tween: Tween
## RUN's clock, top right: how long the hunt has run (WaveDirector.run_time). It is the
## hunt's time, not the whole run's: the WaveDirector paces the waves by it and stops it when
## the ritual completes, so the clock holds through the boss fight and the victory. Labelled
## HUNT so it reads as that (Stage D7-A).
var _clock: Label
## Level and experience, under the HP (RUN only).
var _level_label: Label
var _xp_bar: ColorRect
var _xp_fill: ColorRect
const XP_BAR_WIDTH := 210.0
## Ritual Blessings (Stage D1), with the ritual at the bottom — apart from the level and XP
## up top, two progressions in two places: four rune sockets over the energy bar, the
## thresholds marked on the bar, and how far the next one is. RUN only (DR-3).
var _ritual_row: PanelContainer
var _runes: Array[BlessingRune] = []
var _ticks: Array[ColorRect] = []
## The next threshold, marked on the bar itself: a small diamond over its tick (hollow while
## the first blessing still waits for the third delivery). No line of text competes with the
## energy.
var _next_mark: Control
var _next_at: int = -1
var _next_waits: bool = false
const RUNE_SIZE := 40.0
var _harmony_hud: RitualHarmonyHud

func add_harmony(controller: RitualHarmonyController) -> void:
	_harmony_hud = RitualHarmonyHud.new()
	_harmony_hud.controller = controller
	var rows := $BottomCentre/Rows
	rows.add_child(_harmony_hud)
	rows.move_child(_harmony_hud, rows.get_child_count() - 2)

func _ready() -> void:
	add_to_group("hud")
	boss_panel.visible = false
	carry_label.visible = false
	banner.text = ""
	hints.text = ("WASD move    E grab / throw    SPACE attack    SHIFT dash" if RunState.is_slice()
		else "WASD move    E grab / throw    SHIFT dash    — you attack on your own")
	Events.player_hp_changed.connect(_on_player_hp)
	Events.ritual_energy_changed.connect(_on_energy)
	Events.player_carry_changed.connect(_on_carry)
	Events.boss_spawned.connect(func(_b: Node3D) -> void: boss_panel.visible = true)
	Events.boss_hp_changed.connect(_on_boss_hp)
	Events.boss_phase_changed.connect(func(_i: int, n: String) -> void: boss_name.text = n)
	Events.boss_defeated.connect(func() -> void: boss_panel.visible = false)
	Events.level_state_changed.connect(_on_level_state)
	Events.victory_beat.connect(_on_victory_beat)
	var compass := PitCompass.new()
	compass.name = "PitCompass"
	add_child(compass)
	move_child(compass, 0)    # under every label
	var beacon := CatBeacon.new()
	beacon.name = "CatBeacon"
	add_child(beacon)
	move_child(beacon, 1)
	_toast = Label.new()
	_toast.name = "Toast"
	_toast.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_toast.position = Vector2(-300, 96)
	_toast.size = Vector2(600, 30)
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.add_theme_color_override("font_color", Palette.UI_TEXT)
	_toast.add_theme_font_size_override("font_size", 20)
	_toast.modulate.a = 0.0
	add_child(_toast)
	_announce = Label.new()
	_announce.name = "Announce"
	_announce.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_announce.position = Vector2(-420, 128)
	_announce.size = Vector2(840, 56)
	_announce.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_announce.add_theme_color_override("font_color", Color(1.0, 0.84, 0.36))
	_announce.add_theme_font_size_override("font_size", 36)
	_announce.add_theme_constant_override("outline_size", 6)
	_announce.add_theme_color_override("font_outline_color", Color(0.1, 0.06, 0.02, 0.85))
	_announce.modulate.a = 0.0
	add_child(_announce)
	Events.cat_announced.connect(func(_cat: Node3D, text: String) -> void:
		show_announcement(text, 2.6)
		AudioManager.play("ritual_pulse"))
	_clock = Label.new()
	_clock.name = "RunClock"
	_clock.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_clock.position = Vector2(-148, 22)
	_clock.size = Vector2(124, 32)
	_clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_clock.add_theme_color_override("font_color", Palette.UI_TEXT)
	_clock.add_theme_font_size_override("font_size", 22)
	_clock.visible = not RunState.is_slice()
	add_child(_clock)
	_level_label = Label.new()
	_level_label.name = "Level"
	_level_label.position = Vector2(24, 54)
	_level_label.add_theme_color_override("font_color", Color(0.42, 1.0, 0.72))
	_level_label.add_theme_font_size_override("font_size", 18)
	_level_label.visible = not RunState.is_slice()
	add_child(_level_label)
	# A thin bar: a dark track and a mint fill (the orbs' colour), not a ProgressBar, which
	# sizes itself to its font.
	_xp_bar = ColorRect.new()
	_xp_bar.name = "XpBar"
	_xp_bar.position = Vector2(24, 82)
	_xp_bar.size = Vector2(XP_BAR_WIDTH, 7)
	_xp_bar.color = Color(0.1, 0.06, 0.16, 0.9)
	_xp_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_xp_bar.visible = not RunState.is_slice()
	add_child(_xp_bar)
	_xp_fill = ColorRect.new()
	_xp_fill.name = "Fill"
	_xp_fill.size = Vector2(0, 7)
	_xp_fill.color = Color(0.42, 1.0, 0.72)
	_xp_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_xp_bar.add_child(_xp_fill)
	_build_ritual_row()
	Events.blessing_taken.connect(func(_id: StringName, _lv: int) -> void: _refresh_ritual())
	# The energy signal comes from inside the pit's add_energy, before the RitualLedger has the
	# offering; offering_made comes after it, so the thresholds shown are never one behind.
	Events.offering_made.connect(func(_o: Dictionary) -> void: _refresh_ritual())
	Events.blessing_skipped.connect(func(_why: String) -> void: show_toast("THE PIT HAS NOTHING LEFT TO GIVE", 1.6))
	energy_bar.resized.connect(_place_ticks)
	Events.sacrifice_effect.connect(func(labels: Array) -> void: show_toast("  ·  ".join(labels), 2.4))
	Events.cat_escaped.connect(func(_cat: Node3D) -> void: show_toast("SLIPPED AWAY!", 0.9))
	_on_energy(0, RunState.ritual_target())
	_fit_corners()
	get_viewport().size_changed.connect(_fit_corners)

## The corner readouts (HP, level, XP, the clock) a little larger when the window shows the
## stretched 1600 x 900 canvas small — an 800 x 600 window draws it at half size, and 22 px
## type became 11 — up to x1.45, the same rule as the choice screens. Nothing else moves.
var _corner_k: float = 1.0

func _fit_corners() -> void:
	var on_screen: float = get_viewport().get_final_transform().get_scale().x
	_corner_k = clampf(0.85 / maxf(on_screen, 0.01), 1.0, 1.45)
	var k := _corner_k
	hp_label.add_theme_font_size_override("font_size", int(22 * k))
	_level_label.add_theme_font_size_override("font_size", int(18 * k))
	_level_label.position = Vector2(24, 20 + 34 * k)
	_xp_bar.position = Vector2(24, 20 + 62 * k)
	_xp_bar.size = Vector2(XP_BAR_WIDTH * k, 7 * k)
	_xp_fill.size.y = 7 * k
	_clock.add_theme_font_size_override("font_size", int(22 * k))
	# Offsets from the top-right anchor: a position set in the tree is in the parent's frame.
	_clock.offset_left = -24 - 190 * k
	_clock.offset_right = -24
	_clock.offset_top = 22
	_clock.offset_bottom = 22 + 32 * k

## The corner readouts' scale now. For tests.
func corner_scale() -> float:
	return _corner_k

func _process(delta: float) -> void:
	if _harmony_hud != null:
		# Measure the stack; the old fixed hint offset would overlap the additional row.
		$BottomCentre.offset_top = -24.0 - maxf(86.0, $BottomCentre/Rows.get_combined_minimum_size().y)
		hints.position.y = $BottomCentre.position.y - hints.size.y - 12.0
	if _xp_bar.visible and RunState.experience != null:
		var ex := RunState.experience
		_level_label.text = "LV %d" % ex.level
		_xp_fill.size.x = XP_BAR_WIDTH * _corner_k * clampf(float(ex.xp) / float(maxi(1, ex.to_next())), 0.0, 1.0)
	if _clock.visible:
		var director := get_tree().get_first_node_in_group("wave_director")
		var t: float = director.run_time if director != null else 0.0
		_clock.text = "HUNT  %02d:%02d" % [int(t) / 60, int(t) % 60]
	if _hints_suppressed:
		hints.visible = false
	elif _hint_left > 0.0:
		hints.visible = true
		_hint_left -= delta
		hints.modulate.a = clampf(_hint_left / 2.0, 0.0, 1.0)
		if _hint_left <= 0.0:
			hints.visible = false

## The Ritual Blessing screen hides the control hints while it is up (they showed through
## behind its tablets), and gives them back — if they have not run out — when it goes.
func set_hints_hidden(on: bool) -> void:
	_hints_suppressed = on
	hints.visible = not on and _hint_left > 0.0

func _on_player_hp(hp: int, max_hp: int) -> void:
	hp_label.text = "HP  %d / %d" % [hp, max_hp]

func _on_energy(energy: int, target: int) -> void:
	energy_label.text = "RITUAL ENERGY  %d / %d" % [energy, target]
	energy_bar.max_value = float(target)
	energy_bar.value = float(energy)
	_refresh_ritual()

func _build_ritual_row() -> void:
	var rows := energy_label.get_parent()
	# The blessings: four sockets in a small dark panel of their own, a gap above the energy.
	_ritual_row = PanelContainer.new()
	_ritual_row.name = "RitualBlessings"
	_ritual_row.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_ritual_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ritual_row.add_theme_stylebox_override("panel", _backing(Color(0.06, 0.02, 0.09, 0.5), 12, Vector4(10, 5, 10, 5)))
	var sockets := HBoxContainer.new()
	sockets.add_theme_constant_override("separation", 10)
	sockets.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ritual_row.add_child(sockets)
	for i in RitualLedger.RUN_THRESHOLDS.size():
		var r := BlessingRune.new()
		r.custom_minimum_size = Vector2(RUNE_SIZE, RUNE_SIZE)
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sockets.add_child(r)
		_runes.append(r)
	rows.add_child(_ritual_row)
	rows.move_child(_ritual_row, 0)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 6)
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rows.add_child(gap)
	rows.move_child(gap, 1)
	# The energy: its label and bar on a soft backing, so the pit's bright arcs behind them
	# do not cut through the numbers.
	var energy_box := PanelContainer.new()
	energy_box.name = "EnergyBacking"
	energy_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	energy_box.add_theme_stylebox_override("panel", _backing(Color(0.04, 0.01, 0.06, 0.45), 10, Vector4(14, 4, 14, 8)))
	var inner := VBoxContainer.new()
	inner.add_theme_constant_override("separation", 8)        # room for the next-threshold mark
	inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	energy_box.add_child(inner)
	var at := energy_label.get_index()
	rows.add_child(energy_box)
	rows.move_child(energy_box, at)
	energy_label.reparent(inner)
	energy_bar.reparent(inner)
	for i in RitualLedger.RUN_THRESHOLDS.size():
		var t := ColorRect.new()
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		energy_bar.add_child(t)
		_ticks.append(t)
	_next_mark = Control.new()
	_next_mark.name = "NextBlessingMark"
	_next_mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_next_mark.size = Vector2(14, 10)
	_next_mark.draw.connect(_draw_next_mark)
	energy_bar.add_child(_next_mark)
	var slice := RunState.is_slice()
	_ritual_row.visible = not slice
	for t in _ticks:
		t.visible = not slice
	_next_mark.visible = not slice
	_place_ticks()
	_refresh_ritual()

static func _backing(colour: Color, radius: int, pad: Vector4) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = colour
	b.set_corner_radius_all(radius)
	b.content_margin_left = pad.x
	b.content_margin_top = pad.y
	b.content_margin_right = pad.z
	b.content_margin_bottom = pad.w
	return b

func _draw_next_mark() -> void:
	var c := Vector2(_next_mark.size.x * 0.5, _next_mark.size.y * 0.5)
	var pts := PackedVector2Array([c + Vector2(0, -5), c + Vector2(5, 0), c + Vector2(0, 5), c + Vector2(-5, 0), c + Vector2(0, -5)])
	var col := Color(0.86, 0.72, 1.0)
	if _next_waits:
		_next_mark.draw_polyline(pts, col, 1.5)
	else:
		_next_mark.draw_colored_polygon(pts, col)

func _place_ticks() -> void:
	var L := RunState.ledger
	if L == null or _ticks.is_empty():
		return
	for i in _ticks.size():
		if i >= L.thresholds.size():
			_ticks[i].visible = false
			continue
		var x := energy_bar.size.x * float(L.thresholds[i]) / float(maxi(1, L.target))
		var tall := L.thresholds[i] == _next_at
		_ticks[i].position = Vector2(x - 1.0, -3.0 if tall else -1.0)
		_ticks[i].size = Vector2(2, energy_bar.size.y + (6.0 if tall else 2.0))
	if _next_mark != null:
		_next_mark.visible = _next_at > 0 and not RunState.is_slice()
		if _next_at > 0:
			var nx := energy_bar.size.x * float(_next_at) / float(maxi(1, L.target))
			_next_mark.position = Vector2(nx - _next_mark.size.x * 0.5, -_next_mark.size.y - 1.0)
			_next_mark.queue_redraw()

func _refresh_ritual() -> void:
	var L := RunState.ledger
	if _ritual_row == null or L == null or RunState.blessings == null:
		return
	var order := RunState.blessings.order
	for i in _runes.size():
		_runes[i].blessing = order[i] if i < order.size() else &""
		_runes[i].level = RunState.blessings.level_of(order[i]) if i < order.size() else 0
	_next_at = -1 if L.closed else L.next_threshold()
	# Hollow while the first blessing still waits for its third delivery.
	_next_waits = L.granted == 0 and L.deliveries < RitualLedger.FIRST_AFTER_DELIVERIES
	for i in _ticks.size():
		if i < L.thresholds.size():
			var t := L.thresholds[i]
			if L.crossed.has(t):
				_ticks[i].color = Color(1.0, 0.72, 0.3, 0.95)
			elif t == _next_at:
				_ticks[i].color = Color(0.9, 0.78, 1.0, 1.0)
			else:
				_ticks[i].color = Color(0.7, 0.55, 0.95, 0.5)
	_place_ticks()

func ritual_runes() -> Array:
	return _runes.map(func(r: BlessingRune) -> StringName: return r.blessing)

## The threshold the bar marks as next (-1: none — all given, the ritual done, or SLICE).
func next_blessing_at() -> int:
	return _next_at if _next_mark != null and _next_mark.visible else -1

func _on_carry(carrying: bool) -> void:
	carry_label.visible = carrying
	carry_label.text = "CARRYING CAT    E to throw"

func _on_boss_hp(hp: int, max_hp: int) -> void:
	boss_bar.max_value = float(max_hp)
	boss_bar.value = float(hp)

func _on_level_state(state_name: String) -> void:
	# The ritual's completion, DEFEAT and VICTORY close the blessings (the ModalDirector does,
	# on this same signal, after this node): look again once it has.
	_refresh_ritual.call_deferred()
	match state_name:
		"RITUAL_COMPLETE":
			show_banner("THE RITUAL IS COMPLETE.", 2.0)
		"BOSS_SUMMON":
			show_banner("SOMETHING IS COMING UP.", 2.4)
		"DEFEAT":
			_show_defeat()
		_:
			pass

## A smaller line under the boss bar: what a sacrifice did, a cat that slipped away.
func show_toast(text: String, seconds: float) -> void:
	_toast.text = text
	_toast.modulate.a = 1.0
	if _toast_tween != null:
		_toast_tween.kill()
	_toast_tween = create_tween()
	_toast_tween.tween_interval(seconds)
	_toast_tween.tween_property(_toast, "modulate:a", 0.0, 0.4)

## For tests.
func level_text() -> String:
	return _level_label.text if _level_label.visible else ""

## For tests.
func clock_text() -> String:
	return _clock.text if _clock.visible else ""

func toast_text() -> String:
	return _toast.text if _toast.modulate.a > 0.0 else ""

func show_announcement(text: String, seconds: float) -> void:
	_announce.text = text
	_announce.modulate.a = 1.0
	if _announce_tween != null:
		_announce_tween.kill()
	_announce_tween = create_tween()
	_announce_tween.tween_interval(seconds)
	_announce_tween.tween_property(_announce, "modulate:a", 0.0, 0.5)

## For tests.
func announcement_text() -> String:
	return _announce.text if _announce.modulate.a > 0.0 else ""

func show_banner(text: String, seconds: float) -> void:
	banner.text = text
	banner.modulate.a = 1.0
	var tween := create_tween()
	tween.tween_interval(seconds)
	tween.tween_property(banner, "modulate:a", 0.0, 0.5)

## The gag the whole run has been building toward. Each line lands on the event it names
## rather than on a timer of its own, so the words cannot drift from the picture.
const VICTORY_LINES := {
	"fall": "THE RITUAL IS COMPLETE.",
	"summoned": "YOU HAVE SUMMONED...",
	"kitten": "A CAT.",
}
## The last line, by mode (Stage D7-A): RUN is the game, SLICE the short vertical slice.
const VICTORY_END := {
	"RUN": "RITUAL COMPLETE\n\nR — restart",
	"SLICE": "VERTICAL SLICE COMPLETE\n\nR — restart",
}

func _on_victory_beat(beat: String) -> void:
	if beat == "end":
		_set_banner(victory_end_line())
	elif VICTORY_LINES.has(beat):
		_set_banner(VICTORY_LINES[beat])

## The victory's last line for this run's mode.
func victory_end_line() -> String:
	return VICTORY_END["SLICE" if RunState.is_slice() else "RUN"]

## For tests.
func banner_text() -> String:
	return banner.text

## The run is lost: the world dims behind the line, which is the 2D results screen's
## ("THE PIT REMAINS HUNGRY"), with the restart under it.
const DEFEAT_LINE := "THE PIT REMAINS HUNGRY"

func _show_defeat() -> void:
	boss_panel.visible = false
	carry_label.visible = false
	var shade := ColorRect.new()
	shade.name = "DefeatShade"
	shade.color = Color(0.0, 0.0, 0.0, 0.0)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	move_child(shade, banner.get_index())   # under the banner, over everything else
	create_tween().tween_property(shade, "color:a", 0.55, 0.8)
	_set_banner(DEFEAT_LINE + "\n\nR — restart")

func _set_banner(text: String) -> void:
	banner.text = text
	banner.modulate.a = 1.0
