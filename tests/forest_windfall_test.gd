extends Node
## Many real generated plans. Physical player/held cat checked separately from F5.
var checks := 0
var failures := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	failures += int(not ok)
	print("[%s] %s" % ["PASS" if ok else "FAIL", label])

func xyz(p: Vector2) -> Vector3: return Vector3(p.x,0,p.y)

func _ready() -> void:
	call_deferred("_run")

func _run() -> void:
	var mirrored_variants := {}
	var max_ratio := 0.0
	var min_room := INF
	for seed_value in range(64):
		var l := WorldLayout.new(seed_value,true,true)
		var f := l.forest_shortcut
		var timber: Array = []
		var others: Array = []
		World.use_layout(l)
		for entry in WorldBuilder.plan(l):
			for c: Vector3 in entry.colliders:
				World.add_obstacle(Vector3(c.x,0,c.y),c.z)
				if entry.kind == &"windfall_trunk": timber.append(c)
				else: others.append(c)
		var ok := timber.size() >= 5 and not f.is_empty() and l.map_junctions().size() == 6
		for c: Vector3 in timber:
			var at := Vector2(c.x,c.y)
			min_room = minf(min_room,l.path_distance_xz(at)-c.z)
			for o: Vector3 in others:
				ok = ok and at.distance_to(Vector2(o.x,o.y)) >= c.z + o.z
		for trail in l.walkways():
			var pts: PackedVector2Array = trail.points
			for i in pts.size()-1:
				ok = ok and World.is_inside(xyz(pts[i]),1.0) and World.segment_clear(xyz(pts[i]),xyz(pts[i+1]),.78)
		var short: PackedVector2Array = f.short
		var bank: PackedVector2Array = f.long
		var mid := short[0].lerp(short[-1],.5)
		var cover := bank[1].lerp(bank[-2],.5)
		var chase: Vector2 = f.hunter_at
		var dist := 0.0
		for i in bank.size()-1: dist += bank[i].distance_to(bank[i+1])
		max_ratio = maxf(max_ratio,short[0].distance_to(short[-1])/dist)
		ok = ok and World.is_free(xyz(chase),.7) and World.is_free(xyz(cover),.78) and l.zone_at_xz(mid) == WorldLayout.FOREST
		ok = ok and World.segment_clear(xyz(chase),xyz(mid),.14) and not World.segment_clear(xyz(chase),xyz(cover),.14)
		ok = ok and l.WINDFALL.on_game_trail(f,mid) and not l.WINDFALL.on_game_trail(f,cover)
		ok = ok and bank[0] == short[0] and bank[-1] == short[-1] and short[0].distance_to(short[-1])+5.0 < dist
		ok = ok and f == WorldLayout.new(seed_value,true,true).forest_shortcut
		mirrored_variants[f.variant] = true
		check(ok,"seed %d both connections, carrying-radius clearance, landmark separation, visible lane and solid cover" % seed_value)
	check(max_ratio < .8 and min_room >= 2.09 and mirrored_variants.size()==2,"measured short/long max %.3f; two seeded tree silhouettes, minimum path room %.2fm" % [max_ratio,min_room])
	for l in [WorldLayout.new(42),WorldLayout.new(42,true)]:
		check(l.forest_shortcut.is_empty() and l.map_junctions().is_empty() and l.walkways().size()==4,"legacy SLICE / route-trial unchanged")
	print("checks: %d    failures: %d\nRESULT: %s" % [checks,failures,"ALL PASS" if failures==0 else "FAILURES PRESENT"])
	TestExit.quit(get_tree(),int(failures!=0))
