extends RefCounted
## Test-only graph of actual protected route centrelines. The vertices are
## sampled from every declared walkway and from free altar approaches; edges
## are only accepted when the shared, real World obstacle-circle registry says
## a body of the requested radius can continuously move between them.
## Spatial buckets keep the search small; no guessed district adjacency.

const HOME := Vector2(0,7.5)
const BUCKET := 2.0
const STEP := .9
const EDGE := 1.65
var points := PackedVector2Array()
var _index := {}
var _cells := {}
var _radius: float
var visited := 0

func _xyz(q: Vector2) -> Vector3: return Vector3(q.x,0,q.y)
func _key(q: Vector2) -> Vector2i: return Vector2i((q*100.0).round())
func _cell(q: Vector2) -> Vector2i: return Vector2i((q/BUCKET).floor())

func _add(q: Vector2) -> void:
	if not q.is_finite() or not World.is_free(_xyz(q),_radius): return
	var id := _key(q)
	if _index.has(id): return
	var i := points.size()
	_index[id]=i
	points.append(q)
	var cell := _cell(q)
	if not _cells.has(cell): _cells[cell]=[]
	_cells[cell].append(i)

func _line(a: Vector2, b: Vector2) -> void:
	var count := maxi(1,ceili(a.distance_to(b)/STEP))
	for i in range(count+1): _add(a.lerp(b,float(i)/count))

func build(l: WorldLayout,radius: float) -> void:
	points.clear()
	_index.clear()
	_cells.clear()
	_radius=radius
	# Link the real initial player position to a ring of safe inward-facing
	# altar approaches. Do not rely on shortcuts across the pit's art/centre.
	const RING := 8.0
	const SIDES := 64
	_line(HOME,HOME.normalized()*RING)
	for i in SIDES:
		_line(Vector2.from_angle(TAU*i/SIDES)*RING,Vector2.from_angle(TAU*(i+1)/SIDES)*RING)
	for road in l.paths:
		var pts: PackedVector2Array=road.points
		_line(pts[0].normalized()*RING,pts[0])
		# Join the road's exact preferred radial approach to the sampled ring,
		# even if the orientation happens between ring sample vertices.
		var a:=pts[0].normalized()*RING
		var b:=Vector2.from_angle(roundf(a.angle()/TAU*SIDES)*TAU/SIDES)*RING
		_line(a,b)
	for road in l.walkways():
		var pts: PackedVector2Array=road.points
		for i in pts.size()-1:_line(pts[i],pts[i+1])
	# Also validate every declared map location, not only endpoints selected
	# for a currently active omen. Hidden sites are included in QA, not HUD.
	for j in l.map_junctions():_add(j.at)

func _nearest(q: Vector2) -> int:
	if _index.has(_key(q)):return _index[_key(q)]
	var base:=_cell(q)
	var best:=.85
	var result:=-1
	for dx in range(-1,2):
		for dz in range(-1,2):
			for i: int in _cells.get(base+Vector2i(dx,dz),[]):
				var d:=points[i].distance_to(q)
				if d<best and World.segment_clear(_xyz(points[i]),_xyz(q),_radius):
					best=d;result=i
	return result

func search(origin:=HOME) -> PackedInt32Array:
	var parents:=PackedInt32Array()
	parents.resize(points.size())
	parents.fill(-2)
	visited=0
	var start:=_nearest(origin)
	if start<0:return parents
	parents[start]=-1
	var queue:=PackedInt32Array([start])
	var head:=0
	while head<queue.size():
		var i:=queue[head];head+=1
		var at:=points[i]
		var cell:=_cell(at)
		for dx in range(-1,2):
			for dz in range(-1,2):
				for j: int in _cells.get(cell+Vector2i(dx,dz),[]):
					if parents[j]!=-2 or at.distance_squared_to(points[j])>EDGE*EDGE:continue
					if not World.segment_clear(_xyz(at),_xyz(points[j]),_radius):continue
					parents[j]=i
					queue.append(j)
	visited=queue.size()
	return parents

func route(goal: Vector2,parents: PackedInt32Array) -> PackedVector2Array:
	var i:=_nearest(goal)
	var result:=PackedVector2Array()
	if i<0 or parents[i]==-2:return result
	while i>=0:
		result.append(points[i])
		i=parents[i]
	result.reverse()
	return result

static func length(path: PackedVector2Array) -> float:
	var d:=0.0
	for i in path.size()-1:d+=path[i].distance_to(path[i+1])
	return d
