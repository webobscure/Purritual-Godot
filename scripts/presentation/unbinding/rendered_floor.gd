extends RefCounted
## Presentation floor only. The physical arena is flat, but its actual opaque
## submitted caps (including the ritual pit's closed upper disc) are raised.
## Reuse the batched CPU records: no new collider, scene, resource or RNG.
const StaticDecor:=preload("res://scripts/presentation/static_decor_batch.gd")
const CELL:=3.0
const MAX_MARGIN:=.22
const LIVE_GRID:=.025
const SHRINK_GRID:=.10
const FEATHER:=.065
const CLEARANCE:=.001
var patches:Array[Dictionary]=[]
var _grid:Dictionary={}
var max_height:=0.
# Camera-visible surface is static for this arena instance. Classify each
# small live skin cell once; boundary points still use exact convex tops.
var _contact_cells:Dictionary={}


func read(clearing:Node3D)->void:
	patches.clear();_grid.clear();_contact_cells.clear();max_height=0.
	for row in StaticDecor.records(clearing.get_node("Arena/Ground")):
		var shape:=row.mesh as CylinderMesh
		if shape==null or absf(shape.top_radius-shape.bottom_radius)>.00001:continue # not grass
		_add(row.node,shape,row.transform)
	var pit:Node3D=clearing.get_node("RitualPit")
	for child in pit.get_children():
		var m:=child as MeshInstance3D
		if m==null:continue
		# Closed floor disc, not tall rim stones or the vertical luminous arcs.
		if m.mesh is CylinderMesh and m.mesh.cap_top:_add(m,m.mesh,m.global_transform)
	for mark in pit.get("_runes"):
		_add(mark,mark.mesh,mark.global_transform)
	# Highest submitted opaque top wins. All tops at y<=0 use the real
	# physical Y=0 baseline; the exterior mesh is -0.015 within the wall.
	patches.sort_custom(func(a:Dictionary,b:Dictionary)->bool:return a.y>b.y)
	for row in patches:
		var r:Rect2=row.rect.grow(MAX_MARGIN)
		for x in range(floori(r.position.x/CELL),floori(r.end.x/CELL)+1):
			for z in range(floori(r.position.y/CELL),floori(r.end.y/CELL)+1):
				var k:=Vector2i(x,z)
				if not _grid.has(k):_grid[k]=[]
				_grid[k].append(row)

func _add(node:GeometryInstance3D,shape:Mesh,xf:Transform3D)->void:
	if not node.is_visible_in_tree() or shape==null:return
	var mat:=node.material_override as BaseMaterial3D
	if mat==null or mat.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED or mat.albedo_color.a<.999:return
	var upper:float=(xf*shape.get_aabb()).end.y
	if upper<=.0001:return
	var top:=PackedVector2Array()
	# Build the EXACT polygon of actual top vertices, not a circle guessed
	# from a radius, and not an AABB of the whole cylinder.
	for k in shape.get_surface_count():
		var points:PackedVector3Array=shape.surface_get_arrays(k)[Mesh.ARRAY_VERTEX]
		for p in points:
			var q:=xf*p
			if absf(q.y-upper)<.00001:top.append(Vector2(q.x,q.z))
	if top.size()<3:return
	var hull:=Geometry2D.convex_hull(top)
	if hull.size()>1 and hull[0].is_equal_approx(hull[-1]):hull.resize(hull.size()-1)
	if hull.size()<3:return
	var r:=Rect2(hull[0],Vector2.ZERO)
	for q in hull:r=r.expand(q)
	patches.append({"y":upper,"poly":hull,"rect":r,"mesh":shape,"transform":xf,"node":String(node.name)})
	max_height=maxf(max_height,upper)

## Exact support inside the authored polygon. A small optional horizontal
## margin (cell/skin edge) guarantees that a retained low point cannot miss
## a shallow step. Feather JUST outside the exact top is an anticipatory
## step/settle, never an elevation that persists after leaving the surface.
func height_at(p:Vector2,margin:=0.,feather:=0.)->float:
	var relief:=0.
	var k:=Vector2i(floori(p.x/CELL),floori(p.y/CELL))
	for row in _grid.get(k,[]):
		var height:float=row.y
		if height<=relief:break
		var poly:PackedVector2Array=row.poly
		if Geometry2D.is_point_in_polygon(p,poly):return height
		var reach:=margin+feather
		if reach<=0. or not (row.rect as Rect2).grow(reach).has_point(p):continue
		var dist2:=INF
		for i in poly.size():
			var closest:=Geometry2D.get_closest_point_to_segment(p,poly[i],poly[(i+1)%poly.size()])
			dist2=minf(dist2,closest.distance_squared_to(p))
		if dist2<=margin*margin: return height
		if feather>0. and dist2<reach*reach:
			relief=maxf(relief,height*(1.-smoothstep(margin,reach,sqrt(dist2))))
	return relief

## Constant highest patch throughout a conservative adult footprint is a
## fast path; when near ANY transition, evaluate the actual low skin cells.
func uniform_at(p:Vector2,radius:float)->float:
	var box:=Rect2(p-Vector2.ONE*radius,Vector2.ONE*radius*2.)
	for row in patches:
		if not box.intersects((row.rect as Rect2).grow(FEATHER+.036)):continue
		var poly:PackedVector2Array=row.poly
		if not Geometry2D.is_point_in_polygon(p,poly):return NAN
		for i in poly.size():
			if p.distance_squared_to(Geometry2D.get_closest_point_to_segment(p,poly[i],poly[(i+1)%poly.size()]))<radius*radius:return NAN
		return row.y
	return 0.

func exact_contact_height(point:Vector3)->float:
	var p:=Vector2(point.x,point.z)
	var cell:=Vector2i(floori(p.x/LIVE_GRID),floori(p.y/LIVE_GRID))
	if not _contact_cells.has(cell):
		var centre:=(Vector2(cell)+Vector2.ONE*.5)*LIVE_GRID
		# Fully enclosed cell gets the exact same top for every vertex.
		# A boundary cell MUST test the real point, not just its minimum-Y
		# representative or a circumscribed margin. In particular at the
		# pit lip: a nearby high disc is not a foot that still stands on it.
		if _contact_cells.size()>16384:_contact_cells.clear()
		_contact_cells[cell]=uniform_at(centre,LIVE_GRID*sqrt(2.)*.5+.000001)
	var flat:float=_contact_cells[cell]
	return flat if is_finite(flat) else height_at(p)

static func remember_low(cells:Dictionary,point:Vector3,grid:float)->void:
	var k:=Vector2i(floori(point.x/grid),floori(point.z/grid))
	if not cells.has(k) or point.y<(cells[k] as Vector3).y:cells[k]=point

func correction(cells:Dictionary,minimum:float,grid:float,extra:=.012)->float:
	var shift:=CLEARANCE-minimum
	# A discarded vertex in the same cell is at most sqrt(2)*grid away,
	# and never lower. The real nearest floor can only raise this support.
	var margin:=grid*sqrt(2.)+extra
	for q:Vector3 in cells.values():
		shift=maxf(shift,height_at(Vector2(q.x,q.z),margin,FEATHER)+CLEARANCE-q.y)
	return shift
