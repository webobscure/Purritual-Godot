extends Node3D
## D20 ordinary RUN, world-only guide. The four physical floor junctions live
## in the batched world plan; these retained labels name the actual district &
## neighbouring loop routes when the player approaches. No HUD layer, action,
## new modal or combat affordance. Only one crossroads is close enough to read.
const READ_RADIUS := 7.0
const LABEL_FONT := 27
const PIXEL_SIZE := 0.011
const RISK := {
	WorldLayout.FOREST: "FERAL AMBUSHES",
	WorldLayout.SWAMP: "CAT THIEVES",
	WorldLayout.GRAVEYARD: "RANGED CULTISTS",
	WorldLayout.RUINS: "LUNGES + VOLLEYS",
}
const SHORT := {
	WorldLayout.FOREST: "FOREST",
	WorldLayout.SWAMP: "SWAMP",
	WorldLayout.GRAVEYARD: "GRAVEYARD",
	WorldLayout.RUINS: "RUINS",
}
var layout: WorldLayout
var labels: Array[Label3D] = []
var _player: Node3D
var _phase := "INTRO"

func _ready() -> void:
	for site in layout.crossroads:
		var at: Vector2 = site["at"]
		var id: StringName = site["zone"]
		var district: Dictionary = layout.zone(id)
		var label := Label3D.new()
		label.name = "Crossroad_%s" % id
		label.font = RitualCard.serif()
		label.pixel_size = PIXEL_SIZE
		label.outline_size = 7
		label.outline_modulate = Color(0.04, 0.035, 0.055)
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		# Grow upward from the sign, not downward over the cat or cultist.
		label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		label.no_depth_test = false
		label.modulate = (district["accent"] as Color).lerp(Color("f0dfc0"), 0.58)
		add_child(label)
		# Off-centre from the walkable inlay so it doesn't cover the player.
		var outward := at.normalized()
		var offset := at + outward * 1.2
		label.position = Vector3(offset.x, 2.8, offset.y)
		label.hide()
		labels.append(label)
	_refresh_signs()
	Language.changed.connect(_refresh_signs)
	Accessibility.text_size_changed.connect(_refresh_signs)
	Events.level_state_changed.connect(_on_phase)
	Events.player_died.connect(_close)
	RunState.run_started.connect(_close)
	set_physics_process(false)

func _refresh_signs() -> void:
	for i in labels.size():
		var site: Dictionary = layout.crossroads[i]
		var id: StringName = site["zone"]
		labels[i].font_size = Accessibility.type_px(LABEL_FONT)
		labels[i].text = tr("%s\n%s\nLOOP: %s / %s") % [tr(layout.zone(id)["name"]), tr(RISK[id]), tr(SHORT[site["from"]]), tr(SHORT[site["to"]])]

func _on_phase(state: String) -> void:
	_phase = state
	set_physics_process(state == "HUNT")
	if state != "HUNT":
		_close()

func _close() -> void:
	for label in labels:
		label.hide()
	set_physics_process(false)

func _physics_process(_dt: float) -> void:
	if not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as Node3D
	if _player == null:
		return
	for i in labels.size():
		var at: Vector2 = layout.crossroads[i]["at"]
		var distance := Vector2(_player.global_position.x - at.x, _player.global_position.z - at.y).length()
		labels[i].visible = _phase == "HUNT" and distance <= READ_RADIUS
