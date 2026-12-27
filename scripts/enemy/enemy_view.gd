class_name EnemyView
extends Node3D
## How an enemy looks, by its look's `shape` (Stage C2): &"blob", the round Shadow
## Creature; &"slim", the narrow Fast Shadow; &"skeleton", a bone-white cultist with a
## glowing staff; &"imp", the small red Tiny Demon with horns and a tail. All built from
## shared primitives. Presentation only — it is told what the enemy is doing (update()) and never
## changes it, and the strike lands when enemy.gd says, whatever this is showing.
##
## Built to be cheap in a crowd: every part uses Resources' shared meshes and this script's
## shared materials, so a pack batches; nothing is transparent; there is no light per
## enemy. What reads at night is the rim of the body, a faint violet glow and the eyes.
##
##   spawning   rises out of the ground
##   moving     bobs and leans into its motion, the wisp of a tail trailing
##   wind-up    rears back, swells, eyes flare, a locked ground warning marks the strike
##   strike     lunges
##   hit        a white flash and a quick squash, as if it flinched (Stage D5-C; the body's
##              own scale, never its position: the knockback is the enemy's)
##   lured      the moment it turns to a Spectral Decoy: a hop, eyes flare bone-white; then
##              a thin bone thread to the decoy for as long as it is lured (Stage D5-A).
##              Read from enemy.decoy_target(), so only an enemy that really retargeted
##              shows it, and the thread goes the moment the decoy lets it go.
##   death      shrinks and sinks (Enemy puffs)

const DEATH_S := 0.42
const AttackTellScript := preload("res://scripts/presentation/enemy_attack_tell.gd")

var look: Dictionary = {}

var _body: MeshInstance3D
var _tail: MeshInstance3D
var _eyes: Array[MeshInstance3D] = []
var _ring: AttackTellScript
var _pivot: Node3D
var _t: float = 0.0
var _phase: float = 0.0
var _flash_left: float = 0.0
var _dying: bool = false
var _lunge: float = 0.0
var _flinch: float = 0.0
const FLINCH_S := 0.12
var _was_winding: bool = false
var _height: float = 1.15
var _width: float = 0.62
var _shape: StringName = &"blob"
var _line: AttackTellScript         # lunge telegraph: the nominal dash direction/path
var _orb: MeshInstance3D           # the cultist's staff orb, swelling before a shot
var _tether: MeshInstance3D        # a thief's line to the cat it is grabbing
var _lure: MeshInstance3D          # the thread to a Spectral Decoy it is lured by
var _lured: bool = false
var _attention: float = 0.0
var _eye_material: Material

const ATTENTION_S := 0.45
const LURE := Color(0.86, 0.82, 0.65)

static var _materials: Dictionary = {}

