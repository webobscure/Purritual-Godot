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

func _ready() -> void:
	boss_panel.visible = false
	carry_label.visible = false
	banner.text = ""
	hints.text = "WASD move    E grab / throw    SPACE attack    SHIFT dash"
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
	_on_energy(0, Balance.RITUAL_TARGET)

func _process(delta: float) -> void:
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
