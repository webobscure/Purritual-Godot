class_name PilgrimMapState
extends Node
## Scene-local field journal: the ordinary roads and geography are an atlas,
## not discoveries. The personal overlay is sampled only from the actual
## character's position. No cat, enemy, omen or boss data enters either layer.
signal discovery_changed

const GRAIN := 1.15 # world metres per stroke; never disclose the rest of a visited leg
const CELL := 5.0
const JUNCTION_REACH := 2.4
# A bounded dotted survey, one *actual position* per 2.5m cell. No connecting
# line, grid-centre substitution, or interpolation across a teleport.
const SURVEY_CELL := 2.5
const SURVEY_STEP := 1.35
const MAX_SURVEY := 4096
const DISTRICT_NAMES := {&"forest": "FOREST", &"swamp": "SWAMP", &"graveyard": "GRAVEYARD", &"ruins": "RUINS"}
const DISTRICT_TONES := {
	&"forest": Color("#294139"), &"swamp": Color("#443a29"),
	&"graveyard": Color("#30354a"), &"ruins": Color("#47323a"),
	&"clearing": Color("#514237"),
}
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
var _survey_anchor := Vector2(INF, INF)
var _survey_cells: Dictionary = {}
var _survey := PackedVector2Array()
var _radius: float
var _roads: Array[PackedVector2Array] = []
var _districts: Array[Dictionary] = []
var _terrain: ArrayMesh

func bind(layout: WorldLayout, walker: Node3D, pit: Node3D) -> void:
	_walker = walker
	_pit = pit
	_ink_radius = layout.path_width * 0.53
	_build_overview(layout)
	for walk in layout.walkways():
		_index_trail(walk["points"])
	var authored: Array = layout.call(&"map_junctions") if layout.has_method(&"map_junctions") else layout.crossroads
	for cross: Dictionary in authored:
		var id: StringName = cross.get("id", cross["zone"])
		var at: Vector2 = cross["at"]
		var label: String = cross.get("label", layout.zone(cross["zone"]).get("name", ""))
		_junction_sites.append({"id": id, "at": at, "label": label})
	_sample()

## Public cartography is deliberately whitelisted: the four primary roads and
## their outer loop only. Extra walkways stay hidden until actually visited.
func _build_overview(layout: WorldLayout) -> void:
	_radius = layout.world_radius
	for road in layout.paths + layout.links:
		_roads.append(road["points"].duplicate())
	for zone in layout.zones:
		var id: StringName = zone["id"]
		if DISTRICT_NAMES.has(id):
			_districts.append({"id": id, "name": DISTRICT_NAMES[id], "at": zone["centre"], "tone": DISTRICT_TONES[id]})
	# Sample the real zone rule on a polar tessellation. Cache a compact
	# coloured mesh at bind; the chart does not repaint every sample per frame.
	var vertices := PackedVector3Array()
	var colours := PackedColorArray()
	const RINGS := 24
	const SECTORS := 96
	for ring in RINGS:
		var inner := _radius * ring / RINGS
		var outer := _radius * (ring + 1) / RINGS
		for sector in SECTORS:
			var dir := Vector2.from_angle(TAU * sector / SECTORS)
			var next := Vector2.from_angle(TAU * (sector + 1) / SECTORS)
			var corners := PackedVector2Array([dir * inner, dir * outer, next * outer, next * inner])
			var mid := (corners[0] + corners[1] + corners[2] + corners[3]) * 0.25
			var tone: Color = DISTRICT_TONES[layout.zone_at_xz(mid)]
			for index in ([0, 1, 2] if ring == 0 else [0, 1, 2, 0, 2, 3]):
				var at := corners[index]
				vertices.append(Vector3(at.x, at.y, 0.0))
				colours.append(tone)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_COLOR] = colours
	_terrain = ArrayMesh.new()
	_terrain.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

func overview_radius() -> float:
	return _radius

func overview_roads() -> Array[PackedVector2Array]:
	return _roads.duplicate(true)

func overview_districts() -> Array[Dictionary]:
	var districts := _districts.duplicate(true)
	for district in districts: district["name"] = tr(district["name"])
	return districts

func overview_terrain() -> ArrayMesh:
	return _terrain

func surveyed_points() -> PackedVector2Array:
	return _survey.duplicate()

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
	if not at.is_finite(): return
	if at.distance_squared_to(_last) < 0.0324: return
	var discontinuity := not _last.is_finite() or at.distance_squared_to(_last) > 16.0
	_last = at
	var cell := Vector2i((at / CELL).floor())
	# Sample the actual position, never interpolate between frames: crossing the
	# pit or being relocated must not ink a straight line through the unknown.
	var on_road := false
	for x in range(-1, 2):
		for z in range(-1, 2):
			var indices: Array = _grid.get(cell + Vector2i(x, z), [])
			for idx: int in indices:
				var a := _geometry[idx]
				var b := _geometry[idx + 1]
				if at.distance_squared_to((a + b) * 0.5) <= _ink_radius * _ink_radius:
					on_road = true
					if not _seen.has(idx):
						_seen[idx] = true
						_ink.append(a)
						_ink.append(b)
	if discontinuity or on_road:
		_survey_anchor = at
	elif _survey_anchor.distance_squared_to(at) >= SURVEY_STEP * SURVEY_STEP:
		_survey_anchor = at
		var bucket := Vector2i((at / SURVEY_CELL).floor())
		if at.length() <= _radius and _survey.size() < MAX_SURVEY and not _survey_cells.has(bucket):
			_survey_cells[bucket] = true
			_survey.append(at)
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