func _ready() -> void:
	_height = float(look.get("height", 1.15))
	_width = float(look.get("width", 0.62))
	_shape = look.get("shape", &"blob")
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
	_body.material_override = _body_material(body_col, accent)
	match _shape:
		&"slim":
			_body.mesh = Resources.capsule(0.5, 2.0)
			_body.scale = Vector3(_width, _height * 0.5, _width * 0.8)
			_body.position.y = _height * 0.6
			_body.rotation.x = -0.35          # leaning forward, always about to go
		&"skeleton":
			_body.mesh = Resources.cylinder(0.32, 0.5, 1.0, 10)
			_body.scale = Vector3(_width * 1.6, _height * 0.62, _width * 1.4)
			_body.position.y = _height * 0.34
		&"imp":
			_body.mesh = Resources.sphere(0.5, 10, 14)
			_body.scale = Vector3(_width * 1.1, _height * 0.95, _width)
			_body.position.y = _height * 0.48
		_:
			_body.mesh = Resources.sphere(0.5, 10, 14)
			_body.scale = Vector3(_width, _height * 0.78, _width * 0.9)
			_body.position.y = _height * 0.55
	_pivot.add_child(_body)
	if _shape == &"skeleton":
		var skull := MeshInstance3D.new()
		skull.mesh = Resources.sphere(0.2, 8, 12)
		skull.material_override = _flat_lit(body_col.lightened(0.15))
		skull.position = Vector3(0, _height * 0.82, -0.04)
		_pivot.add_child(skull)
		var hood := MeshInstance3D.new()
		hood.mesh = Resources.cylinder(0.05, 0.27, 0.32, 10)
		hood.material_override = _flat_lit(accent)
		hood.position = Vector3(0, _height * 0.9, 0.03)
		hood.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_pivot.add_child(hood)
		var staff := MeshInstance3D.new()
		staff.mesh = Resources.cylinder(0.03, 0.03, 1.3, 6)
		staff.material_override = _flat_lit(Color("5a4630"))
		staff.position = Vector3(_width * 0.6, 0.65, -0.1)
		_pivot.add_child(staff)
		_orb = MeshInstance3D.new()
		_orb.mesh = Resources.sphere(0.11, 8, 10)
		_orb.material_override = Resources.emissive(look.get("eyes", Color("64ffcf")), 4.0)
		_orb.position = Vector3(_width * 0.6, 1.36, -0.1)
		_orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_pivot.add_child(_orb)

	_tail = MeshInstance3D.new()
	_tail.name = "Tail"
	_tail.mesh = Resources.cylinder(0.24, 0.02, 0.55, 8) if _shape != &"imp" else Resources.cylinder(0.05, 0.01, 0.5, 6)
	_tail.material_override = _body.material_override
	_tail.position = Vector3(0.0, _height * 0.2, 0.12)
	_tail.rotation.x = 0.5
	_tail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_pivot.add_child(_tail)

	if _shape == &"skeleton":
		_tail.visible = false
	for side in [-1.0, 1.0]:
		var horn := MeshInstance3D.new()
		horn.mesh = Resources.cylinder(0.0, 0.07, 0.24, 6) if _shape != &"imp" else Resources.cylinder(0.0, 0.06, 0.26, 6)
		horn.material_override = _body.material_override if _shape != &"imp" else Resources.emissive(accent, 1.4)
		horn.position = Vector3(side * _width * 0.24, _height * 0.92, 0.02)
		horn.visible = _shape != &"skeleton"
		horn.rotation = Vector3(-0.25, 0.0, -side * 0.45)
		horn.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_pivot.add_child(horn)
		var eye := MeshInstance3D.new()
		eye.name = "Eye"
		eye.mesh = Resources.sphere(0.065, 6, 8)
		eye.material_override = Resources.emissive(eyes_col, 5.0)
		eye.position = Vector3(side * _width * 0.2, _height * 0.66, -_width * 0.4)
		if _shape == &"skeleton":
			eye.position = Vector3(side * 0.07, _height * 0.84, -0.17)
			eye.scale = Vector3(0.8, 0.8, 0.6)
		elif _shape == &"imp":
			eye.position = Vector3(side * _width * 0.22, _height * 0.62, -_width * 0.44)
		eye.scale = Vector3(1.25, 0.8, 0.7)
		eye.rotation.z = side * 0.35
		eye.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_pivot.add_child(eye)
		_eyes.append(eye)

	# Keep the legacy Fast Shadow child name available before its first windup.
	# Other attack markers are created only if this actor actually needs one.
	if _shape == &"slim":
		_make_line()
	if _shape == &"imp":
		_make_tether()
	_eye_material = _eyes[0].material_override

func _make_ring() -> void:
	_ring = AttackTellScript.new()
	_ring.name = "Telegraph"
	add_child(_ring)

func _make_line() -> void:
	_line = AttackTellScript.new()
	_line.name = "LungeLine"
	add_child(_line)

func _make_tether() -> void:
	_tether = MeshInstance3D.new()
	_tether.name = "Tether"
	_tether.mesh = Resources.box(Vector3(1, 1, 1))
	_tether.material_override = _unshaded(Color(1.0, 0.45, 0.2))
	_tether.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_tether.top_level = true
	_tether.visible = false
	add_child(_tether)

