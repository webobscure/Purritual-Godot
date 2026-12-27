extends Node
## CatRegistry as data: the twelve 2D species with their 2D numbers, the seven built so
## far, the slice's Common Cat unchanged, where each species turns up and how often, and
## that a unique species comes out once.

var checks: int = 0
var failures: int = 0

func check(name: String, condition: bool, detail: String = "") -> void:
	checks += 1
	if not condition:
		failures += 1
	print("  [%s] %s%s" % ["PASS" if condition else "FAIL", name,
		("   " + detail) if detail != "" else ""])

func _expected(z: Dictionary, progress: float) -> Dictionary:
	var tiers := {}
	for d in CatRegistry.all():
		if not d.unlocked_by_default or d.id in z.get("cat_blocklist", []):
			continue
		var w: float = d.spawn_weight * float(z.get("cat_weights", {}).get(d.id, 1.0))
		if not tiers.has(d.rarity):
			tiers[d.rarity] = {"all": 0.0, "built": {}}
		tiers[d.rarity]["all"] += w
		if d.implemented and (d.native_spawn_zone == &"" or d.native_spawn_zone == StringName(z.get("id", &""))):
			tiers[d.rarity]["built"][d.id] = w
	var mods: Dictionary = z.get("rarity_mods", {})
	var raw := {}
	var total := 0.0
	for r in tiers:
		var tier_w: float = Balance.RARITY_WEIGHTS[r] * (1.0 + progress * Balance.RARITY_PROGRESS_BOOST[r]) * float(mods.get(r, 1.0))
		for id in tiers[r]["built"]:
			raw[id] = tier_w * tiers[r]["built"][id] / tiers[r]["all"]
			total += raw[id]
	for id in raw:
		raw[id] = raw[id] / total
	return raw

