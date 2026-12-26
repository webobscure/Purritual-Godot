extends RefCounted
## Cut across the *actual* elbow of this seed's old ruins road. No shared RNG,
## saved state, fabricated map waypoints or closed-off dead end.
const ZONE := &"ruins"
const GATE_ID := &"ruins_gate"
const TRACK_ID := &"ruins_return"
const RADIUS := .56
const STEP := .91
const END := 6
const DOOR_END := 2

static func plan(l: RefCounted) -> Dictionary:
	for primary: Dictionary in l.paths:
		if primary.zone != ZONE: continue
		var p: PackedVector2Array = primary.points
		if p.size() != 4: return {}
		var a := p[0].lerp(p[1],.27)
		var b := p[2]
		var at := a.lerp(b,.53)
		var forward := a.direction_to(b)
		var short := PackedVector2Array([a,b])
		var via := PackedVector2Array([a,p[1],b])
		var fixed: Array[Vector2] = []
		var moving: Array[Vector2] = []
		for i in range(-END,END+1):
			var c := at + forward.orthogonal() * i * STEP
			if abs(i)<=DOOR_END: moving.append(c)
			else: fixed.append(c)
			# Even the tips of the buttresses must leave the entire old road
			# (and every previously reserved track) clear on the way home.
			if l.path_distance_xz(c) < RADIUS+l.path_width*.5+.5: return {}
		for i in range(25):
			var pt := a.lerp(b,i/24.0)
			if pt.length()<l.clearing_radius+3 or pt.length()>l.world_radius-3: return {}
			for z: Dictionary in l.zones:
				if pt.distance_to(z.centre)<8: return {}
			for walk: Dictionary in l.walkways():
				if walk == primary: continue
				var pts: PackedVector2Array = walk.points
				for j in pts.size()-1:
					if Geometry2D.get_closest_point_to_segment(pt,pts[j],pts[j+1]).distance_to(pt)<3.2: return {}
		var pad := at+forward*3.6
		return {"short":short,"long":via,"at":at,"switch_at":pad,"forward":forward,
			"fixed":fixed,"moving":moving,"junction":{"id":GATE_ID,"zone":ZONE,"at":pad,"label":"Ruins postern"}}
	return {}
