extends Node
## Generate real scenery on both sides of the physical gate for 64 seeds.
var checks := 0
var failures := 0
func check(ok: bool, label: String) -> void:
	checks += 1
	failures += int(not ok)
	print("[%s] %s" % ["PASS" if ok else "FAIL",label])
func xyz(p: Vector2) -> Vector3: return Vector3(p.x,0,p.y)
func _ready() -> void: call_deferred("_run")
func _run() -> void:
	var min_saving := INF
	var max_ratio := 0.0
	for s in range(64):
		var l := WorldLayout.new(s,true,true)
		var g := l.ruins_gate
		if g.is_empty():
			check(false,"Missing gate on %d" % s)
			continue
		var via: PackedVector2Array = g.long
		var cut: PackedVector2Array = g.short
		var saving := l.trail_length(via)-l.trail_length(cut)
		min_saving = minf(min_saving,saving)
		max_ratio = maxf(max_ratio,l.trail_length(cut)/l.trail_length(via))
		var registries := 0
		for walker in l.walkways():
			if walker.get("id","") == &"ruins_return" and walker.points==cut: registries+=1
		for post in l.map_junctions():
			if post.get("id","") == &"ruins_gate" and post.at==g.switch_at: registries+=1
		World.use_layout(l)
		for entry in WorldBuilder.plan(l):
			for c: Vector3 in entry.colliders: World.add_obstacle(Vector3(c.x,0,c.y),c.z)
		var clear := World.is_free(xyz(g.switch_at),1.25)
		for c: Vector2 in g.fixed:
			clear = clear and World.is_free(xyz(c),l.GATE_PLAN.RADIUS+.20)
		for c: Vector2 in g.fixed: World.add_obstacle(xyz(c),l.GATE_PLAN.RADIUS)
		for c: Vector2 in g.moving: World.add_obstacle(xyz(c),l.GATE_PLAN.RADIUS)
		var closed := not World.segment_clear(xyz(cut[0]),xyz(cut[-1]),.41)
		for i in via.size()-1: clear = clear and World.segment_clear(xyz(via[i]),xyz(via[i+1]),.49)
		for c: Vector2 in g.moving: World.remove_obstacle(xyz(c),l.GATE_PLAN.RADIUS)
		var open := World.segment_clear(xyz(cut[0]),xyz(cut[-1]),.49)
		check(clear and closed and open and registries==2 and WorldLayout.new(s,true,true).ruins_gate==g,
			"seed %d: stable gate, actual clear long/short, exact local switch and discovery" % s)
	check(min_saving>7.5 and max_ratio<.85,"minimum saving %.2fm, worst ratio %.3f" % [min_saving,max_ratio])
	for legacy in [WorldLayout.new(42),WorldLayout.new(42,true)]:
		check(legacy.ruins_gate.is_empty() and legacy.walkways().size()==4 and legacy.map_junctions().is_empty(),"SLICE/explicit trial unchanged")
	print("checks: %d    failures: %d\nRESULT: %s"%[checks,failures,"ALL PASS" if failures==0 else "FAILURES PRESENT"])
	TestExit.quit(get_tree(),int(failures!=0))
