class_name SpectralDecoy
extends Node3D
## One reusable visual/recipient. Not a player, enemy, cat or Health: never grants rewards.
##
## How it reads (Stage D5-A), all presentation, none of it touching `left` or `_active`:
##   raised    a bone ring bursts outward from its base
##   ending    over its last WARN_S it flickers, the way a candle gutters
##   gone      the moment it ends it stops attracting; expired or struck, the figure then
##             sinks and shrinks away over FADE_S with a falling tone (a hit bursts the
##             ring once more); cleared by the game, it simply goes
signal ended(reason: String)
const WARN_S := 0.6
const FADE_S := 0.3
const BURST_S := 0.35
const BONE := Color(0.86, 0.82, 0.65)
const BRONZE := Color(0.46, 0.34, 0.19)
var left := 0.0
var _active := false
var _time := 0.0
var _figure: Node3D
var _smoke: Array[MeshInstance3D] = []
var _burst: MeshInstance3D
var _burst_left := 0.0
var _fade_left := 0.0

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
	_burst = _piece(self, Resources.torus(0.9, 1.0), Vector3(0, 0.08, 0), Resources.emissive_alpha(BONE, 2.0, 0.55))
	_burst.visible = false
	set_process(false)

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
	_fade_left = 0.0
	_figure.visible = true
	_figure.scale = Vector3.ONE
	_figure.position.y = 0.12
	_start_burst()

func is_active() -> bool:
	return _active

func tick(delta: float) -> void:
	if not _active: return
	left = maxf(0.0, left - delta)
	_time += delta
	_figure.position.y = 0.12 + sin(_time * 2.5) * 0.045
	# Guttering before it goes: on and off, faster as the end nears.
	if Accessibility.reduced:
		# A continuous sinking silhouette replaces the end-of-life strobe.
		_figure.visible = true
		_figure.position.y -= 0.30 * (1.0 - clampf(left / WARN_S, 0.0, 1.0))
	else:
		_figure.visible = left > WARN_S or int(_time * lerpf(18.0, 9.0, left / WARN_S)) % 2 == 0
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
	if reason in ["expired", "hit"]:
		# Its own end, seen: it sinks away. Cleared by the game (a phase change, death, a
		# restart) it simply goes, as before.
		_fade_left = FADE_S
		_figure.visible = true
		if reason == "hit": _start_burst()
		AudioManager.play("decoy_fade")
		set_process(true)
	else:
		visible = false
		_burst.visible = false
		_burst_left = 0.0
	ended.emit(reason)

## Still showing its disappearance, after it has stopped attracting. For tests.
func is_fading() -> bool:
	return _fade_left > 0.0

func _start_burst() -> void:
	_burst_left = BURST_S
	_burst.visible = true
	_burst.scale = Vector3.ONE * 0.4
	set_process(true)

func _process(delta: float) -> void:
	if _burst_left > 0.0:
		_burst_left = maxf(0.0, _burst_left - delta)
		var u := 1.0 - _burst_left / BURST_S
		_burst.scale = Vector3(0.4 + 1.6 * u, 1.0 - 0.8 * u, 0.4 + 1.6 * u)
		_burst.visible = _burst_left > 0.0
	if _fade_left > 0.0:
		_fade_left = maxf(0.0, _fade_left - delta)
		var u := 1.0 - _fade_left / FADE_S
		_figure.scale = Vector3.ONE * (1.0 - 0.85 * u)
		_figure.position.y = 0.12 - 0.5 * u
		if _fade_left <= 0.0 and not _active:
			visible = false
			_figure.scale = Vector3.ONE
	if _burst_left <= 0.0 and _fade_left <= 0.0:
		set_process(false)
