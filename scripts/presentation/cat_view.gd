class_name CatView
extends Node3D
## Presentation for an ordinary cat.
##
## Builds the placeholder body and animates it procedurally.
##
## The game no longer uses this: `cat.gd` spawns `CatModelView`, which drives the rigged
## COMMON CAT model through the same `set_pose()` seam. This is kept as the comparison
## half of `scenes/dev/common_cat_model_review.tscn` — judging the model against what it
## replaced needs the thing it replaced.

## Pose names come from CatPose so this and the rigged view cannot drift apart.
const POSE_IDLE := CatPose.IDLE
const POSE_WALK := CatPose.WALK
const POSE_RUN := CatPose.RUN
const POSE_ALERT := CatPose.ALERT
const POSE_TIRED := CatPose.TIRED
const POSE_CARRIED := CatPose.CARRIED
const POSE_THROWN := CatPose.THROWN

var _pose: String = POSE_IDLE
var _speed01: float = 0.0
var _t: float = 0.0

var _body: Node3D
var _head: Node3D
var _tail: Node3D
var _ears: Array[Node3D] = []
var _legs: Array[Node3D] = []

func _ready() -> void:
	_build()

## `speed01` is 0..1 of top speed. The cat passes it so walk and run share one clip.
func set_pose(pose: String, speed01: float = 0.0) -> void:
	_pose = pose
	_speed01 = clampf(speed01, 0.0, 1.0)

func _process(delta: float) -> void:
	_t += delta
	match _pose:
		POSE_IDLE: _anim_idle(delta)
		POSE_WALK, POSE_RUN: _anim_move(delta)
		POSE_ALERT: _anim_alert(delta)
		POSE_TIRED: _anim_tired(delta)
		POSE_CARRIED: _anim_carried(delta)
		POSE_THROWN: _anim_thrown(delta)

func _lerp_to(node: Node3D, pos: Vector3, rot: Vector3, k: float) -> void:
	node.position = node.position.lerp(pos, k)
	node.rotation = node.rotation.lerp(rot, k)

func _anim_idle(delta: float) -> void:
	# Breathing: the whole body swells very slightly.
	var b := sin(_t * 2.1)
	_body.scale = Vector3(1.0 + b * 0.012, 1.0 - b * 0.016, 1.0 + b * 0.012)
	_lerp_to(_head, Vector3(0, 0.28, -0.17), Vector3(sin(_t * 0.7) * 0.05, sin(_t * 0.43) * 0.22, 0), 6.0 * delta)
	# A slow, lazy tail sway.
	_tail.rotation.z = sin(_t * 1.1) * 0.20
	_tail.rotation.x = -0.45
	for i in range(_legs.size()):
		_legs[i].rotation.x = 0.0
	for ear in _ears:
		ear.rotation.x = lerpf(ear.rotation.x, 0.0, 6.0 * delta)

func _anim_move(delta: float) -> void:
	var rate: float = 6.0 + _speed01 * 9.0
	var swing: float = 0.35 + _speed01 * 0.5
	for i in range(_legs.size()):
		# Diagonal pairs, so it reads as a trot rather than a hop.
		var phase: float = PI if (i == 0 or i == 3) else 0.0
		_legs[i].rotation.x = sin(_t * rate + phase) * swing
	var bounce: float = absf(sin(_t * rate)) * (0.015 + _speed01 * 0.03)
	_body.position.y = bounce
	_body.scale = Vector3.ONE
	_tail.rotation.z = sin(_t * rate * 0.5) * (0.25 + _speed01 * 0.35)
	_tail.rotation.x = -0.45 - _speed01 * 0.45
	_lerp_to(_head, Vector3(0, 0.28, -0.17), Vector3(-_speed01 * 0.12, 0, 0), 8.0 * delta)

func _anim_alert(delta: float) -> void:
	# Frozen, head up, ears pinned forward, tail stiff. The tell before it bolts.
	_body.scale = _body.scale.lerp(Vector3(1.0, 1.06, 0.96), 10.0 * delta)
	_body.position.y = lerpf(_body.position.y, 0.02, 10.0 * delta)
	_lerp_to(_head, Vector3(0, 0.31, -0.19), Vector3(-0.18, 0, 0), 12.0 * delta)
	_tail.rotation.x = lerpf(_tail.rotation.x, -1.15, 10.0 * delta)
	_tail.rotation.z = lerpf(_tail.rotation.z, 0.0, 10.0 * delta)
	for ear in _ears:
		ear.rotation.x = lerpf(ear.rotation.x, -0.22, 10.0 * delta)

func _anim_tired(delta: float) -> void:
	# Heavy breathing, head low, ears back.
	var b := sin(_t * 6.5)
	_body.scale = Vector3(1.0 + b * 0.04, 1.0 - b * 0.05, 1.0 + b * 0.04)
	_body.position.y = lerpf(_body.position.y, -0.02, 6.0 * delta)
	_lerp_to(_head, Vector3(0, 0.24, -0.17), Vector3(0.16, 0, 0), 6.0 * delta)
	_tail.rotation.x = lerpf(_tail.rotation.x, -0.15, 6.0 * delta)
	_tail.rotation.z = sin(_t * 2.0) * 0.08
	for ear in _ears:
		ear.rotation.x = lerpf(ear.rotation.x, 0.42, 6.0 * delta)
	for leg in _legs:
		leg.rotation.x = lerpf(leg.rotation.x, 0.0, 6.0 * delta)

