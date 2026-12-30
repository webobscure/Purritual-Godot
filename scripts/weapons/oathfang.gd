extends Node3D
## OATHFANG — the deliberately aimed ritual marks one surviving confirmed target.
## A later accepted hit from THIS player's ordinary dagger consumes the mark and
## gets one separate bonus Health call. The mark is not another hitbox/projectile.

const Targets := preload("res://scripts/weapons/armament_targets.gd")
const ImpactContact := preload("res://scripts/presentation/impact_contact.gd")
const INK := Color("d5b9ff")
const FADE := Color("9a81b8")
const EPS := 0.00001

var loadout: Node
var level: int = 0
var marks: int = 0
var hits: int = 0
var mark_remaining: float = 0.0
var _target: Node3D
var _health: Health
var _bonus: int = 0
var _run: int = -1
var _phase: String = ""
var _marker: MeshInstance3D
var _effects: Node
static var _mesh: ArrayMesh
static var _mark_mat: StandardMaterial3D
static var _fade_mat: StandardMaterial3D

func _ready() -> void:
	name = "Oathfang"
	top_level = true
	_run = RunState.run_number
	if _mesh == null:
		_mesh = _make_geometry()
		_mark_mat = _material(INK)
		_fade_mat = _material(FADE)
	_marker = MeshInstance3D.new()
	_marker.name = "OathMark"
	_marker.top_level = true
	_marker.mesh = _mesh
	_marker.material_override = _mark_mat
	_marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_marker.visible = false
	add_child(_marker)
	loadout.player.ritual_cast.markable_hit.connect(_on_ritual_hit)
	loadout.player.attack_area.hit_landed.connect(_on_dagger_hit)

func set_level(l: int) -> void:
	level = clampi(l, 1, Balance.OATHFANG_LEVELS.size() - 1)

func stats() -> Dictionary:
	return Balance.OATHFANG_LEVELS[level]

func marked_target() -> Node3D:
	return _target if _valid_mark() else null

func _legal(ignore_pause: bool = false) -> bool:
	return level > 0 and RunState.run_number == _run and is_instance_valid(loadout) \
		and loadout.new_armaments_armed(ignore_pause)

func _valid_mark() -> bool:
	return mark_remaining > EPS and is_instance_valid(loadout) and loadout.level_state == _phase \
		and RunState.run_number == _run and is_instance_valid(_target) and Targets.valid(_target, _phase) \
		and is_instance_valid(_health) and _health.is_alive() and Targets.health_from(_target) == _health

func clear_context() -> void:
	_target = null
	_health = null
	_bonus = 0
	_phase = ""
	mark_remaining = 0.0
	if is_instance_valid(_marker):
		_marker.visible = false

func _on_ritual_hit(target: Node3D, cast_run: int) -> void:
	if not _legal() or cast_run != _run or not Targets.valid(target, loadout.level_state):
		return
	var h := Targets.health_from(target)
	if h == null or not h.is_alive():
		return
	var s := stats()
	_target = target
	_health = h
	_bonus = s["bonus"]
	mark_remaining = s["window"]
	_phase = loadout.level_state
	marks += 1
	_marker.material_override = _mark_mat
	_place_marker()
	_marker.visible = true

func _on_dagger_hit(raw: Node, _damage: int) -> void:
	if not _legal(true) or not _valid_mark():
		clear_context()
		return
	if not _legal():
		return
	# AttackHitbox.hit_landed is emitted AFTER Health accepted the original dagger.
	# It names the body or a child Area; resolve to the one actual Health marked.
	if Targets.health_from(raw) != _health:
		return
	var player: Node3D = loadout.player
	var target := _target
	var h := _health
	var bonus := _bonus
	var phase := _phase
	var contact := ImpactContact.snapshot(target, player.global_position, -player.model_root.global_transform.basis.z)
	var pending := ImpactContact.capture_surface(target, contact)
	clear_context() # before the bonus: reentrant observers cannot consume it twice
	if not _legal() or not Targets.valid(target, phase) or loadout.level_state != phase or not h.is_alive():
		return
	var actual := h.apply_damage_amount(bonus, player, player.global_position)
	if actual > 0 and RunState.run_number == _run:
		contact = ImpactContact.accepted(contact, pending)
		hits += 1
		if not is_instance_valid(_effects):
			_effects = get_tree().get_first_node_in_group("effects")
		if is_instance_valid(_effects) and contact.origin.is_finite():
			_effects.spark(contact.origin, INK, -contact.basis.z, 0.66 if actual >= CombatFeedback.STRONG_AT else 0.48,
				CombatFeedback.FX_MID if actual >= CombatFeedback.STRONG_AT else CombatFeedback.FX_LOW)

func _physics_process(delta: float) -> void:
	if mark_remaining <= 0.0:
		return
	if not _legal(true) or not _valid_mark():
		clear_context()
		return
	if not _legal() or delta <= 0.0 or not is_finite(delta):
		return
	mark_remaining = maxf(0.0, mark_remaining - delta)
	if mark_remaining <= EPS:
		clear_context()
		return
	_marker.material_override = _fade_mat if mark_remaining < 0.35 else _mark_mat
	_place_marker()

func _place_marker() -> void:
	var height := 4.78
	var size := 0.82
	if _target is Enemy:
		var en := _target as Enemy
		height = float(en.definition.look.get("height", 1.0)) + 0.26
		size = 0.46
	elif _target.has_method("boss_marker_height"):
		var actual_height := float(_target.call("boss_marker_height"))
		if is_finite(actual_height) and actual_height > 0.0:
			height = actual_height
	_marker.global_transform = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * size), _target.global_position + Vector3.UP * height)

static func _material(colour: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.billboard_keep_scale = true
	mat.albedo_color = colour
	return mat

static func _tri(vertices: PackedVector3Array, a: Vector2, b: Vector2, c: Vector2) -> void:
	for p in [a, b, c]:
		vertices.append(Vector3(p.x, p.y, 0))

static func _make_geometry() -> ArrayMesh:
	# One open diamond (the target of the vow), with a small fang point below.
	var vertices := PackedVector3Array()
	var points := [Vector2(0, 0.60), Vector2(0.48, 0.10), Vector2(0, -0.40), Vector2(-0.48, 0.10)]
	var centre := Vector2(0, 0.10)
	for i in 4:
		var a: Vector2 = points[i]
		var b: Vector2 = points[(i + 1) % 4]
		var c := centre + (b - centre) * 0.76
		var d := centre + (a - centre) * 0.76
		_tri(vertices, a, b, c)
		_tri(vertices, a, c, d)
	_tri(vertices, Vector2(-0.10, 0.12), Vector2(0.10, 0.12), Vector2(0, -0.23))
	var normals := PackedVector3Array()
	normals.resize(vertices.size())
	normals.fill(Vector3.FORWARD)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