func _ready() -> void:
	print("=== CAT REGISTRY ===")
	var all := CatRegistry.all()
	var ids := all.map(func(d: CatDefinition) -> StringName: return d.id)
	var unique_ids := {}
	for i in ids:
		unique_ids[i] = true
	check("twelve species, one id each", all.size() == 12 and unique_ids.size() == 12)
	var built := CatRegistry.spawnable().map(func(d: CatDefinition) -> StringName: return d.id)
	built.sort()
	var want := [CatRegistry.NORMAL, CatRegistry.FAT, CatRegistry.BLACK, CatRegistry.GHOST, CatRegistry.GOLDEN, CatRegistry.ORANGE, CatRegistry.MUSHROOM]
	want.sort()
	check("seven built species, including Orange and the native Mushroom Cat, are the ones that spawn", built == want, str(built))
	check("locked species stay locked", not CatRegistry.get_species(CatRegistry.SHADOW).unlocked_by_default
		and not CatRegistry.get_species(CatRegistry.STAR).unlocked_by_default)
	# 2D numbers, spot-checked against src/cats/CatRegistry.ts.
	var g := CatRegistry.get_species(CatRegistry.GOLDEN)
	var f := CatRegistry.get_species(CatRegistry.FAT)
	var n := CatRegistry.get_species(CatRegistry.NORMAL)
	check("2D numbers: Golden 190/420 px/s, 24 energy, difficulty 0.8, Legendary",
		g.movement_speed_px == 190.0 and g.flee_speed_px == 420.0 and g.ritual_energy == 24
		and is_equal_approx(g.catch_difficulty, 0.8) and g.rarity == CatDefinition.Rarity.LEGENDARY)
	check("2D numbers: Fat carries at 0.62, worth 6; the RUN Common flees at 4.2 m/s and is worth 3",
		is_equal_approx(f.carry_speed_multiplier, 0.62) and f.ritual_energy == 6
		and is_equal_approx(n.flee_speed(), 4.2) and n.ritual_energy == 3)
	var s := CatRegistry.slice_common()
	check("the slice's Common Cat is the slice's: 1.56 / 6.6 m/s, worth 10, its own temperament",
		is_equal_approx(s.wander_speed(), 1.56) and is_equal_approx(s.flee_speed(), 6.6)
		and s.ritual_energy == 10 and s.forced_personality == CatPersonality.SLICE_DEFAULT
		and s.look.is_empty() and s.abilities.is_empty())
	var missing := []
	for d in CatRegistry.spawnable():
		if d.sacrifice_effect != &"" and not d.sacrifice_effect in SacrificeEffects.IMPLEMENTED:
			missing.append(d.sacrifice_effect)
		for a in d.abilities:
			if not CatAbility.MODULES.has(a["id"]):
				missing.append(a["id"])
		for pid in d.allowed_personalities:
			if not pid in CatPersonality.ALL_2D:
				missing.append(pid)
	check("every spawnable species' effect, abilities and personalities exist", missing.is_empty(), str(missing))
	var p := CatPersonality.of(CatPersonality.SLICE_DEFAULT)
	check("the slice temperament: idle 0.7-2.1 s, wander 1.1-2.8 s, no approach, flat flight",
		p.idle_time == Vector2(0.7, 2.1) and p.wander_time == Vector2(1.1, 2.8) and p.approach_chance == 0.0
		and not p.proximity_panic and p.detection_multiplier == 1.0)
	var lazy := CatPersonality.of(CatPersonality.LAZY)
	check("2D temperaments: Lazy notices at half range and barely runs", is_equal_approx(lazy.detection_multiplier, 0.5)
		and is_equal_approx(lazy.flee_intensity, 0.35))
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var rolled_ok := true
	for i in 200:
		var pid := CatRegistry.roll_personality(CatRegistry.get_species(CatRegistry.BLACK), rng)
		rolled_ok = rolled_ok and pid in CatRegistry.get_species(CatRegistry.BLACK).allowed_personalities
	check("a Black Cat only ever rolls its own temperaments", rolled_ok)

	# Where they turn up.
	var layout := WorldLayout.new()
	var shares := {}
	for zone_id in [WorldLayout.FOREST, WorldLayout.GRAVEYARD, WorldLayout.RUINS, WorldLayout.SWAMP]:
		for progress in [0.0, 1.0]:
			var counts := {}
			for i in 6000:
				var d := CatRegistry.pick(layout.zone(zone_id), 0.0, progress, rng)
				counts[d.id] = counts.get(d.id, 0) + 1
			shares["%s@%d" % [zone_id, int(progress)]] = counts
	var share := func(key: String, id: StringName) -> float:
		return float(shares[key].get(id, 0)) / 6000.0
	# Each built species' chance by the 2D formula, worked out here independently of the
	# registry: its rarity's share times its part of that rarity among ALL eligible
	# species (built or not), renormalised over what can be rolled.
	var worst := 0.0
	var worst_at := ""
	for key in shares:
		var parts: PackedStringArray = key.split("@")
		var z := layout.zone(StringName(parts[0]))
		var progress := float(parts[1])
		var expected := _expected(z, progress)
		for id in expected:
			var got: float = share.call(key, id)
			var sigma := sqrt(maxf(expected[id] * (1.0 - expected[id]), 1e-6) / 6000.0)
			var z_score := absf(got - expected[id]) / sigma
			if z_score > worst:
				worst = z_score
				worst_at = "%s %s: %.2f%% vs %.2f%%" % [key, id, got * 100.0, expected[id] * 100.0]
	check("in every zone, early and late, each species turns up as often as the 2D tables say",
		worst < 4.0, "worst %.1f sigma (%s)" % [worst, worst_at])
	check("golden cats: rare from the start, likelier in the ruins, several times likelier late",
		share.call("ruins@0", CatRegistry.GOLDEN) > 0.0 and share.call("ruins@0", CatRegistry.GOLDEN) < 0.03
		and share.call("ruins@1", CatRegistry.GOLDEN) > share.call("ruins@0", CatRegistry.GOLDEN) * 2.5
		and share.call("ruins@0", CatRegistry.GOLDEN) > share.call("forest@0", CatRegistry.GOLDEN),
		"ruins %.2f%% -> %.2f%%, forest %.2f%%" % [share.call("ruins@0", CatRegistry.GOLDEN) * 100,
			share.call("ruins@1", CatRegistry.GOLDEN) * 100, share.call("forest@0", CatRegistry.GOLDEN) * 100])
	check("ghosts haunt the graveyard most", share.call("graveyard@0", CatRegistry.GHOST) > share.call("forest@0", CatRegistry.GHOST))
	var mushroom := CatRegistry.get_species(CatRegistry.MUSHROOM)
	var mushroom_early:float=share.call("swamp@0",CatRegistry.MUSHROOM)
	var mushroom_late:float=share.call("swamp@1",CatRegistry.MUSHROOM)
	check("Mushroom stays UNCOMMON and native swamp only, about one in ten early local births",
		mushroom.rarity==CatDefinition.Rarity.UNCOMMON and mushroom.ritual_energy==5 and mushroom.spawn_weight==50.0
		and mushroom.native_spawn_zone==&"swamp" and mushroom_early>.07 and mushroom_early<.14 and mushroom_late>mushroom_early
		and share.call("forest@0",CatRegistry.MUSHROOM)==0.0 and share.call("ruins@1",CatRegistry.MUSHROOM)==0.0 and share.call("graveyard@0",CatRegistry.MUSHROOM)==0.0,
		"swamp %.2f%% → %.2f%%, native release only"%[100*mushroom_early,100*mushroom_late])
	# Compare the actual released draw with the original dormant entry on
	# identical seeds. No changed probability, kind or RNG state elsewhere.
	var parity:=true
	for z in [layout.zone(WorldLayout.FOREST),layout.zone(WorldLayout.GRAVEYARD),layout.zone(WorldLayout.RUINS),layout.clearing_zone(),{}]:
		for progress in [0.0,1.0]:
			var existing:=RandomNumberGenerator.new();existing.seed=7154
			var staged:=RandomNumberGenerator.new();staged.seed=7154
			for i in 200:
				mushroom.implemented=true
				var a:=CatRegistry.pick(z,0.2,progress,existing)
				mushroom.implemented=false
				var b:=CatRegistry.pick(z,0.2,progress,staged)
				parity=parity and a.id==b.id and existing.state==staged.state and a.id!=CatRegistry.MUSHROOM
			mushroom.implemented=true
	check("native Mushroom release leaves 2000 original non-swamp/unknown kind choices and RNG states identical",parity)
	var no_black := true
	for i in 500:
		no_black = no_black and CatRegistry.pick(layout.zone(WorldLayout.RUINS), 0.0, 1.0, rng, {CatRegistry.BLACK: true}).id != CatRegistry.BLACK
	check("a species already out (a unique) is never picked again", no_black)
	var lucky := CatRegistry.rarity_weights(layout.zone(WorldLayout.FOREST), 0.5, 0.0)
	var plain := CatRegistry.rarity_weights(layout.zone(WorldLayout.FOREST), 0.0, 0.0)
	check("luck pushes toward rarer cats (the 2D rule)", lucky[4] > plain[4] * 2.0 and lucky[0] < plain[0])
	print("\n=================================")
	print("checks: %d    failures: %d" % [checks, failures])
	print("RESULT: %s" % ("ALL PASS" if failures == 0 else "FAILURES PRESENT"))
	print("=================================")
	TestExit.quit(get_tree(), 0 if failures == 0 else 1)
