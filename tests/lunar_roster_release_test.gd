extends Node
## Release regression: all five stable sorted definitions, exactly same old
## affinity weights, fresh roster stream once per draw, no ordinary override.
const ROSTER:=preload("res://scripts/bosses/boss_roster.gd")
const STAGED:=preload("res://scripts/bosses/staged_bosses.gd")
const CAT:=preload("res://scripts/bestiary/catalog.gd")
const PROFILE:=preload("res://scripts/bestiary/profile.gd")
const ORDER:=[&"bengal_huntress",&"briar_regent",&"great_one",&"lunar_guardian",&"veiled_oracle"]
const FOLIOS:=["boss/great_one","boss/veiled_oracle","boss/briar_regent","boss/bengal_huntress","boss/lunar_guardian"]
var checks:=0
var failures:=0
func check(label:String,ok:bool,detail:Variant="")->void:
	checks+=1
	if not ok:failures+=1
	print("[PASS] " if ok else "[FAIL] ",label," ",str(detail))
func _ready()->void:
	_run.call_deferred()
func _run()->void:
	var eligible:=ROSTER.eligible(false)
	var ids:Array=eligible.map(func(d:Dictionary):return d.id)
	check("all five true RUN definitions, sorted and real packed assets",ids==ORDER and ROSTER.eligible(true)==eligible and eligible.all(func(d:Dictionary):return not d.trial_only and ResourceLoader.exists(d.scene)))
	check("old four affinity weights unchanged; Lunar adds ruins only",ROSTER.definition(ROSTER.GREAT_ONE).routes==[&"hearth"] and ROSTER.definition(ROSTER.GREAT_ONE).zones==[&"forest",&"swamp"] and ROSTER.definition(ROSTER.ORACLE).routes==[&"whisper"] and ROSTER.definition(ROSTER.ORACLE).zones==[&"graveyard",&"ruins"] and ROSTER.definition(ROSTER.REGENT).routes.is_empty() and ROSTER.definition(ROSTER.REGENT).zones==[&"forest"] and ROSTER.definition(ROSTER.BENGAL).routes.is_empty() and ROSTER.definition(ROSTER.BENGAL).zones==[&"forest"] and ROSTER.definition(ROSTER.LUNAR).routes.is_empty() and ROSTER.definition(ROSTER.LUNAR).zones==[&"ruins"])
	var cat:=CAT.new()
	check("append fifth folio; original four exact order and stable ID mapping",cat.shelves[2]==FOLIOS and cat.pages.size()==20 and cat.boss_id(ROSTER.definition(ROSTER.LUNAR).scene)==FOLIOS[4] and cat.allowed(FOLIOS[4])==(CAT.SEEN|CAT.DEFEATED) and STAGED.definition(ROSTER.LUNAR).is_empty())
	check("frozen V1 cohort remains original ten including Great One only",PROFILE.ARCHIVIST_V1==["cat/normal_cat","cat/fat_cat","cat/black_cat","cat/ghost_cat","cat/golden_cat","enemy/shadow_creature","enemy/fast_shadow","enemy/skeleton_cultist","enemy/tiny_demon","boss/great_one"])
	var samplers:Array=[
		[&"",&"",[1,1,1,1,1]],
		[&"hearth",&"forest",[2,2,2,1,1]],
		[&"hearth",&"swamp",[1,1,2,1,1]],
		[&"whisper",&"graveyard",[1,1,1,1,2]],
		[&"whisper",&"ruins",[1,1,1,2,2]],
		[&"",&"ruins",[1,1,1,2,2]],
	]
	var count:=1024
	for sample in samplers:
		var counters:Dictionary={}
		for id in ORDER:counters[id]=0
		var matched:=true;var stable:=true;var independent:=true
		for i in count:
			RunState.begin_run(RunState.Mode.RUN,i)
			var rng:=RunState.rng(RunState.STREAM_CATS_SPAWN)
			var old_state:=rng.state
			var stream:=RunState.make_rng(ROSTER.STREAM)
			var w:Array=sample[2]
			var roll:int=stream.randi_range(0,w.reduce(func(a,b):return a+b,0)-1)
			var expected:StringName=&""
			for j in ORDER.size():
				if roll<w[j]:expected=ORDER[j];break
				roll-=w[j]
			var selected:=ROSTER.select(false,sample[0],sample[1])
			matched=matched and selected==expected
			independent=independent and rng.state==old_state
			rng.randi()
			stable=stable and ROSTER.select(false,sample[0],sample[1])==selected and ROSTER.select(true,sample[0],sample[1])==selected and ROSTER.select(false,sample[0],sample[1],ROSTER.LUNAR)==selected
			if counters.has(selected):counters[selected]+=1
		check("one expected seeded draw (incl OR affinity) %s/%s; other stream unchanged; override ignored"%[sample[0],sample[1]],matched and stable and independent)
		var distribution:=true;var sum:int=sample[2].reduce(func(a,b):return a+b,0)
		for j in ORDER.size():
			var exp:=float(count)*float(sample[2][j])/float(sum)
			var prob:=exp/float(count)
			distribution=distribution and counters[ORDER[j]]>0 and absf(float(counters[ORDER[j]])-exp)<5.*sqrt(count*prob*(1.-prob))
		check("all five observed within five-sigma weighted range %s/%s"%[sample[0],sample[1]],distribution,counters)
	RunState.begin_run(RunState.Mode.RUN,127)
	check("explicit trial still selects released Lunar and all old bosses",ORDER.all(func(id:StringName):return ROSTER.select(true,&"",&"",id)==id))
	RunState.begin_run(RunState.Mode.SLICE,127)
	check("SLICE still Great One and no released Lunar even if forced trial",ROSTER.select(true,&"",&"",ROSTER.LUNAR)==ROSTER.GREAT_ONE and ROSTER.eligible(true,true).size()==1)
	print("checks: %d    failures: %d"%[checks,failures]);print("RESULT: ","ALL PASS" if failures==0 else "FAILURES PRESENT")
	TestExit.quit(get_tree(),0 if failures==0 else 1)
