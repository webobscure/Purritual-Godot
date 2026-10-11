class_name LevelUpScreen
extends CanvasLayer
## The choice at a level-up: the game pauses (Pause, reason "level_up"), three cards come
## up, the player takes one (click, or 1 / 2 / 3), it is applied, and the game goes on.
## ESC does nothing here: a choice cannot be skipped for free.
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

var offers: Array = []
## Who decides when it opens (Stage D1): with a ModalDirector bound, this screen never opens
## itself — the director asks wants_open() and calls open(), so it and the Ritual Blessing
## screen take turns under one rule. Without one it keeps its own C1 rule.
var director: Node = null
var _open: bool = false
var _state: String = ""
var _state_time: float = 0.0
var _root: Control
var _row: HBoxContainer
var _heading: Label
var _cards: Array[Button] = []

func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	Events.level_state_changed.connect(_on_level_state)
	_build()
	_root.visible = false

func is_open() -> bool:
	return _open

func _on_level_state(s: String) -> void:
	_state = s
	_state_time = 0.0
	if s in ["DEFEAT", "VICTORY"]:
		RunState.experience.drop_pending()
		if _open:
			_close()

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
	if not _open:
		_open = true
		Pause.request(&"level_up")
	_root.visible = true
	_heading.text = "LEVEL %d" % level
	for i in _cards.size():
		var card := _cards[i]
		card.visible = i < offers.size()
		if card.visible:
			_fill(card, offers[i], i)

func _close() -> void:
	var was_open := _open
	_open = false
	offers = []
	_root.visible = false
	# The next window, if one is waiting, opens before this one lets go of the pause: no
	# tick of play between two choices.
	if was_open and director != null:
		director.handoff(self)
	Pause.release(&"level_up")

## Takes card `index` (0-based). Ignored if there is no such card or the screen is shut.
func choose(index: int) -> void:
	if not _open or index < 0 or index >= offers.size():
		return
	var d: UpgradeDefinition = offers[index]
	offers = []
	RunState.upgrades.take(d)
	chosen.emit(d.id)
	_next()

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
			# Everything but the restart and the debug view stays here — ESC included.
			get_viewport().set_input_as_handled()

# --- look ---------------------------------------------------------------------------------------

func _build() -> void:
	_root = Control.new()
	_root.name = "LevelUp"
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)
	var shade := ColorRect.new()
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0.03, 0.01, 0.07, 0.8)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(shade)
	var centre := CenterContainer.new()
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(centre)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 26)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	centre.add_child(column)
	_heading = Label.new()
	_heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_heading.add_theme_font_size_override("font_size", 44)
	_heading.add_theme_color_override("font_color", Color(1.0, 0.62, 0.25))
	_heading.add_theme_constant_override("outline_size", 8)
	_heading.add_theme_color_override("font_outline_color", Color(0.12, 0.04, 0.0, 0.9))
	column.add_child(_heading)
	var sub := Label.new()
	# Stage D1: the pit's gifts are the Ritual Blessings now; a level is the cultist's own.
	sub.text = "YOUR POWER GROWS.  CHOOSE ONE."
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 18)
	sub.add_theme_color_override("font_color", Color(0.82, 0.74, 0.98))
	column.add_child(sub)
	_row = HBoxContainer.new()
	_row.add_theme_constant_override("separation", 34)
	_row.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_child(_row)
	for i in 3:
		var card := _make_card(i)
		_row.add_child(card)
		_cards.append(card)

func _make_card(index: int) -> Button:
	var b := Button.new()
	b.name = "Card%d" % (index + 1)
	b.custom_minimum_size = Vector2(300, 410)
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(func() -> void: choose(index))
	var box := VBoxContainer.new()
	box.name = "Box"
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.offset_left = 22
	box.offset_right = -22
	box.offset_top = 18
	box.offset_bottom = -18
	box.add_theme_constant_override("separation", 12)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(box)
	for n in ["Rarity", "Icon", "Title", "Level", "Text", "Key"]:
		var node: Control
		if n == "Icon":
			var holder := CenterContainer.new()
			holder.name = "IconHolder"
			holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var ic := UpgradeIcon.new()
			ic.name = "Icon"
			holder.add_child(ic)
			node = holder
		else:
			var l := Label.new()
			l.name = n
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			l.mouse_filter = Control.MOUSE_FILTER_IGNORE
			node = l
		box.add_child(node)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(spacer)
	box.move_child(spacer, 5)
	return b

func _fill(card: Button, d: UpgradeDefinition, index: int) -> void:
	var col: Color = RARITY_COLOURS[d.rarity]
	for state in ["normal", "hover", "pressed"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.1, 0.05, 0.17, 0.97) if state == "normal" else Color(0.16, 0.08, 0.26, 0.98)
		sb.border_color = col if state != "normal" else Color(col, 0.75)
		sb.set_border_width_all(4 if state != "normal" else 3)
		sb.set_corner_radius_all(14)
		sb.shadow_color = Color(col, 0.35 if state != "normal" else 0.18)
		sb.shadow_size = 14
		card.add_theme_stylebox_override(state, sb)
	var box := card.get_node("Box")
	var owned := RunState.upgrades.level_of(d.id)
	var rarity: Label = box.get_node("Rarity")
	rarity.text = RARITY_NAMES[d.rarity] + ("  ·  WEAPON" if d.category == UpgradeDefinition.Category.WEAPON else "")
	rarity.add_theme_font_size_override("font_size", 15)
	rarity.add_theme_color_override("font_color", col)
	var icon: UpgradeIcon = box.get_node("IconHolder/Icon")
	icon.icon = d.icon
	icon.colour = col.lerp(Color(1.0, 0.62, 0.25), 0.25)
	icon.queue_redraw()
	var title: Label = box.get_node("Title")
	title.text = d.title
	title.add_theme_font_size_override("font_size", 27)
	title.add_theme_color_override("font_color", Color(0.98, 0.94, 1.0))
	var lv: Label = box.get_node("Level")
	lv.text = "NEW" if owned == 0 else "LEVEL %d  >  %d" % [owned, owned + 1]
	lv.add_theme_font_size_override("font_size", 16)
	lv.add_theme_color_override("font_color", Color(1.0, 0.62, 0.25) if owned == 0 else Color(0.8, 0.74, 0.95))
	var text: Label = box.get_node("Text")
	text.text = d.describe(owned)
	text.add_theme_font_size_override("font_size", 19)
	text.add_theme_color_override("font_color", Color(0.86, 0.82, 0.94))
	var key: Label = box.get_node("Key")
	key.text = "[ %d ]" % (index + 1)
	key.add_theme_font_size_override("font_size", 18)
	key.add_theme_color_override("font_color", Color(col, 0.9))
