extends RefCounted
## An uncommon loop off the actual approach to a deeper, dangerous district.
## Pure seed data: no scene, spawn director, saved discovery or live RNG state.
const TRACK_ID := &"quiet_way"
const CHANCE := .24
const CORE_RADIUS := 1.65
const WINDOW_S := 9.0

static func plan(l: RefCounted) -> Dictionary:
	if not l.expanded_run:return {}
	var rng:RandomNumberGenerator=l.rng_for("quiet_branch")
	if rng.randf()>=CHANCE:return {}
	var zones: Array[StringName]=[&"graveyard",&"ruins"]
	if rng.randf()<.5:zones.reverse()
	var preferred := 1.0 if rng.randf()<.5 else -1.0
	var width := rng.randf_range(6.6,7.4)
	for zone_id in zones:
		var host:=PackedVector2Array()
		for road in l.paths:
			if road.zone==zone_id:host=road.points
		if host.size()<4:continue
		# Always before the difficult outer landmark. Try both real primary
		# bends, different sizes and either side in a fixed order. No extra
		# random draws when existing authored terrain vetoes a possibility.
		for leg in [0,1]:
			for span:Vector2 in [Vector2(.43,.93),Vector2(.24,.79),Vector2(.12,.95)]:
				var a:=host[leg].lerp(host[leg+1],span.x)
				var b:=host[leg].lerp(host[leg+1],span.y)
				var length:=a.distance_to(b)
				if a.length()<22.0 or length<11.0:continue
				var forward:Vector2=a.direction_to(b)
				for bank_width:float in [width,6.1]:
					for sign_value in [preferred,-preferred]:
						var side:=forward.orthogonal()*float(sign_value)
						var path:=PackedVector2Array([a,a+forward*1.35+side*bank_width,b-forward*1.35+side*bank_width,b])
						# Only the separated central bank is quiet, never the main
						# road or either shared entrance. Rounded caps are bounded
						# by the independent main-road clearance below.
						var core:=PackedVector2Array([a.lerp(path[1],.72),path[1],path[2],b.lerp(path[2],.72)])
						var approach:=host.slice(0,leg+1)
						approach.append(a)
						var leave:=PackedVector2Array([b])
						leave.append_array(host.slice(leg+1))
						var data:Dictionary={"id":TRACK_ID,"variant":&"right_shelter" if sign_value>0 else &"left_shelter", "zone":zone_id,
							"path":path,"main":PackedVector2Array([a,b]),"core":core,"approach":approach,"leave":leave,"side":side,"forward":forward,
							"junctions":[{"id":&"quiet_entry","zone":zone_id,"at":a,"label":"Quiet turn"},
								{"id":&"quiet_rejoin","zone":zone_id,"at":b,"label":"Quiet return"}]}
						if fits(l,data):return data
	return {}

static func distance_to(p: Vector2,line: PackedVector2Array) -> float:
	var best:=INF
	for i in line.size()-1:best=minf(best,Geometry2D.get_closest_point_to_segment(p,line[i],line[i+1]).distance_to(p))
	return best

## Calm is only the actual bank's core. Even the whole 3.2m-wide host road
## stays neutral; sharing a junction doesn't spend anything.
static func contains(data: Dictionary,p: Vector2) -> bool:
	return not data.is_empty() and distance_to(p,data.main)>2.35 and distance_to(p,data.core)<=CORE_RADIUS

## Exact clearance from already authored solids and protected tracks; do not
## casually cross a locked postern, the watch vault or another secret path.
## Sample long walking segments at ≤.4m for district and boundary membership.
static func fits(l: RefCounted,data: Dictionary) -> bool:
	if data.is_empty():return false
	var path:PackedVector2Array=data.path
	var keep:float=l.path_width*.5+.5
	var guarded: Array[Vector3]=[]
	if not l.graveyard_watch.is_empty():
		for v:Vector2 in l.graveyard_watch.vaults:guarded.append(Vector3(v.x,v.y,l.GRAVE_WATCH.VAULT_RADIUS))
	if not l.ruins_gate.is_empty():
		for v:Vector2 in l.ruins_gate.fixed+l.ruins_gate.moving:guarded.append(Vector3(v.x,v.y,l.GATE_PLAN.RADIUS))
	if not l.forest_shortcut.is_empty():
		for i in range(-l.WINDFALL.LOG_END,l.WINDFALL.LOG_END+1):
			var v:Vector2=l.forest_shortcut.timber+l.forest_shortcut.forward*i*l.WINDFALL.LOG_SPACING
			guarded.append(Vector3(v.x,v.y,l.WINDFALL.LOG_RADIUS))
	for o in guarded:
		if distance_to(Vector2(o.x,o.y),path)<o.z+keep:return false
	for z in l.zones:
		if distance_to(z.centre,path)<4.0+keep:return false
	# Keep the entire added corridor separate from previously laid routes;
	# the sole intentional contacts are its two mouths on its own primary.
	for i in path.size()-1:
		var samples:=maxi(1,ceili(path[i].distance_to(path[i+1])/.4))
		for k in samples+1:
			var p:=path[i].lerp(path[i+1],float(k)/samples)
			if p.length()<l.clearing_radius+3.0 or p.length()>l.world_radius-2.0 or l.zone_at_xz(p)!=data.zone:return false
			if l.SWAMP_CROSSING.muck_distance(l.swamp_crossing,p)<keep:return false
			if not l.graveyard_watch.is_empty() and l.GRAVE_WATCH.covers(l.graveyard_watch,p):return false
			for road in l.walkways():
				if road.get("zone",&"")==data.zone or road.get("id",&"")==TRACK_ID:continue
				if distance_to(p,road.points)<keep+.3:return false
	for p in data.core:
		if distance_to(p,data.main)<CORE_RADIUS+2.35:return false
	return l.trail_length(path)>l.trail_length(data.main)+5.0
