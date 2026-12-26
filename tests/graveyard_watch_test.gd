extends Node
## Both marked passages against the real, collider-backed plan.
var failures := 0
var checks := 0
func ck(value: bool, label: String) -> void:
	checks += 1
	failures += int(not value)
	print("[%s] %s" % ["PASS" if value else "FAIL",label])

func _ready() -> void:
	var min_room := INF
	var min_gain := INF
	var fraction := 1.0
	for seed_id in 64:
		var l := WorldLayout.new(seed_id,true,true)
		var d := l.graveyard_watch
		var ok := not d.is_empty() and d == WorldLayout.new(seed_id,true,true).graveyard_watch
		if not ok:
			ck(false,"seed %d missing/nondeterministic post" % seed_id)
			continue
		var solids := PackedVector3Array()
		var vault_count := 0
		var marks := 0
		for e in WorldBuilder.plan(l):
			if e.kind == &"crypt": vault_count+=1
			if e.kind == &"grave_watch_pike": marks+=1
			solids.append_array(e.colliders)
		var aisle: PackedVector2Array = d.short
		var bank: PackedVector2Array = d.long
		ok = ok and l.trail_length(aisle) < l.trail_length(bank) and vault_count==3 and marks==4
		for way in [d.aisle,bank]:
			var here := 0
			var total := 0
			for i in way.size()-1:
				var a: Vector2 = way[i]
				var b: Vector2 = way[i+1]
				for c in solids:
					var centre := Vector2(c.x,c.y)
					var free := Geometry2D.get_closest_point_to_segment(centre,a,b).distance_to(centre)-c.z
					min_room=minf(min_room,free)
					ok = ok and free >= 2.09
				for k in range(1,21):
					var pt := a.lerp(b,k/20.0)
					total+=1
					if l.zone_at_xz(pt)==&"graveyard": here+=1
					ok = ok and pt.length()<=l.world_radius-2 and l.local_path_distance(pt)<.005
					if way == bank: ok = ok and not WorldLayout.GRAVE_WATCH.covers(d,pt)
			fraction = minf(fraction,float(here)/total)
		for j in d.junctions: ok = ok and l.map_junctions().has(j)
		ok = ok and WorldLayout.GRAVE_WATCH.covers(d,d.mid) and not WorldLayout.GRAVE_WATCH.covers(d,aisle[0]) and not WorldLayout.GRAVE_WATCH.covers(d,aisle[-1])
		min_gain = minf(min_gain,l.trail_length(bank)-l.trail_length(aisle))
		ck(ok,"seed %d: both roads, markers, 3 real crypts, clear carry corridors and avoidable patrol" % seed_id)
	ck(min_room>=2.09 and min_gain>8 and fraction>.5,"64 seeds: min collider clearance %.2fm, bypass extra %.2fm, minimum native-zone coverage %.1f%%" % [min_room,min_gain,100*fraction])
	for l in [WorldLayout.new(42),WorldLayout.new(42,true)]:
		ck(l.graveyard_watch.is_empty() and l.walkways().size()==4 and l.map_junctions().is_empty(),"SLICE/explicit trial unchanged")
	print("checks: %d    failures: %d\nRESULT: %s" % [checks,failures,"ALL PASS" if failures==0 else "FAILURES PRESENT"])
	TestExit.quit(get_tree(),int(failures!=0))
