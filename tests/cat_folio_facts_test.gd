extends Node
## 055: actual definitions, real existing offering effects and a pure
## informational projection. This suite never writes a real profile.
const Facts := preload("res://scripts/bestiary/cat_folio_facts.gd")
const Profile := preload("res://scripts/bestiary/profile.gd")
const EXPECTED := {
	&"normal_cat": [3,100,100,&""],
	&"orange_cat": [5,100,100,&"speed_surge"],
	&"fat_cat": [6,62,72,&"hearty_offering"],
	&"black_cat": [9,100,100,&"fortune_favours"],
	&"mushroom_cat": [5,100,100,&"spore_mend"],
	&"ghost_cat": [14,100,100,&"wild_magic"],
	&"golden_cat": [24,100,100,&"golden_blessing"],
}
var checks:=0
var failures:=0
var target:Node3D
var hp:Health

func check(label:String,ok:bool,detail:Variant="")->void:
	checks+=1
	if not ok:failures+=1
	print("[%s] %s %s"%["PASS" if ok else "FAIL",label,str(detail)])

func _ready()->void:
	_run.call_deferred()

func _run()->void:
	RunState.begin_run(RunState.Mode.RUN,55055)
	var old_lang:=Language.current
	Language._apply("en")
	var english:Dictionary={}
	for id in EXPECTED:
		var d:=CatRegistry.get_species(id)
		var data:=Facts.from_species(d)
		var row:Array=[data.base_energy,data.carry_walk_percent,data.throw_speed_percent,data.effect_id]
		check("read from actual %s definition, not an offered/modified result"%id,row==EXPECTED[id],row)
		english[id]=data.gift
	Language._apply("ru")
	for id in EXPECTED:
		var data:=Facts.from_species(CatRegistry.get_species(id))
		check("each known gift has Russian wording: "+id,not data.gift.is_empty() and data.gift!=english[id])
	Language._apply("en")
	check("unknown future effect is not silently described as NONE",Facts.gift_text(&"future_effect")!=Facts.gift_text(&""))
	var rng:RandomNumberGenerator=RunState.rng(RunState.STREAM_SACRIFICE_EFFECTS)
	var rs0:=rng.state
	var stats0:=RunState.stats.snapshot()
	for i in 12:
		for id in EXPECTED:Facts.from_species(CatRegistry.get_species(id))
	check("reading any folio consumes no RNG, changes no stat",rng.state==rs0 and RunState.stats.snapshot()==stats0)
	RunState.stats.add_modifier(RunState.RITUAL_ENERGY_GAIN,StatBlock.MULT,.5,&"test")
	RunState.stats.add_modifier(RunState.MOVE_SPEED,StatBlock.MULT,.5,&"test")
	RunState.stats.add_modifier(RunState.CARRY_RELIEF,StatBlock.FLAT,.2,&"test")
	check("live stat multipliers cannot change base energy or handling facts",Facts.from_species(CatRegistry.get_species(CatRegistry.GOLDEN)).base_energy==24 and Facts.from_species(CatRegistry.get_species(CatRegistry.FAT)).carry_walk_percent==62 and Facts.from_species(CatRegistry.get_species(CatRegistry.FAT)).throw_speed_percent==72)
	# Authority comes from the same existing real effect calls, not the notes.
	RunState.begin_run(RunState.Mode.RUN,55055)
	var base_speed:float=RunState.value(RunState.MOVE_SPEED)
	SacrificeEffects.apply(&"speed_surge",null)
	var speed_mods:=RunState.stats.modifiers().filter(func(m):return m.id==&"speed_surge")
	check("Orange gift actual stat/duration equals displayed fixed constants",is_equal_approx(RunState.value(RunState.MOVE_SPEED),base_speed*1.25) and speed_mods.size()==1 and is_equal_approx(speed_mods[0].remaining_ms,12000.0) and "25%" in Facts.gift_text(&"speed_surge") and "12 s" in Facts.gift_text(&"speed_surge"))
	var max0:float=RunState.value(RunState.MAX_HP)
	SacrificeEffects.apply(&"hearty_offering",null)
	check("Fat gift actually adds one max HP",RunState.value(RunState.MAX_HP)==max0+1 and "+1 max HP" in Facts.gift_text(&"hearty_offering"))
	var luck0:float=RunState.value(RunState.LUCK)
	SacrificeEffects.apply(&"fortune_favours",null)
	check("Black gift actually adds .1 luck",is_equal_approx(RunState.value(RunState.LUCK),luck0+.1) and "0.1" in Facts.gift_text(&"fortune_favours"))
	target=Node3D.new()
	hp=Health.new();hp.name="Health";hp.max_hp=10
	target.add_child(hp);add_child(target)
	hp.hp=4;var heal:=SacrificeEffects.apply(&"spore_mend",target)
	check("Mushroom heals actual 3 of ten with missing HP",hp.hp==7 and "+3 HP" in heal.labels[0] and "30%" in Facts.gift_text(&"spore_mend") and "missing HP only" in Facts.gift_text(&"spore_mend"))
	hp.hp=9;heal=SacrificeEffects.apply(&"spore_mend",target)
	check("Mushroom gift not a guaranteed three HP: real missing one only",hp.hp==10 and "+1 HP" in heal.labels[0])
	heal=SacrificeEffects.apply(&"spore_mend",target)
	check("full health gets no actual healing and echo cannot repeat it",hp.hp==10 and "+0 HP" in heal.labels[0] and not &"spore_mend" in SacrificeEffects.ECHO_SAFE)
	hp.hp=0;heal=SacrificeEffects.apply(&"spore_mend",target)
	check("actual dead Health is not revived by the offering",hp.hp==0 and "+0 HP" in heal.labels[0])
	_random_pools()
	check("archive V1 remains exact historical five cats, four adversaries, Great One",Profile.ARCHIVIST_V1==["cat/normal_cat","cat/fat_cat","cat/black_cat","cat/ghost_cat","cat/golden_cat","enemy/shadow_creature","enemy/fast_shadow","enemy/skeleton_cultist","enemy/tiny_demon","boss/great_one"])
	var archived:=Profile.new("user://bestiary_test_055_data.json")
	for id in Profile.ARCHIVIST_V1:
		archived.stamp(id,4 if id.begins_with("cat/") else 8)
	check("new species and data display cannot revoke frozen five/v1 achievements",archived.milestones().has("FIELD_FIVE_OFFERINGS_V1") and archived.milestones().has("FIELD_ARCHIVIST_V1") and archived.bits("cat/orange_cat")==0 and archived.bits("cat/mushroom_cat")==0)
	Language._apply(old_lang)
	target.queue_free()
	print("checks: %d    failures: %d\nRESULT: %s"%[checks,failures,"ALL PASS" if failures==0 else "FAILURES PRESENT"])
	TestExit.quit(get_tree(),0 if failures==0 else 1)

