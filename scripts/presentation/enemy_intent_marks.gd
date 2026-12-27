extends Node3D
## Presentation only: read the actual AI decision after enemy and director upkeep.
## A windup can outlive disengagement, and a watch patrol is not a retreat.
const RETREAT := &"retreat"
const CARRIER := &"carrier"
const READ_RADIUS := 13.0
const MAX_MARKS := 6
const WIDTH := .54
const LIFT := .065
const EDGE := Color("#241f29")
const BONE := Color("#dfded0")
const AMBER := Color("#ffd18c")

static var _faces: Dictionary = {}
static var _ink: StandardMaterial3D
var _pool: Array[MeshInstance3D] = []
var _shown: Dictionary = {}
var _player: Node3D
var _hunt := false

func _ready() -> void:
	process_physics_priority = 100
	Events.level_state_changed.connect(_phase)
	Events.player_carry_changed.connect(_carry)
	Events.player_died.connect(_clear)
	Events.enemy_died.connect(_death)
	set_physics_process(false)

func bind(player: Node3D) -> void:
	_player = player

func _phase(value: String) -> void:
	_hunt = value == "HUNT" and RunState.mode_name() == "RUN"
	set_physics_process(_hunt)
	if not _hunt: _clear()

func _carry(_value: bool) -> void:
	# Synchronous throw/drop removes a mark before the thief reconsiders its goal.
	if _hunt: _refresh()

func _death(enemy: Node3D, _xp: int) -> void:
	_hide(enemy.get_instance_id())

func _physics_process(_dt: float) -> void:
	_refresh()

func _kind(e: Enemy, carrying: bool) -> StringName:
	if not e.active or e.is_dead() or e.is_stunned() or e.is_leaving() or not e.is_visible_in_tree():
		return &""
	if e.state == Enemy.State.RETREAT and e.watch_post.is_empty():
		return RETREAT
	if carrying and e.definition.steals_cats and e.goal == Enemy.Goal.CARRIED_CAT and e.state in [Enemy.State.NOTICE,Enemy.State.CHASE]:
		return CARRIER
	return &""

func _refresh() -> void:
	var cam := get_viewport().get_camera_3d()
	if not _hunt or not is_instance_valid(_player) or not _player.health.is_alive() or cam == null:
		_clear()
		return
	var at := _player.global_position
	var carrying: bool = _player.can_be_snatched()
	var rows: Array[Dictionary] = []
	for n in get_tree().get_nodes_in_group("enemies"):
		var e := n as Enemy
		if e == null or e.is_queued_for_deletion(): continue
		var distance := e.global_position.distance_squared_to(at)
		if distance > READ_RADIUS*READ_RADIUS: continue
		var kind := _kind(e,carrying)
		if kind == &"": continue
		# A Feral may retain its decoy for one upkeep interval across the turn.
		var decoy := e.decoy_target() if kind == RETREAT else null
		var dir := (decoy.global_position if decoy != null else at)-e.global_position
		dir.y = 0.0
		if dir.length_squared() < .001: continue
		dir = dir.normalized()*(-1.0 if kind == RETREAT else 1.0)
		var pin := e.global_position + dir*(e.definition.body_radius()+WIDTH*1.22)
		pin.y = LIFT
		if not cam.is_position_in_frustum(pin): continue
		rows.append({"e":e,"kind":kind,"pin":pin,"dir":dir,"distance":distance})
	if rows.is_empty():
		if not _shown.is_empty(): _clear()
		return
	rows.sort_custom(func(a: Dictionary,b: Dictionary) -> bool:
		if a.kind != b.kind: return a.kind == CARRIER
		if a.distance == b.distance: return a.e.serial < b.e.serial
		return a.distance < b.distance)
	var want := {}
	for i in mini(MAX_MARKS,rows.size()):
		var row := rows[i]
		want[row.e.get_instance_id()] = row
	for id in _shown.keys():
		if not want.has(id): _hide(id)
	for id in want:
		var row: Dictionary = want[id]
		var mark: MeshInstance3D = _shown.get(id)
		if mark == null:
			mark = _take()
			_shown[id] = mark
		var kind: StringName = row.kind
		if mark.get_meta(&"intent",&"") != kind:
			mark.mesh = _mesh(kind)
			mark.set_meta(&"intent",kind)
		var dir: Vector3 = row.dir
		mark.global_transform = Transform3D(Basis(Vector3.UP,atan2(-dir.x,-dir.z)).scaled_local(Vector3(WIDTH,1,WIDTH)),row.pin)
		mark.show()

func marker_for(e: Enemy) -> MeshInstance3D:
	return _shown.get(e.get_instance_id())

func shown_count() -> int:
	return _shown.size()

func _take() -> MeshInstance3D:
	for mark in _pool:
		if not mark.visible: return mark
	var mark := MeshInstance3D.new()
	mark.name = "IntentionRune"
	mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mark.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	if _ink == null:
		_ink = StandardMaterial3D.new()
		_ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_ink.vertex_color_use_as_albedo = true
		_ink.vertex_color_is_srgb = true
		_ink.cull_mode = BaseMaterial3D.CULL_DISABLED
	mark.material_override = _ink
	add_child(mark)
	_pool.append(mark)
	return mark

func _hide(id: int) -> void:
	if _shown.has(id):
		_shown[id].hide()
		_shown.erase(id)

func _clear() -> void:
	for mark in _pool: mark.hide()
	_shown.clear()

## Two nonverbal silhouettes with dark edges; both stay static in reduced effects.
## Local -Z points in the AI intention's direction. No depth-test bypass.
static func _mesh(kind: StringName) -> ArrayMesh:
	if _faces.has(kind): return _faces[kind]
	var shape: Array[PackedVector2Array] = []
	var ink := BONE
	if kind == RETREAT:
		for z: float in [-.84,-.14]:
			shape.append(PackedVector2Array([Vector2(-.88,z+.58),Vector2(0,z),Vector2(.88,z+.58),
				Vector2(.59,z+.80),Vector2(0,z+.36),Vector2(-.59,z+.80)]))
	else:
		shape.append(PackedVector2Array([Vector2(-.82,-.89),Vector2(-.29,-.45),Vector2(.29,-.45),
			Vector2(.82,-.89),Vector2(.92,.24),Vector2(.55,.70),Vector2(-.55,.70),Vector2(-.92,.24)]))
		ink = AMBER
	var v := PackedVector3Array()
	var c := PackedColorArray()
	for outline in shape:
		_polygon(v,c,outline,EDGE,1.16,0)
		_polygon(v,c,outline,ink,1.0,.003)
	if kind == CARRIER:
		for x: float in [-.33,.33]:
			_polygon(v,c,PackedVector2Array([Vector2(x-.19,-.04),Vector2(x,.19),Vector2(x+.19,-.04)]),EDGE,1.0,.006)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_COLOR] = c
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	_faces[kind] = mesh
	return mesh

static func _polygon(v: PackedVector3Array,c: PackedColorArray,p: PackedVector2Array,color: Color,k: float,y: float) -> void:
	var centre := Vector2.ZERO
	for point in p: centre += point
	centre /= p.size()
	for i in Geometry2D.triangulate_polygon(p):
		var point := centre+(p[i]-centre)*k
		v.append(Vector3(point.x,y,point.y))
		c.append(color)
