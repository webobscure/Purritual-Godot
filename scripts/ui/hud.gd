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
var _toast: Label
var _toast_tween: Tween
## A rare cat's arrival gets its own line, high up: the centre banner would sit on the
## player and the beacon that points the way.
var _announce: Label
var _announce_tween: Tween
## RUN's clock, top right: how long the hunt has run (WaveDirector.run_time).
var _clock: Label
## Level and experience, under the HP (RUN only).
var _level_label: Label
var _xp_bar: ColorRect
var _xp_fill: ColorRect
const XP_BAR_WIDTH := 210.0

func _ready() -> void:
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
	Events.sacrifice_effect.connect(func(labels: Array) -> void: show_toast("  ·  ".join(labels), 2.4))
	Events.cat_escaped.connect(func(_cat: Node3D) -> void: show_toast("SLIPPED AWAY!", 0.9))
	_on_energy(0, RunState.ritual_target())

func _process(delta: float) -> void:
	if _xp_bar.visible and RunState.experience != null:
		var ex := RunState.experience
		_level_label.text = "LV %d" % ex.level
		_xp_fill.size.x = XP_BAR_WIDTH * clampf(float(ex.xp) / float(maxi(1, ex.to_next())), 0.0, 1.0)
	if _clock.visible:
		var director := get_tree().get_first_node_in_group("wave_director")
		var t: float = director.run_time if director != null else 0.0
		_clock.text = "%02d:%02d" % [int(t) / 60, int(t) % 60]
	if _hint_left > 0.0:
		_hint_left -= delta
		hints.modulate.a = clampf(_hint_left / 2.0, 0.0, 1.0)
		if _hint_left <= 0.0:
			hints.visible = false

func _on_player_hp(hp: int, max_hp: int) -> void:
	hp_label.text = "HP  %d / %d" % [hp, max_hp]

func _on_energy(energy: int, target: int) -> void:
	energy_label.text = "RITUAL ENERGY  %d / %d" % [energy, target]
	energy_bar.max_value = float(target)
	energy_bar.value = float(energy)

func _on_carry(carrying: bool) -> void:
	carry_label.visible = carrying
	carry_label.text = "CARRYING CAT    E to throw"

func _on_boss_hp(hp: int, max_hp: int) -> void:
	boss_bar.max_value = float(max_hp)
	boss_bar.value = float(hp)

func _on_level_state(state_name: String) -> void:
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
	"end": "VERTICAL SLICE COMPLETE\n\nR — restart",
}

func _on_victory_beat(beat: String) -> void:
	if VICTORY_LINES.has(beat):
		_set_banner(VICTORY_LINES[beat])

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
