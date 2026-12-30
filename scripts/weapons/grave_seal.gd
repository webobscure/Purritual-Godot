extends Node3D
## GRAVE SEAL — escape-route weapon. A real accepted dash must cover the minimum
## unobstructed displacement before placing a world-fixed seal at its departure.
## After a short visible arm time the first hostile body reaching it consumes it.
## No projected path, extra dash, shove, pulse, random roll or area physics body.

const Targets := preload("res://scripts/weapons/armament_targets.gd")
const ImpactContact := preload("res://scripts/presentation/impact_contact.gd")
const POOL := 3
const LIFT := 0.075
const EPS := 0.00001
const TRAVEL_TOLERANCE := 0.04
const INK := Color("d6c3ff")
const DORMANT := Color("8577ad")

var loadout: Node
var level: int = 0
var deployments: int = 0
var hits: int = 0
var remaining: float = 0.0
var tracking: bool = false
var slots: Array[Dictionary] = []
var _run: int = -1
var _track_phase: String = ""
var _departure := Vector3.ZERO
var _last := Vector3.ZERO
var _travel: float = 0.0
var _serial: int = 0
var _effects: Node
static var _mesh: ArrayMesh
static var _unarmed_mat: StandardMaterial3D
static var _armed_mat: StandardMaterial3D

func _ready() -> void:
	name = "GraveSeal"
	_run = RunState.run_number
	top_level = true
	if _mesh == null:
		_mesh = _make_geometry()
		_unarmed_mat = _material(DORMANT)
		_armed_mat = _material(INK)
	for i in POOL:
		var m := MeshInstance3D.new()
		m.name = "Seal%d" % i
		m.top_level = true
		m.mesh = _mesh
		m.material_override = _unarmed_mat
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.visible = false
		add_child(m)
		slots.append({"node": m, "active": false, "serial": 0, "at": Vector3.ZERO,
			"arm": 0.0, "life": 0.0, "radius": 0.0, "damage": 0, "boss_damage": 0})

func set_level(l: int) -> void:
	level = clampi(l, 1, Balance.GRAVE_SEAL_LEVELS.size() - 1)

func stats() -> Dictionary:
	return Balance.GRAVE_SEAL_LEVELS[level]

func active_count() -> int:
	var amount := 0
	for slot in slots:
		if slot["active"]:
			amount += 1
	return amount

func _legal(ignore_pause: bool = false) -> bool:
	return level > 0 and RunState.run_number == _run and is_instance_valid(loadout) \
		and loadout.new_armaments_armed(ignore_pause)

func begin_dash(origin: Vector3) -> void:
	end_dash()
	if remaining > EPS or not _legal() or not origin.is_finite():
		return
	tracking = true
	_departure = origin
	_last = origin
	_track_phase = loadout.level_state

func end_dash() -> void:
	tracking = false
	_track_phase = ""
	_travel = 0.0

## Observer of actual motion after move_and_slide, not the cosmetic dash trail.
## Interruption/teleport/wall contact invalidates an unfinished placement. Normal
## collision-free carry-shortened dashes still work if they cover the threshold.
func observe_dash(from: Vector3, to: Vector3, max_distance: float, blocked: bool) -> void:
	if not tracking:
		return
	if not _legal() or loadout.level_state != _track_phase or blocked \
			or not from.is_finite() or not to.is_finite() or not is_finite(max_distance) \
			or max_distance <= 0.0 or from.distance_to(_last) > TRAVEL_TOLERANCE \
			or absf(to.y - from.y) > TRAVEL_TOLERANCE:
		end_dash()
		return
	var distance := Vector2(to.x - from.x, to.z - from.z).length()
	if distance > max_distance + TRAVEL_TOLERANCE:
		end_dash()
		return
	_last = to
	_travel += distance
	if _travel + EPS >= Balance.GRAVE_SEAL_MIN_DASH_M:
		var origin := _departure
		end_dash() # spend at most one seal for this actual dash
		_place_seal(origin)

func clear_context() -> void:
	end_dash()
	for slot in slots:
		_hide(slot)

func _physics_process(delta: float) -> void:
	if not _legal(true):
		clear_context()
		return
	if not _legal() or delta <= 0.0 or not is_finite(delta):
		return
	remaining = maxf(0.0, remaining - delta)
	if remaining < EPS:
		remaining = 0.0
	if active_count() == 0:
		return
	var phase: String = loadout.level_state
	var group := "boss" if phase == "BOSS_FIGHT" else "enemies"
	var candidates: Array = []
	var scanned := false
	for slot in slots:
		if not slot["active"]:
			continue
		var step := delta
		if float(slot["arm"]) > 0.0:
			step = maxf(0.0, delta - float(slot["arm"]))
			slot["arm"] = maxf(0.0, float(slot["arm"]) - delta)
			if float(slot["arm"]) > EPS:
				continue
			slot["arm"] = 0.0
			(slot["node"] as MeshInstance3D).material_override = _armed_mat
		slot["life"] = float(slot["life"]) - step
		if float(slot["life"]) <= EPS:
			_hide(slot)
			continue
		if not scanned:
			candidates = get_tree().get_nodes_in_group(group)
			scanned = true
		var target := _nearest(slot, candidates, phase)
		if target != null:
			_trigger(slot, target, phase)
			# Health can synchronously end this fight or start a new run.
			if not _legal() or loadout.level_state != phase:
				break

