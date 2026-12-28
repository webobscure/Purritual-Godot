extends Node
## Measure the real production draw and RunState.make_rng() rather than a second
## guessed PRNG. Fixed seeds. Existing wave, upgrade, cat and FX streams untouched.
const Relic := preload("res://scripts/weapons/ash_katana.gd")
var checks:=0
var failures:=0
func check(ok:bool,description:String)->void:
	checks+=1
	if not ok:failures+=1
	print("%s %s" % ["[PASS]" if ok else "[FAIL]",description])

func _ready()->void:
	var old_seed:=RunState.run_seed
	var before:Dictionary={}
	for id in [RunState.STREAM_WAVES,RunState.STREAM_WAVE_KINDS,RunState.STREAM_UPGRADES,RunState.STREAM_CATS_BEHAVIOR,RunState.STREAM_XP_VISUALS]:
		before[id]=RunState.rng(id).state
	var bounds:=[11,20,25,50,100,200]
	var counts:=[0,0,0,0,0,0]
	for seed_index in 10000:
		RunState.run_seed=seed_index
		var first:=-1
		for serial in 200:
			if Relic.winning_roll(RunState.make_rng(Relic.STREAM,serial)):
				first=serial;break
		for i in bounds.size():
			if first>=0 and first<bounds[i]:counts[i]+=1
	RunState.run_seed=1016
	check(Relic.winning_roll(RunState.make_rng(Relic.STREAM,0)),"seed 1016 first normal ticket wins")
	for i in range(1,64):Relic.winning_roll(RunState.make_rng(Relic.STREAM,i))
	check(Relic.winning_roll(RunState.make_rng(Relic.STREAM,0)),"same identity still wins after other things die")
	RunState.run_seed=1017
	check(not Relic.winning_roll(RunState.make_rng(Relic.STREAM,0)),"adjacent seed has no first-ticket drop")
	var independent:=true
	for id in before:
		if RunState.rng(id).state!=before[id]:independent=false
	check(independent and not RunState._streams.has(Relic.STREAM),"old stream states and the shared stream set were unmodified")
	check(counts.slice(2)==[123,249,493,970],"stable measured first-find cohort (10,000 seeds)")
	print("KATANA_RATES n=10000 eligible_kills=",bounds," at_least_one=",counts)
	var clear:=Vector3(1,0,1)
	var standing:=clear+Vector3.RIGHT*2.0
	check(Relic.landing_point(clear,standing).is_equal_approx(clear),"walkable ordinary death leaves the prize where it fell")
	World.add_obstacle(clear,.51)
	var placed:=Relic.landing_point(clear,standing)
	check(World.is_free(placed,.44) and placed.distance_to(clear)<1.5 and (placed-clear).dot(Vector3.RIGHT)>.8,"occluded death drops on a nearby walkable point on pilgrim side")
	World.remove_obstacle(clear,.51)
	RunState.run_seed=old_seed
	print("checks: %d    failures: %d\nRESULT: %s"%[checks,failures,"ALL PASS" if failures==0 else "FAILURES PRESENT"])
	TestExit.quit(get_tree(),0 if failures==0 else 1)
