class_name EnemyView
extends Node3D
## How an enemy looks: a hooded wisp of shadow with two hot eyes, built from shared
## primitives. Presentation only — it is told what the enemy is doing (update()) and never
## changes it, and the strike lands when enemy.gd says, whatever this is showing.
##
## Built to be cheap in a crowd: every part uses Resources' shared meshes and this script's
## shared materials, so a pack batches; nothing is transparent; there is no light per
## enemy. What reads at night is the rim of the body, a faint violet glow and the eyes.
##
##   spawning   rises out of the ground
##   moving     bobs and leans into its motion, the wisp of a tail trailing
##   wind-up    rears back, swells, eyes flare, a ring opens on the ground to its reach
##   strike     lunges
##   hit        a white flash
##   death      shrinks and sinks (Enemy puffs)

const DEATH_S := 0.42

var look: Dictionary = {}

var _body: MeshInstance3D
var _tail: MeshInstance3D
var _eyes: Array[MeshInstance3D] = []
var _ring: MeshInstance3D
var _pivot: Node3D
var _t: float = 0.0
var _phase: float = 0.0
var _flash_left: float = 0.0
var _dying: bool = false
var _lunge: float = 0.0
var _was_winding: bool = false
var _height: float = 1.15
var _width: float = 0.62

static var _materials: Dictionary = {}

func _ready() -> void:
	_height = float(look.get("height", 1.15))
	_width = float(look.get("width", 0.62))
	_phase = randf_range(0.0, TAU)   # presentation only; gameplay draws from RunState
	_build()
	scale = Vector3.ONE * 0.05

func _build() -> void:
	var body_col: Color = look.get("body", Color("1a1230"))
	var accent: Color = look.get("accent", Color("6b3dff"))
	var eyes_col: Color = look.get("eyes", Color("ff5c7a"))
	_pivot = Node3D.new()
	_pivot.name = "Pivot"
	add_child(_pivot)

	_body = MeshInstance3D.new()
	_body.name = "Body"
	_body.mesh = Resources.sphere(0.5, 10, 14)
	_body.material_override = _body_material(body_col, accent)
	_body.scale = Vector3(_width, _height * 0.78, _width * 0.9)
	_body.position.y = _height * 0.55
	_pivot.add_child(_body)

	_tail = MeshInstance3D.new()
	_tail.name = "Tail"
	_tail.mesh = Resources.cylinder(0.24, 0.02, 0.55, 8)
	_tail.material_override = _body.material_override
	_tail.position = Vector3(0.0, _height * 0.2, 0.12)
	_tail.rotation.x = 0.5
	_tail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_pivot.add_child(_tail)

	for side in [-1.0, 1.0]:
		var horn := MeshInstance3D.new()
		horn.mesh = Resources.cylinder(0.0, 0.07, 0.24, 6)
		horn.material_override = _body.material_override
		horn.position = Vector3(side * _width * 0.24, _height * 0.92, 0.02)
		horn.rotation = Vector3(-0.25, 0.0, -side * 0.45)
		horn.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_pivot.add_child(horn)
		var eye := MeshInstance3D.new()
		eye.name = "Eye"
		eye.mesh = Resources.sphere(0.065, 6, 8)
		eye.material_override = Resources.emissive(eyes_col, 5.0)
		eye.position = Vector3(side * _width * 0.2, _height * 0.66, -_width * 0.4)
		eye.scale = Vector3(1.25, 0.8, 0.7)
		eye.rotation.z = side * 0.35
		eye.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_pivot.add_child(eye)
		_eyes.append(eye)

	# The telegraph: an opaque glowing ring on the ground that opens to the strike's reach.
	_ring = MeshInstance3D.new()
	_ring.name = "Telegraph"
	_ring.mesh = Resources.torus(0.9, 1.0)
	_ring.material_override = _unshaded(eyes_col.lerp(Color(1, 0.2, 0.2), 0.4))
	_ring.position.y = 0.03
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring.visible = false
	add_child(_ring)

