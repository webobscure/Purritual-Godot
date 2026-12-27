extends Node
## Planner tests build the same actual registered circles as WorldBuilder
## without drawing or injecting a cat. F5 test separately witnesses scene
## collider/ray/movement and ordinary actor state.
const Refuge:=preload("res://scripts/world/cat_refuge.gd")
const Builder:=preload("res://scripts/world/world_builder.gd")
const Layout:=preload("res://scripts/world/world_layout.gd")
var checks:=0
var failures:=0
func check(label:String,ok:bool)->void:
	checks+=1
	if not ok:failures+=1
	print("[%s] %s"%["PASS" if ok else "FAIL",label])
func _build(l:WorldLayout)->void:
	World.use_layout(l)
	for e in Builder.plan(l):
		for c:Vector3 in e.colliders:World.add_obstacle(Vector3(c.x,0,c.y),c.z)
	if not l.ruins_gate.is_empty():
		for v:Vector2 in l.ruins_gate.fixed+l.ruins_gate.moving:World.add_obstacle(Vector3(v.x,0,v.y),l.GATE_PLAN.RADIUS)
func _run()->void:
	var sites:=0
	for seed in [42,83,3,6,9,12,17,21,32,55,80,113,317,642,777,905]:
		var l:=Layout.new(seed,true,true)
		_build(l)
		var count:=World.obstacle_count()
		var old_walks:=l.walkways().duplicate(true)
		var a:=Refuge.plan(l);var b:=Refuge.plan(l)
		check("seed %d deterministic or empty, old registered world/corridors untouched"%seed,a==b and count==World.obstacle_count() and l.walkways()==old_walks)
		if a.is_empty():
			print("SITE SKIPPED ",seed)
			continue
		sites+=1
		print("SITE ",seed," ",a.zone," road ",a.road," mouth ",a.mouth," hide ",a.hide," stones ",a.stones.size())
		for at:Vector3 in a.stones:World.add_obstacle(at,Refuge.STONE_R)
		var valid:bool=a.zone in [Layout.FOREST,Layout.SWAMP]
		for at:Vector3 in a.stones:
			valid=valid and l.local_path_distance(Vector2(at.x,at.z))>=l.path_width*.5+Refuge.STONE_R+.8 and not l.is_quiet_branch_at(at)
		for pair in [[a.road,a.front],[a.front,a.mouth],[a.mouth,a.hide],[a.hide,a.flank]]:
			valid=valid and World.is_free(pair[0],Refuge.WALK_R) and World.is_free(pair[1],Refuge.WALK_R) and World.segment_clear(pair[0],pair[1],Refuge.WALK_R)
		for i in a.around.size()-1:valid=valid and World.segment_clear(a.around[i],a.around[i+1],Refuge.WALK_R)
		var across:Vector3=a.base+a.side*2.37+a.forward*1.20
		check("seed %d whole physical two-exit niche, original paths outside, walk round it, side wall solid"%seed,valid and not World.segment_clear(across,a.hide,.05) and World.obstacle_count()==count+a.stones.size())
	check("suitable sites exist in diverse seeds",sites>=8)
	World.use_layout(Layout.new(42,false,false))
	check("legacy/slice never gets a refuge",Refuge.plan(World.layout).is_empty())
	var impossible:=Layout.new(42,true,true)
	World.use_layout(impossible)
	# Impossible layout fixture: no permitted district remains outside the clearing.
	impossible.clearing_radius=impossible.world_radius
	World.add_obstacle(Vector3.ZERO,1.0)
	check("impossible site fails closed, no new obstacle",Refuge.plan(impossible).is_empty() and World.obstacle_count()==1)
	World.use_layout(Layout.new())
	print("checks: %d    failures: %d"%[checks,failures])
	print("RESULT: ","ALL PASS" if failures==0 else "FAILURES PRESENT")
	TestExit.quit(get_tree(),0 if failures==0 else 1)
func _ready()->void:_run.call_deferred()
