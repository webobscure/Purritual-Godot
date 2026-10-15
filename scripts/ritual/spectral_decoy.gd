class_name SpectralDecoy
extends Node3D
## One reusable visual/recipient. Not a player, enemy, cat or Health: never grants rewards.
signal ended(reason: String)
const BONE := Color(0.86, 0.82, 0.65)
const BRONZE := Color(0.46, 0.34, 0.19)
var left := 0.0
var _active := false
var _time := 0.0
var _figure: Node3D
var _smoke: Array[MeshInstance3D] = []

func _ready() -> void:
	visible = false
	_figure = Node3D.new()
	add_child(_figure)
	# The cultist's tapered robe, pointed hood, short limbs and two eyes, in bone smoke.
	var ghost := Resources.emissive_alpha(BONE, 1.2, 0.42)
	_piece(_figure, Resources.cylinder(0.215, 0.285, 0.54), Vector3(0, 0.70, 0), ghost)
	_piece(_figure, Resources.sphere(0.305, 14, 18), Vector3(0, 1.11, 0), ghost)
	_piece(_figure, Resources.cylinder(0.0, 0.29, 0.36), Vector3(0, 1.34, 0.03), ghost)
	_piece(_figure, Resources.cylinder(0.33, 0.26, 0.07), Vector3(0, 1.08, -0.09), ghost)
	for side in [-1.0, 1.0]:
		_piece(_figure, Resources.capsule(0.065, 0.30), Vector3(side * 0.25, 0.76, 0), ghost)
		_piece(_figure, Resources.capsule(0.07, 0.30), Vector3(side * 0.105, 0.28, 0), ghost)
		_piece(_figure, Resources.sphere(0.04, 8, 8), Vector3(side * 0.084, 1.13, -0.28), Resources.emissive(BONE, 3.0))
	_piece(self, Resources.cylinder(0.62, 0.68, 0.09), Vector3(0, 0.045, 0), Resources.material(BRONZE))
	_piece(self, Resources.torus(0.48, 0.52), Vector3(0, 0.105, 0), Resources.emissive(BONE, 1.2))
	for i in 3:
		var rune := _piece(self, Resources.box(Vector3(0.045, 0.03, 0.62)), Vector3(0, 0.105, 0), Resources.emissive(BONE, 1.0))
		rune.rotation.y = i * PI / 3.0
		var mist := _piece(self, Resources.sphere(0.20, 8, 8), Vector3.ZERO, Resources.emissive_alpha(BONE, 0.4, 0.12))
		_smoke.append(mist)

func _piece(parent: Node3D, mesh: Mesh, at: Vector3, material: Material) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = material
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(part)
	part.position = at
	return part

func start(at: Vector3, yaw: float) -> void:
	global_position = at
	rotation.y = yaw
	left = Balance.DECOY_SECONDS
	_time = 0.0
	_active = true
	visible = true

func is_active() -> bool:
	return _active

func tick(delta: float) -> void:
	if not _active: return
	left = maxf(0.0, left - delta)
	_time += delta
	_figure.position.y = 0.12 + sin(_time * 2.5) * 0.045
	for i in _smoke.size():
		var a := _time * 0.7 + i * TAU / 3.0
		_smoke[i].position = Vector3(cos(a) * 0.36, 0.25 + fmod(_time * 0.5 + i * 0.35, 1.0), sin(a) * 0.36)
		_smoke[i].scale = Vector3(1.0, 1.7, 1.0)
	if left <= 0.0: finish("expired")

func receive_hit(_enemy: Node3D) -> bool:
	if not _active: return false
	finish("hit")
	return true

func finish(reason: String = "cancelled") -> void:
	if not _active: return
	_active = false
	left = 0.0
	visible = false
	ended.emit(reason)
