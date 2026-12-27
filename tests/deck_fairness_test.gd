extends Node
## Roadmap 050. Exact weighted draws from the real UpgradeManager. The old
## pool is the same legacy definitions in the expanded registry, excluding
## only the three newly released armaments. Separate first-card rarity and
## offer-level inclusion: 60/28/10/2 are weights per definition, not an
## advertised unconditional rarity distribution among unequal tier counts.
const Guidance := preload("res://scripts/progression/upgrade_guidance.gd")
const N := 3000
const TAGS := [&"MOVEMENT",&"STRIKE",&"RITUAL"]
const NEW_IDS := [&"lunar_sickle",&"pilgrim_censer",&"bell_of_the_vow"]
const STYLES := {
	"movement":[&"swift_feet",&"strong_arms",&"quick_recovery",&"cat_whisperer",&"gentle_hands"],
	"strike":[&"ritual_strength",&"frenzy",&"wide_swing",&"oathfang",&"bell_of_the_vow"],
	"ritual":[&"spirit_bolt",&"orbiting_sigil",&"warding_pulse",&"grave_seal",&"lunar_sickle",&"pilgrim_censer"],
}
var checks:=0
var failures:=0
func check(label:String,ok:bool,detail:Variant="")->void:
	checks+=1
	if not ok:failures+=1
	print("[%s] %s %s" % ["PASS" if ok else "FAIL",label,str(detail)])
func _weight(d:UpgradeDefinition)->float:
	return UpgradeManager.RARITY_WEIGHT[d.rarity]*d.weight
func _key(d:UpgradeDefinition)->StringName:
	return d.id
func _expect(pool:Array)->Dictionary:
	# Enumerate all ordered three-card draws without replacement, not
	# a multinomial approximation. For event probabilities, each ordered path
	# contributes its actual normalized conditional product exactly once.
	var total:=0.0
	for d in pool:total+=_weight(d)
	var one:Dictionary={}
	var any:Dictionary={}
	var rarity:Dictionary={}
	var style:Dictionary={}
	var tags:Dictionary={}
	for tag in TAGS:tags[tag]=0.0
	for d in pool:
		one[d.id]=_weight(d)/total
		any[d.id]=0.0
		rarity[d.rarity]=float(rarity.get(d.rarity,0.0))+one[d.id]
	for key in STYLES:style[key]=0.0
	for a in pool:
		for b in pool:
			if a==b:continue
			for c in pool:
				if c==a or c==b:continue
				var p:float=_weight(a)/total*_weight(b)/(total-_weight(a))*_weight(c)/(total-_weight(a)-_weight(b))
				for d in [a,b,c]:any[d.id]+=p
				for key in STYLES:
					if a.id in STYLES[key] or b.id in STYLES[key] or c.id in STYLES[key]:style[key]+=p
				for tag in TAGS:
					if Guidance.direction(a.id)==tag or Guidance.direction(b.id)==tag or Guidance.direction(c.id)==tag:tags[tag]+=p
	return {"one":one,"any":any,"rarity":rarity,"style":style,"tags":tags}
func _sample(pool:Array,seed:int)->Dictionary:
	RunState.begin_run(RunState.Mode.RUN,seed)
	RunState.upgrades.pool=func()->Array:return pool
	var r={"one":{},"any":{},"rarity":{},"style":{},"tags":{},"unique":true}
	var digest:=HashingContext.new();digest.start(HashingContext.HASH_SHA256)
	for i in N:
		var cards:=RunState.upgrades.offers(3)
		var ids:=cards.map(_key)
		var unique:Dictionary={}
		for d in cards:
			unique[d.id]=true
			r.any[d.id]=int(r.any.get(d.id,0))+1
		r.unique=r.unique and cards.size()==3 and unique.size()==3 and cards.all(RunState.upgrades.is_eligible)
		var first:UpgradeDefinition=cards[0]
		r.one[first.id]=int(r.one.get(first.id,0))+1
		r.rarity[first.rarity]=int(r.rarity.get(first.rarity,0))+1
		for k in STYLES:
			if ids.any(func(id):return id in STYLES[k]):r.style[k]=int(r.style.get(k,0))+1
		for tag in TAGS:
			if ids.any(func(id):return Guidance.direction(id)==tag):r.tags[tag]=int(r.tags.get(tag,0))+1
		digest.update(str(ids).to_utf8_buffer())
	r["sha"]=digest.finish().hex_encode()
	r["rng"]=RunState.rng(RunState.STREAM_UPGRADES).state
	return r
