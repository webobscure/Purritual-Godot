extends Node
## Pure layout plus the actual scatter/collider plan before a visual scene.
## Independent many-seed preflight: the real F5 journey tests physics below.
const PLAN := preload("res://scripts/world/swamp_crossing.gd")
var checks := 0
var failures := 0

func check(ok: bool, label: String) -> void:
	checks+=1
	failures+=int(not ok)
	print("[%s] %s" % ["PASS" if ok else "FAIL",label])

func xyz(p: Vector2) -> Vector3:return Vector3(p.x,0,p.y)

func _ready() -> void:call_deferred("_run")

func _run() -> void:
	var variants := {}
	var min_room := INF
	var min_saved := INF
	var layouts := 0
	var seeds: Array[int]=[]
	for i in 60:seeds.append(i)
	seeds.append_array([83,20261009,2147483647,515])
	for seed_value in seeds:
		var l := WorldLayout.new(seed_value,true,true)
		var f := l.swamp_crossing
		if f.is_empty():
			check(false,"seed %d missing valid crossing"%seed_value)
			continue
		layouts+=1
		variants[f.variant]=true
		var short: PackedVector2Array=f.short
		var bank: PackedVector2Array=f.long
		var clear := PLAN.fits(l,f) and f==WorldLayout.new(seed_value,true,true).swamp_crossing
		var host: PackedVector2Array=PackedVector2Array()
		for path in l.paths:
			if path.zone==WorldLayout.SWAMP:host=path.points
		clear=clear and short[0]==bank[0] and short[-1]==bank[-1] and f.approach[0]==host[0] and f.approach[-1]==short[0] and f.leave[-1]==host[-1]
		min_saved=minf(min_saved,l.trail_length(bank)-l.trail_length(short))
		clear=clear and l.trail_length(short)+5.0<l.trail_length(bank)
		var listed:=false
		for path in l.walkways():
			if path.get("id",&"")==&"swamp_dry_bank":listed=path.points==bank
		var seen:=0
		for j in l.map_junctions():
			if j.get("id",&"") in [&"swamp_lower_ford",&"swamp_upper_ford"]:seen+=1
		clear=clear and listed and seen==2
		World.use_layout(l)
		for entry in WorldBuilder.plan(l):
			for c:Vector3 in entry.colliders:
				World.add_obstacle(Vector3(c.x,0,c.y),c.z)
				var distance := PLAN.muck_distance(f,Vector2(c.x,c.y))-c.z
				min_room=minf(min_room,distance)
				clear=clear and distance>=.349
		# Every actual route, old and new, stays safe for the generous .78m
		# carrying capsule; the fork has no new static hazard or blocking wall.
		for road in l.walkways():
			var pts:PackedVector2Array=road.points
			for i in pts.size()-1:
				clear=clear and World.is_inside(xyz(pts[i]),.78) and World.segment_clear(xyz(pts[i]),xyz(pts[i+1]),.78)
		for pts:PackedVector2Array in [bank,f.approach,f.leave]:
			for i in pts.size()-1:
				for j in 17:
					clear=clear and l.swamp_speed_factor(xyz(pts[i].lerp(pts[i+1],float(j)/16)))==1.0
		# Exactly the same four signed physical water edges drive speed. It
		# cannot spill across the rest of the swamp, world reset or route.
		var centre:Vector2=f.centre
		for axis:Vector2 in [f.forward,-f.forward,f.side,-f.side]:
			var extent:float=f.half_length if absf(axis.dot(f.forward))>.9 else f.half_width
			clear=clear and l.swamp_speed_factor(xyz(centre+axis*(extent-.025)))==PLAN.MUCK_FACTOR \
				and l.swamp_speed_factor(xyz(centre+axis*(extent+.025)))==1.0
		clear=clear and l.swamp_speed_factor(Vector3.ZERO)==1.0 and l.swamp_speed_factor(xyz(centre))==PLAN.MUCK_FACTOR
		for sign_data in f.signs:
			clear=clear and PLAN.muck_distance(f,sign_data.at)>.8
		check(clear,"seed %d actual ford, dry route, signs, all real collider clearances, bounded mud"%seed_value)
	check(layouts==64 and variants.size()==2 and min_saved>=5 and min_room>=.349,
		"64 physical layouts; two bank variants; short saves ≥%.2fm; wet edge room ≥%.2fm"%[min_saved,min_room])
	for legacy in [WorldLayout.new(42),WorldLayout.new(42,true)]:
		check(legacy.swamp_crossing.is_empty() and legacy.swamp_speed_factor(Vector3(0,0,-30))==1 and legacy.walkways().size()==4 and legacy.map_junctions().is_empty(),"legacy/trial neutral surface and old road layout")
	print("checks: %d    failures: %d\nRESULT: %s"%[checks,failures,"ALL PASS" if failures==0 else "FAILURES PRESENT"])
	TestExit.quit(get_tree(),int(failures!=0))
