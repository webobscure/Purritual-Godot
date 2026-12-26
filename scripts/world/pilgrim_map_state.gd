class_name PilgrimMapState
extends Node
## A disposable field journal, owned by a single ordinary clearing. Only paths and
## physical waymarks are sampled: no cat, omen, spawn or boss data enters the journal.
signal discovery_changed

const GRAIN := 1.15 # world metres per stroke; never disclose the rest of a visited leg
const CELL := 5.0
const JUNCTION_REACH := 2.4
var _walker: Node3D
var _pit: Node3D
var _ink_radius := 1.6
var _grid: Dictionary = {} # cell => indices of short, authored walkway segments
var _geometry := PackedVector2Array() # endpoint pairs, private
var _seen: Dictionary = {}
var _ink := PackedVector2Array()
var _junction_sites: Array[Dictionary] = []
var _known: Dictionary = {}
var _names: Dictionary = {}
var _last := Vector2(INF, INF)

func bind(layout: WorldLayout, walker: Node3D, pit: Node3D) -> void:
	_walker = walker
	_pit = pit
	_ink_radius = layout.path_width * 0.53
	for walk in layout.walkways():
		_index_trail(walk["points"])
	var authored: Array = layout.call(&"map_junctions") if layout.has_method(&"map_junctions") else layout.crossroads
	for cross: Dictionary in authored:
		var id: StringName = cross.get("id", cross["zone"])
		var at: Vector2 = cross["at"]
		var label: String = cross.get("label", layout.zone(cross["zone"]).get("name", ""))
		_junction_sites.append({"id": id, "at": at, "label": label})
	_sample()

func _index_trail(points: PackedVector2Array) -> void:
	for i in range(1, points.size()):
		var a := points[i - 1]
		var b := points[i]
		var steps := ceili(a.distance_to(b) / GRAIN)
		for j in steps:
			var start := a.lerp(b, float(j) / steps)
			var end := a.lerp(b, float(j + 1) / steps)
			var idx := _geometry.size()
			_geometry.append(start)
			_geometry.append(end)
			var key := Vector2i(((start + end) / (2.0 * CELL)).floor())
			if not _grid.has(key): _grid[key] = []
			_grid[key].append(idx)

func _physics_process(_dt: float) -> void:
	_sample()

func _sample() -> void:
	if not is_instance_valid(_walker): return
	var at := Vector2(_walker.global_position.x, _walker.global_position.z)
	if at.distance_squared_to(_last) < 0.0324: return
	_last = at
	var cell := Vector2i((at / CELL).floor())
	# Sample the actual position, never interpolate between frames: crossing the
	# pit or being relocated must not ink a straight line through the unknown.
	for x in range(-1, 2):
		for z in range(-1, 2):
			var indices: Array = _grid.get(cell + Vector2i(x, z), [])
			for idx: int in indices:
				if _seen.has(idx): continue
				var a := _geometry[idx]
				var b := _geometry[idx + 1]
				if at.distance_squared_to((a + b) * 0.5) <= _ink_radius * _ink_radius:
					_seen[idx] = true
					_ink.append(a)
					_ink.append(b)
	for site in _junction_sites:
		var id: StringName = site["id"]
		if _known.has(id): continue
		var point: Vector2 = site["at"]
		if point.distance_squared_to(at) <= JUNCTION_REACH * JUNCTION_REACH:
			_known[id] = Vector3(point.x, 0.0, point.y)
			_names[id] = site["label"]
			discovery_changed.emit()

## Public geometry is already redacted. A UI or waypoint can never select an
## unreached fork just because the generator knows its position.
func discovered_junctions() -> Dictionary:
	return _known.duplicate()

func junction_label(id: StringName) -> String:
	return tr(_names[id]) if _names.has(id) else ""

func visited_segments() -> PackedVector2Array:
	return _ink.duplicate()

func player_position() -> Vector3:
	return _walker.global_position

func pit_position() -> Vector3:
	return _pit.global_position
