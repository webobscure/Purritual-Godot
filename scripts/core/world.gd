extends Node
## The world's shared answers for anything that moves: where the edge is, which zone this
## is, what stands in the way and how to get round it. The player, cats and (later)
## enemies ask here instead of each carrying its own idea of the arena.
##
## The layout comes from WorldLayout (one seed, one world). WorldBuilder builds the
## visible world from it and registers every solid obstacle here; until a level does that
## (a test building a lone cat, say) there is a layout and no obstacles, which is an empty
## round field.
##
## Obstacles are circles on the ground, kept in a coarse grid so a query only looks at
## its neighbourhood. The same circles are the colliders WorldBuilder makes, so what
## steering avoids and what physics blocks are one and the same.

const CELL := 4.0

var layout: WorldLayout
var _grid: Dictionary = {}   # Vector2i -> Array[Vector3] (x, z, radius)
var _count: int = 0

func _ready() -> void:
	use_layout(WorldLayout.new())

func use_layout(l: WorldLayout) -> void:
	layout = l
	_grid.clear()
	_count = 0

# --- bounds and zones -------------------------------------------------------------------

func is_inside(p: Vector3, margin: float = 0.0) -> bool:
	return layout.is_inside(p, margin)

func distance_to_edge(p: Vector3) -> float:
	return layout.distance_to_edge(p)

func contain(p: Vector3, margin: float = 0.0) -> Vector3:
	return layout.contain(p, margin)

func zone_at(p: Vector3) -> StringName:
	return layout.zone_at(p)

# --- obstacles --------------------------------------------------------------------------

func add_obstacle(at: Vector3, radius: float) -> void:
	var key := _cell(Vector2(at.x, at.z))
	if not _grid.has(key):
		_grid[key] = []
	_grid[key].append(Vector3(at.x, at.z, radius))
	_count += 1

## Remove only an exact registered circle; neighbouring solids and counts remain intact.
func remove_obstacle(at: Vector3, radius: float) -> void:
	var key := _cell(Vector2(at.x, at.z))
	if not _grid.has(key): return
	var bucket: Array = _grid[key]
	var idx := bucket.find(Vector3(at.x, at.z, radius))
	if idx < 0: return
	bucket.remove_at(idx)
	if bucket.is_empty(): _grid.erase(key)
	_count -= 1

func obstacle_count() -> int:
	return _count

## Obstacles whose circle comes within `reach` of a point. Each as Vector3(x, z, radius).
func obstacles_near(p: Vector3, reach: float) -> Array:
	var out := []
	var c := _cell(Vector2(p.x, p.z))
	var span := int(ceil((reach + 2.0) / CELL))
	for dx in range(-span, span + 1):
		for dz in range(-span, span + 1):
			var key := c + Vector2i(dx, dz)
			if not _grid.has(key):
				continue
			for o: Vector3 in _grid[key]:
				if Vector2(o.x - p.x, o.y - p.z).length() - o.z <= reach:
					out.append(o)
	return out

## Room for something of `radius` here: inside the world and clear of every obstacle.
func is_free(p: Vector3, radius: float) -> bool:
	if not is_inside(p, radius):
		return false
	for o: Vector3 in obstacles_near(p, radius):
		if Vector2(o.x - p.x, o.y - p.z).length() < o.z + radius:
			return false
	return true

## Bends a wanted heading so a body of `radius` at `p` goes round what is ahead of it and
## turns back from the edge of the world. Returns a unit vector on the ground plane (or
## zero for zero). A plain steering rule — enough for cats that flee and wander; anything
## that must path across the map gets real pathfinding when it exists.
## With `through_obstacles` (a ghost, phasing) only the edge is avoided.
func steer(p: Vector3, wanted: Vector3, radius: float, look: float = 2.4, through_obstacles: bool = false) -> Vector3:
	var dir := Vector3(wanted.x, 0.0, wanted.z)
	if dir.length_squared() < 1e-6:
		return Vector3.ZERO
	dir = dir.normalized()
	var push := Vector3.ZERO
	for o: Vector3 in ([] if through_obstacles else obstacles_near(p, look + radius)):
		var to := Vector3(o.x - p.x, 0.0, o.y - p.z)
		var ahead := to.dot(dir)
		if ahead <= 0.0:
			continue
		var lateral := to - dir * ahead
		var clearance := o.z + radius + 0.25
		if lateral.length() >= clearance:
			continue
		# Sideways, away from the obstacle; harder the closer and more head-on it is.
		var away := -lateral.normalized() if lateral.length_squared() > 1e-6 else Vector3(-dir.z, 0.0, dir.x)
		push += away * (1.0 - lateral.length() / clearance) * (1.0 - ahead / (look + o.z))
	var edge := distance_to_edge(p)
	if edge < 3.0:
		var inward := -Vector3(p.x, 0.0, p.z).normalized()
		push += inward * (1.0 - edge / 3.0) * 1.5
	var out := dir + push * 1.6
	return out.normalized() if out.length_squared() > 1e-6 else dir

## Whether a body of `radius` can travel straight from `a` to `b` without touching an
## obstacle (the ground plane only). Stage C2's shooters ask this before they fire.
func segment_clear(a: Vector3, b: Vector3, radius: float = 0.0) -> bool:
	var a2 := Vector2(a.x, a.z)
	var b2 := Vector2(b.x, b.z)
	var mid := (a2 + b2) * 0.5
	var half := a2.distance_to(b2) * 0.5
	for o: Vector3 in obstacles_near(Vector3(mid.x, 0.0, mid.y), half + radius):
		var c := Vector2(o.x, o.y)
		var closest := Geometry2D.get_closest_point_to_segment(c, a2, b2)
		if closest.distance_to(c) < o.z + radius:
			return false
	return true

func _cell(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x / CELL), floori(p.y / CELL))