func _body_material(body_col: Color, accent: Color) -> StandardMaterial3D:
	var key := "body|%s|%s" % [body_col.to_html(), accent.to_html()]
	if _materials.has(key):
		return _materials[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = body_col
	m.roughness = 0.75
	m.rim_enabled = true
	m.rim = 0.55
	m.rim_tint = 0.6
	m.emission_enabled = true
	m.emission = accent
	m.emission_energy_multiplier = 0.14
	_materials[key] = m
	return m

func _unshaded(colour: Color) -> StandardMaterial3D:
	var key := "flat|%s" % colour.to_html()
	if _materials.has(key):
		return _materials[key]
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = colour
	_materials[key] = m
	return m

func _flash_material() -> StandardMaterial3D:
	if not _materials.has("flash"):
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.95, 0.9, 1.0)
		m.emission_enabled = true
		m.emission = Color(0.95, 0.85, 1.0)
		m.emission_energy_multiplier = 1.6
		_materials["flash"] = m
	return _materials["flash"]

func flash() -> void:
	_flash_left = 0.08
	_body.material_override = _flash_material()

## Mid-wind-up when the ritual took it: no ring, no lunge.
func calm() -> void:
	_ring.visible = false
	_lunge = 0.0
	_was_winding = false

func die() -> void:
	_dying = true
	_ring.visible = false
	# Dark again for the fall: the hit flash must not freeze on as a white blob.
	_body.material_override = _body_material(look.get("body", Color("1a1230")), look.get("accent", Color("6b3dff")))
	var tween := create_tween().set_parallel(true)
	tween.tween_property(self, "scale", Vector3(1.25, 0.05, 1.25), DEATH_S).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tween.tween_property(self, "position:y", -0.25, DEATH_S)
	for eye in _eyes:
		tween.tween_property(eye, "scale", Vector3.ZERO, DEATH_S * 0.6)

## Telegraph ring radius, in metres, while it is shown (tests).
func telegraph_radius() -> float:
	return _ring.scale.x if _ring.visible else 0.0

func update(enemy: Enemy, delta: float) -> void:
	if _dying:
		return
	_t += delta
	if _flash_left > 0.0:
		_flash_left -= delta
		if _flash_left <= 0.0:
			_body.material_override = _body_material(look.get("body", Color("1a1230")), look.get("accent", Color("6b3dff")))
	var s := enemy.state
	# Spawning: up out of the ground.
	var grow := 1.0
	if s == Enemy.State.SPAWNING:
		grow = clampf(1.0 - enemy._timer / Enemy.SPAWN_MS, 0.05, 1.0)
	scale = scale.lerp(Vector3.ONE * grow, minf(1.0, delta * 18.0))

	var planar := Vector3(enemy.velocity.x, 0.0, enemy.velocity.z)
	var speed01 := clampf(planar.length() / maxf(enemy.definition.chase_speed(), 0.01), 0.0, 1.0)
	var bob := sin(_t * (5.0 + speed01 * 4.0) + _phase) * (0.04 + speed01 * 0.03)
	var lean := -0.22 * speed01
	var swell := 1.0
	var eye_scale := 1.0
	var winding := s == Enemy.State.WINDUP
	if winding:
		var w := enemy.windup_progress()
		lean = 0.35 * w                 # rears back
		swell = 1.0 + 0.16 * w
		eye_scale = 1.0 + 0.9 * w
		_ring.visible = true
		var reach := enemy.definition.attack_range() * enemy.definition.strike_reach_share
		var r := lerpf(0.25, reach, w)
		_ring.scale = Vector3(r, 0.02, r)
	else:
		if _was_winding:
			_lunge = 1.0
		_ring.visible = false
	_was_winding = winding
	if _lunge > 0.0:
		_lunge = maxf(0.0, _lunge - delta * 5.0)
		lean = -0.55 * _lunge
	_pivot.position = Vector3(0.0, 0.12 + bob, -0.35 * _lunge)
	_pivot.rotation.x = lerpf(_pivot.rotation.x, lean, minf(1.0, delta * 14.0))
	_pivot.scale = Vector3(swell, 1.0 / sqrt(swell), swell)
	_tail.rotation.z = sin(_t * 3.1 + _phase) * 0.25
	for eye in _eyes:
		eye.scale = Vector3(1.25, 0.8, 0.7) * eye_scale
