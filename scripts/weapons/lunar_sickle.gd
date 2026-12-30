extends Node3D
## A single real ritual release throws this moon blade along its committed ray.
## Outbound and homeward have independent accepted-hit ledgers. Rejected hits don't
## spend a slot; no hit (or return) travels through a solid, and no actor/RNG is spawned.
const Targets := preload("res://scripts/weapons/armament_targets.gd")
const Contact := preload("res://scripts/presentation/impact_contact.gd")
const EPS := 0.00001
const LIFT := 0.72
const OUT_INK := Color("c4edff")
const HOME_INK := Color("dbc4ff")

var loadout: Node
var level := 0
var launches := 0
var accepted_hits := 0
var active := false
var returning := false
var at := Vector3.ZERO
var direction := Vector3.FORWARD
var _distance := 0.0
var _flight_stats: Dictionary = {}
var _life := 0.0
var _run := -1
var _phase := ""
var _flight := 0
var _out_hits: Dictionary = {}
var _home_hits: Dictionary = {}
var _visual: MeshInstance3D
var _effects: Node
static var _mesh: ArrayMesh
static var _out_mat: StandardMaterial3D
static var _home_mat: StandardMaterial3D
static var _body: SphereShape3D

func _ready() -> void:
	name = "LunarSickle"
	top_level = true
	if _mesh == null:
		_mesh = _make_geometry()
		_out_mat = _material(OUT_INK)
		_home_mat = _material(HOME_INK)
		_body = SphereShape3D.new()
		_body.radius = Balance.LUNAR_SICKLE_RADIUS_M
	_visual = MeshInstance3D.new()
	_visual.name = "Crescent"
	_visual.top_level = true
	_visual.mesh = _mesh
	_visual.material_override = _out_mat
	_visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_visual.visible = false
	add_child(_visual)
	# This signal is only emitted after the true cast's one-shot validation and
	# commitment. The committed values are already locked on the ritual controller.
	loadout.player.ritual_cast.gesture_release.connect(_release)

func set_level(l: int) -> void:
	level = clampi(l, 1, Balance.LUNAR_SICKLE_LEVELS.size() - 1)

func stats() -> Dictionary:
	return Balance.LUNAR_SICKLE_LEVELS[level]

func _legal(ignore_pause: bool = false) -> bool:
	return level > 0 and is_instance_valid(loadout) and loadout.new_armaments_armed(ignore_pause)

func _same(flight: int) -> bool:
	return active and flight == _flight and _legal(true) and RunState.run_number == _run and loadout.level_state == _phase

func _release() -> void:
	if active or not _legal(): return
	var cast: RitualCast = loadout.player.ritual_cast
	var origin := _flat(cast.origin)
	var aim := _flat(cast.direction)
	if not origin.is_finite() or not aim.is_finite() or aim.length_squared() <= EPS \
			or not World.is_inside(origin, Balance.LUNAR_SICKLE_RADIUS_M): return
	# A wind-up may have moved the player; never teleport a blade through a wall
	# from a visual muzzle at a different location. Spawn on the committed origin.
	if not _space_clear(origin): return
	_flight += 1
	_run = RunState.run_number
	_phase = loadout.level_state
	at = origin
	direction = aim.normalized()
	_distance = 0.0
	_life = Balance.LUNAR_SICKLE_LIFE_S
	_flight_stats = stats().duplicate()
	_out_hits.clear()
	_home_hits.clear()
	returning = false
	active = true
	launches += 1
	_visual.material_override = _out_mat
	_visual.visible = true
	_place_visual()
	Events.armament_cue.emit(&"lunar_sickle", false, at + Vector3.UP * LIFT, 0, _run)

func clear_context() -> void:
	active = false
	returning = false
	_out_hits.clear()
	_home_hits.clear()
	_phase = ""
	_flight_stats.clear()
	_run = -1
	if is_instance_valid(_visual): _visual.visible = false

