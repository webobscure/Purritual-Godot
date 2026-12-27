extends Node
## The actual released selector, not a second production predictor. Independently
## calculate one weighted draw for each same seed and context, with explicit
## declared affinity expectations and no changes to any RNG or archive.
const ROSTER := preload("res://scripts/bosses/boss_roster.gd")
const PLAN := preload("res://scripts/world/ritual_route_plan.gd")
const IDS := [&"bengal_huntress", &"briar_regent", &"great_one", &"lunar_guardian", &"veiled_oracle"]
const ZONES := {&"great_one": [&"forest",&"swamp"], &"veiled_oracle": [&"graveyard",&"ruins"],
	&"briar_regent": [&"forest"], &"bengal_huntress": [&"forest"], &"lunar_guardian": [&"ruins"]}
const ROUTES := {&"great_one": [&"hearth"], &"veiled_oracle": [&"whisper"],
	&"briar_regent": [], &"bengal_huntress": [], &"lunar_guardian": []}
const CONTEXTS := [[&"",&""], [&"hearth",&"forest"], [&"hearth",&"swamp"],
	[&"whisper",&"graveyard"], [&"whisper",&"ruins"], [&"",&"forest"], [&"",&"ruins"], [&"hearth",&""], [&"whisper",&""]]
const SAMPLE := 1024
var checks := 0
var failures := 0

func check(label: String, yes: bool, detail := "") -> void:
	checks+=1
	if not yes: failures+=1
	print("  [%s] %s%s" % ["PASS" if yes else "FAIL",label,"   "+detail if not detail.is_empty() else ""])

func _counts() -> Dictionary:
	var d := {}
	for id in IDS:d[id]=0
	return d

func _expected(route: StringName, terrain: StringName) -> StringName:
	var weights:Array[int]=[]
	var total:=0
	for id in IDS:
		var weight := 2 if route in ROUTES[id] or terrain in ZONES[id] else 1
		weights.append(weight)
		total+=weight
	# The real run's private named seed, exactly one call. Matching both is
	# still 2, not 4, and no normalizing or random roll is added by the folio.
	var roll:=RunState.make_rng(&"boss_roster").randi_range(0,total-1)
	for i in IDS.size():
		if roll<weights[i]:return IDS[i]
		roll-=weights[i]
	return &""

func _ready() -> void:
	var actual_ids:Array=ROSTER.eligible(false).map(func(entry:Dictionary)->StringName:return entry.id)
	var declarations:=actual_ids==IDS
	for id in IDS:
		var entry:=ROSTER.definition(id)
		declarations=declarations and entry.zones==ZONES[id] and entry.routes==ROUTES[id] and not entry.trial_only
	check("five actual released IDs, exact terrain/route preferences",declarations,str(actual_ids))
	var by_context:Array[Dictionary]=[]
	var changed:Array[int]=[]
	var unexpected:Array[int]=[]
	for _i in CONTEXTS.size():
		by_context.append(_counts())
		changed.append(0)
		unexpected.append(0)
	var matches:=true
	var independent:=true
	var stable:=true
	for seed in SAMPLE:
		RunState.begin_run(RunState.Mode.RUN,seed)
		var cats_rng:=RunState.rng(RunState.STREAM_CATS_SPAWN)
		var boss_rng:=RunState.rng(&"boss_roster")
		var cstate:=cats_rng.state
		var bstate:=boss_rng.state
		var neutral:=ROSTER.select(false)
		for i in CONTEXTS.size():
			var context:Array=CONTEXTS[i]
			var pick:=ROSTER.select(false,context[0],context[1])
			matches=matches and pick==_expected(context[0],context[1]) and IDS.has(pick)
			if not IDS.has(pick):continue
			by_context[i][pick]+=1
			if pick!=neutral:changed[i]+=1
			if i>0 and not context[0] in ROUTES[pick] and not context[1] in ZONES[pick]:unexpected[i]+=1
		independent=independent and cats_rng.state==cstate and boss_rng.state==bstate
		cats_rng.randi()
		stable=stable and ROSTER.select(false)==neutral and boss_rng.state==bstate
	check("actual %d x %d selector choices equal independent one-draw calculation (OR, not double bonus)"%[SAMPLE,CONTEXTS.size()],matches)
	check("actual selector never consumes unrelated cat or persistent boss streams; repeat unaffected",independent and stable)
	for i in CONTEXTS.size():
		var context:Array=CONTEXTS[i]
		var counts:Dictionary=by_context[i]
		var all_nonzero:bool=counts.values().min()>0 and counts.values().reduce(func(sum:int,n:int)->int:return sum+n,0)==SAMPLE
		var favoured_up:=true
		if i>0:
			for id in IDS:
				if context[0] in ROUTES[id] or context[1] in ZONES[id]:favoured_up=favoured_up and counts[id]>by_context[0][id]
		check("context %s/%s: all five possible; paired choices change and unexpected summons remain"%context,
			all_nonzero and (i==0 or (changed[i]>0 and unexpected[i]>0 and favoured_up)),"counts=%s changed=%d unexpected=%d"%[counts,changed[i],unexpected[i]])
	# Find concrete first-gate seeds from the actual pure route plan (not a
	# fabricated context). The real F5 gate's accepted selection is separately
	# checked by the journey; these examples merely choose deterministic seeds.
	var fav:=[]
	var odd:=[]
	for seed in 120:
		if not fav.is_empty() and not odd.is_empty():break
		RunState.begin_run(RunState.Mode.RUN,seed)
		var layout:=WorldLayout.new(seed,true,true)
		var options:=PLAN.options(layout)
		var neutral:=ROSTER.select(false)
		for index in options.size():
			var choice:Dictionary=options[index]
			var actual:=ROSTER.select(false,choice.id,choice.zone)
			if actual==&"lunar_guardian" and choice.zone==&"ruins" and actual!=neutral and fav.is_empty():fav=[seed,index,choice.id,choice.zone,neutral,actual]
			if actual==&"bengal_huntress" and not choice.zone in ZONES[actual] and not choice.id in ROUTES[actual] and odd.is_empty():odd=[seed,index,choice.id,choice.zone,neutral,actual]
	check("actual first-gate examples include changed favoured Lunar and unexpected Bengal",not fav.is_empty() and not odd.is_empty(),"fav=%s odd=%s"%[fav,odd])
	print("checks: %d    failures: %d\nRESULT: %s"%[checks,failures,"ALL PASS" if failures==0 else "FAILURES PRESENT"])
	TestExit.quit(get_tree(),0 if failures==0 else 1)
