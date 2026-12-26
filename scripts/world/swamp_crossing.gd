extends RefCounted
## Pure, seeded physical branch in the middle of the existing swamp road.
## The short lane crosses a clearly bounded patch of mud. Its longer dry bank
## is a protected additional walkway, not a teleport or a stat modifier.
const ZONE := &"swamp"
const MUCK_FACTOR := .52
const HALF_WIDTH := 2.35

static func plan(layout: RefCounted, rng: RandomNumberGenerator) -> Dictionary:
	var host := PackedVector2Array()
	for road in layout.paths:
		if road.zone == ZONE: host = road.points
	if host.size()<3: return {}
	# Use the deeper half of the existing winding primary road, well away from
	# both the altar and the big mushroom's solid footprint.
	var first := rng.randf_range(.07,.11)
	var last := rng.randf_range(.80,.86)
	var width := rng.randf_range(7.0,7.8)
	var preferred := -1.0 if rng.randf()<.5 else 1.0
	# The noise-wobbled districts can pull the start of the bend over a
	# neighbour's boundary. Try smaller/deeper genuine subsegments before
	# omitting the optional variant; no other stream consumes more rolls.
	for span:Vector2 in [Vector2(first,last),Vector2(.16,.83),Vector2(.24,.83),Vector2(.18,.75),Vector2(.30,.79)]:
		var a := host[-2].lerp(host[-1],span.x)
		var b := host[-2].lerp(host[-1],span.y)
		var forward := (b-a).normalized()
		var length := a.distance_to(b)
		if length<9.5:continue
		for bank_width:float in [width,6.1]:
			for sign_value in [preferred,-preferred]:
				var side := forward.orthogonal()*float(sign_value)
				var bank := PackedVector2Array([a,a+forward*1.3+side*bank_width,b-forward*1.3+side*bank_width,b])
				var approach := host.slice(0,host.size()-1)
				approach.append(a)
				var leave := PackedVector2Array([b,host[-1]])
				var data := {"id": &"swamp_ford", "variant": &"left_bank" if sign_value<0 else &"right_bank", "zone": ZONE,
					"short":PackedVector2Array([a,b]), "long":bank, "approach":approach, "leave":leave,
					"centre":a.lerp(b,.5), "forward":forward, "side":side, "half_length":length*.34, "half_width":HALF_WIDTH,
					"junctions":[{"id":&"swamp_lower_ford", "zone":ZONE, "at":a,"label":"Lower ford"},
						{"id":&"swamp_upper_ford", "zone":ZONE, "at":b,"label":"Upper ford"}]}
				if not fits(layout,data): continue
				data["signs"] = _signs(data)
				return data
	return {}

## Ground-plane distance from the *authored* slowdown rectangle; zero inside.
## Used by both the player's feet and the scatter planner's physical circles.
static func muck_distance(data: Dictionary, p: Vector2) -> float:
	if data.is_empty(): return INF
	var delta: Vector2 = p-data.centre
	var side: Vector2 = data.side
	var forward: Vector2 = data.forward
	return Vector2(maxf(0.0,absf(delta.dot(side))-float(data.half_width)),
		maxf(0.0,absf(delta.dot(forward))-float(data.half_length))).length()

static func movement_factor(data: Dictionary, p: Vector2) -> float:
	return MUCK_FACTOR if muck_distance(data,p)==0.0 else 1.0

static func _safe_point(layout: RefCounted, p: Vector2, margin: float, skip_primary: bool) -> bool:
	if p.length()<layout.clearing_radius+3.0 or p.length()>layout.world_radius-2.0 or layout.zone_at_xz(p)!=ZONE: return false
	for z in layout.zones:
		if p.distance_to(z.centre)<4.0+margin: return false
	for road in layout.walkways():
		if skip_primary and (road.get("zone",&"")==ZONE or road.get("id",&"")==&"swamp_dry_bank"): continue
		var points: PackedVector2Array=road.points
		for i in points.size()-1:
			if Geometry2D.get_closest_point_to_segment(p,points[i],points[i+1]).distance_to(p)<margin: return false
	return true

## Fail closed if a subsequent terrain profile competes for this land. Check
## entire real bank and muck surface including corner/edge spacing against all
## existing paths/landmarks. The host road is the only intentional overlap.
static func fits(layout: RefCounted, data: Dictionary) -> bool:
	if data.is_empty(): return false
	var bank: PackedVector2Array=data.long
	var direct: PackedVector2Array=data.short
	var room: float=layout.path_width*.5+.5
	for pts: PackedVector2Array in [direct,bank]:
		for i in pts.size()-1:
			var n := maxi(1,ceili(pts[i].distance_to(pts[i+1])/.5))
			for j in n+1:
				var p := pts[i].lerp(pts[i+1],float(j)/n)
				if not _safe_point(layout,p,room,true): return false
				if pts.size()>2 and muck_distance(data,p)<.85: return false
	# Check rectangular footprint rather than a single point at its centre.
	for x in range(-2,3):
		for z in range(-4,5):
			var p: Vector2=data.centre + data.side*(data.half_width*x/2.0) + data.forward*(data.half_length*z/4.0)
			if not _safe_point(layout,p,room,true): return false
	return true

## The visible wet warning lies before the boundary in BOTH directions.
## Dry chevrons lie on the distinct side passage, so no colour reading needed.
static func _signs(data: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary]=[]
	var short: PackedVector2Array=data.short
	var bank: PackedVector2Array=data.long
	for end in [0,-1]:
		var wet_dir := (short[1 if end==0 else 0]-short[end]).normalized()
		var dry_dir := (bank[1 if end==0 else -2]-bank[end]).normalized()
		var before: float=short[0].distance_to(short[1])*.5-float(data.half_length)
		out.append({"junction":short[end],"at":short[end]+wet_dir*maxf(.63,minf(before-.9,before*.55)),"direction":wet_dir,"wet":true})
		out.append({"junction":bank[end],"at":bank[end]+dry_dir*2.35,"direction":dry_dir,"wet":false})
	return out
