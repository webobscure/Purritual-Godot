class_name CatView
extends Node3D
## Presentation for an ordinary cat.
##
## Builds the placeholder body and animates it procedurally.
##
## One of the two views CatPresentation can show (F9 switches), and a full fallback rather
## than legacy code: it answers to every pose in CatPose.ALL, plays the same one-shot
## startle on capture, and takes the same sync/activate calls as the rigged view.

## Pose names come from CatPose so this and the rigged view cannot drift apart.
const POSE_IDLE := CatPose.IDLE
const POSE_WALK := CatPose.WALK
const POSE_RUN := CatPose.RUN
const POSE_ALERT := CatPose.ALERT
const POSE_TIRED := CatPose.TIRED
const POSE_CARRIED := CatPose.CARRIED
const POSE_THROWN := CatPose.THROWN
const POSE_FLEE := CatPose.FLEE

## The capture startle, matching the rigged view's one-shot.
const REACT_SECONDS := 0.21

var _pose: String = POSE_IDLE
var _speed01: float = 0.0
var _t: float = 0.0
var _react_left: float = 0.0

var _body: Node3D
var _head: Node3D
var _tail: Node3D
var _ears: Array[Node3D] = []
var _legs: Array[Node3D] = []
const TemperamentStyle := preload("res://scripts/presentation/cat_temperament_style.gd")
var _manner:Dictionary=TemperamentStyle.neutral()
# Restore the underlying procedural pose before every sample: visual-only
# offsets cannot accumulate into the next locomotion/ownership animation.
var _manner_base:Dictionary={}
var _manner_head:=Vector3.ZERO
var _manner_ear:=Vector2.ZERO
var _manner_tail:=Vector3.ZERO
var _manner_lower:=0.0
var _manner_tuck:=0.0

func _ready() -> void:
	_build()

## `speed01` is 0..1 of top speed. The cat passes it so walk and run share one clip.
func set_pose(pose: String, speed01: float = 0.0) -> void:
	# Once, on the transition: cat.gd asks for CARRIED every frame the cat is held.
	if pose == POSE_CARRIED and _pose != POSE_CARRIED:
		_react_left = REACT_SECONDS
	_pose = pose
	_speed01 = clampf(speed01, 0.0, 1.0)

## Switched in by CatPresentation: take the current pose without reacting to it.
func sync_pose(pose: String, speed01: float = 0.0) -> void:
	_pose = pose
	_speed01 = clampf(speed01, 0.0, 1.0)
	_react_left = 0.0

func set_active(on: bool) -> void:
	if not on:_restore_manner()
	visible = on
	set_process(on)

func current_pose() -> String:
	return _pose

func is_reacting() -> bool:
	return _react_left > 0.0

func _process(delta: float) -> void:
	_restore_manner()
	_t += delta
	match _pose:
		POSE_IDLE: _anim_idle(delta)
		POSE_WALK, POSE_RUN: _anim_move(delta)
		POSE_FLEE: _anim_flee(delta)
		POSE_ALERT: _anim_alert(delta)
		POSE_TIRED: _anim_tired(delta)
		POSE_CARRIED: _anim_carried(delta)
		POSE_THROWN: _anim_thrown(delta)
	_apply_manner(delta)

func set_temperament_pose(score:Dictionary,snap:=false)->void:
	_manner=score
	if score.cue==TemperamentStyle.NONE:
		_restore_manner()
		_manner_head=Vector3.ZERO;_manner_ear=Vector2.ZERO;_manner_tail=Vector3.ZERO;_manner_lower=0.;_manner_tuck=0.
	elif snap:
		_manner_head=score.head;_manner_ear=score.ear;_manner_tail=score.tail;_manner_lower=score.lower;_manner_tuck=score.tuck

func _restore_manner()->void:
	for node in _manner_base:
		if is_instance_valid(node):node.transform=_manner_base[node]
	_manner_base.clear()