func _anim_carried(delta: float) -> void:
	# Dangling and wriggling, tail whipping — visibly unhappy about it.
	var w := sin(_t * 5.0)
	_body.rotation.z = w * 0.16
	_body.position.y = sin(_t * 3.2) * 0.04
	_body.scale = Vector3.ONE
	_lerp_to(_head, Vector3(0, 0.28, -0.17), Vector3(0.1, sin(_t * 3.7) * 0.35, 0), 8.0 * delta)
	_tail.rotation.z = sin(_t * 7.0) * 0.6
	_tail.rotation.x = -0.25
	for i in range(_legs.size()):
		_legs[i].rotation.x = sin(_t * 6.0 + float(i)) * 0.45

func _anim_thrown(delta: float) -> void:
	# Splayed legs, tail streaming. The rotation itself is applied by the cat's motion code.
	for leg in _legs:
		leg.rotation.x = lerpf(leg.rotation.x, -0.55, 8.0 * delta)
	_tail.rotation.x = lerpf(_tail.rotation.x, -1.3, 8.0 * delta)
	_tail.rotation.z = sin(_t * 12.0) * 0.4
	_body.scale = _body.scale.lerp(Vector3(0.94, 1.08, 0.94), 6.0 * delta)

func _build() -> void:
	var fur := Palette.CAT_FUR
	var pale := Palette.CAT_FUR_PALE

	_body = Node3D.new()
	_body.name = "Body"
	add_child(_body)

	# Torso and haunches: a stretched sphere reads as a cat far better than a capsule.
	Stylized.place(_body, Stylized.sphere(0.150, fur), Vector3(0, 0.20, 0.06), Vector3(0.92, 0.84, 1.32))
	Stylized.place(_body, Stylized.sphere(0.105, fur), Vector3(0, 0.19, 0.20), Vector3(1.0, 0.95, 0.9))

	# Head on its own pivot so it can turn independently.
	_head = Node3D.new()
	_head.name = "Head"
	_body.add_child(_head)
	_head.position = Vector3(0, 0.28, -0.17)
	Stylized.place(_head, Stylized.sphere(0.135, fur), Vector3.ZERO, Vector3(1.05, 1.0, 0.98))
	Stylized.place(_head, Stylized.sphere(0.060, pale), Vector3(0, -0.035, -0.10), Vector3(1.05, 0.72, 0.9))
	Stylized.place(_head, Stylized.sphere(0.022, Palette.CAT_NOSE), Vector3(0, -0.025, -0.155), Vector3(1.1, 0.8, 0.8))
	# Cheek tufts.
	for side in [-1.0, 1.0]:
		Stylized.place(_head, Stylized.sphere(0.058, fur), Vector3(0.095 * side, -0.045, -0.045), Vector3(0.9, 0.8, 1.0))
	# Upright ears on pivots — they pin back when alert or tired.
	for side in [-1.0, 1.0]:
		var ear := Node3D.new()
		_head.add_child(ear)
		ear.position = Vector3(0.072 * side, 0.10, 0.01)
		Stylized.place(ear, Stylized.cone(0.050, 0.105, fur), Vector3.ZERO, Vector3.ONE, Vector3(0, 0, 0.14 * -side))
		Stylized.place(ear, Stylized.cone(0.028, 0.07, Palette.CAT_NOSE), Vector3(0, 0.005, -0.018), Vector3.ONE, Vector3(0, 0, 0.14 * -side))
		_ears.append(ear)
	# Eyes — the brightest thing on the cat, so it is findable in a dark clearing.
	for side in [-1.0, 1.0]:
		var eye := Stylized.sphere(0.026, Palette.CAT_EYES, 8, 10)
		eye.material_override = Stylized.emissive(Palette.CAT_EYES, 1.8)
		Stylized.place(_head, eye, Vector3(0.050 * side, 0.015, -0.095))

	# Legs, front pair then back pair, on pivots.
	for spec in [[-0.075, -0.08], [0.075, -0.08], [-0.075, 0.16], [0.075, 0.16]]:
		var leg := Node3D.new()
		_body.add_child(leg)
		leg.position = Vector3(spec[0], 0.14, spec[1])
		Stylized.place(leg, Stylized.capsule(0.032, 0.15, pale), Vector3(0, -0.075, 0))
		_legs.append(leg)

	# Contact shadow.
	var shadow := BlobShadow.create(0.30, 0.55)
	add_child(shadow)
	shadow.position = Vector3(0, 0.05, 0.03)

	# Tail.
	_tail = Node3D.new()
	_tail.name = "TailPivot"
	_body.add_child(_tail)
	_tail.position = Vector3(0, 0.25, 0.21)
	Stylized.place(_tail, Stylized.capsule(0.028, 0.30, fur), Vector3(0, 0.10, 0.02))
	Stylized.place(_tail, Stylized.sphere(0.036, pale), Vector3(0, 0.25, 0.03))