func _physics_process(delta: float) -> void:
	if not active: return
	if not _same(_flight):
		clear_context()
		return
	if not _legal() or delta <= 0.0 or not is_finite(delta): return
	_life -= delta
	if _life <= EPS:
		clear_context()
		return
	var old := at
	var distance := Balance.LUNAR_SICKLE_SPEED_OUT * delta
	if returning:
		var toward := _flat(loadout.player.global_position) - old
		var length := toward.length()
		if length <= EPS:
			clear_context()
			return
		direction = toward / length
		distance = minf(length, Balance.LUNAR_SICKLE_SPEED_HOME * delta)
	else:
		distance = minf(distance, float(_flight_stats.reach) - _distance)
	var proposed := old + direction * distance
	var safe := _safe_fraction(old, proposed)
	at = old.lerp(proposed, safe)
	var flight := _flight
	if at.distance_squared_to(old) > EPS:
		_strike_segment(old, at, flight)
	if not _same(flight): return
	if returning:
		if safe < 1.0 or at.distance_squared_to(_flat(loadout.player.global_position)) <= EPS:
			clear_context()
			return
	else:
		_distance += distance * safe
		if safe < 1.0 or _distance >= float(_flight_stats.reach) - EPS:
			returning = true
			_visual.material_override = _home_mat
	_place_visual()

# First clamp the real world boundary and registered circular solids, then sweep
# against actual layer-1 physics for even authored/unregistered walls. A collision
# stops the outbound path and starts recall; a blocked recall simply dissipates.
func _safe_fraction(a: Vector3, b: Vector3) -> float:
	if not _space_clear(a): return 0.0
	var rad := Balance.LUNAR_SICKLE_RADIUS_M
	var high := 1.0
	if not World.is_inside(b, rad) or not World.segment_clear(a, b, rad):
		var low := 0.0
		for i in 12:
			var m := (low + high) * 0.5
			var point := a.lerp(b, m)
			if World.is_inside(point, rad) and World.segment_clear(a, point, rad): low = m
			else: high = m
		high = low
	var q := _query(a)
	q.motion = (b - a) * high
	var fractions := get_world_3d().direct_space_state.cast_motion(q)
	if fractions.size() != 2: return 0.0
	var limit := high * fractions[0]
	# Keep a small separation from the wall so recall can reverse next tick.
	if limit < 1.0:
		limit = maxf(0.0, limit - 0.015 / maxf(EPS, a.distance_to(b)))
	return limit

func _query(p: Vector3) -> PhysicsShapeQueryParameters3D:
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = _body
	q.transform = Transform3D(Basis.IDENTITY, p + Vector3.UP * LIFT)
	q.collision_mask = 1
	q.collide_with_areas = false
	return q

func _space_clear(p: Vector3) -> bool:
	return World.is_free(p, Balance.LUNAR_SICKLE_RADIUS_M) and get_world_3d().direct_space_state.intersect_shape(_query(p), 1).is_empty()

func _visible_contact(from: Vector3, to: Vector3) -> bool:
	if not World.segment_clear(from, to): return false
	if from.distance_squared_to(to) <= EPS: return true
	var ray := PhysicsRayQueryParameters3D.create(from + Vector3.UP * LIFT, to + Vector3.UP * LIFT, 1)
	ray.collide_with_areas = false
	ray.hit_from_inside = true
	return get_world_3d().direct_space_state.intersect_ray(ray).is_empty()