func _apply_manner(delta:float)->void:
	if _manner.cue==TemperamentStyle.NONE:return
	var rate:=24.0 if _manner.cue in [TemperamentStyle.CURIOUS_LISTEN,TemperamentStyle.COWARD_STARTLE,TemperamentStyle.LAZY_WAKE] else 11.0
	var k:=1.0-exp(-minf(maxf(delta,0.0),.1)*rate)
	_manner_head=_manner_head.lerp(_manner.head,k);_manner_ear=_manner_ear.lerp(_manner.ear,k);_manner_tail=_manner_tail.lerp(_manner.tail,k)
	_manner_lower=lerpf(_manner_lower,_manner.lower,k);_manner_tuck=lerpf(_manner_tuck,_manner.tuck,k)
	for node in [_body,_head,_tail]+_ears+_legs:_manner_base[node]=node.transform
	_body.position.y-=_manner_lower
	# The procedural mesh faces -Z, unlike the +Z imported rig.
	_head.rotation+=Vector3(-_manner_head.x,_manner_head.y,-_manner_head.z)
	for j in _ears.size():
		_ears[j].rotation.x+=_manner_ear.x
		_ears[j].rotation.z+=(1.0 if j>0 else -1.0)*_manner_ear.y
	_tail.rotation.x-=_manner_tail.x
	_tail.rotation.z-=_manner_tail.y+_manner_tail.z*.5
	# Single-piece procedural legs fold inward under a lowered loaf. The
	# imported rig uses actual chain IK; this fallback keeps its pads planted.
	var bend:=acos(clampf(1.0-_manner_lower/.15,0.0,1.0))
	for j in _legs.size():
		_legs[j].rotation.x=lerpf(_legs[j].rotation.x,(-1.0 if j<2 else 1.0)*bend,clampf(_manner_lower/.022,0.0,1.0))
		_legs[j].position.z+=(1.0 if j<2 else -.65)*_manner_tuck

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

func _anim_flee(delta: float) -> void:
	# The run, panicking: lower, ears pinned back, the tail thrashing. Speed is cat.gd's;
	# this only reads it to pace the legs, exactly as the run does.
	_anim_move(delta)
	_body.position.y -= 0.025
	_tail.rotation.z = sin(_t * (6.0 + _speed01 * 9.0)) * 0.75
	_tail.rotation.x = -0.25
	for ear in _ears:
		ear.rotation.x = lerpf(ear.rotation.x, 0.55, 12.0 * delta)
	_head.position.y = lerpf(_head.position.y, 0.25, 10.0 * delta)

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
	# The capture startle over the first moments: legs snatched up, ears forward, body
	# bunched — then it settles into the dangle above.
	if _react_left > 0.0:
		_react_left = maxf(0.0, _react_left - delta)
		var k := sin((1.0 - _react_left / REACT_SECONDS) * PI)
		for i in range(_legs.size()):
			_legs[i].rotation.x = lerpf(_legs[i].rotation.x, 1.1 if i < 2 else -1.1, k)
		for ear in _ears:
			ear.rotation.x = lerpf(ear.rotation.x, -0.3, k)
		_body.scale = Vector3.ONE.lerp(Vector3(1.06, 0.9, 1.06), k)

func _anim_thrown(delta: float) -> void:
	# Splayed legs, tail streaming. The rotation itself is applied by the cat's motion code.
	for leg in _legs:
		leg.rotation.x = lerpf(leg.rotation.x, -0.55, 8.0 * delta)
	_tail.rotation.x = lerpf(_tail.rotation.x, -1.3, 8.0 * delta)
	_tail.rotation.z = sin(_t * 12.0) * 0.4
	_body.scale = _body.scale.lerp(Vector3(0.94, 1.08, 0.94), 6.0 * delta)

var _look: Dictionary = {}
var _alpha_materials: Array[StandardMaterial3D] = []
var _base_alpha: float = 1.0

## The procedural stand-in takes a species' fur, pale and eye colours and its
## transparency, so F9 shows the same species in the old view.
func apply_look(look: Dictionary) -> void:
	_look = look
	if look.is_empty() or not is_inside_tree():
		return
	_base_alpha = float(look.get("alpha", 1.0))
	for node in find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.name.begins_with("MushroomMantle"): continue
		var source := mi.material_override as StandardMaterial3D
		if source == null:
			source = mi.mesh.surface_get_material(0) as StandardMaterial3D if mi.mesh != null else null
		if source == null:
			continue
		var colour := source.albedo_color
		var mat := source.duplicate() as StandardMaterial3D
		if colour.is_equal_approx(Palette.CAT_FUR) and look.has("fur"):
			mat.albedo_color = look["fur"]
		elif colour.is_equal_approx(Palette.CAT_FUR_PALE) and look.has("marking"):
			mat.albedo_color = (look["marking"] as Color).lightened(0.25)
		elif colour.is_equal_approx(Palette.CAT_EYES) and look.has("eye"):
			mat.albedo_color = look["eye"]
			mat.emission = look["eye"]
		if _base_alpha < 1.0:
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.albedo_color.a = _base_alpha
			_alpha_materials.append(mat)
		if not bool(look.get("shadow", true)):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.material_override = mat
	if bool(look.get("mushroom_mantle", false)):
		MushroomMantle.mount_procedural(_body)

func set_solidity(amount: float) -> void:
	for mat in _alpha_materials:
		mat.albedo_color.a = lerpf(_base_alpha * 0.22, _base_alpha, amount)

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
