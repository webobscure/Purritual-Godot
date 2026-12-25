class_name SacrificeEffects
extends RefCounted
## What a species gives beyond its energy when it goes into the pit — the 2D build's
## sacrifice effects (src/cats/SacrificeEffects.ts), on RunState's StatBlock. Every
## modifier is tagged "sacrifice:<id>"; a new run builds a new StatBlock, so none of them
## outlives the run.
##
## apply() returns {labels: Array[String] for the HUD, bonus_energy: int}. An id with no
## effect here returns nothing; CatRegistry's test checks every spawnable species' effect
## exists.

const IMPLEMENTED: Array[StringName] = [
	&"speed_surge", &"hearty_offering", &"fortune_favours", &"void_step", &"sharpened_bones",
	&"spore_mend", &"wild_magic", &"golden_blessing", &"gregory_knows",
]

## Effects THE PIT REMEMBERS (Stage D1) may repeat: fixed and free of energy, healing and
## randomness. Left out: wild_magic (rolls energy or healing, and draws from the sacrifice
## stream), golden_blessing (rolls +25% ritual energy among others, same stream),
## gregory_knows (bonus energy), spore_mend (healing — no pit healing, DR-10), and
## hearty_offering (its +1 max HP heals by as much: the pit would heal, DR-10).
const ECHO_SAFE: Array[StringName] = [
	&"speed_surge", &"fortune_favours", &"void_step", &"sharpened_bones",
]

static func apply(effect_id: StringName, player: Node, rng: RandomNumberGenerator = null) -> Dictionary:
	if rng == null:
		rng = RunState.rng(RunState.STREAM_SACRIFICE_EFFECTS)
	var s := RunState.stats
	match effect_id:
		&"speed_surge":
			_timed(s, &"speed_surge", RunState.MOVE_SPEED, 0.25, 12000.0)
			return _say("SPEED SURGE  +25% SPEED")
		&"hearty_offering":
			# Raising max HP heals by as much (Player._apply_max_hp): +1 / +1, as in 2D.
			s.add_base(RunState.MAX_HP, 1.0)
			return _say("HEARTY OFFERING  +1 MAX HP")
		&"fortune_favours":
			s.add_modifier(RunState.LUCK, StatBlock.FLAT, 0.1, &"sacrifice:fortune_favours")
			return _say("FORTUNE FAVOURS  +LUCK")
		&"void_step":
			s.add_modifier(RunState.DASH_COOLDOWN, StatBlock.MULT, -0.15, &"sacrifice:void_step")
			return _say("VOID STEP  FASTER DASH")
		&"sharpened_bones":
			s.add_modifier(RunState.ATTACK_DAMAGE, StatBlock.MULT, 0.1, &"sacrifice:sharpened_bones")
			return _say("SHARPENED BONES  +10% DAMAGE")
		&"spore_mend":
			var hp := _health(player)
			var healed := 0
			if hp != null:
				var before := hp.hp
				hp.heal(maxi(1, roundi(hp.max_hp * 0.3)))
				healed = hp.hp - before
			return _say("SPORE MEND  +%d HP" % healed)
		&"wild_magic":
			return _wild(rng, player)
		&"golden_blessing":
			var r := _golden(rng, player)
			r["labels"].push_front("GOLDEN BOON")    # DR-8: "blessing" is the ritual's word now
			return r
		&"gregory_knows":
			var g := _golden(rng, player)
			g["labels"].push_front("GREGORY KNOWS")
			g["bonus_energy"] = int(g.get("bonus_energy", 0)) + 2
			return g
	return {"labels": [], "bonus_energy": 0}

## The pool Ghost Cats draw from.
static func _wild(rng: RandomNumberGenerator, player: Node) -> Dictionary:
	var s := RunState.stats
	match rng.randi_range(0, 5):
		0:
			_timed(s, &"wild_haste", RunState.MOVE_SPEED, 0.4, 18000.0)
			return _say("WILD MAGIC  +40% SPEED")
		1:
			var hp := _health(player)
			var healed := 0
			if hp != null:
				var before := hp.hp
				hp.heal(2)
				healed = hp.hp - before
			return _say("WILD MAGIC  +%d HP" % healed)
		2:
			s.add_modifier(RunState.LUCK, StatBlock.FLAT, 0.15, &"sacrifice:wild_luck")
			return _say("WILD MAGIC  +LUCK")
		3:
			_timed(s, &"wild_fury", RunState.ATTACK_SPEED, 0.55, 15000.0)
			return _say("WILD MAGIC  +55% ATTACK SPEED")
		4:
			var r := _say("WILD MAGIC  ENERGY BONUS")
			r["bonus_energy"] = 3
			return r
		_:
			s.add_modifier(RunState.CATCH_RANGE, StatBlock.MULT, 0.2, &"sacrifice:wild_reach")
			return _say("WILD MAGIC  +20% CATCH RANGE")

## Golden Cats roll from a strictly better pool.
static func _golden(rng: RandomNumberGenerator, _player: Node) -> Dictionary:
	var s := RunState.stats
	match rng.randi_range(0, 4):
		0:
			s.add_base(RunState.MAX_HP, 2.0)
			return _say("+2 MAX HP")
		1:
			s.add_modifier(RunState.ATTACK_DAMAGE, StatBlock.MULT, 0.3, &"sacrifice:golden_edge")
			return _say("+30% DAMAGE")
		2:
			s.add_modifier(RunState.RITUAL_ENERGY_GAIN, StatBlock.MULT, 0.25, &"sacrifice:golden_greed")
			return _say("+25% RITUAL ENERGY")
		3:
			s.add_modifier(RunState.LUCK, StatBlock.FLAT, 0.4, &"sacrifice:golden_fortune")
			return _say("+LUCK")
		_:
			s.add_modifier(RunState.DASH_COOLDOWN, StatBlock.MULT, -0.35, &"sacrifice:golden_step")
			return _say("MUCH FASTER DASH")

## A timed buff that replaces itself rather than stacking (2D tempBuff).
static func _timed(s: StatBlock, id: StringName, stat: StringName, value: float, ms: float) -> void:
	s.remove_modifier(id)
	s.add_modifier(stat, StatBlock.MULT, value, StringName("sacrifice:%s" % id), ms, id)

static func _say(text: String) -> Dictionary:
	return {"labels": [text], "bonus_energy": 0}

static func _health(player: Node) -> Health:
	return player.get_node_or_null("Health") as Health if player != null else null
