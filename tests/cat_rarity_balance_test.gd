extends Node
## Roadmap 060: no new draw path. Compare actual CatRegistry streams with
## independently calculated unconditional kind probabilities for each stage.
## All eligible dormant species keep their share in the denominator.
const SEEDS: Array[int] = [14,31,42,83]
const DRAWS_PER_SEED := 1000
const STAGES: Array[float] = [0.0,0.5,0.99]
const LUCKS: Array[float] = [0.0,0.5]
const ZONES: Array[StringName] = [&"forest",&"swamp",&"graveyard",&"ruins",&"clearing",&""]
const BUILT: Array[StringName] = [&"normal_cat",&"orange_cat",&"fat_cat",&"black_cat",&"mushroom_cat",&"ghost_cat",&"golden_cat"]
var checks:=0
var failures:=0

func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:failures+=1
	print("[%s] %s"%["PASS" if ok else "FAIL",label])

func _zone(layout:WorldLayout,id:StringName)->Dictionary:
	if id==&"":return {}
	if id==&"clearing":return layout.clearing_zone()
	return layout.zone(id)

func _expected(z:Dictionary,luck:float,progress:float)->Dictionary:
	# Written per-kind rather than by the runtime's two RNG draws.
	var all_weight: Array[float] = [0.,0.,0.,0.,0.]
	var by_kind:Dictionary={}
	for cat:CatDefinition in CatRegistry.all():
		if not cat.unlocked_by_default or cat.id in z.get("cat_blocklist",[]):continue
		var share:=cat.spawn_weight*float(z.get("cat_weights",{}).get(cat.id,1.0))
		if share<=0.:continue
		all_weight[cat.rarity]+=share
		if cat.id in BUILT and (cat.id!=CatRegistry.MUSHROOM or z.get("id",&"")==&"swamp"):
			by_kind[cat.id]=share
	var mass:=0.0
	for kind:StringName in by_kind:
		var cat:=CatRegistry.get_species(kind)
		var r:=int(cat.rarity)
		var rarity:float=Balance.RARITY_WEIGHTS[r]*clampf(1.+luck*Balance.RARITY_LUCK_INFLUENCE[r],.15,6.) \
			*(1.+clampf(progress,0.,1.)*Balance.RARITY_PROGRESS_BOOST[r])*float(z.get("rarity_mods",{}).get(r,1.))
		by_kind[kind]=rarity*float(by_kind[kind])/all_weight[r]
		mass+=by_kind[kind]
	for kind:StringName in by_kind:by_kind[kind]=float(by_kind[kind])/mass
	return by_kind

