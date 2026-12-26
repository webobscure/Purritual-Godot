extends CanvasLayer
const Hints := preload("res://scripts/ui/input_hints.gd")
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
var _reward_toast_active := false
var _reward_receipts_seen: Dictionary = {}
## A rare cat's arrival gets its own line, high up: the centre banner would sit on the
## player and the beacon that points the way.
var _announce: Label
var _announce_tween: Tween
## RUN's clock, top right: how long the hunt has run (WaveDirector.run_time). It is the
## hunt's time, not the whole run's: the WaveDirector paces the waves by it and stops it when
## the ritual completes, so the clock holds through the boss fight and the victory. Labelled
## HUNT so it reads as that (Stage D7-A).
var _clock: Label
## D15-D: wave rhythm on the hunt clock, not a popup.
var _wave_phase: Label
## The level beside the HP (RUN only); experience is at the bottom, under the ritual's
## energy (Stage D14-A).
var _level_label: Label
var _xp: HudXpBar
## Stage D14-A plates: health and level top left, the clock top right, and at the bottom one
## altar plate — the blessing sockets and the energy side by side, experience under them.
var _vitals: PanelContainer
var _vitals_row: HBoxContainer
var _vitals_stack: VBoxContainer
var _hp_bar: ProgressBar
var _hp_fill: StyleBoxFlat
var _clock_plate: PanelContainer
var _altar: PanelContainer
var _altar_top: HBoxContainer
var _sockets: HBoxContainer
var _divider: Control
var _rule: Control
## D15-B: a compact, always-readable key and cooldown beside (not on) the altar.
const CAST_COLOUR := Color(0.65, 0.88, 0.91)
const CAST_DIM := Color(0.64, 0.66, 0.69)
var _cast_plate: PanelContainer
var _cast_name: Label
var _cast_status: Label
var _cast_bar: ProgressBar
var _cast_sigil: HudStyle.Sigil
var _dash_sigil: HudStyle.Sigil
var _ability_stack: VBoxContainer
var _cast_playing := false
var _cast_available := false
## D15-L: dash shares the existing ability plate. Pale slate distinguishes
## movement from the ritual's teal; SHORT describes the live carrying state.
const DASH_COLOUR := Color(0.82, 0.83, 0.94)
const DASH_DIM := Color(0.64, 0.65, 0.73)
const DASH_SHORT := Color(0.77, 0.72, 0.88)
var _dash_name: Label
var _dash_carry: Label
var _dash_status: Label
var _dash_bar: ProgressBar
var _dash_gap: Control
var _dash_available := false
## D15-M: current offering advice borrows the carry line, not another popup.
## The observer reports a possible path, never a guaranteed sacrifice.
const OFFERING_CARRY_TEXT := {
	&"hidden": "CARRYING CAT",
	&"distant": "CARRY CAT TO THE CENTRAL PIT",
	&"adjust": "FACE THE PIT · LINE UP THE ARC",
	&"lined_up": "{interact}  THROW INTO PIT · FEED RITUAL",
}
# D15-N: the same status line describes a real catch opportunity or result
# when the hands are empty. Carrying always owns the line.
const CATCH_TEXT := {
	&"hidden": "",
	&"ready": "{interact} CATCH",
	&"catching": "CATCHING...",
	&"no_target": "NO CAT IN REACH",
	&"escaped": "CAT SLIPPED AWAY",
	&"out_of_range": "CAT OUT OF REACH",
	&"lost": "CAT LOST",
}
var _carry_plate: PanelContainer
const MISSED_THROW_TEXT := "MISSED PIT · NO RITUAL ENERGY"
const MISSED_THROW_S := 1.8
var _miss_left := 0.0
var _offering_aim_state: StringName = &"hidden"
var _catch_feedback_state: StringName = &"hidden"
var _carrying_cat := false
var _offering_hunt := false
var _energy_col: VBoxContainer
## D15-O: a value-only receipt on the existing altar plate. Never infer a
## sacrifice from a changed energy meter (debug energy changes that too).
const RECEIPT_S := 1.15
const RECEIPT_WIPE_S := 0.20
const RECEIPT_GOLD := Color(1.0, 0.84, 0.54)
const RECEIPT_LIGHT := Color(1.0, 0.95, 0.75)
var _receipt_label: Label
var _receipt_fill: ColorRect
var _receipt_wipe: ColorRect
var _receipt_credit := 0
var _receipt_from := 0
var _receipt_to := 0
var _receipt_target := 0
var _receipt_left := 0.0
var _receipt_final := false
var _receipt_run := -1
var _receipt_ledger_count := 0
var _receipt_phase := "INTRO"
var _energy_value := 0
var _energy_before := 0
var _energy_target := 0
var _receipt_energy_run := -1
var _receipt_energy_pending := false
var _receipt_header_dirty := true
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
const RUNE_SIZE := 28.0
const ENERGY_W := 290.0
var _harmony_hud: RitualHarmonyHud

func add_harmony(controller: RitualHarmonyController) -> void:
	_harmony_hud = RitualHarmonyHud.new()
	_harmony_hud.controller = controller
	# Contextual tools occupy a single right-hand zone, never stack over the altar.
	add_child(_harmony_hud)
	_harmony_hud.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	# A just-unlocked/hidden F tool must restack Q before the next drawn frame.
	_harmony_hud.visibility_changed.connect(func() -> void: _layout_secondary.call_deferred())

func _ready() -> void:
	add_to_group("hud")
	boss_panel.visible = false
	carry_label.visible = false
	banner.text = ""
	# The grimoire is the tutorial. The existing short startup reminder is kept
	# quiet, compact and transient, with no duplicate attack/ability tooltips.
	# Populated after the ability plates exist.
	Events.player_hp_changed.connect(_on_player_hp)
	Events.ritual_energy_changed.connect(_on_energy)
	Events.player_carry_changed.connect(_on_carry)
	Events.offering_aim_changed.connect(_on_offering_aim_changed)
	Events.cat_throw_missed.connect(_on_missed_throw)
	Events.catch_feedback_changed.connect(_on_catch_feedback_changed)
	Events.ritual_cast_changed.connect(_on_cast_changed)
	Events.dash_changed.connect(_on_dash_changed)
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
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	HudStyle.label(_toast, HudStyle.BONE, 19)
	_toast.modulate.a = 0.0
	add_child(_toast)
	_announce = Label.new()
	_announce.name = "Announce"
	_announce.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_announce.position = Vector2(-420, 128)
	_announce.size = Vector2(840, 56)
	_announce.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_announce.mouse_filter = Control.MOUSE_FILTER_IGNORE
	HudStyle.label(_announce, HudStyle.EMBER_HOT, 28)
	_announce.modulate.a = 0.0
	add_child(_announce)
	Events.cat_announced.connect(func(_cat: Node3D, text: String) -> void:
		show_announcement(text, 2.6)
		AudioManager.play("ritual_pulse"))
	_build_corners()
	Events.wave_phase_changed.connect(_on_wave_phase)
	_build_cast_plate()
	_build_ritual_row()
	_style_rest()
	Events.blessing_taken.connect(func(_id: StringName, _lv: int) -> void: _refresh_ritual())
	# The energy signal comes from inside the pit's add_energy, before the RitualLedger has the
	# offering; offering_made comes after it, so the thresholds shown are never one behind.
	Events.offering_made.connect(_on_offering_receipt)
	Events.blessing_skipped.connect(func(_why: String) -> void: show_toast("THE PIT HAS NOTHING LEFT TO GIVE", 1.6))
	energy_bar.resized.connect(_place_ticks)
	energy_bar.resized.connect(_receipt_resized)
	energy_label.resized.connect(_receipt_resized)
	RunState.run_started.connect(_reset_offering_receipt)
	Events.player_died.connect(_on_receipt_player_died)
	_reset_offering_receipt()
	Events.sacrifice_effect.connect(_on_sacrifice_rewards)
	Events.offering_made.connect(_on_offering_rewards)
	Events.level_state_changed.connect(_on_reward_phase)
	Events.player_died.connect(_clear_reward_toast)
	Pause.changed.connect(_on_reward_pause)
	RunState.run_started.connect(_reset_reward_toast)
	_on_energy(0, RunState.ritual_target())
	_fit_corners()
	get_viewport().size_changed.connect(_fit_corners)
	Accessibility.text_size_changed.connect(_fit_corners)
	Language.changed.connect(_on_language_changed)
	Hints.watch_changes(_refresh_hints)
	_refresh_hints()