## Observes the same existing strike check and committed direction as gameplay. Using
## target-centre reach includes the player (or decoy) radius; unlike the old nominal ring
## it does not misleadingly underreport the threat. The decoy commitment stays grey
## even when the decoy vanishes: that strike cannot retarget the player.
func _update_attack_tell(enemy: Enemy) -> void:
	if not enemy.active or enemy.state != Enemy.State.WINDUP or enemy.is_stunned():
		clear_attack_tell()
		return
	var kind := enemy.windup_kind()
	var progress := enemy.windup_progress()
	if _ring != null and kind not in [&"melee", &"snatch"]:
		_ring.hide_tell()
	if _line != null and kind != &"lunge":
		_line.hide_tell()
	if _tether != null:
		_tether.visible = false
	if _orb != null:
		_orb.scale = Vector3.ONE * (1.0 + 2.2 * progress) if kind == &"ranged" else Vector3.ONE
	match kind:
		&"melee", &"snatch":
			if _ring == null:
				_make_ring()
			var radius := enemy.definition.attack_range() * enemy.definition.strike_reach_share
			if kind == &"snatch":
				_ring.show_radial(enemy.global_position, radius + Balance.player_radius(), progress)
			else:
				var at_decoy := enemy._strike_at_decoy
				radius += Balance.DECOY_BODY_RADIUS_M if at_decoy else Balance.player_radius()
				_ring.show_sector(enemy.global_position, enemy.aim_dir(), radius,
					deg_to_rad(enemy.definition.strike_arc_deg) * 0.5, progress, at_decoy)
		&"lunge":
			if _line == null:
				_make_line()
			var length := enemy.definition.lunge_speed_m * enemy.definition.lunge_ms / 1000.0
			_line.show_lunge(enemy.global_position, enemy.aim_dir(), length, progress)
		&"grab":
			if enemy.goal_cat() != null:
				if _tether == null:
					_make_tether()
				_show_tether(enemy.global_position, enemy.goal_cat().global_position, progress)

## Read-only existence of the actual first-frame danger visual (not a new
## gameplay guard). Called once on commitment, not on every enemy tick.
func warning_visible(kind: StringName) -> bool:
	match kind:
		&"melee": return is_instance_valid(_ring) and _ring.is_visible_in_tree() and _ring.kind == &"melee"
		&"snatch": return is_instance_valid(_ring) and _ring.is_visible_in_tree() and _ring.kind == &"snatch"
		&"lunge": return is_instance_valid(_line) and _line.is_visible_in_tree() and _line.kind == &"lunge"
		&"grab": return is_instance_valid(_tether) and _tether.is_visible_in_tree()
		&"ranged": return is_instance_valid(_orb) and _orb.is_visible_in_tree() and _orb.scale.x>1.0
	return false

## Called on the ordinary physics update, and synchronously when gameplay releases or
## cancels an attack. Does not touch the pose, lure indicator, attack timers or target.
func clear_attack_tell() -> void:
	if _ring != null and _ring.visible:
		_ring.hide_tell()
	if _line != null and _line.visible:
		_line.hide_tell()
	if _tether != null and _tether.visible:
		_tether.visible = false
	if _orb != null:
		_orb.scale = Vector3.ONE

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

func _flat_lit(colour: Color) -> StandardMaterial3D:
	return Resources.material(colour, 0.8)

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
	_flinch = FLINCH_S
	if not Accessibility.reduced: _body.material_override = _flash_material()

## Mid-wind-up when the ritual took it: no ring, no lunge.
func calm() -> void:
	clear_attack_tell()
	if _lure != null: _lure.visible = false
	_lunge = 0.0
	_was_winding = false

func die() -> void:
	_dying = true
	clear_attack_tell()
	if _lure != null: _lure.visible = false
	# Dark again for the fall: the hit flash must not freeze on as a white blob.
	_body.material_override = _body_material(look.get("body", Color("1a1230")), look.get("accent", Color("6b3dff")))
	var tween := create_tween().set_parallel(true)
	tween.tween_property(self, "scale", Vector3(1.25, 0.05, 1.25), DEATH_S).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tween.tween_property(self, "position:y", -0.25, DEATH_S)
	for eye in _eyes:
		tween.tween_property(eye, "scale", Vector3.ZERO, DEATH_S * 0.6)

## Actual rendered target-centre radius in metres, including the target radius,
## while a sector or radial threat is shown (tests).
func telegraph_radius() -> float:
	return _ring.reach if _ring != null and _ring.visible else 0.0

