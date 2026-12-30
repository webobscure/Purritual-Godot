extends Node3D
## A RUN armament made by actual voluntary, resolved walking. Each small
## world-fixed ember is finite, takes one accepted hostile contact and never
## refills without another metre walked. Dash, knockback and teleports cannot
## generate an ember. The held model is separate from this ground warning.
const Targets := preload("res://scripts/weapons/armament_targets.gd")
const Contact := preload("res://scripts/presentation/impact_contact.gd")
const EPS := 0.00001
const TRACK_TOLERANCE := 0.02
const MAX_TARGETS := 16
const INK := Color("a2f6d7")
const LIFT := 0.095
static var _mesh: ArrayMesh

var loadout: Node
var level := 0
var deployments := 0
var hits := 0
var marks: Array[Dictionary] = []
var walked := 0.0
var _last := Vector3.INF
var _run := -1
var _serial := 0
var _target_wait: Dictionary = {}

func _ready() -> void:
	name = "PilgrimCenser"
	_run = RunState.run_number
	top_level = true
	if _mesh == null:
		_mesh = _make_geometry()
	for i in Balance.CENSER_CAP:
		var m := MeshInstance3D.new()
		m.name = "Ember%d" % i
		m.mesh = _mesh
		m.material_override = _material()
		m.top_level = true
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.hide()
		add_child(m)
		marks.append({"node": m, "active": false, "serial": 0, "at": Vector3.ZERO, "life": 0.0})

func set_level(l: int) -> void:
	level = clampi(l, 1, Balance.CENSER_LEVELS.size() - 1)

func stats() -> Dictionary:
	return Balance.CENSER_LEVELS[level]

func active_count() -> int:
	var n := 0
	for mark in marks:
		if mark.active:
			n += 1
	return n

func _legal(ignore_pause: bool = false) -> bool:
	return level > 0 and RunState.run_number == _run and is_instance_valid(loadout) \
		and loadout.new_armaments_armed(ignore_pause)

func _reset_walk() -> void:
	walked = 0.0
	_last = Vector3.INF

## Player supplies the exact pre/post move_and_slide endpoints. A speed cap is
## only a rejection gate: it cannot itself produce distance. Discontinuous
## samples discard unfinished distance. Sliding outside intended direction,
## wall-push, post-dash overspeed and inputless deceleration never generate it.
func observe_walk(from: Vector3, to: Vector3, wish: Vector3, delta: float, voluntary: bool) -> void:
	if not _legal() or not voluntary or not from.is_finite() or not to.is_finite() \
			or not wish.is_finite() or not is_finite(delta) or delta <= 0.0 \
			or absf(to.y - from.y) > TRACK_TOLERANCE:
		_reset_walk()
		return
	if _last.is_finite() and from.distance_to(_last) > TRACK_TOLERANCE:
		_reset_walk()
		return
	_last = to
	var movement := Vector2(to.x - from.x, to.z - from.z)
	var intended := Vector2(wish.x, wish.z)
	var distance := movement.length()
	if distance <= EPS or intended.length_squared() <= EPS \
			or distance > intended.length() * delta + 0.0001 \
			or movement.normalized().dot(intended.normalized()) < 0.65:
		_reset_walk()
		return
	# The chord is actual resolved motion, not a projected path. A skipped
	# corner or depenetration cannot stamp through even a physics-only wall.
	if not _clear_line(from, to):
		_reset_walk()
		return
	var traversed := 0.0
	# A normal physics tick walks a small fraction of a metre. Even an
	# anomalously long tick is bounded by the fixed pool and cannot burst.
	for i in Balance.CENSER_CAP:
		var need := Balance.CENSER_STEP_M - walked
		if traversed + need > distance + EPS:
			walked += maxf(0.0, distance - traversed)
			return
		traversed += need
		var at := from.lerp(to, clampf(traversed / distance, 0.0, 1.0))
		if World.is_free(at, 0.04):
			_place(at)
		walked = 0.0
	_reset_walk()
	_last = to

func _clear_line(a: Vector3, b: Vector3) -> bool:
	var from := Vector3(a.x, 0.0, a.z)
	var to := Vector3(b.x, 0.0, b.z)
	if not World.segment_clear(from, to, 0.03):
		return false
	if from.distance_squared_to(to) <= EPS:
		return true
	var ray := PhysicsRayQueryParameters3D.create(from + Vector3.UP * 0.38, to + Vector3.UP * 0.38, 1)
	ray.collide_with_areas = false
	ray.hit_from_inside = true
	return get_world_3d().direct_space_state.intersect_ray(ray).is_empty()

func _place(at: Vector3) -> void:
	var chosen: Dictionary = {}
	var oldest: Dictionary = {}
	for mark in marks:
		if not mark.active and chosen.is_empty():
			chosen = mark
		elif mark.active and (oldest.is_empty() or int(mark.serial) < int(oldest.serial)):
			oldest = mark
	if chosen.is_empty():
		chosen = oldest
	if chosen.is_empty():
		return
	_serial += 1
	chosen.serial = _serial
	chosen.active = true
	chosen.at = at
	# Keep each real ember at the rank which laid it. An upgrade while an
	# ember burns may not change its radius, lifetime, or damage retroactively.
	var rank := stats()
	chosen.life_max = rank.life
	chosen.life = rank.life
	chosen.radius = rank.radius
	chosen.damage = rank.damage
	chosen.boss_damage = rank.boss_damage
	var node: MeshInstance3D = chosen.node
	var r: float = chosen.radius
	node.global_transform = Transform3D(Basis.IDENTITY.scaled(Vector3(r, 1.0, r)), at + Vector3.UP * LIFT)
	(node.material_override as StandardMaterial3D).albedo_color = INK
	node.show()
	deployments += 1
	Events.armament_cue.emit(&"pilgrim_censer", false, at + Vector3.UP * 0.34, 0, _run)

