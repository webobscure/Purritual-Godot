extends StaticBody3D
const Hints := preload("res://scripts/ui/input_hints.gd")
## A non-hostile slate on a ritual lectern. Only the shipped dagger hitbox and ritual
## fan can light its engravings; aiming, cooldown and damage stay with the real player.
## No Enemy / boss groups, serial, death handler, reward, XP or persistent state.
const MARK_SECONDS := 4.0
const READ_RADIUS := 5.8
const AMBER := Color("#ffc37a")
const MINT := Color("#94efe1")
const SLATE := Color("#545069")
const BASALT := Color("#292839")
const BRASS := Color("#a87e54")

@onready var health: Health = $Health
var dagger_mark: Node3D
var cast_mark: Node3D
var sign := Label3D.new()
var _player: Node3D
var _dagger_left := 0.0
var _cast_left := 0.0

func _ready() -> void:
	_build_lectern()
	_build_footings()
	_build_sign()
	health.default_impact.connect(AudioManager.play_enemy_impact)
	health.damaged.connect(_restore_slate)
	# Defer until the sibling Player has built its actual cast and attack area.
	_bind_player.call_deferred()

func _bind_player() -> void:
	_player = get_node_or_null("../Player") as Node3D
	if not is_instance_valid(_player) or not is_instance_valid(_player.ritual_cast):
		return
	var body := ($Collision.shape as CylinderShape3D)
	_player.ritual_cast.set_practice_receiver(health, body.radius)
	_player.attack_area.hit_landed.connect(_on_dagger_hit)
	_player.ritual_cast.markable_hit.connect(_on_cast_hit)

func _restore_slate(_amount: int, _remaining: int, _source: Node) -> void:
	# Synchronous after real Health acceptance and before Health checks for death.
	# Unlimited practice, even a lethal hit; never emits a fabricated kill or heal.
	health.hp = health.max_hp

func _on_dagger_hit(target: Node, _amount: int) -> void:
	if target == $Hurtbox:
		_dagger_left = MARK_SECONDS
		dagger_mark.show()

func _on_cast_hit(target: Node3D, run: int) -> void:
	if target == self and run == RunState.run_number:
		_cast_left = MARK_SECONDS
		cast_mark.show()

func _physics_process(dt: float) -> void:
	_dagger_left = maxf(0.0, _dagger_left - dt)
	_cast_left = maxf(0.0, _cast_left - dt)
	dagger_mark.visible = _dagger_left > 0.0
	cast_mark.visible = _cast_left > 0.0
	sign.visible = is_instance_valid(_player) and _player.global_position.distance_squared_to(global_position) <= READ_RADIUS * READ_RADIUS

func _build_sign() -> void:
	sign.name = "PracticeInscription"
	sign.font = RitualCard.serif()
	sign.font_size = 30
	sign.pixel_size = 0.012
	sign.outline_size = 7
	sign.outline_modulate = BASALT
	sign.modulate = Color("#f3e8cc")
	sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sign.position = Vector3(0, 2.45, 0)
	sign.hide()
	add_child(sign)
	_refresh_sign()
	Language.changed.connect(_refresh_sign)
	Hints.watch_changes(_refresh_sign)

func _refresh_sign() -> void:
	sign.text = Hints.text("{attack_mouse} · dagger up close\n{cast_mouse} · magic from afar")

func _build_lectern() -> void:
	# Broad stepped footing, a wrapped stem, and a slate tablet leaning toward the
	# fixed elevated camera. Its face, not the player or the floor, holds the marks.
	_piece(self, Resources.cylinder(0.49, 0.62, 0.16, 8), BASALT, Vector3.UP * 0.08)
	_piece(self, Resources.cylinder(0.28, 0.44, 0.14, 8), SLATE, Vector3.UP * 0.23)
	_piece(self, Resources.cylinder(0.11, 0.18, 0.70, 6), BRASS, Vector3.UP * 0.63)
	for y in [0.48, 0.70]:
		_piece(self, Resources.cylinder(0.16, 0.16, 0.075, 8), BASALT, Vector3.UP * y)
	var face := Node3D.new()
	face.name = "Slate"
	face.position = Vector3(0, 1.23, 0)
	face.rotation_degrees.x = -23.0
	add_child(face)
	var rim := _piece(face, Resources.cylinder(0.63, 0.66, 0.13, 8), BRASS, Vector3.ZERO)
	rim.rotation_degrees.x = 90.0
	var stone := _piece(face, Resources.cylinder(0.56, 0.60, 0.11, 8), SLATE, Vector3.BACK * 0.09)
	stone.rotation_degrees.x = 90.0
	# The small dark divider remains unlit. Only an accepted strike paints a rune.
	_piece(face, Resources.box(Vector3(0.025, 0.63, 0.018)), BASALT, Vector3.BACK * 0.155)
	dagger_mark = Node3D.new()
	dagger_mark.name = "DaggerNotches"
	face.add_child(dagger_mark)
	dagger_mark.position = Vector3(-0.25, 0, 0.17)
	for x in [-0.066, 0.066]:
		var cut := _piece(dagger_mark, Resources.box(Vector3(0.055, 0.35, 0.026)), AMBER, Vector3.RIGHT * x, true)
		cut.rotation_degrees.z = -21.0
	dagger_mark.hide()
	cast_mark = Node3D.new()
	cast_mark.name = "RitualDiamond"
	face.add_child(cast_mark)
	cast_mark.position = Vector3(0.25, 0, 0.17)
	for x in [-1, 1]:
		for y in [-1, 1]:
			var edge := _piece(cast_mark, Resources.box(Vector3(0.044, 0.22, 0.028)), MINT,
					Vector3(0.073 * x, 0.073 * y, 0.0), true)
			edge.rotation_degrees.z = 45.0 * x * y
	cast_mark.hide()

## Example places to stand, not pretend hit volumes. The warm pair is inside actual
## dagger reach; the jade diamond is outside it but inside the true ritual sector.
func _build_footings() -> void:
	var near := Marker3D.new()
	near.name = "NearFooting"
	near.position = Vector3(0, 0.035, 1.35)
	add_child(near)
	for x in [-0.11, 0.11]:
		var line := _piece(near, Resources.box(Vector3(0.10, 0.025, 0.48)), Color("#b58c5d"), Vector3.RIGHT * x)
		line.rotation_degrees.y = 22.0
	var far := Marker3D.new()
	far.name = "FarFooting"
	far.position = Vector3(0, 0.035, 4.0)
	add_child(far)
	for x in [-1, 1]:
		for z in [-1, 1]:
			var edge := _piece(far, Resources.box(Vector3(0.08, 0.025, 0.37)), Color("#71afaa"),
					Vector3(0.12 * x, 0.0, 0.12 * z))
			edge.rotation_degrees.y = -45.0 * x * z

func _piece(parent: Node3D, mesh: Mesh, tint: Color, at: Vector3, lit := false) -> MeshInstance3D:
	var piece := MeshInstance3D.new()
	piece.mesh = mesh
	piece.material_override = Resources.emissive(tint, 1.3) if lit else Resources.material(tint)
	piece.position = at
	parent.add_child(piece)
	return piece
