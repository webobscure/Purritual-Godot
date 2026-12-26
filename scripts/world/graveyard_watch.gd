extends RefCounted
## Two uncharted roads link the burial spoke to one tangential outer-road leg.
## A straight aisle between two facing vaults, or a wider pallbearers' walk.
## All points are XZ. The patrol uses the same worn ground as the player.
const ZONE := &"graveyard"
const VAULT_RADIUS := 1.65 # enclosing disk incl. roof and all four actual collider circles
const WATCH_HALF := 3.9
const WATCH_WIDTH := 2.45
const PATROL_HALF := 1.6
const FORK_HALF := 5.7 # both real decisions are outside the stakes but within sight

static func plan(layout: RefCounted) -> Dictionary:
	var spoke := PackedVector2Array()
	for road in layout.paths:
		if road.zone == ZONE: spoke = road.points
	if spoke.size() < 4: return {}
	var rng: RandomNumberGenerator = layout.rng_for("crypt_watch")
	var options: Array[PackedVector2Array] = []
	for link in layout.links:
		if link.from != ZONE and link.to != ZONE: continue
		var pts: PackedVector2Array = link.points.duplicate()
		if link.to == ZONE: pts.reverse()
		options.append(pts)
	if rng.randi_range(0,1) == 1: options.reverse()
	for edge in options:
		for cut in [.95, .75, .55]:
			var a := spoke[1].lerp(spoke[2], cut)
			var b := edge[1]
			var forward := (b-a).normalized()
			if a.distance_to(b) < 14: continue
			var mid := a.lerp(b, .5)
			var side := forward.orthogonal()
			if side.dot(mid-spoke[-1]) < 0: side = -side
			var lower := mid-forward*FORK_HALF
			var upper := mid+forward*FORK_HALF
			var aisle := PackedVector2Array([a,lower,upper,b])
			var direct := PackedVector2Array([lower,upper])
			var pall := PackedVector2Array([lower,lower+forward*1.25+side*10,upper-forward*1.25+side*10,upper])
			var vaults := PackedVector2Array([mid+side*4.05,mid-side*4.05])
			if not _fits(layout,aisle,pall,vaults): continue
			var approach := PackedVector2Array([spoke[0],spoke[1],a,lower])
			return {"id": &"graveyard_watch", "zone": ZONE, "short": direct, "long": pall, "approach": approach, "aisle": aisle,
				"vaults": vaults, "side": side, "forward": forward, "mid": mid,
				"patrol": PackedVector2Array([mid-forward*PATROL_HALF,mid+forward*PATROL_HALF]),
				"junctions": [{"id": &"crypt_watch_inner", "zone":ZONE,"at":lower,"label":"Watch aisle"},
					{"id": &"crypt_watch_outer", "zone":ZONE,"at":upper,"label":"Pallbearers' turn"}]}
	return {}

static func _distance(p: Vector2, line: PackedVector2Array) -> float:
	var best := INF
	for i in line.size()-1:
		best = minf(best,Geometry2D.get_closest_point_to_segment(p,line[i],line[i+1]).distance_to(p))
	return best

static func _fits(l: RefCounted, direct: PackedVector2Array, pall: PackedVector2Array, vaults: PackedVector2Array) -> bool:
	var keep: float = l.path_width*.5 + .50
	for line: PackedVector2Array in [direct,pall]:
		for pt in line:
			if pt.length()>l.world_radius-2.0: return false
		# No unmarked intersections through some other authored feature; the
		# only permitted joins are the two real branch mouths.
		for road in l.walkways():
			var pts: PackedVector2Array = road.points
			for i in line.size()-1:
				for j in pts.size()-1:
					var x = Geometry2D.segment_intersects_segment(line[i],line[i+1],pts[j],pts[j+1])
					if x != null and x.distance_to(line[0])>.05 and x.distance_to(line[-1])>.05: return false
		for z in l.zones:
			if _distance(z.centre,line) < 4.0+keep: return false
		for c in vaults:
			if _distance(c,line) < VAULT_RADIUS+keep: return false
	for c in vaults:
		if c.length()+VAULT_RADIUS>l.world_radius-1: return false
		for z in l.zones:
			if c.distance_to(z.centre)<4.0+VAULT_RADIUS: return false
		for road in l.walkways():
			if _distance(c,road.points) < VAULT_RADIUS+keep: return false
	if l.zone_at_xz(direct[0].lerp(direct[-1],.5)) != ZONE: return false
	return true

## Unlike a global detection circle, this deliberately ends before both mouths.
## LOS and the actor's real detection distance are checked by Enemy as well.
static func covers(data: Dictionary, p: Vector2) -> bool:
	var to: Vector2 = p - data.mid
	return absf(to.dot(data.forward)) < WATCH_HALF and absf(to.dot(data.side)) < WATCH_WIDTH