# Contact order is path order, with stable enemy serial/path as tie-breaker, not
# physics query order. Each Health can pay once per leg regardless of body/area
# duplication. Check validity again after every synchronous damage callback.
func _strike_segment(a: Vector3, b: Vector3, flight: int) -> void:
	var line := b - a
	var length_squared := line.length_squared()
	var candidates: Array = []
	var ledger := _home_hits if returning else _out_hits
	for n in get_tree().get_nodes_in_group("boss" if _phase == "BOSS_FIGHT" else "enemies"):
		var target := n as Node3D
		if not Targets.valid(target, _phase): continue
		var h := Targets.health_from(target)
		if h == null or ledger.has(h.get_instance_id()): continue
		var centre := _flat(target.global_position)
		var t := clampf((centre - a).dot(line) / length_squared, 0.0, 1.0)
		var nearest := a + line * t
		var radius := Targets.radius(target) + Balance.LUNAR_SICKLE_RADIUS_M
		if nearest.distance_squared_to(centre) <= radius * radius:
			candidates.append([t, target.serial if target is Enemy else 0, String(target.get_path()), target])
	candidates.sort_custom(func(x: Array, y: Array) -> bool:
		if x[0] != y[0]: return x[0] < y[0]
		if x[1] != y[1]: return x[1] < y[1]
		return x[2] < y[2])
	for entry in candidates:
		if not _same(flight) or not _legal(): break
		var target: Node3D = entry[3] if is_instance_valid(entry[3]) else null
		if not Targets.valid(target, _phase): continue
		var h := Targets.health_from(target)
		if h == null: continue
		var id := h.get_instance_id()
		if ledger.has(id): continue
		var centre := _flat(target.global_position)
		var nearest := a + line * clampf((centre - a).dot(line) / length_squared, 0.0, 1.0)
		var radius := Targets.radius(target) + Balance.LUNAR_SICKLE_RADIUS_M
		if nearest.distance_squared_to(centre) > radius * radius or not _visible_contact(nearest, centre): continue
		# Previous segment's origin, not current player position: a real returning
		# blade approaches a guarded enemy from the other side.
		var contact := Contact.snapshot(target, a, direction)
		var pending := Contact.capture_surface(target, contact)
		var amount: int = _flight_stats["boss_damage" if _phase == "BOSS_FIGHT" else "damage"]
		var run := _run
		ledger[id] = true # reserve before synchronous Health callbacks
		var actual := h.apply_damage_amount(amount, loadout.player, a)
		if actual > 0 and RunState.run_number == run:
			contact = Contact.accepted(contact, pending)
			accepted_hits += 1
			Events.armament_cue.emit(&"lunar_sickle", true, contact.origin, actual, run)
			if not is_instance_valid(_effects): _effects = get_tree().get_first_node_in_group("effects")
			if is_instance_valid(_effects) and contact.origin.is_finite():
				_effects.spark(contact.origin, HOME_INK if returning else OUT_INK, -contact.basis.z, 0.54, CombatFeedback.FX_LOW)
		elif _same(flight): ledger.erase(id)

func _place_visual() -> void:
	_visual.global_transform = Transform3D(Basis.looking_at(direction, Vector3.UP), at + Vector3.UP * LIFT)

static func _flat(p: Vector3) -> Vector3:
	return Vector3(p.x, 0, p.z)

static func _material(ink: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = ink
	m.emission_enabled = true
	m.emission = ink
	m.emission_energy_multiplier = 1.35
	return m

# A blade-wide crescent rather than a generic bright orb. The pointed ends and
# concave cutting edge remain legible from the actual high gameplay camera.
static func _make_geometry() -> ArrayMesh:
	var v := PackedVector3Array()
	var r := Balance.LUNAR_SICKLE_RADIUS_M
	for i in 32:
		var t := float(i) / 32.0 * PI
		var u := float(i + 1) / 32.0 * PI
		var p := Vector3(-cos(t) * r, 0, -sin(t) * r)
		var q := Vector3(-cos(u) * r, 0, -sin(u) * r)
		var inner_p := Vector3(p.x, 0, -sin(t) * r * 0.35)
		var inner_q := Vector3(q.x, 0, -sin(u) * r * 0.35)
		v.append_array(PackedVector3Array([p, q, inner_q, p, inner_q, inner_p]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
