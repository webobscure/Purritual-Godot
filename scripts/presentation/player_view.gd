class_name PlayerView
extends Node3D
## Presentation for the cultist.
##
## The player script calls `set_pose()` once per frame with what it is doing; everything
## visual happens here. No gameplay decision reads a bone, a mesh or an animation clip.

const POSE_IDLE := "idle"
const POSE_MOVE := "move"
const POSE_DASH := "dash"
const POSE_ATTACK := "attack"
const POSE_CARRY := "carry"

var _pose: String = POSE_IDLE
var _speed01: float = 0.0
var _carrying: bool = false
var _t: float = 0.0
var _attack_t: float = 0.0

var _body: Node3D
var _hood: Node3D
var _arm_l: Node3D
var _arm_r: Node3D
var _leg_l: Node3D
var _leg_r: Node3D
var _eyes: Array[MeshInstance3D] = []
var _eye_materials: Array[StandardMaterial3D] = []
var _glow: OmniLight3D

func _ready() -> void:
	_build()

func set_pose(pose: String, speed01: float = 0.0, carrying: bool = false) -> void:
	_pose = pose
	_speed01 = clampf(speed01, 0.0, 1.0)
	_carrying = carrying

## Fired by the player when an attack starts; drives a one-shot arm swing.
func trigger_attack() -> void:
	_attack_t = 1.0

func _process(delta: float) -> void:
	_t += delta
	if _attack_t > 0.0:
		_attack_t = maxf(0.0, _attack_t - delta * 5.0)

	match _pose:
		POSE_IDLE: _anim_idle(delta)
		POSE_MOVE: _anim_move(delta)
		POSE_DASH: _anim_dash(delta)
		_: _anim_idle(delta)

	if _carrying:
		_apply_carry(delta)
	if _attack_t > 0.0:
		_apply_attack(delta)

	# The eyes pulse faintly at rest and burn brighter the faster the cultist moves —
	# the cheapest possible "this thing is alive" signal from a top-down camera.
	var energy: float = 2.6 + _speed01 * 2.2 + sin(_t * 2.3) * 0.35
	for mat in _eye_materials:
		mat.emission_energy_multiplier = energy
	if _glow != null:
		_glow.light_energy = 0.65 + _speed01 * 0.5

func _anim_idle(delta: float) -> void:
	var b := sin(_t * 1.8)
	_body.position.y = b * 0.018
	_body.rotation.z = lerpf(_body.rotation.z, 0.0, 8.0 * delta)
	_hood.rotation.x = lerpf(_hood.rotation.x, sin(_t * 1.1) * 0.04, 6.0 * delta)
	_leg_l.rotation.x = lerpf(_leg_l.rotation.x, 0.0, 8.0 * delta)
	_leg_r.rotation.x = lerpf(_leg_r.rotation.x, 0.0, 8.0 * delta)
	if not _carrying:
		_arm_l.rotation.x = lerpf(_arm_l.rotation.x, 0.0, 8.0 * delta)
		_arm_r.rotation.x = lerpf(_arm_r.rotation.x, 0.0, 8.0 * delta)

func _anim_move(delta: float) -> void:
	var rate: float = 7.0 + _speed01 * 7.0
	var swing: float = 0.30 + _speed01 * 0.45
	_leg_l.rotation.x = sin(_t * rate) * swing
	_leg_r.rotation.x = sin(_t * rate + PI) * swing
	if not _carrying:
		_arm_l.rotation.x = sin(_t * rate + PI) * swing * 0.6
		_arm_r.rotation.x = sin(_t * rate) * swing * 0.6
	# A little bob, and the hood trails the motion.
	_body.position.y = absf(sin(_t * rate)) * (0.02 + _speed01 * 0.035)
	_hood.rotation.x = lerpf(_hood.rotation.x, -0.10 - _speed01 * 0.12, 8.0 * delta)

func _anim_dash(delta: float) -> void:
	# Hard forward lean, arms swept back, legs together. Reads instantly as "committed".
	_body.rotation.x = lerpf(_body.rotation.x, -0.34, 18.0 * delta)
	_hood.rotation.x = lerpf(_hood.rotation.x, -0.30, 18.0 * delta)
	_arm_l.rotation.x = lerpf(_arm_l.rotation.x, 0.95, 18.0 * delta)
	_arm_r.rotation.x = lerpf(_arm_r.rotation.x, 0.95, 18.0 * delta)
	_leg_l.rotation.x = lerpf(_leg_l.rotation.x, -0.35, 18.0 * delta)
	_leg_r.rotation.x = lerpf(_leg_r.rotation.x, 0.25, 18.0 * delta)
	_body.position.y = lerpf(_body.position.y, 0.05, 12.0 * delta)

func _apply_carry(delta: float) -> void:
	# Both arms up and forward, holding something that does not want to be held.
	var strain := sin(_t * 4.2) * 0.06
	_arm_l.rotation.x = lerpf(_arm_l.rotation.x, -1.15 + strain, 10.0 * delta)
	_arm_r.rotation.x = lerpf(_arm_r.rotation.x, -1.15 - strain, 10.0 * delta)
	_body.rotation.x = lerpf(_body.rotation.x, 0.07, 8.0 * delta)

