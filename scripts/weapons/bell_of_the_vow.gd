extends Node3D
## A deliberate interval, measured on the game clock between actual committed
## dagger swings (manual AND automatic). A miss spends the prepared swing.
## The first accepted hostile hit may take +10 in the dagger's own Health call.
const Targets := preload("res://scripts/weapons/armament_targets.gd")
const EPS := 0.000001

var loadout: Node
var level := 0
var quiet_s := 0.0
var bonus_hits := 0
var committed_ready_swings := 0
var _run := -1
var _swing := 0
var _reservation := -1
var _prepared_swing := false
var _swing_bonus := 0
var _marker: MeshInstance3D
static var _charging_mesh: ArrayMesh
static var _ready_mesh: ArrayMesh
static var _ink: StandardMaterial3D

func _ready() -> void:
	name = "BellOfTheVow"
	_run = RunState.run_number
	# Charge once per legal physics tick before Player chooses its automatic
	# swing on that tick. A manual press consumes precisely the state displayed.
	process_physics_priority = -10
	loadout.player.attack_started.connect(_on_dagger_started)
	loadout.player.attack_area.dagger_bonus_provider = self
	_marker = MeshInstance3D.new()
	_marker.name = "VowReadiness"
	_marker.position = Vector3(0, 0.08, .95)
	_marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if _ink == null:
		_ink = StandardMaterial3D.new()
		_ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_ink.vertex_color_use_as_albedo = true
		_ink.cull_mode = BaseMaterial3D.CULL_DISABLED
		_charging_mesh = _glyph(false)
		_ready_mesh = _glyph(true)
	_marker.material_override = _ink
	_marker.mesh = _charging_mesh
	_marker.hide()
	add_child(_marker)

func set_level(l: int) -> void:
	level = clampi(l, 0, Balance.VOW_BELL_LEVELS.size() - 1)
	if level == 0: clear_context()
	else:
		quiet_s = minf(quiet_s, float(stats().quiet_s))
		_refresh_marker()

func stats() -> Dictionary:
	return Balance.VOW_BELL_LEVELS[level]

func _legal(ignore_pause: bool = false) -> bool:
	return level > 0 and RunState.run_number == _run and is_instance_valid(loadout) \
		and loadout.new_armaments_armed(ignore_pause)

## Marker remains frozen during existing pauses; the displayed readiness and
## the commit use the same threshold, not a visual animation clock.
func ready_to_ring() -> bool:
	return _legal(true) and quiet_s >= float(stats().quiet_s)-EPS

func marker_is_ready() -> bool:
	return is_instance_valid(_marker) and _marker.is_visible_in_tree() and _marker.mesh == _ready_mesh

func window_prepared() -> bool:
	return _prepared_swing and _legal(true) and loadout.player.is_swinging()

func clear_context() -> void:
	quiet_s = 0.0
	_swing += 1
	_prepared_swing = false
	_swing_bonus = 0
	if is_instance_valid(_marker): _marker.hide()

func _physics_process(delta: float) -> void:
	if not _legal():
		if not _legal(true): clear_context()
		return
	if not loadout.player.is_swinging():
		# A finished missed window cannot leak into subsequent calls.
		_prepared_swing = false
	quiet_s = minf(float(stats().quiet_s), quiet_s + delta)
	_refresh_marker()

func _refresh_marker() -> void:
	if not is_instance_valid(_marker): return
	_marker.mesh = _ready_mesh if ready_to_ring() else _charging_mesh
	_marker.visible = _legal(true)

func _on_dagger_started(_yaw: float, _target: Node3D) -> void:
	if not _legal():
		clear_context()
		return
	_swing += 1
	_prepared_swing = ready_to_ring()
	_swing_bonus = int(stats().bonus) if _prepared_swing else 0
	if _prepared_swing:
		committed_ready_swings += 1
		var at: Vector3 = loadout.player.global_position + Vector3.UP * 0.68 + Vector3.FORWARD.rotated(Vector3.UP, _yaw) * 0.45
		Events.armament_cue.emit(&"bell_of_the_vow", false, at, 0, _run)
	quiet_s = 0.0
	_refresh_marker()

func reserve_dagger_bonus(h: Health) -> int:
	if not _prepared_swing or not _legal() or not loadout.player.attack_area.is_open():
		return 0
	var target := h.get_parent() as Node3D
	if not Targets.valid(target, loadout.level_state) or Targets.health_from(target) != h:
		return 0
	# Consume locally before Health (which may synchronously kill a target or
	# transition the level). Reentrant contact cannot reserve another bonus.
	_prepared_swing = false
	_reservation = _swing
	return _swing_bonus

func finish_dagger_bonus(actual: int, hit_run: int, at: Vector3) -> void:
	if actual > 0 and hit_run == _run and RunState.run_number == _run:
		bonus_hits += 1
		Events.armament_cue.emit(&"bell_of_the_vow", true, at, actual, hit_run)
	elif actual == 0 and _reservation == _swing and _legal() and loadout.player.attack_area.is_open():
		# A real blocked/invulnerable contact isn't an accepted hit: a different
		# legitimate hostile contact in this same original window may still ring.
		_prepared_swing = true
	_reservation = -1

func _exit_tree() -> void:
	if not is_instance_valid(loadout) or not is_instance_valid(loadout.player): return
	var area: AttackHitbox = loadout.player.attack_area
	if is_instance_valid(area) and area.dagger_bonus_provider == self:
		area.dagger_bonus_provider = null

## Small non-textual ground engraving; hollow while preparing, solid silhouette
## when the actual next swing qualifies. Stable in reduced effects.
static func _glyph(filled: bool) -> ArrayMesh:
	var outline := PackedVector2Array([Vector2(-.23,-.27),Vector2(.23,-.27),Vector2(.28,-.05),
		Vector2(.53,.19),Vector2(.53,.30),Vector2(-.53,.30),Vector2(-.53,.19),Vector2(-.28,-.05)])
	var v := PackedVector3Array()
	var c := PackedColorArray()
	_poly(v,c,outline,Color("#241f29"),1.15,0)
	_poly(v,c,outline,Color("#ffdd98") if filled else Color("#aea797"),1.0,.003)
	if not filled:
		_poly(v,c,outline,Color("#241f29"),.73,.006)
	_poly(v,c,PackedVector2Array([Vector2(-.12,.34),Vector2(.12,.34),Vector2(0,.52)]),Color("#ffdd98") if filled else Color("#aea797"),1,.009)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_COLOR] = c
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
	return mesh

static func _poly(v: PackedVector3Array,c: PackedColorArray,p: PackedVector2Array,color: Color,k: float,y: float) -> void:
	for i in Geometry2D.triangulate_polygon(p):
		var point := p[i]*k
		v.append(Vector3(point.x,y,point.y))
		c.append(color)
