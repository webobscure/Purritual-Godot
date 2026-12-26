extends RefCounted
## One real fork cut into the radial leg of the forest's broad outer connector.
## Pure seed data. No RunState RNG, camera, spawned enemies or persisted discovery.
const ZONE := &"forest"
const RISK_WIDTH := 2.0
const LOG_SPACING := .72
const LOG_RADIUS := .80
const LOG_END := 4

static func plan(paths: Array[Dictionary], links: Array[Dictionary], rng: RandomNumberGenerator) -> Dictionary:
	var approach := PackedVector2Array()
	for spoke in paths:
		if spoke.zone == ZONE:
			approach = spoke.points.duplicate()
	# Use the wider angular interval beside the forest; the other side borders the
	# swamp's close landmark. Inspect actual endpoints, independent of reflection.
	var chosen := PackedVector2Array()
	var widest := -1.0
	for link in links:
		if link.from != ZONE and link.to != ZONE: continue
		var points: PackedVector2Array = link.points.duplicate()
		if link.to == ZONE: points.reverse()
		var span := absf(points[0].angle_to(points[-1]))
		if span > widest:
			widest = span
			chosen = points
	var inner := chosen[1]
	var outer := chosen[2]
	var forward := (outer - inner).normalized()
	var side := forward.orthogonal()
	if side.dot(inner - chosen[0]) < 0: side = -side
	var length := inner.distance_to(outer)
	var wide := rng.randf_range(8.8, 9.6)
	var lean := rng.randf_range(-.45, .45)
	var cut := PackedVector2Array([inner, outer])
	var bank := PackedVector2Array([inner, inner + forward*(length*.10 + lean) + side*wide,
		outer - forward*(length*.10 - lean) + side*wide, outer])
	var middle := inner.lerp(outer, .5)
	var reversed := rng.randi_range(0, 1) == 1
	approach.append(inner)
	return {"id": &"forest_windfall", "variant": &"crown_inward" if reversed else &"root_inward",
		"zone": ZONE, "short": cut, "long": bank, "approach": approach,
		"forward": -forward if reversed else forward, "side": side,
		"timber": middle + side * (wide*.5), "hunter_at": middle - side*1.35,
		"junctions": [{"id": &"windfall_inner", "zone": ZONE, "at": inner, "label": "Lower windfall"},
			{"id": &"windfall_outer", "zone": ZONE, "at": outer, "label": "Windfall ridge"}]}

## Fail closed if a later terrain variant competes for this space. All are
## bounded short loops at layout construction (no per-frame route solving).
static func fits(layout: RefCounted, data: Dictionary) -> bool:
	var bank: PackedVector2Array = data.long
	var tracks: Array = layout.walkways().duplicate()
	tracks.append({"points": bank})
	var clearance: float = layout.path_width*.5 + .5
	for i in range(-LOG_END,LOG_END+1):
		var p: Vector2 = data.timber + data.forward * (LOG_SPACING * i)
		if p.length()+LOG_RADIUS > layout.world_radius - 1.0: return false
		for path in tracks:
			var pts: PackedVector2Array = path.points
			for j in pts.size()-1:
				if Geometry2D.get_closest_point_to_segment(p,pts[j],pts[j+1]).distance_to(p)<LOG_RADIUS+clearance: return false
		# District landmarks are first-priority solids; even the crypt fits
		# within a 4m circle. Never put timber where one could already stand.
		for z in layout.zones:
			if p.distance_to(z.centre)<LOG_RADIUS+4.0: return false
	for pt in bank:
		if pt.length()>layout.world_radius-2.0: return false
	for j in bank.size()-1:
		for z in layout.zones:
			if Geometry2D.get_closest_point_to_segment(z.centre,bank[j],bank[j+1]).distance_to(z.centre)<4.0+clearance: return false
	var pts: PackedVector2Array = data.short
	return layout.zone_at_xz(pts[0].lerp(pts[1],.5)) == ZONE

## Only the middle of the scratched open track is more likely to produce an
## already-eligible Fast Shadow. The sheltered bank/approaches stay neutral.
static func on_game_trail(plan_data: Dictionary, p: Vector2) -> bool:
	if plan_data.is_empty(): return false
	var pts: PackedVector2Array = plan_data.short
	var a := pts[0].lerp(pts[1], .23)
	var b := pts[0].lerp(pts[1], .77)
	return Geometry2D.get_closest_point_to_segment(p, a, b).distance_squared_to(p) < RISK_WIDTH*RISK_WIDTH