func _apply_attack(delta: float) -> void:
	# One-shot overhead swing on the right arm, decaying back.
	var swing := sin(_attack_t * PI)
	_arm_r.rotation.x = lerpf(_arm_r.rotation.x, -2.1 * swing, 22.0 * delta)
	_body.rotation.y = lerpf(_body.rotation.y, -0.28 * swing, 18.0 * delta)

func _build() -> void:
	var robe := Palette.PLAYER_ROBE
	var robe_light := Palette.PLAYER_ROBE_LIGHT
	var trim := Palette.PLAYER_TRIM

	_body = Node3D.new()
	_body.name = "Body"
	add_child(_body)

	# Short legs on pivots.
	_leg_l = Node3D.new(); _body.add_child(_leg_l); _leg_l.position = Vector3(-0.105, 0.30, 0)
	_leg_r = Node3D.new(); _body.add_child(_leg_r); _leg_r.position = Vector3(0.105, 0.30, 0)
	Stylized.place(_leg_l, Stylized.capsule(0.070, 0.30, robe), Vector3(0, -0.15, 0))
	Stylized.place(_leg_r, Stylized.capsule(0.070, 0.30, robe), Vector3(0, -0.15, 0))

	# Small tapered body.
	Stylized.place(_body, Stylized.cylinder(0.215, 0.285, 0.54, robe), Vector3(0, 0.57, 0))
	# Belt, the one warm accent at ground level.
	Stylized.place(_body, Stylized.torus(0.225, 0.275, trim, 0.7), Vector3(0, 0.36, 0))

	# Tiny arms on pivots at the shoulders.
	_arm_l = Node3D.new(); _body.add_child(_arm_l); _arm_l.position = Vector3(-0.235, 0.74, 0)
	_arm_r = Node3D.new(); _body.add_child(_arm_r); _arm_r.position = Vector3(0.235, 0.74, 0)
	Stylized.place(_arm_l, Stylized.capsule(0.055, 0.30, robe_light), Vector3(0, -0.15, 0), Vector3.ONE, Vector3(0, 0, -0.30))
	Stylized.place(_arm_r, Stylized.capsule(0.055, 0.30, robe_light), Vector3(0, -0.15, 0), Vector3.ONE, Vector3(0, 0, 0.30))

	# A small dagger in the attacking hand. A child of the pivot the swing itself rotates,
	# so it follows every existing pose for free and needs no new animation state.
	var dagger := Node3D.new()
	dagger.name = "Dagger"
	_arm_r.add_child(dagger)
	dagger.position = Vector3(0, -0.28, 0)
	Stylized.place(dagger, Stylized.cylinder(0.022, 0.026, 0.09, robe), Vector3(0, -0.045, 0))
	Stylized.place(dagger, Stylized.box(Vector3(0.10, 0.018, 0.018), trim), Vector3(0, -0.09, 0))
	Stylized.place(dagger, Stylized.cylinder(0.030, 0.002, 0.22, trim), Vector3(0, -0.20, 0), Vector3(0.5, 1.0, 1.0))

	# Big hood on its own pivot — the dominant top-down silhouette.
	_hood = Node3D.new()
	_hood.name = "Hood"
	_body.add_child(_hood)
	_hood.position = Vector3(0, 0.98, 0)
	Stylized.place(_hood, Stylized.sphere(0.305, robe_light, 14, 18), Vector3(0, 0, -0.02), Vector3(1.0, 0.95, 1.05))
	Stylized.place(_hood, Stylized.cone(0.29, 0.36, robe_light), Vector3(0, 0.23, 0.03))
	# A small brim, so the hood reads as a hood and not a ball from above.
	Stylized.place(_hood, Stylized.cylinder(0.33, 0.26, 0.07, robe), Vector3(0, -0.03, -0.09), Vector3.ONE, Vector3(0.28, 0, 0))
	# Dark face cavity.
	Stylized.place(_hood, Stylized.sphere(0.20, Color(0.02, 0.02, 0.035)), Vector3(0, -0.02, -0.17), Vector3(1.0, 0.85, 0.6))

	# Two glowing eyes, kept from the first pass. The only bright thing on the player.
	for side in [-1.0, 1.0]:
		var eye := Stylized.sphere(0.038, Palette.PLAYER_EYES, 8, 10)
		var mat := Stylized.unique_emissive(Palette.PLAYER_EYES, 2.8)
		eye.material_override = mat
		_eye_materials.append(mat)
		_eyes.append(eye)
		Stylized.place(_hood, eye, Vector3(0.084 * side, 0.0, -0.265))

	# Contact shadow, so the cultist is planted on the ground rather than floating.
	var shadow := BlobShadow.create(0.42, 0.6)
	add_child(shadow)
	shadow.position = Vector3(0, 0.05, 0)

	# Personal light so the player separates from a dark floor without lighting the map.
	_glow = OmniLight3D.new()
	_glow.light_color = Palette.PLAYER_EYES
	_glow.light_energy = 0.65
	_glow.omni_range = 3.4
	_glow.shadow_enabled = false
	_hood.add_child(_glow)
	_glow.position = Vector3(0, 0.0, -0.2)