func _ready()->void:
	var actual_built:Array=CatRegistry.spawnable().map(func(d:CatDefinition):return d.id)
	check(actual_built.size()==BUILT.size() and BUILT.all(func(id):return id in actual_built),"exact seven released kinds, no dormant or locked species")
	var normal:=CatRegistry.get_species(CatRegistry.NORMAL)
	check(normal.rarity==CatDefinition.Rarity.COMMON and normal.ritual_energy==3 and normal.sacrifice_effect==&"" and normal.native_spawn_zone==&"" and not normal.unique,"Normal is always ordinary three energy, no sacrifice RNG/bonus, no native or unique block")
	check(Balance.RUN_RITUAL_TARGET==155 and Balance.RUN_CAT_MAX_ALIVE==11 and Balance.RUN_CAT_SPAWN_INTERVAL_MS==5200. and Balance.CAT_MAX_ALIVE==4,"stock RUN target155/cap11/interval5.2s, practice cap4")
	var feasible:=true
	for before in range(Balance.RUN_RITUAL_TARGET):
		var need:=ceili(float(Balance.RUN_RITUAL_TARGET-before)/normal.ritual_energy)
		# Each accepted normal credit is at least one, prior to completion.
		feasible=feasible and need>=1 and (need-1)*normal.ritual_energy+before<Balance.RUN_RITUAL_TARGET and need*normal.ritual_energy+before>=Balance.RUN_RITUAL_TARGET
	check(feasible and ceili(float(Balance.RUN_RITUAL_TARGET)/normal.ritual_energy)==52,"every residual 1..155 is reachable without a rare or bonus; ceil(155/3)=52 actual Normal offerings")
	var observed:Dictionary={}
	var worst_z:=0.0
	var min_normal:=1.0
	var min_ordinary:=1.0
	var total:=0
	var layout:=WorldLayout.new(42,true,true)
	var map_valid:=true
	var marked_nonrare:=true
	for seed in SEEDS:
		var m:=WorldLayout.new(seed,true,true)
		map_valid=map_valid and m.zone_data_at(Vector3.ZERO).get("id")==WorldLayout.CLEARING
		for id in ZONES.slice(0,4):
			var z:=m.zone(id)
			var c:Vector2=z.centre
			map_valid=map_valid and m.zone_data_at(Vector3(c.x,0,c.y)).get("id")==id
			map_valid=map_valid and not CatRegistry.NORMAL in z.get("cat_blocklist",[]) and float(z.get("cat_weights",{}).get(CatRegistry.NORMAL,1.))>0.
		# The optional near seal reserves a legal Normal/Fat offering even
		# if the ordinary ten-slot random population is unlucky. Both
		# chapters are finite and this is not an unlimited guarantee.
		var first:=RitualRoutePlan.options(m)
		var second:=RitualRoutePlan.second_options(m,first)
		for pair:Array in [first,second]:
			if pair.size()!=2:
				marked_nonrare=false
				continue
			var chosen:Dictionary=pair[0]
			var d:=CatRegistry.get_species(chosen.species)
			var district:=m.zone(chosen.zone)
			marked_nonrare=marked_nonrare and chosen.id==RitualRoutePlan.HEARTH and d.id in [CatRegistry.NORMAL,CatRegistry.FAT] 				and d.rarity<=CatDefinition.Rarity.UNCOMMON and d.can_spawn_in(chosen.zone) and not d.id in district.get("cat_blocklist",[]) 				and not chosen.candidates.is_empty()
	check(map_valid,"four actual generated maps resolve district centres and neutral clearing; Normal never blocked")
	check(marked_nonrare,"both finite near seal chapters offer legal nonrare Normal/Fat on all four actual seed maps")
	for id in ZONES:
		var z:=_zone(layout,id)
		for progress in STAGES:
			for luck in LUCKS:
				var expectation:=_expected(z,luck,progress)
				var counts:Dictionary={}
				var legal:=true
				for seed in SEEDS:
					var rng:=RandomNumberGenerator.new()
					rng.seed=seed
					for i in DRAWS_PER_SEED:
						var cat:=CatRegistry.pick(z,luck,progress,rng)
						counts[cat.id]=counts.get(cat.id,0)+1
						observed[cat.id]=true
						legal=legal and expectation.has(cat.id) and cat.implemented and cat.unlocked_by_default and (cat.id!=CatRegistry.MUSHROOM or id==&"swamp")
				var n:=float(SEEDS.size()*DRAWS_PER_SEED)
				total+=int(n)
				var sigma_max:=0.
				var kinds:=PackedStringArray()
				var ordinary:=0.
				var ordinary_observed:=0
				for kind in BUILT:
					var expected:float=expectation.get(kind,0.)
					var count:int=counts.get(kind,0)
					var got:=count/n
					if expected==0.:
						legal=legal and count==0
					else:
						var sig:=sqrt(expected*(1.-expected)/n)
						sigma_max=maxf(sigma_max,absf(got-expected)/maxf(sig,1./n))
					if CatRegistry.get_species(kind).rarity<=CatDefinition.Rarity.UNCOMMON:
						ordinary+=expected
						ordinary_observed+=count
					kinds.append("%s %.2f/%.2f"%[String(kind).trim_suffix("_cat"),100.*expected,100.*got])
				var norm:float=expectation.get(CatRegistry.NORMAL,0.)
				min_normal=minf(min_normal,norm)
				min_ordinary=minf(min_ordinary,ordinary)
				worst_z=maxf(worst_z,sigma_max)
				check(legal and sigma_max<4.8 and norm>1.0/3.0 and ordinary>.65 and counts.get(CatRegistry.NORMAL,0)>0 and ordinary_observed/n>.62,
					"%s progress %.2f luck %.2f, expected/observed %% [%s]; ordinary %.2f/%.2f; worst %.2fσ"%[str(id) if id!=&"" else "unknown",progress,luck,", ".join(kinds),100.*ordinary,100.*ordinary_observed/n,sigma_max])
	check(total==144000 and observed.size()==BUILT.size() and BUILT.all(func(kind):return observed.has(kind)),"144000 actual seeded picks, each released species observed and no illegal kind")
	print("BALANCE MATRIX minimum Normal %.2f%%, Common+Uncommon %.2f%%, worst %.3fσ"%[100.*min_normal,100.*min_ordinary,worst_z])
	print("checks: %d    failures: %d\nRESULT: %s"%[checks,failures,"ALL PASS" if failures==0 else "FAILURES PRESENT"])
	get_tree().quit(0 if failures==0 else 1)