func clear_context() -> void:
	_reset_walk()
	_target_wait.clear()
	for mark in marks:
		_hide(mark)

func _hide(mark: Dictionary) -> void:
	mark.active = false
	mark.life = 0.0
	(mark.node as MeshInstance3D).hide()

func _physics_process(delta: float) -> void:
	if not _legal(true):
		clear_context()
		return
	if not _legal() or delta <= 0.0 or not is_finite(delta):
		return
	for id in _target_wait.keys():
		var ttl := float(_target_wait[id]) - delta
		if ttl <= EPS:
			_target_wait.erase(id)
		else:
			_target_wait[id] = ttl
	if active_count() == 0:
		return
	var phase: String = loadout.level_state
	var candidates := get_tree().get_nodes_in_group("boss" if phase == "BOSS_FIGHT" else "enemies")
	for mark in marks:
		if not mark.active:
			continue
		mark.life = float(mark.life) - delta
		if float(mark.life) <= EPS:
			_hide(mark)
			continue
		var node: MeshInstance3D = mark.node
		var colour := INK
		colour.a = lerpf(0.38, 1.0, float(mark.life) / float(mark.life_max))
		(node.material_override as StandardMaterial3D).albedo_color = colour
		if _target_wait.size() >= MAX_TARGETS:
			continue
		var target := _nearest(mark, candidates, phase)
		if target == null:
			continue
		var h := Targets.health_from(target)
		var origin: Vector3 = mark.at # target guard reads the contact's real origin
		var amount: int = mark.boss_damage if phase == "BOSS_FIGHT" else mark.damage
		var id := target.get_instance_id()
		var contact := Contact.snapshot(target, origin, Vector3.FORWARD)
		var pending := Contact.capture_surface(target, contact)
		var actual := h.apply_damage_amount(amount, loadout.player, origin)
		if actual > 0:
			_hide(mark) # only spend a mark for an accepted wound
			if RunState.run_number == _run:
				contact = Contact.accepted(contact, pending)
				hits += 1
				Events.armament_cue.emit(&"pilgrim_censer", true, contact.origin, actual, _run)
			if not _legal() or phase != loadout.level_state:
				break # synchronous callbacks can end the fight
			_target_wait[id] = Balance.CENSER_REHIT_S

func _nearest(mark: Dictionary, candidates: Array, phase: String) -> Node3D:
	var best: Node3D = null
	var best_d := INF
	var best_serial := 0x7fffffff
	var origin: Vector3 = mark.at
	for n in candidates:
		if not is_instance_valid(n):
			continue
		var target := n as Node3D
		if not Targets.valid(target, phase) or _target_wait.has(target.get_instance_id()):
			continue
		var h := Targets.health_from(target)
		if h == null or h.is_invulnerable():
			continue
		var d := Vector2(target.global_position.x - origin.x, target.global_position.z - origin.z).length_squared()
		var r := float(mark.radius) + Targets.radius(target)
		if d > r * r + EPS or not _clear_line(origin, target.global_position):
			continue
		var serial: int = (target as Enemy).serial if target is Enemy else 0
		if best == null or d < best_d - EPS or (absf(d - best_d) <= EPS and \
				(serial < best_serial or (serial == best_serial and String(target.get_path()) < String(best.get_path())))):
			best = target
			best_d = d
			best_serial = serial
	return best

static func _material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = INK
	return mat

static func _tri(vertices: PackedVector3Array, a: Vector2, b: Vector2, c: Vector2) -> void:
	for p in [a, b, c]:
		vertices.append(Vector3(p.x, 0, p.y))

## A segmented, cool-coloured perimeter describes the real contact radius;
## centre a curl of incense (not an enemy's orange danger disk or seal ring).
static func _make_geometry() -> ArrayMesh:
	var verts := PackedVector3Array()
	for arc in 3:
		var start := arc * TAU / 3.0 + 0.18
		for i in 12:
			var a := start + (TAU / 3.0 - 0.36) * i / 12.0
			var b := start + (TAU / 3.0 - 0.36) * (i + 1) / 12.0
			var u := Vector2(cos(a), sin(a))
			var v := Vector2(cos(b), sin(b))
			_tri(verts, u, v, v * 0.91)
			_tri(verts, u, v * 0.91, u * 0.91)
	for j in 17:
		var a := j * PI * 1.5 / 17.0
		var b := (j + 1) * PI * 1.5 / 17.0
		var u := Vector2(cos(a), sin(a))
		var v := Vector2(cos(b), sin(b))
		var ra := lerpf(0.10, 0.56, j / 17.0)
		var rb := lerpf(0.10, 0.56, (j + 1) / 17.0)
		_tri(verts, u * ra, v * rb, v * (rb + 0.08))
		_tri(verts, u * ra, v * (rb + 0.08), u * (ra + 0.08))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
