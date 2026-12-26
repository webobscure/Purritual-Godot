extends Node
## Many actual seeded layouts and actual decoration/solid circles. The real F5
## journey proves that the same geometry is a physical, temporary quiet road.
const PLAN := preload("res://scripts/world/quiet_branch.gd")
var checks:=0
var failures:=0

func check(ok:bool,label:String) -> void:
	checks+=1
	failures+=int(not ok)
	print("[%s] %s"%["PASS" if ok else "FAIL",label])

func xyz(p:Vector2) -> Vector3:return Vector3(p.x,0,p.y)

func _ready() -> void:call_deferred("_run")

func _run() -> void:
	var eligible:=0
	var generated:=0
	var zones:={}
	var mirrors:={}
	var min_detour:=INF
	var max_path:=0.0
	for sn in 64:
		var l:=WorldLayout.new(sn,true,true)
		var f:=l.quiet_branch
		var rolled:=l.rng_for("quiet_branch").randf()<PLAN.CHANCE
		eligible+=int(rolled)
		var actual_paths:=0
		var actual_junctions:=0
		for road in l.walkways():
			if road.get("id",&"")==PLAN.TRACK_ID:actual_paths+=1
		for j in l.map_junctions():
			if j.get("id",&"") in [&"quiet_entry",&"quiet_rejoin"]:actual_junctions+=1
		if f.is_empty():
			check(actual_paths==0 and actual_junctions==0 and not l.is_quiet_branch_at(Vector3(0,0,-35)),"seed %d absent, no pretend path or marker"%sn)
			continue
		generated+=1
		zones[f.zone]=true
		mirrors[f.variant]=true
		var path:PackedVector2Array=f.path
		var main:PackedVector2Array=f.main
		var core:PackedVector2Array=f.core
		var delta:=l.trail_length(path)-l.trail_length(main)
		min_detour=minf(min_detour,delta)
		max_path=maxf(max_path,l.trail_length(path))
		var valid:=rolled and actual_paths==1 and actual_junctions==2 and f==WorldLayout.new(sn,true,true).quiet_branch and PLAN.fits(l,f)
		valid=valid and path[0]==main[0] and path[-1]==main[-1] and f.approach[-1]==path[0] and f.leave[0]==path[-1] and delta>=5.0
		# Every host point is neutral; the core is real off-road ground.
		for i in 41:
			valid=valid and not l.is_quiet_branch_at(xyz(main[0].lerp(main[1],i/40.0)))
		for i in core.size()-1:
			for k in 21:
				valid=valid and l.is_quiet_branch_at(xyz(core[i].lerp(core[i+1],k/20.0)))
		valid=valid and not l.is_quiet_branch_at(Vector3.ZERO) and not l.is_quiet_branch_at(xyz(path[0])) and not l.is_quiet_branch_at(xyz(path[-1]))
		World.use_layout(l)
		for e in WorldBuilder.plan(l):
			for c:Vector3 in e.colliders:World.add_obstacle(Vector3(c.x,0,c.y),c.z)
		# Include the closed postern's physical moving/fixed circles here too,
		# despite the gate remaining separate from scatter in WorldBuilder.
		if not l.ruins_gate.is_empty():
			for at:Vector2 in l.ruins_gate.fixed+l.ruins_gate.moving:World.add_obstacle(xyz(at),l.GATE_PLAN.RADIUS)
		for line:PackedVector2Array in [path,core,f.approach,f.leave]:
			for i in line.size()-1:
				valid=valid and World.is_inside(xyz(line[i]),.78) and World.segment_clear(xyz(line[i]),xyz(line[i+1]),.78)
		check(valid,"seed %d actual quiet detour, both joins, core, host, landmarks & closed-gate clearance"%sn)
	check(generated>=5 and generated<=26 and generated<=eligible and zones.size()==2 and mirrors.size()==2 and min_detour>5 and max_path<38,
		"rare real geometry %d/64 (%d eligible), both far zones and both sides; extra %.2fm+, total ≤%.2fm"%[generated,eligible,min_detour,max_path])
	for legacy in [WorldLayout.new(3),WorldLayout.new(3,true)]:
		check(legacy.quiet_branch.is_empty() and legacy.walkways().size()==4 and legacy.map_junctions().is_empty(),"legacy/trial never rolls quiet feature")
	print("checks: %d    failures: %d\nRESULT: %s"%[checks,failures,"ALL PASS" if failures==0 else "FAILURES PRESENT"])
	TestExit.quit(get_tree(),int(failures!=0))