func _refresh_hints() -> void:
	if Hints.using_pad():
		hints.text = Hints.text("{move} MOVE  ·  {interact} CATCH / OFFER  ·  RS AIM")
	elif RunState.is_slice():
		hints.text = Hints.text("{move} MOVE  ·  {interact} CATCH / OFFER  ·  {attack_mouse} / {ATTACK_KEY} ATTACK  ·  {DASH} DASH")
	else:
		hints.text = Hints.text("{move} MOVE  ·  {interact} CATCH A CAT  ·  FEED THE PIT TO SUMMON THE BOSS")
	_cast_name.text = Hints.text("{cast_mouse}  CAST") if Hints.using_pad() else Hints.text("{cast_mouse} / {CAST_KEY}  CAST")
	_dash_name.text = Hints.text("{DASH} DASH")
	_refresh_carry_text()
	_fit_corners.call_deferred()

func _on_language_changed() -> void:
	_refresh_hints()
	if has_node("DefeatShade"): # Created only by the actual DEFEAT presentation.
		banner.text = tr(DEFEAT_LINE) + "\n\n" + tr("R — restart")
	hp_label.text = tr("HP  %d / %d") % [roundi(_hp_bar.value), roundi(_hp_bar.max_value)]
	_refresh_clock_and_level()
	if _receipt_left > 0.0:
		_receipt_label.text = tr("OFFERING +%d") % _receipt_credit
	_receipt_header_dirty = true
	_update_receipt_visuals()
	_fit_corners.call_deferred()

## The readouts (HP, level, the clock, the bottom altar) a little larger when the window shows
## the stretched 1600 x 900 canvas small — an 800 x 600 window draws it at half size, and 22 px
## type became 11 — up to x1.45, the same rule as the choice screens.
var _corner_k: float = 1.0

func _fit_corners() -> void:
	# A live language switch may queue this just before the old clearing is detached.
	if not is_inside_tree(): return
	var on_screen: float = get_viewport().get_final_transform().get_scale().x
	_corner_k = clampf(0.85 / maxf(on_screen, 0.01), 1.0, 1.45)
	var k := _corner_k
	hp_label.add_theme_font_size_override("font_size", Accessibility.type_px(22 * k))
	_level_label.add_theme_font_size_override("font_size", Accessibility.type_px(19 * k))
	_vitals_row.add_theme_constant_override("separation", int(18 * k))
	_vitals_stack.add_theme_constant_override("separation", int(5 * k))
	_hp_bar.custom_minimum_size = Vector2(196, 9) * k
	_vitals.add_theme_stylebox_override("panel", HudStyle.Plate.new(Vector4(12, 6, 12, 7) * k, 6.0 * k, false))
	_vitals.position = Vector2(18, 14)
	# PanelContainer grows to fit larger text but does not automatically shrink
	# on a later larger window. Explicitly fit the real minimum each resize.
	_vitals.reset_size()
	_clock_plate.add_theme_stylebox_override("panel", HudStyle.Plate.new(Vector4(11, 5, 11, 6) * k, 6.0 * k, false))
	_clock.add_theme_font_size_override("font_size", Accessibility.type_px(21 * k))
	_wave_phase.add_theme_font_size_override("font_size", Accessibility.type_px(18 * k))
	_wave_phase.add_theme_constant_override("outline_size", int(3 * k))
	# The phrase changes, not the corner's footprint.
	var phase_font := _wave_phase.get_theme_font("font")
	var phase_fs := _wave_phase.get_theme_font_size("font_size")
	_wave_phase.custom_minimum_size.x = ceilf(phase_font.get_string_size(tr("WAVE   BREATHER"), HORIZONTAL_ALIGNMENT_LEFT, -1, phase_fs).x + 3 * k)
	_fit_clock_plate()
	_fit_altar(k)
	_fit_cast_plate(k)
	boss_panel.custom_minimum_size = Vector2(380 * k, 0)
	boss_name.add_theme_font_size_override("font_size", Accessibility.type_px(21 * k))
	boss_bar.custom_minimum_size = Vector2(0, 12 * k)
	HudStyle.label(hints, HudStyle.BONE_DIM, Accessibility.type_px(17 * k))
	hints.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if Accessibility.large_text else TextServer.AUTOWRAP_OFF
	hints.offset_left = -minf(get_viewport().get_visible_rect().size.x - 32, 800 * k) * 0.5
	hints.offset_right = -hints.offset_left
	hints.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_announce.add_theme_font_size_override("font_size", Accessibility.type_px(28 * k))
	# Keep both notifications readable after resizing, without blocking the boss plate.
	_announce.offset_left = -minf(get_viewport().get_visible_rect().size.x - 24, 820 * k) * 0.5
	_announce.offset_right = -_announce.offset_left
	_fit_reward_toast(k)
	_layout_secondary()

func _layout_secondary() -> void:
	# No dependency on gameplay state: each tool controls its own visibility.
	var unit := _corner_k * (Accessibility.LARGE_TYPE if Accessibility.large_text else 1.0)
	var leash_hud := get_node_or_null("SpectralLeashHUD") as SpectralLeashHud
	var right_width := 268.0 * unit
	if leash_hud != null and leash_hud.visible:
		right_width = maxf(right_width, leash_hud.get_combined_minimum_size().x)
	var offset := _side_inset(false, right_width)
	if is_instance_valid(_harmony_hud):
		_harmony_hud.fit_corner(unit, offset)
		if _harmony_hud.visible:
			offset += _harmony_hud.size.y + 8.0
	if leash_hud != null:
		leash_hud.fit_corner(unit, offset)

