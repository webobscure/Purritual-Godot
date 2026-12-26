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
	var min_solids := INF
	var max_solids := 0
	var min_delta := INF
	var min_far := INF
	for seed_value in range(64):
		var l := WorldLayout.new(seed_value,true,true)
		var f := l.forest_shortcut
		var timber: Array = []
		var exterior_ok := true
		var others: Array = []
		World.use_layout(l)
		for entry in WorldBuilder.plan(l):
			if entry.zone==&"edge": exterior_ok=exterior_ok and entry.colliders.is_empty()
			for c: Vector3 in entry.colliders:
				World.add_obstacle(Vector3(c.x,0,c.y),c.z)
				if entry.kind == &"windfall_trunk": timber.append(c)
				else: others.append(c)
		min_solids=minf(min_solids,others.size())
		max_solids=maxi(max_solids,others.size())
		var pair := RitualRoutePlan.options(l)
		var deep: Vector3 = pair[1].anchor
		var near: Vector3 = pair[0].anchor
		min_delta=minf(min_delta,deep.length()-near.length())
		min_far=minf(min_far,deep.length())
		var destinations_ok := deep.length()-near.length()>=12 and near.length()>=44 and deep.length()>=65
		for option in pair + RitualRoutePlan.second_options(l,pair):
			var points: PackedVector2Array = option.path
			var encounter := false
			for at: Vector3 in option.candidates:
				var flat := Vector2(at.x,at.z)
				if at.length()<float(option.anchor.length())-12.1 or not World.is_free(at,.70) or l.zone_at(at)!=option.zone: continue
				for segment in points.size()-1:
					for fraction in [0.0,.25,.5,.75,1.0]:
						var p := points[segment].lerp(points[segment+1],fraction)
						if p.distance_to(flat)>=Balance.run_cat_min_player_distance() and p.distance_to(flat)<=Balance.cat_spawn_max_player_distance(): encounter=true
			destinations_ok=destinations_ok and encounter
		# The local index cannot under-protect a path. Test exactness near each
		# route bend (edges, near point, on path) for real tested seeds.
		for trail in l.walkways():
			for pt: Vector2 in trail.points:
				for shift in [Vector2.ZERO,Vector2(3.0,2.4),Vector2(-6.0,1.2)]:
					destinations_ok=destinations_ok and absf(l.local_path_distance(pt+shift)-minf(WorldLayout.PATH_LOCAL_REACH,l.path_distance_xz(pt+shift)))<.001
		var grid_rng := l.rng_for("path_index_test")
		for cell_x in range(-10,11):
			for cell_z in range(-10,11):
				var sample := Vector2(cell_x,cell_z)*9.4+Vector2(grid_rng.randf_range(-4.6,4.6),grid_rng.randf_range(-4.6,4.6))
				destinations_ok=destinations_ok and absf(l.local_path_distance(sample)-minf(WorldLayout.PATH_LOCAL_REACH,l.path_distance_xz(sample)))<.001
		var ok := exterior_ok and destinations_ok and timber.size() >= 5 and not f.is_empty() and l.map_junctions().size() == 8 + 2 * int(not l.swamp_crossing.is_empty()) + 2 * int(not l.graveyard_watch.is_empty()) + int(not l.ruins_gate.is_empty()) + 2 * int(not l.quiet_branch.is_empty()) and l.rim_lookouts.size()==2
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
	check(min_delta>=12.0 and min_far>=65.0 and min_solids>=480 and max_solids<=810,
		"actual far destinations ≥%.1fm, radial separation ≥%.1fm, collision budget %.0f–%d across 64 enlarged maps" % [min_far,min_delta,min_solids,max_solids])
	check(max_ratio < .8 and min_room >= 2.09 and mirrored_variants.size()==2,"measured short/long max %.3f; two seeded tree silhouettes, minimum path room %.2fm" % [max_ratio,min_room])
	for l in [WorldLayout.new(42),WorldLayout.new(42,true)]:
		check(l.forest_shortcut.is_empty() and l.map_junctions().is_empty() and l.walkways().size()==4,"legacy SLICE / route-trial unchanged")
	print("checks: %d    failures: %d\nRESULT: %s" % [checks,failures,"ALL PASS" if failures==0 else "FAILURES PRESENT"])
	TestExit.quit(get_tree(),int(failures!=0))