func _random_pools()->void:
	for effect in [&"wild_magic",&"golden_blessing"]:
		var n:=6 if effect==&"wild_magic" else 5
		var seen:Dictionary={}
		var exact:=true
		for sd in 120:
			if seen.size()==n:break
			var rng:=RandomNumberGenerator.new();rng.seed=sd
			var probe:=RandomNumberGenerator.new();probe.state=rng.state
			var choice:=probe.randi_range(0,n-1)
			if seen.has(choice):continue
			RunState.begin_run(RunState.Mode.RUN,sd)
			hp.hp=4
			var before:=RunState.stats.snapshot()
			var reward:=SacrificeEffects.apply(effect,target,rng)
			seen[choice]=true
			exact=exact and rng.state==probe.state
			if effect==&"wild_magic":
				match choice:
					0:exact=exact and is_equal_approx(RunState.value(RunState.MOVE_SPEED),before[RunState.MOVE_SPEED]*1.4)
					1:exact=exact and hp.hp==6
					2:exact=exact and is_equal_approx(RunState.value(RunState.LUCK),before[RunState.LUCK]+.15)
					3:exact=exact and is_equal_approx(RunState.value(RunState.ATTACK_SPEED),before[RunState.ATTACK_SPEED]*1.55)
					4:exact=exact and reward.bonus_energy==3
					5:exact=exact and is_equal_approx(RunState.value(RunState.CATCH_RANGE),before[RunState.CATCH_RANGE]*1.2)
			else:
				match choice:
					0:exact=exact and RunState.value(RunState.MAX_HP)==before[RunState.MAX_HP]+2
					1:exact=exact and is_equal_approx(RunState.value(RunState.ATTACK_DAMAGE),before[RunState.ATTACK_DAMAGE]*1.3)
					2:exact=exact and is_equal_approx(RunState.value(RunState.RITUAL_ENERGY_GAIN),before[RunState.RITUAL_ENERGY_GAIN]*1.25)
					3:exact=exact and is_equal_approx(RunState.value(RunState.LUCK),before[RunState.LUCK]+.4)
					4:exact=exact and is_equal_approx(RunState.value(RunState.DASH_COOLDOWN),before[RunState.DASH_COOLDOWN]*.65)
		var gift:=Facts.gift_text(effect)
		var words := ["speed","healing","luck","attack speed","energy","catch reach"] if n==6 else ["max HP","damage","energy gain","luck","dash recharge"]
		check("all actual "+String(effect)+" rolls reproduce only one documented random gift",exact and seen.size()==n and gift.begins_with("One random gift:") and words.all(func(word):return word in gift),seen.keys())