# Only lift a side dock if its real width would intersect the centre stack.
# The centre owns the current offering instruction, including long localized binds.
func _side_inset(left: bool, side: float) -> float:
	if not Accessibility.large_text: return 18.0
	var width := get_viewport().get_visible_rect().size.x
	var margin := 18.0
	for c: Control in [_altar, _carry_plate, hints]:
		if not c.is_visible_in_tree(): continue
		var r := c.get_global_rect()
		if (left and r.position.x < 26.0 + side) or (not left and r.end.x > width - 26.0 - side):
			margin = maxf(margin, get_viewport().get_visible_rect().size.y - r.position.y + 8.0)
	return margin

func _fit_reward_toast(k: float) -> void:
	var font_size := Accessibility.type_px(19 * k)
	var outline := maxi(3, int(font_size * 0.2))
	_toast.add_theme_font_size_override("font_size", font_size)
	_toast.add_theme_constant_override("outline_size", outline)
	var width := minf(1000.0, get_viewport().get_visible_rect().size.x - 48.0)
	# A stable slot below the rare-cat announcement (128..184). Reserve room for the temporary reward summary.
	_toast.offset_left = -width * 0.5
	_toast.offset_right = width * 0.5
	_toast.offset_top = 196.0
	var line_height := _toast.get_theme_font("font").get_height(font_size)
	_toast.offset_bottom = 196.0 + ceilf(3.0 * line_height + 2.0 * outline + 12.0)

func _fit_clock_plate() -> void:
	# Dynamic width/height keep even the longest phase within the anchored corner.
	var minimum := _clock_plate.get_combined_minimum_size()
	_clock_plate.offset_right = -18
	_clock_plate.offset_left = -18 - minimum.x
	_clock_plate.offset_top = 14
	_clock_plate.offset_bottom = 14 + minimum.y

func _on_wave_phase(phase: String, _cycle: int) -> void:
	if _wave_phase == null:
		return
	match phase:
		"BUILDUP":
			_wave_phase.text = "WAVE   BUILDUP"
			_wave_phase.add_theme_color_override("font_color", HudStyle.BONE)
		"PEAK":
			_wave_phase.text = "WAVE   PEAK"
			_wave_phase.add_theme_color_override("font_color", HudStyle.EMBER_HOT)
		"BREATHER":
			_wave_phase.text = "WAVE   BREATHER"
			_wave_phase.add_theme_color_override("font_color", CAST_COLOUR)
		_:
			return
	_fit_clock_plate()

func _fit_altar(k: float) -> void:
	_altar.add_theme_stylebox_override("panel", HudStyle.Plate.new(Vector4(12, 8, 12, 5) * k, 7.0 * k))
	_sockets.add_theme_constant_override("separation", int(5 * k))
	for r in _runes:
		r.custom_minimum_size = Vector2(RUNE_SIZE, RUNE_SIZE) * k
	_altar_top.add_theme_constant_override("separation", int(10 * k))
	_divider.custom_minimum_size = Vector2(2, RUNE_SIZE * k)
	_energy_col.custom_minimum_size = Vector2(ENERGY_W * k, 0)
	_energy_col.add_theme_constant_override("separation", int(7 * k))
	energy_label.add_theme_font_size_override("font_size", Accessibility.type_px(20 * k))
	energy_label.add_theme_constant_override("outline_size", int(4 * k))
	energy_bar.custom_minimum_size = Vector2(0, 10 * k)
	_rule.custom_minimum_size = Vector2(0, 3 * k)
	_carry_plate.add_theme_stylebox_override("panel", HudStyle.Plate.new(Vector4(9, 3, 9, 3) * k, 5.0 * k, false))
	_fit_receipt(k)
	_xp.k = k * (Accessibility.LARGE_TYPE if Accessibility.large_text else 1.0)
	_next_mark.size = Vector2(14, 10) * k
	_fit_carry_label(k)
	_place_ticks()