func update(enemy: Enemy, delta: float) -> void:
	if _dying:
		return
	_t += delta
	if _flash_left > 0.0:
		_flash_left -= delta
		if _flash_left <= 0.0 or Accessibility.reduced:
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
	_update_attack_tell(enemy)
	if winding:
		var w := enemy.windup_progress()
		lean = 0.35 * w                 # rears back
		swell = 1.0 + 0.16 * w
		eye_scale = 1.0 + 0.9 * w
	elif _was_winding:
		_lunge = 1.0
	if s == Enemy.State.DASH:
		lean = -0.6
	_was_winding = winding
	if _lunge > 0.0:
		_lunge = maxf(0.0, _lunge - delta * 5.0)
		lean = -0.55 * _lunge
	var hop := _update_lure(enemy, delta)
	if _attention > 0.0:
		eye_scale *= 1.0 + 0.7 * hop
	_pivot.position = Vector3(0.0, 0.12 + bob + 0.12 * hop, -0.35 * _lunge)
	_pivot.rotation.x = lerpf(_pivot.rotation.x, lean, minf(1.0, delta * 14.0))
	var flinch := 0.0
	if _flinch > 0.0:
		_flinch = maxf(0.0, _flinch - delta)
		flinch = sin(_flinch / FLINCH_S * PI)
	_pivot.scale = Vector3(swell * (1.0 + 0.16 * flinch), (1.0 / sqrt(swell)) * (1.0 - 0.14 * flinch), swell * (1.0 + 0.16 * flinch))
	_tail.rotation.z = sin(_t * 3.1 + _phase) * 0.25
	for eye in _eyes:
		eye.scale = Vector3(1.25, 0.8, 0.7) * eye_scale

## Whether it is lured by a decoy, and the turn-to-it reaction; returns the reaction's
## strength, 1 at the moment of turning, 0 once it has passed.
func _update_lure(enemy: Enemy, delta: float) -> float:
	# The common case, every enemy every tick: never lured, nothing showing.
	if enemy._decoy == null and not _lured and _attention <= 0.0:
		return 0.0
	var decoy := enemy.decoy_target()
	if decoy != null and not _lured:
		_attention = ATTENTION_S
		for eye in _eyes:
			eye.material_override = _lured_eyes()
	_lured = decoy != null
	if _attention > 0.0:
		_attention = maxf(0.0, _attention - delta)
		if _attention <= 0.0:
			for eye in _eyes:
				eye.material_override = _eye_material
	if _lured and _lure == null:
		_make_lure()
	if _lure != null:
		_lure.visible = _lured
	if _lured:
		var a := Vector3(enemy.global_position.x, 0.6, enemy.global_position.z)
		var b := Vector3(decoy.global_position.x, 0.9, decoy.global_position.z)
		var d := a.distance_to(b)
		if d < 0.05:
			_lure.visible = false
		else:
			var w := 0.022 + 0.03 * (_attention / ATTENTION_S)
			var direction := (b - a).normalized()
			var up := Vector3.FORWARD if absf(direction.dot(Vector3.UP)) > 0.99 else Vector3.UP
			_lure.global_transform = Transform3D(Basis.looking_at(direction, up).scaled_local(Vector3(w, w, d)), (a + b) * 0.5)
	var u := _attention / ATTENTION_S
	return sin(u * PI) if _attention > 0.0 else 0.0

## Made the first time this enemy is lured; most never are.
func _make_lure() -> void:
	_lure = MeshInstance3D.new()
	_lure.name = "LureThread"
	_lure.mesh = Resources.box(Vector3(1, 1, 1))
	_lure.material_override = _unshaded(LURE.darkened(0.25))
	_lure.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_lure.top_level = true
	add_child(_lure)

func _lured_eyes() -> StandardMaterial3D:
	if not _materials.has("lured_eyes"):
		var m := StandardMaterial3D.new()
		m.albedo_color = LURE
		m.emission_enabled = true
		m.emission = LURE
		m.emission_energy_multiplier = 6.0
		_materials["lured_eyes"] = m
	return _materials["lured_eyes"]

## Whether the decoy thread shows, for tests.
func is_lured_shown() -> bool:
	return _lure != null and _lure.visible

## The thief's line to the cat it is reaching for: a thin glowing strip, thicker as the grab
## closes.
func _show_tether(from: Vector3, to: Vector3, w: float) -> void:
	var a := Vector3(from.x, 0.55, from.z)
	var b := Vector3(to.x, 0.45, to.z)
	var d := a.distance_to(b)
	if d < 0.05:
		return
	_tether.visible = true
	var direction := (b - a).normalized()
	# A cat directly beneath the thief makes the tether vertical. Use a perpendicular up
	# vector then; the default would be colinear and produce an engine warning every tick.
	var up := Vector3.FORWARD if absf(direction.dot(Vector3.UP)) > 0.99 else Vector3.UP
	var basis := Basis.looking_at(direction, up)
	_tether.global_transform = Transform3D(basis.scaled(Vector3(0.04 + 0.05 * w, 0.04 + 0.05 * w, d)), (a + b) * 0.5)
