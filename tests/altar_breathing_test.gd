extends Node3D
const Breath:=preload("res://scripts/presentation/altar_breathing.gd")
var checks:=0
var failures:=0
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:failures+=1
	print("[PASS] " if ok else "[FAIL] ",label)
func _state(b:Node)->Array:
	var points:=[]
	for m in b._marks:points.append(m.transform)
	var ink:=[]
	for m in b._ink:ink.append([m.albedo_color,m.emission_energy_multiplier])
	return [b.shown,b.stage_mix,b.phase,b.beat,b.frequency,b.motion_weight,b.light_energy(),b.core_energy(),points,ink]
func _ready()->void:
	var b:=Breath.new();add_child(b);b.build(1.84)
	for i in Balance.RITUAL_STAGES.size():
		var f:float=Balance.RITUAL_STAGES[i]
		check(Breath.authoritative_stage(f-.00001)==i and Breath.authoritative_stage(f)==i+1,"actual authored threshold %s, no off-by-one or quarter-band substitution"%f)
	check(b._marks.size()==6 and b._ink.size()==3 and b.stage==0 and b.shown==0.0,"one bounded scene-local rim model, dormant initial state")
	var time:=1.0/60.0
	b.advance(time,0.0,false,true)
	var prior_phase:float=b.phase
	b.advance(time,.95,false,true)
	check(b.stage==2 and b.shown<.03 and b.stage_mix<.03,"instant real threshold witness, gently eased presentation even on a large jump")
	check(absf(angle_difference(prior_phase,b.phase)-TAU*b.frequency*time)<.00001,"crossing thresholds integrates phase continuously, never remultiplies elapsed clock")
	var max_light_delta:=0.0;var min_light:=18.0;var max_light:=7.5;var last_light:float=b.light_energy()
	var max_rune_delta:=0.0;var last_rune:float=b.rune_energy(0,12)
	for i in 300:
		b.advance(time,.95,false,true)
		var light:float=b.light_energy()
		max_light_delta=maxf(max_light_delta,absf(last_light-light));last_light=light
		min_light=minf(min_light,light);max_light=maxf(max_light,light)
		var rune:float=b.rune_energy(0,12);max_rune_delta=maxf(max_rune_delta,absf(last_rune-rune));last_rune=rune
	check(b.shown==.95 and b.stage_mix==2.0 and b.frequency==Breath.CADENCE[2] and min_light>=7.5 and max_light<=18.0 and max_light_delta<.18 and max_rune_delta<.65,"bounded light and rune emission slopes, threshold cadence reached smoothly")
	check(b._activation(0)==1.0 and b._activation(1)==1.0 and b._activation(2)==1.0,"both authored thresholds visibly illuminate all three pairs")
	var weight:float=b.motion_weight
	b.advance(time,.95,true,true)
	check(b.motion_weight<weight and b.motion_weight>0.0,"explicit reduced transition eases instead of abruptly snapping geometry")
	for i in 30:b.advance(time,.95,true,true)
	var still:=_state(b)
	for i in 240:b.advance(time,.95,true,true)
	check(still==_state(b) and b.motion_weight==0.0 and b.beat==.5,"reduced stable all stage light/materials/marks/phase; no animation over four seconds")
	b.advance(time,1.0,true,false)
	check(b.stage==3 and b.shown<1.0 and b.motion_weight==0.0,"real full threshold immediate while final hold remains still and erases no state")
	for i in 120:b.advance(time,1.0,true,false)
	check(b.shown==1.0 and b.light_energy()==18.0 and b.rune_energy(11,12)==2.4 and b.stage_mix==3.0,"full settled signal stays inside old light maximum and all twelve runes are fully lit")
	var next:=Breath.new();add_child(next);next.build(1.84)
	check(next.stage==0 and next.shown==0.0 and next.phase!=b.phase and next._marks[0]!=b._marks[0],"fresh scene-local controller, no previous run state or shared nodes")
	print("BREATH SLOPES light=%s rune=%s range=%s..%s"%[max_light_delta,max_rune_delta,min_light,max_light])
	print("checks: %d    failures: %d"%[checks,failures]);print("RESULT: ","ALL PASS" if failures==0 else "FAILURES PRESENT")
	TestExit.quit(get_tree(),0 if failures==0 else 1)