func _fit_carry_label(k: float) -> void:
	var font_size := Accessibility.type_px(17 * k)
	var outline := maxi(3, int(font_size * 0.2))
	carry_label.add_theme_font_size_override("font_size", font_size)
	carry_label.add_theme_constant_override("outline_size", outline)
	# Reserve the widest of these short lines once per window fit, rather than
	# resize the bottom stack as the aim alternates between its states.
	var font := carry_label.get_theme_font("font")
	var width := font.get_string_size(tr(MISSED_THROW_TEXT), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	for lines in [OFFERING_CARRY_TEXT, CATCH_TEXT]:
		for text in lines.values():
			width = maxf(width, font.get_string_size(Hints.text(String(text)), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x)
	carry_label.custom_minimum_size = Vector2(ceilf(width + 2.0 * outline), 0.0)

## The corner readouts' scale now. For tests.
func corner_scale() -> float:
	return _corner_k

func _process(delta: float) -> void:
	# The bottom stack grows upward from its margin by what it holds (the harmony row comes and
	# goes); the control hints sit just above it.
	var bottom := $BottomCentre
	bottom.offset_bottom = -14.0
	bottom.offset_top = -14.0 - $BottomCentre/Rows.get_combined_minimum_size().y
	hints.position.y = bottom.position.y - hints.size.y - 10.0
	if Accessibility.large_text:
		var margin := _side_inset(true, _cast_plate.size.x)
		var h := _cast_plate.get_combined_minimum_size().y
		_cast_plate.offset_top = -margin - h
		_cast_plate.offset_bottom = -margin
	_layout_secondary()
	_refresh_clock_and_level()
	if _hints_suppressed:
		hints.visible = false
	elif _hint_left > 0.0:
		hints.visible = true
		_hint_left -= delta
		hints.modulate.a = clampf(_hint_left / 2.0, 0.0, 1.0)
		if _hint_left <= 0.0:
			hints.visible = false
	_advance_receipt(delta)
	if _miss_left > 0.0 and not get_tree().paused:
		_miss_left = maxf(0.0, _miss_left - delta)
		if _miss_left == 0.0:
			_refresh_carry_text()

func _refresh_clock_and_level() -> void:
	if _level_label.visible and RunState.experience != null:
		_level_label.text = tr("LV %d") % RunState.experience.level
	if _clock.visible:
		var director := get_tree().get_first_node_in_group("wave_director")
		var t: float = director.run_time if director != null else 0.0
		var clock_format := tr("REPLAY  %02d:%02d") if RunState.is_clearing_replay else tr("HUNT  %02d:%02d")
		_clock.text = clock_format % [int(t) / 60, int(t) % 60]

## The Ritual Blessing screen hides the control hints while it is up (they showed through
## behind its tablets), and gives them back — if they have not run out — when it goes.
func set_hints_hidden(on: bool) -> void:
	_hints_suppressed = on
	hints.visible = not on and _hint_left > 0.0
	_cast_plate.visible = _cast_playing and not on
	if on:
		_miss_left = 0.0
		_offering_aim_state = &"hidden"
		_clear_reward_toast()
	# CatchFeedback owns pause/modal invalidation and re-publishes on resume.
	# A HUD-only hide must not discard its latest deduplicated state.
	_refresh_carry_text()
	_update_receipt_visuals()

func _on_player_hp(hp: int, max_hp: int) -> void:
	hp_label.text = tr("HP  %d / %d") % [hp, max_hp]
	if _hp_bar != null:
		_hp_bar.max_value = maxf(1.0, float(max_hp))
		_hp_bar.value = float(hp)
		var low := float(hp) <= float(max_hp) * 0.30
		hp_label.add_theme_color_override("font_color", HudStyle.BLOOD if low else HudStyle.BONE)
		_hp_fill.bg_color = HudStyle.BLOOD if low else Color(0.67, 0.21, 0.31)

func _on_energy(energy: int, target: int) -> void:
	# The meter changes before the ledger commits its receipt. Remember that
	# one transition, but never start a receipt from this signal alone.
	_energy_before = _energy_value
	_energy_value = energy
	_energy_target = target
	_receipt_energy_run = RunState.run_number
	_receipt_energy_pending = true
	_receipt_header_dirty = true
	if _receipt_left > 0.0 and (energy != _receipt_to or target != _receipt_target):
		_clear_offering_receipt()
	energy_label.text = _energy_caption()
	energy_bar.max_value = float(target)
	energy_bar.value = float(energy)
	_refresh_ritual()
	_update_receipt_visuals()

func _energy_caption() -> String:
	var heading := "SUMMON BOSS" if _receipt_phase == "HUNT" else "RITUAL ENERGY"
	return "%s  %d / %d" % [tr(heading), _energy_value, _energy_target]

func _on_offering_receipt(offering: Dictionary) -> void:
	# Keep the old post-ledger refresh order for blessing thresholds.
	_refresh_ritual()
	var ledger := RunState.ledger
	if ledger == null or _receipt_phase != "HUNT" or _receipt_run != RunState.run_number \
			or offering.get("run", -1) != _receipt_run or not offering.has("id") \
			or typeof(offering["id"]) != TYPE_INT or not ledger.has_offering(int(offering["id"])) \
			or ledger.offerings <= _receipt_ledger_count:
		return
	# The monotonically advancing ledger count is a bounded dedupe guard, not
	# a second offering registry. A re-emitted or refused id can't flash again.
	_receipt_ledger_count = ledger.offerings
	var matched: bool = _receipt_energy_pending and _receipt_energy_run == _receipt_run \
		and typeof(offering.get("before")) == TYPE_INT and typeof(offering.get("after")) == TYPE_INT \
		and offering["before"] == _energy_before and offering["after"] == _energy_value
	_receipt_energy_pending = false
	if not matched or _energy_target <= 0 or _energy_value < _energy_before:
		return

	# The committed pit delta is what filled the meter, not the raw rolled
	# energy (which can overshoot the final target). Even +0 is an honest
	# receipt for an accepted zero-credit cat, without a bar highlight.
	_receipt_from = _energy_before
	_receipt_to = _energy_value
	_receipt_target = _energy_target
	_receipt_credit = _receipt_to - _receipt_from
	_receipt_left = RECEIPT_S
	_receipt_final = _receipt_to >= _receipt_target
	# Latest actual offering only: a brisk pair of offerings must not make
	# overlapping, accumulated or indefinitely queued badges.
	_miss_left = 0.0
	_refresh_carry_text()
	_receipt_label.text = tr("OFFERING +%d") % _receipt_credit
	_receipt_header_dirty = true
	_update_receipt_visuals()

func _reset_offering_receipt() -> void:
	_miss_left = 0.0
	_refresh_carry_text()
	_receipt_run = RunState.run_number
	_receipt_ledger_count = RunState.ledger.offerings if RunState.ledger != null else 0
	_receipt_energy_run = -1
	_receipt_energy_pending = false
	_clear_offering_receipt()

func _on_receipt_player_died() -> void:
	_receipt_energy_pending = false
	_receipt_phase = "DEFEAT"
	_clear_offering_receipt()

func _on_receipt_phase(state_name: String) -> void:
	if state_name != _receipt_phase:
		_receipt_energy_pending = false
		# The final real offering precedes ritual_complete synchronously. Keep
		# its short receipt during that beat, but never through the summon.
		if state_name != "RITUAL_COMPLETE" or not _receipt_final or _receipt_left <= 0.0:
			_clear_offering_receipt()
	_receipt_phase = state_name
	_receipt_header_dirty = true
	_update_receipt_visuals()

func _clear_offering_receipt() -> void:
	_receipt_left = 0.0
	_receipt_credit = 0
	_receipt_from = 0
	_receipt_to = 0
	_receipt_target = 0
	_receipt_final = false
	_receipt_header_dirty = true
	if _receipt_label != null:
		_receipt_label.text = ""
		_receipt_label.hide()
		_receipt_fill.hide()
		_receipt_wipe.hide()
		_receipt_fill.size = Vector2.ZERO
		_receipt_wipe.size = Vector2.ZERO
		var text := _energy_caption()
		if energy_label.text != text:
			energy_label.text = text

func _advance_receipt(delta: float) -> void:
	if _receipt_left <= 0.0:
		return
	# HUD uses the game's pausable delta. A modal may cover this plate, but
	# neither it nor hit-stop should spend the receipt's game-time.
	if not get_tree().paused and not _hints_suppressed:
		_receipt_left = maxf(0.0, _receipt_left - maxf(delta, 0.0))
	if _receipt_left <= 0.0:
		_clear_offering_receipt()
	else:
		_update_receipt_visuals()

## Actual currently visible latest receipt text and the credited value interval.
func offering_receipt_text() -> String:
	return _receipt_label.text if _receipt_label != null and _receipt_label.visible else ""

func offering_receipt_segment() -> Vector2i:
	return Vector2i(_receipt_from, _receipt_to) if _receipt_left > 0.0 else Vector2i.ZERO

func _build_offering_receipt() -> void:
	# Keep the existing label and bar in their original VBox. The badge is a
	# child overlay of the label, not a Container sibling: neither the altar
	# nor the energy column can grow when +N appears.
	energy_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_receipt_label = Label.new()
	_receipt_label.name = "OfferingReceipt"
	_receipt_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_receipt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_receipt_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	HudStyle.label(_receipt_label, RECEIPT_GOLD, 18)
	energy_label.add_child(_receipt_label)
	_receipt_label.anchor_left = 1.0
	_receipt_label.anchor_right = 1.0
	_receipt_label.anchor_top = 0.0
	_receipt_label.anchor_bottom = 1.0
	_receipt_label.offset_right = 0.0
	_receipt_label.offset_top = 0.0
	_receipt_label.offset_bottom = 0.0
	_receipt_label.hide()
	# Created before the threshold tick children and diamond. Draw the new
	# gold ink inside the filled track, beneath those unchanged markers.
	_receipt_fill = ColorRect.new()
	_receipt_fill.name = "OfferingReceiptFill"
	_receipt_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	energy_bar.add_child(_receipt_fill)
	_receipt_fill.hide()
	_receipt_wipe = ColorRect.new()
	_receipt_wipe.name = "OfferingReceiptWipe"
	_receipt_wipe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	energy_bar.add_child(_receipt_wipe)
	_receipt_wipe.hide()

func _fit_receipt(k: float) -> void:
	if _receipt_label == null:
		return
	_receipt_label.add_theme_font_size_override("font_size", Accessibility.type_px(18 * k))
	_receipt_label.add_theme_constant_override("outline_size", maxi(3, int(3 * k)))
	_receipt_resized()

func _receipt_resized() -> void:
	_receipt_header_dirty = true
	_update_receipt_visuals()

func _label_width(label: Label, text: String) -> float:
	var font := label.get_theme_font("font")
	var font_size := label.get_theme_font_size("font_size")
	return ceilf(font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x \
		+ 2.0 * label.get_theme_constant("outline_size"))

func _fit_receipt_header() -> void:
	# Reserve the widest legitimate number so the gain never widens the
	# plate. Only the text inside the fixed energy line may abbreviate on an
	# unusually wide system serif; the current energy/target stay visible.
	var badge := tr("OFFERING +%d") % maxi(_receipt_credit, _energy_target)
	var width := _label_width(_receipt_label, badge) + 2.0 * _corner_k
	_receipt_label.offset_left = -width
	var available := maxf(energy_label.size.x, ENERGY_W * _corner_k)
	var text := _energy_caption()
	if _label_width(energy_label, text) + width + 5.0 * _corner_k > available:
		text = tr("ENERGY  %d / %d") % [_energy_value, _energy_target]
	if _label_width(energy_label, text) + width + 5.0 * _corner_k > available:
		text = "%d / %d" % [_energy_value, _energy_target]
	if energy_label.text != text:
		energy_label.text = text

func _receipt_track_rect() -> Rect2:
	if _receipt_target <= 0 or _receipt_to <= _receipt_from:
		return Rect2()
	var bg := energy_bar.get_theme_stylebox("background") as StyleBoxFlat
	var fg := energy_bar.get_theme_stylebox("fill") as StyleBoxFlat
	var left := 0.0
	var right := 0.0
	var top := 0.0
	var bottom := 0.0
	# Follow the exact bar-fraction mapping used by the threshold marks, then
	# clip to its rounded inner track. Keep the existing copper/lit borders.
	for style in [bg, fg]:
		if style != null:
			left = maxf(left, maxf(style.border_width_left, maxi(style.corner_radius_top_left, style.corner_radius_bottom_left)))
			right = maxf(right, maxf(style.border_width_right, maxi(style.corner_radius_top_right, style.corner_radius_bottom_right)))
			top = maxf(top, style.border_width_top)
			bottom = maxf(bottom, style.border_width_bottom)
	var w := energy_bar.size.x
	var h := energy_bar.size.y
	if w <= left + right or h <= top + bottom:
		return Rect2()
	var from_x := clampf(w * float(_receipt_from) / _receipt_target, left, w - right)
	var to_x := clampf(w * float(_receipt_to) / _receipt_target, left, w - right)
	return Rect2(Vector2(from_x, top), Vector2(maxf(0.0, to_x - from_x), h - top - bottom))

func _update_receipt_visuals() -> void:
	if _receipt_label == null:
		return
	if _receipt_left <= 0.0 or _hints_suppressed:
		_receipt_header_dirty = true
		_receipt_label.hide()
		_receipt_fill.hide()
		_receipt_wipe.hide()
		var text := _energy_caption()
		if energy_label.text != text:
			energy_label.text = text
		return

	# Font shaping and badge layout happen on receipt/energy/resize or a
	# modal restore only; the fade tick updates just the retained ink.
	if _receipt_header_dirty:
		_receipt_header_dirty = false
		_fit_receipt_header()
	var elapsed := RECEIPT_S - _receipt_left
	var fade := 1.0 - smoothstep(0.28, RECEIPT_S, elapsed)
	_receipt_label.modulate.a = fade
	_receipt_label.show()

	var rect := _receipt_track_rect()
	_receipt_fill.position = rect.position
	_receipt_fill.size = rect.size
	_receipt_fill.color = Color(RECEIPT_GOLD, 0.62 * fade)
	_receipt_fill.visible = rect.has_area()
	var u := clampf(elapsed / RECEIPT_WIPE_S, 0.0, 1.0)
	var cap := minf(rect.size.x, maxf(2.0, 9.0 * _corner_k))
	_receipt_wipe.position = rect.position + Vector2((rect.size.x - cap) * smoothstep(0.0, 1.0, u), 0.0)
	_receipt_wipe.size = Vector2(cap, rect.size.y)
	_receipt_wipe.color = Color(RECEIPT_LIGHT, 0.86 * (1.0 - u))
	_receipt_wipe.visible = rect.has_area() and u < 1.0

## Top left, health and level on one plate; top right, the hunt's clock on another.
func _build_corners() -> void:
	_vitals = PanelContainer.new()
	_vitals.name = "Vitals"
	_vitals.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vitals.add_theme_stylebox_override("panel", HudStyle.Plate.new(Vector4(14, 5, 16, 6), 7.0, false))
	_vitals_stack = VBoxContainer.new()
	_vitals_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vitals.add_child(_vitals_stack)
	_vitals_row = HBoxContainer.new()
	_vitals_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vitals_stack.add_child(_vitals_row)
	add_child(_vitals)
	hp_label.reparent(_vitals_row)
	hp_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	HudStyle.label(hp_label, HudStyle.BONE, 22)
	hp_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_level_label = Label.new()
	_level_label.name = "Level"
	_level_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	HudStyle.label(_level_label, HudStyle.SOUL, 18)
	_level_label.visible = not RunState.is_slice()
	_vitals_row.add_child(_level_label)
	_hp_bar = ProgressBar.new()
	_hp_bar.name = "HealthCharge"
	_hp_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hp_bar.show_percentage = false
	_hp_bar.max_value = 10
	_hp_bar.value = 10
	var health_styles := HudStyle.bar_styles(Color(0.67, 0.21, 0.31), HudStyle.BLOOD)
	_hp_fill = health_styles[1]
	_hp_bar.add_theme_stylebox_override("background", health_styles[0])
	_hp_bar.add_theme_stylebox_override("fill", _hp_fill)
	_vitals_stack.add_child(_hp_bar)
	_clock_plate = PanelContainer.new()
	_clock_plate.name = "ClockPlate"
	_clock_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_clock_plate.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_clock_plate.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_clock_plate.add_theme_stylebox_override("panel", HudStyle.Plate.new(Vector4(16, 5, 16, 6), 7.0, false))
	_clock_plate.visible = not RunState.is_slice()
	add_child(_clock_plate)
	_clock = Label.new()
	_clock.name = "RunClock"
	_clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	HudStyle.label(_clock, HudStyle.BONE, 21)
	_clock.visible = not RunState.is_slice()
	_clock.text = "HUNT  00:00"
	var clock_rows := HBoxContainer.new()
	clock_rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	clock_rows.add_theme_constant_override("separation", 12)
	_clock_plate.add_child(clock_rows)
	clock_rows.add_child(_clock)
	_wave_phase = Label.new()
	_wave_phase.name = "WavePhase"
	_wave_phase.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_wave_phase.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_wave_phase.mouse_filter = Control.MOUSE_FILTER_IGNORE
	HudStyle.label(_wave_phase, HudStyle.BONE, 18)
	_wave_phase.text = "WAVE   BUILDUP"
	_wave_phase.hide()
	clock_rows.add_child(_wave_phase)
	clock_rows.move_child(_wave_phase, 0) # clock is always aligned to the far right

## Bottom-left: one ability plate, visually separate from the altar and XP.
## It observes the two game-time cooldowns from the player, never drives timers itself.
func _build_cast_plate() -> void:
	_cast_plate = PanelContainer.new()
	_cast_plate.name = "RitualCastPlate"
	_cast_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cast_plate.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_cast_plate.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(_cast_plate)
	_ability_stack = VBoxContainer.new()
	_ability_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cast_plate.add_child(_ability_stack)
	var cast_header := HBoxContainer.new()
	cast_header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cast_header.add_theme_constant_override("separation", 5)
	_ability_stack.add_child(cast_header)
	_cast_sigil = HudStyle.Sigil.new()
	_cast_sigil.ink = CAST_COLOUR
	cast_header.add_child(_cast_sigil)
	_cast_name = Label.new()
	_cast_name.name = "CastKey"
	_cast_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cast_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	HudStyle.label(_cast_name, CAST_COLOUR, 18)
	cast_header.add_child(_cast_name)
	_cast_status = Label.new()
	_cast_status.name = "CastStatus"
	_cast_status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cast_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	HudStyle.label(_cast_status, CAST_DIM, 17)
	cast_header.add_child(_cast_status)
	_cast_bar = _ability_bar("CastCharge", Color(0.21, 0.57, 0.63), CAST_COLOUR)
	_ability_stack.add_child(_cast_bar)
	_build_dash_section(_ability_stack)
	_on_cast_changed(0.0, 1.0, false)
	_on_dash_changed(0.0, 1.0, false, false)
	_cast_plate.hide()

func _ability_bar(node_name: String, fill: Color, lit: Color) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.name = node_name
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.show_percentage = false
	bar.max_value = 1.0
	bar.step = 0.0
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var styles := HudStyle.bar_styles(fill, lit)
	bar.add_theme_stylebox_override("background", styles[0])
	bar.add_theme_stylebox_override("fill", styles[1])
	return bar

func _build_dash_section(stack: VBoxContainer) -> void:
	_dash_gap = Control.new()
	_dash_gap.name = "AbilityGap"
	_dash_gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_child(_dash_gap)
	var heading := HBoxContainer.new()
	heading.name = "DashHeading"
	heading.mouse_filter = Control.MOUSE_FILTER_IGNORE
	heading.add_theme_constant_override("separation", 5)
	stack.add_child(heading)
	_dash_sigil = HudStyle.Sigil.new()
	_dash_sigil.kind = &"dash"
	_dash_sigil.ink = DASH_COLOUR
	heading.add_child(_dash_sigil)
	_dash_name = Label.new()
	_dash_name.name = "DashKey"
	_dash_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dash_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	HudStyle.label(_dash_name, DASH_COLOUR, 17)
	heading.add_child(_dash_name)
	_dash_carry = Label.new()
	_dash_carry.name = "DashCarryCue"
	_dash_carry.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dash_carry.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	HudStyle.label(_dash_carry, DASH_SHORT, 17)
	heading.add_child(_dash_carry)
	_dash_status = Label.new()
	_dash_status.name = "DashStatus"
	_dash_status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dash_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	HudStyle.label(_dash_status, DASH_DIM, 17)
	heading.add_child(_dash_status)
	_dash_bar = _ability_bar("DashCharge", Color(0.39, 0.40, 0.58), DASH_COLOUR)
	stack.add_child(_dash_bar)

func _fit_cast_plate(k: float) -> void:
	_cast_plate.add_theme_stylebox_override("panel", HudStyle.Plate.new(Vector4(9, 5, 9, 6) * k, 6.0 * k, false))
	_ability_stack.add_theme_constant_override("separation", int(2 * k))
	_cast_sigil.custom_minimum_size = Vector2(19, 19) * k
	_dash_sigil.custom_minimum_size = Vector2(19, 19) * k
	for l in [_cast_name, _cast_status, _dash_name, _dash_carry, _dash_status]:
		var label: Label = l
		var font_size := Accessibility.type_px(17 * k)
		label.add_theme_font_size_override("font_size", font_size)
		label.add_theme_constant_override("outline_size", maxi(2, int(3 * k)))
	for status in [_cast_status, _dash_status]:
		var status_font: Font = status.get_theme_font("font")
		var status_size: int = status.get_theme_font_size("font_size")
		var status_width := 61.0 * k
		for word in [tr("LOCKED"), tr("READY"), tr("%.1fs") % 99.9]:
			status_width = maxf(status_width, status_font.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, status_size).x + 4 * k)
		status.custom_minimum_size = Vector2(ceilf(status_width), 0.0)
	# Reserve SHORT's exact width even when it is blank, so a catch never shifts a bar.
	var f := _dash_carry.get_theme_font("font")
	var fs := _dash_carry.get_theme_font_size("font_size")
	var short_width := f.get_string_size(tr("SHORT"), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	_dash_carry.custom_minimum_size = Vector2(ceilf(short_width + 6.0 * k), 0)
	_cast_bar.custom_minimum_size = Vector2(0, 5 * k)
	_dash_bar.custom_minimum_size = Vector2(0, 5 * k)
	_dash_gap.custom_minimum_size = Vector2(0, 2 * k)
	_cast_plate.custom_minimum_size = Vector2.ZERO
	var min_size := _cast_plate.get_combined_minimum_size()
	_cast_plate.custom_minimum_size = Vector2(maxf(235.0 * k, min_size.x), 0.0)
	_cast_plate.offset_left = 18.0
	_cast_plate.offset_right = 18.0 + _cast_plate.get_combined_minimum_size().x
	_cast_plate.offset_bottom = -18.0
	_cast_plate.offset_top = -18.0 - _cast_plate.get_combined_minimum_size().y

func _on_cast_changed(remaining: float, total: float, available: bool) -> void:
	# Player can enter the tree before the HUD; the first physics tick supplies current state.
	if _cast_status == null:
		return
	_cast_bar.value = clampf(1.0 - remaining / maxf(total, 0.001), 0.0, 1.0)
	var status := "READY" if available else (tr("%.1fs") % remaining if remaining > 0.0 else "LOCKED")
	if _cast_status.text != status:
		_cast_status.text = status
	if _cast_available != available:
		_cast_available = available
		_cast_status.add_theme_color_override("font_color", CAST_COLOUR if available else CAST_DIM)

func _on_dash_changed(remaining: float, total: float, available: bool, carrying: bool) -> void:
	if _dash_status == null:
		return
	_dash_bar.value = clampf(1.0 - remaining / maxf(total, 0.001), 0.0, 1.0)
	# The last fraction of a tenth must not look ready until gameplay says so.
	var status := "READY" if available else (tr("%.1fs") % maxf(remaining, 0.1) if remaining > 0.0 else "LOCKED")
	if _dash_status.text != status:
		_dash_status.text = status
	if _dash_available != available:
		_dash_available = available
		_dash_status.add_theme_color_override("font_color", DASH_COLOUR if available else DASH_DIM)
	var cue := "SHORT" if carrying else ""
	if _dash_carry.text != cue:
		_dash_carry.text = cue

## The bottom altar: one plate, the four blessing sockets left of the ritual's energy and its
## thresholds, a copper rule, experience under them. The harmony row and the carry line
## stay below it in the same stack.
func _build_ritual_row() -> void:
	var rows := energy_label.get_parent()
	var bottom: Control = $BottomCentre
	bottom.grow_horizontal = Control.GROW_DIRECTION_BOTH
	bottom.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_altar = PanelContainer.new()
	_altar.name = "Altar"
	_altar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_altar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	rows.add_child(_altar)
	rows.move_child(_altar, 0)
	var stack := VBoxContainer.new()
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_theme_constant_override("separation", 2)
	_altar.add_child(stack)
	_altar_top = HBoxContainer.new()
	_altar_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_altar_top.alignment = BoxContainer.ALIGNMENT_CENTER
	stack.add_child(_altar_top)
	# The blessings: four sockets, no backing of their own now — the altar is it.
	_ritual_row = PanelContainer.new()
	_ritual_row.name = "RitualBlessings"
	_ritual_row.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_ritual_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ritual_row.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	_sockets = HBoxContainer.new()
	_sockets.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ritual_row.add_child(_sockets)
	for i in RitualLedger.RUN_THRESHOLDS.size():
		var r := BlessingRune.new()
		r.custom_minimum_size = Vector2(RUNE_SIZE, RUNE_SIZE)
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_sockets.add_child(r)
		_runes.append(r)
	_altar_top.add_child(_ritual_row)
	_divider = Control.new()
	_divider.name = "Divider"
	_divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_divider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_divider.draw.connect(func() -> void: _draw_divider(_divider, true))
	_altar_top.add_child(_divider)
	# The energy: its line and bar; the bar's thresholds are marked on it.
	_energy_col = VBoxContainer.new()
	_energy_col.name = "Energy"
	_energy_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_energy_col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_altar_top.add_child(_energy_col)
	_altar_top.move_child(_energy_col, 0)
	_altar_top.move_child(_divider, 1)
	energy_label.reparent(_energy_col)
	energy_bar.reparent(_energy_col)
	energy_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	energy_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	energy_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	HudStyle.label(energy_label, HudStyle.EMBER_HOT, 20)
	var bar_styles := HudStyle.bar_styles(Color(0.86, 0.42, 0.14), HudStyle.EMBER_HOT)
	energy_bar.add_theme_stylebox_override("background", bar_styles[0])
	energy_bar.add_theme_stylebox_override("fill", bar_styles[1])
	_build_offering_receipt()
	_rule = Control.new()
	_rule.name = "Rule"
	_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rule.draw.connect(func() -> void: _draw_divider(_rule, false))
	stack.add_child(_rule)
	_xp = HudXpBar.new()
	_xp.name = "Experience"
	stack.add_child(_xp)
	# The action line takes visual priority over persistent progression but appears only
	# when an observer has a catch/throw state. A receipt can still use the toast API.
	_carry_plate = PanelContainer.new()
	_carry_plate.name = "ActionCue"
	_carry_plate.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_carry_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rows.add_child(_carry_plate)
	rows.move_child(_carry_plate, 0)
	carry_label.reparent(_carry_plate)
	carry_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_carry_plate.hide()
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
	_divider.visible = not slice
	_rule.visible = not slice
	_xp.visible = not slice
	for t in _ticks:
		t.visible = not slice
	_next_mark.visible = not slice
	_place_ticks()
	_refresh_ritual()

## A copper divider with a small diamond at its middle: upright between the sockets and the
## energy, level over the experience.
func _draw_divider(c: Control, upright: bool) -> void:
	var m := c.size * 0.5
	var col := Color(HudStyle.COPPER_DIM, 0.95)
	var s := 3.0 * _corner_k
	if upright:
		c.draw_line(Vector2(m.x, 2), Vector2(m.x, c.size.y - 2), col, 1.0)
	else:
		c.draw_line(Vector2(2 * _corner_k, m.y), Vector2(c.size.x - 2 * _corner_k, m.y), Color(col, 0.64), 1.0)
		return
	c.draw_colored_polygon(PackedVector2Array([m + Vector2(0, -s), m + Vector2(s, 0), m + Vector2(0, s), m + Vector2(-s, 0)]), HudStyle.COPPER)

## The rest in the same type: the carry line, the boss's plate and bar.
func _style_rest() -> void:
	HudStyle.label(carry_label, HudStyle.BONE, 16)
	HudStyle.label(boss_name, HudStyle.EMBER, 18)
	boss_panel.add_theme_stylebox_override("panel", HudStyle.Plate.new(Vector4(12, 7, 12, 7), 7.0))
	boss_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	boss_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	boss_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bar_styles := HudStyle.bar_styles(Color(0.78, 0.22, 0.16), HudStyle.EMBER)
	boss_bar.add_theme_stylebox_override("background", bar_styles[0])
	boss_bar.add_theme_stylebox_override("fill", bar_styles[1])

func _draw_next_mark() -> void:
	var c := Vector2(_next_mark.size.x * 0.5, _next_mark.size.y * 0.5)
	var r := 5.0 * _corner_k
	var pts := PackedVector2Array([c + Vector2(0, -r), c + Vector2(r, 0), c + Vector2(0, r), c + Vector2(-r, 0), c + Vector2(0, -r)])
	var col := HudStyle.VIOLET.lightened(0.25)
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
		var w := maxf(2.0, 2.0 * _corner_k)
		_ticks[i].position = Vector2(x - w * 0.5, (-3.0 if tall else -1.0) * _corner_k)
		_ticks[i].size = Vector2(w, energy_bar.size.y + (6.0 if tall else 2.0) * _corner_k)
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
	_carrying_cat = carrying
	if carrying:
		_miss_left = 0.0
		_catch_feedback_state = &"hidden"
	else:
		_offering_aim_state = &"hidden"
	_refresh_carry_text()

func _on_offering_aim_changed(state: StringName) -> void:
	# A player-owned observer may publish on the carry event before the HUD
	# receives that same event. Keep the latest state even if the line is hidden.
	_offering_aim_state = state if OFFERING_CARRY_TEXT.has(state) else &"hidden"
	_refresh_carry_text()

func _on_catch_feedback_changed(state: StringName) -> void:
	# The observer owns the live opportunity and the short miss timeout.
	# Latch events even if they precede the corresponding carry=false event.
	_catch_feedback_state = state if CATCH_TEXT.has(state) else &"hidden"
	if _catch_feedback_state == &"catching":
		_miss_left = 0.0
	_refresh_carry_text()

func _on_missed_throw(throw_run: int) -> void:
	# Only the actual landing can say this. No cue on release, snatch, death or failed prediction.
	if throw_run != RunState.run_number or not _offering_hunt or _hints_suppressed or _carrying_cat:
		return
	_miss_left = MISSED_THROW_S
	_refresh_carry_text()

func _refresh_carry_text() -> void:
	var playing := _offering_hunt and not _hints_suppressed
	var text := ""
	if _carrying_cat:
		text = OFFERING_CARRY_TEXT[_offering_aim_state if playing else &"hidden"]
	elif playing:
		text = CATCH_TEXT[_catch_feedback_state]
		if _miss_left > 0.0 and _catch_feedback_state in [&"hidden", &"ready", &"no_target"]:
			text = MISSED_THROW_TEXT
	if "{" in text: text = Hints.text(text)
	if carry_label.text != text:
		carry_label.text = text
	carry_label.visible = not text.is_empty()
	if _carry_plate != null:
		_carry_plate.visible = carry_label.visible
	var colour := HudStyle.BONE
	if playing:
		if (_carrying_cat and _offering_aim_state == &"lined_up") or (not _carrying_cat and _catch_feedback_state == &"ready"):
			colour = HudStyle.EMBER_HOT
		elif _carrying_cat and _offering_aim_state == &"adjust":
			colour = HudStyle.VIOLET
	carry_label.add_theme_color_override("font_color", colour)

func _on_boss_hp(hp: int, max_hp: int) -> void:
	boss_bar.max_value = float(max_hp)
	boss_bar.value = float(hp)

func _on_level_state(state_name: String) -> void:
	_on_receipt_phase(state_name)
	_offering_hunt = state_name == "HUNT"
	if not _offering_hunt:
		_miss_left = 0.0
		_offering_aim_state = &"hidden"
		_catch_feedback_state = &"hidden"
	_refresh_carry_text()
	_wave_phase.visible = state_name == "HUNT" and not RunState.is_slice()
	if _wave_phase.visible:
		_on_wave_phase("BUILDUP", 0)
	else:
		_fit_clock_plate()
	_cast_playing = state_name in ["HUNT", "BOSS_FIGHT"]
	_cast_plate.visible = _cast_playing and not _hints_suppressed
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

## Complete one receipt's main reward and any echo in the same existing toast.
## The two legacy sacrifice_effect events remain separate and keep their order;
## only a true combined receipt replaces the second line's intermediate toast.
func _on_offering_rewards(receipt: Dictionary) -> void:
	if receipt.get("run", -1) != RunState.run_number:
		return
	var id: Variant = receipt.get("id")
	if not (id is int) or RunState.ledger == null or not RunState.ledger.has_offering(id) \
			or _reward_receipts_seen.has(id):
		return
	_reward_receipts_seen[id] = true
	if not _reward_context():
		return
	var main := PackedStringArray()
	var echo := PackedStringArray()
	var echo_started := false
	for item in receipt.get("reward_labels", []):
		var label := String(item)
		if label.begins_with("THE PIT REMEMBERS: "):
			echo_started = true
		if echo_started:
			echo.append(_reward_line(label))
		else:
			main.append(_reward_line(label))
	if not main.is_empty() and not echo.is_empty():
		_show_reward_toast("  ·  ".join(main) + "\n" + "  ·  ".join(echo))

func _reward_context() -> bool:
	return _offering_hunt and not _hints_suppressed and not get_tree().paused

func _on_sacrifice_rewards(labels: Array) -> void:
	if not labels.is_empty() and _reward_context():
		_show_reward_toast("  ·  ".join(labels.map(_reward_line)))

# Receipt/event strings stay canonical for replay, tests and reward logic. Convert
# the two formatted heals and the echo wrapper only at their presentation boundary.
func _reward_line(value: Variant) -> String:
	var raw := String(value)
	const PREFIX := "THE PIT REMEMBERS: "
	if raw.begins_with(PREFIX):
		return tr("THE PIT REMEMBERS: %s") % _reward_line(raw.trim_prefix(PREFIX))
	for key in ["SPORE MEND  +%d HP", "WILD MAGIC  +%d HP"]:
		var prefix := String(key).get_slice("%d", 0)
		if raw.begins_with(prefix) and raw.ends_with(" HP"):
			var n := raw.trim_prefix(prefix).trim_suffix(" HP")
			if n.is_valid_int():
				return tr(key) % int(n)
	return tr(raw)

func _show_reward_toast(text: String) -> void:
	show_toast(text, 2.4)
	_reward_toast_active = true

func _clear_reward_toast() -> void:
	# Non-reward toasts (such as the standalone blessing-skipped signal) keep
	# their existing behavior. A receipt must not show through a modal or
	# survive into the next phase/run.
	if not _reward_toast_active:
		return
	_reward_toast_active = false
	if _toast_tween != null:
		_toast_tween.kill()
	_toast.modulate.a = 0.0

func _on_reward_phase(state: String) -> void:
	if state != "HUNT":
		_clear_reward_toast()

func _on_reward_pause(paused: bool) -> void:
	if paused:
		_miss_left = 0.0
		_refresh_carry_text()
		_clear_reward_toast()

func _reset_reward_toast() -> void:
	_reward_receipts_seen.clear()
	_clear_reward_toast()

## A smaller line for reward effects, below the rare-cat announcement.
func show_toast(text: String, seconds: float) -> void:
	_reward_toast_active = false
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

## For tests: no wave indicator outside the hunt or in SLICE.
func wave_phase_text() -> String:
	return _wave_phase.text if _wave_phase.visible else ""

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
	_carrying_cat = false
	_catch_feedback_state = &"hidden"
	_offering_aim_state = &"hidden"
	_refresh_carry_text()
	var shade := ColorRect.new()
	shade.name = "DefeatShade"
	shade.color = Color(0.0, 0.0, 0.0, 0.0)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	move_child(shade, banner.get_index())   # under the banner, over everything else
	create_tween().tween_property(shade, "color:a", 0.55, 0.8)
	_set_banner(tr(DEFEAT_LINE) + "\n\n" + tr("R — restart"))

func _set_banner(text: String) -> void:
	banner.text = text
	banner.modulate.a = 1.0