func _within(expected:Dictionary,observed:Dictionary)->bool:
	for k in expected:
		var p:float=expected[k]
		# 5 standard errors + continuity correction; deterministic seed
		# reduces chance of random gate flakes across many comparisons.
		var tolerance:=5.0*sqrt(p*(1.0-p)/N)+1.0/N
		if absf(float(observed.get(k,0))/N-p)>tolerance:return false
	return true
func _run()->void:
	var released:=UpgradeRegistry.all()
	var old:=released.filter(func(d:UpgradeDefinition):return not d.id in NEW_IDS)
	check("eighteen ordinary RUN definitions, old fifteen unchanged membership",released.size()==18 and old.size()==15)
	if released.size()!=18 or old.size()!=15:
		TestExit.quit(get_tree(),1);return
	var exp_old:=_expect(old)
	var exp_new:=_expect(released)
	var old_obs:=_sample(old,63050)
	var new_obs:=_sample(released,63050)
	for item in [[exp_old,old_obs,"OLD15"],[exp_new,new_obs,"NEW18"]]:
		var expected:Dictionary=item[0]
		var measured:Dictionary=item[1]
		var label:String=item[2]
		check(label+" 3000 actual three-card offers are unique and eligible",measured.unique)
		for family in ["one","any","rarity","style","tags"]:
			check(label+" "+family+" measured frequencies match exact weighted distribution",_within(expected[family],measured[family]))
		print("DECK_SAMPLE ",label," n=",N," first=",measured.one," inclusion=",measured.any," rarity=",measured.rarity," style=",measured.style," expected_style=",expected.style," sha=",measured.sha," rng=",measured.rng)
		for style in STYLES:
			check(label+" early offer retains "+style+" choice",float(expected.style[style])>.30 and float(measured.style.get(style,0))/N>.30)
	print("DECK_TAGS old observed=",old_obs.tags," expected=",exp_old.tags," new observed=",new_obs.tags," expected=",exp_new.tags)
	check("actual visible direction tags each have positive appearance probability",TAGS.all(func(tag):return float(exp_new.tags[tag])>0.0 and int(new_obs.tags.get(tag,0))>0))
	check("new deck improves visible RITUAL tag availability",exp_new.tags[&"RITUAL"]>exp_old.tags[&"RITUAL"])
	var again:=_sample(released,63050)
	check("same seed reproduces 3000 ordered offers and exact RNG state",again.sha==new_obs.sha and again.rng==new_obs.rng)
	for id in NEW_IDS:
		var d:=UpgradeRegistry.get_upgrade(id)
		check("released new "+String(id)+" is uncommon rank5 and appears among ordinary offers",d!=null and d.rarity==UpgradeDefinition.Rarity.UNCOMMON and d.max_level==5 and int(new_obs.any.get(id,0))>0)
	for d in old:
		check("old choice retains nonzero first-offer probability "+String(d.id),float(exp_new.one[d.id])>0.0 and int(new_obs.any.get(d.id,0))>0)
	RunState.begin_run(RunState.Mode.SLICE,63050)
	check("legacy SLICE retains 13 eligible only, no new IDs",RunState.upgrades.eligible().size()==13 and not RunState.upgrades.eligible().any(func(d:UpgradeDefinition):return d.id in NEW_IDS))
	RunState.begin_run(RunState.Mode.RUN,63050)
	var taken_count:=0;var unique_choices:=true
	for i in 12:
		var cards:=RunState.upgrades.offers(3)
		var d:UpgradeDefinition=cards[i%cards.size()]
		unique_choices=unique_choices and RunState.upgrades.take(d)
		taken_count+=1
	check("12 real manager choices consume exactly twelve ranks",unique_choices and RunState.upgrades.owned().values().reduce(func(a,b):return a+b,0)==taken_count)
	print("checks: %d    failures: %d" %[checks,failures])
	print("RESULT: ","ALL PASS" if failures==0 else "FAILURES PRESENT")
	TestExit.quit(get_tree(),0 if failures==0 else 1)
func _ready()->void:
	_run.call_deferred()