func _place_seal(at: Vector3) -> void:
	if remaining > EPS or not _legal() or not at.is_finite():
		return
	var s := stats()
	var chosen: Dictionary = {}
	var oldest: Dictionary = {}
	for slot in slots:
		if not slot["active"] and chosen.is_empty():
			chosen = slot
		elif slot["active"] and (oldest.is_empty() or int(slot["serial"]) < int(oldest["serial"])):
			oldest = slot
	if active_count() >= int(s["cap"]) or chosen.is_empty():
		chosen = oldest
	if chosen.is_empty():
		return
	_serial += 1
	chosen["serial"] = _serial
	chosen["active"] = true
	chosen["at"] = at
	chosen["arm"] = Balance.GRAVE_SEAL_ARM_S
	chosen["life"] = s["life"]
	chosen["radius"] = s["radius"]
	chosen["damage"] = s["damage"]
	chosen["boss_damage"] = s["boss_damage"]
	var node: MeshInstance3D = chosen["node"]
	var radius: float = chosen["radius"]
	node.global_transform = Transform3D(Basis.IDENTITY.scaled(Vector3(radius, 1.0, radius)), at + Vector3.UP * LIFT)
	node.material_override = _unarmed_mat
	node.visible = true
	remaining = float(s["period"]) * maxf(0.05, RunState.value(RunState.WEAPON_COOLDOWN))
	deployments += 1

func _nearest(slot: Dictionary, candidates: Array, phase: String) -> Node3D:
	var best: Node3D = null
	var best_d := INF
	var best_serial := 0x7fffffff
	var centre: Vector3 = slot["at"]
	for n in candidates:
		if not is_instance_valid(n):
			continue
		var target := n as Node3D
		if not Targets.valid(target, phase):
			continue
		var d := Vector2(target.global_position.x - centre.x, target.global_position.z - centre.z).length_squared()
		var radius := float(slot["radius"]) + Targets.radius(target)
		if d > radius * radius + EPS:
			continue
		var serial: int = (target as Enemy).serial if target is Enemy else 0
		if best == null or d < best_d - EPS or (absf(d - best_d) <= EPS and \
				(serial < best_serial or (serial == best_serial and String(target.get_path()) < String(best.get_path())))):
			best = target
			best_d = d
			best_serial = serial
	return best

func _trigger(slot: Dictionary, target: Node3D, phase: String) -> void:
	if not slot["active"] or not _legal() or not Targets.valid(target, phase):
		return
	var player: Node3D = loadout.player
	var h := Targets.health_from(target)
	var amount: int = slot["boss_damage"] if phase == "BOSS_FIGHT" else slot["damage"]
	var at: Vector3 = slot["at"]
	var contact := ImpactContact.snapshot(target, at, Vector3.FORWARD)
	var pending := ImpactContact.capture_surface(target, contact)
	_hide(slot) # consume before synchronous Health and XP callbacks
	if h != null and h.apply_damage(amount, player, at) and RunState.run_number == _run:
		contact = ImpactContact.accepted(contact, pending)
		hits += 1
		if not is_instance_valid(_effects):
			_effects = get_tree().get_first_node_in_group("effects")
		if is_instance_valid(_effects) and contact.origin.is_finite():
			_effects.spark(contact.origin, INK, -contact.basis.z, 0.48, CombatFeedback.FX_LOW)

func _hide(slot: Dictionary) -> void:
	slot["active"] = false
	slot["arm"] = 0.0
	slot["life"] = 0.0
	(slot["node"] as MeshInstance3D).visible = false

static func _material(colour: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = colour
	return mat

static func _tri(vertices: PackedVector3Array, a: Vector2, b: Vector2, c: Vector2) -> void:
	for p in [a, b, c]:
		vertices.append(Vector3(p.x, 0, p.y))

static func _quad(vertices: PackedVector3Array, a: Vector2, b: Vector2, c: Vector2, d: Vector2) -> void:
	_tri(vertices, a, b, c)
	_tri(vertices, a, c, d)

static func _make_geometry() -> ArrayMesh:
	# Six open stone arcs make the radius visible from the first armed frame;
	# a central spindle distinguishes the friendly rune from enemy hazard rings.
	var vertices := PackedVector3Array()
	for i in 6:
		for k in 6:
			var a := TAU * float(i) / 6.0 + 0.09 + float(k) * (TAU / 6.0 - 0.18) / 6.0
			var b := a + (TAU / 6.0 - 0.18) / 6.0
			var u := Vector2(cos(a), sin(a))
			var v := Vector2(cos(b), sin(b))
			_quad(vertices, u, v, v * 0.88, u * 0.88)
	_quad(vertices, Vector2(0, -0.62), Vector2(0.15, 0), Vector2(0, 0.62), Vector2(-0.15, 0))
	_quad(vertices, Vector2(-0.41, -0.06), Vector2(0.41, -0.06), Vector2(0.41, 0.06), Vector2(-0.41, 0.06))
	var normals := PackedVector3Array()
	normals.resize(vertices.size())
	normals.fill(Vector3.UP)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
