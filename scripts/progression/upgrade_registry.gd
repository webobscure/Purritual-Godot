class_name UpgradeRegistry
extends RefCounted
## Run upgrades. Each is data: which stats it moves per level (through
## RunState's StatBlock, tagged "upgrade:<id>"), or which weapon it gives and levels.
##
## Values are additive per level unless marked compound (see UpgradeDefinition). Damage,
## attack speed, range, move speed and catch range use the 2D build's StatBlock rule, so a
## cat's sacrifice effect and an upgrade on one stat combine as (base + flat) * (1 + a)(1 + b).

const RITUAL_STRENGTH := &"ritual_strength"
const FRENZY := &"frenzy"
const SWIFT_FEET := &"swift_feet"
const THICK_SKIN := &"thick_skin"
const WIDE_SWING := &"wide_swing"
const QUICK_RECOVERY := &"quick_recovery"
const CAT_WHISPERER := &"cat_whisperer"
const GENTLE_HANDS := &"gentle_hands"
const STRONG_ARMS := &"strong_arms"
const SOUL_MAGNET := &"soul_magnet"
const ORBITING_SIGIL := &"orbiting_sigil"
const SPIRIT_BOLT := &"spirit_bolt"
const WARDING_PULSE := &"warding_pulse"
const GRAVE_SEAL := &"grave_seal"
const OATHFANG := &"oathfang"
const LUNAR_SICKLE := &"lunar_sickle"

## Staged armaments are directly addressable for focused playtests, but not in the
## seeded offer pool until the shared progression pass establishes all their ranks.
const STAGED_ARMAMENTS := [&"lunar_sickle", &"pilgrim_censer", &"bell_of_the_vow"]
const PILGRIM_CENSER := &"pilgrim_censer"
const BELL_OF_THE_VOW := &"bell_of_the_vow"

const R := UpgradeDefinition.Rarity
const C := UpgradeDefinition.Category

static var _all: Dictionary = {}

static func all() -> Array:
	if _all.is_empty():
		_build()
	var out := _all.values().filter(func(d: UpgradeDefinition) -> bool: return not d.id in STAGED_ARMAMENTS)
	out.sort_custom(func(a: UpgradeDefinition, b: UpgradeDefinition) -> bool: return String(a.id) < String(b.id))
	return out

static func get_upgrade(id: StringName) -> UpgradeDefinition:
	if _all.is_empty():
		_build()
	return _all.get(id)

static func _stat(id: StringName, title: String, text: String, icon: StringName, rarity: int, category: int,
		max_level: int, effects: Array) -> void:
	var d := UpgradeDefinition.new()
	d.id = id
	d.title = title
	d.description = text
	d.icon = icon
	d.rarity = rarity
	d.category = category
	d.max_level = max_level
	var typed: Array[Dictionary] = []
	for e in effects:
		typed.append(e)
	d.effects = typed
	_all[id] = d

static func _weapon(id: StringName, title: String, icon: StringName, notes: Array,
		weight: float = 1.5, run_only: bool = false) -> void:
	var d := UpgradeDefinition.new()
	d.id = id
	d.title = title
	d.icon = icon
	d.category = C.WEAPON
	d.max_level = 5
	d.weapon = id
	# Uncommon and weighted up: measured, as RARE (weight 10 of 60) a weapon turned up in
	# about one offer in eight, and in half the runs not once in the first six level-ups.
	# Keep that weight on the three established arms. D17 adds two less-weighted
	# uncommon RUN-only choices, without changing any old card's relative weight.
	d.rarity = R.UNCOMMON
	d.weight = weight
	d.run_only = run_only
	var typed: Array[String] = [""]
	for n in notes:
		typed.append(n)
	d.level_notes = typed
	d.description = typed[1]
	_all[id] = d

static func _build() -> void:
	var F := StatBlock.FLAT
	var M := StatBlock.MULT
	_stat(RITUAL_STRENGTH, "RITUAL STRENGTH", "+15% damage on your basic attack", &"blade", R.COMMON, C.STAT, 5,
		[{"stat": RunState.ATTACK_DAMAGE, "kind": M, "per_level": 0.15}])
	_stat(FRENZY, "FRENZY", "+12% attack speed", &"frenzy", R.COMMON, C.STAT, 5,
		[{"stat": RunState.ATTACK_SPEED, "kind": M, "per_level": 0.12}])
	_stat(SWIFT_FEET, "SWIFT FEET", "+8% movement speed", &"feet", R.COMMON, C.STAT, 5,
		[{"stat": RunState.MOVE_SPEED, "kind": M, "per_level": 0.08}])
	_stat(THICK_SKIN, "THICK SKIN", "+2 max HP (and the 2 HP with it)", &"heart", R.COMMON, C.STAT, 5,
		[{"stat": RunState.MAX_HP, "kind": F, "per_level": 2.0}])
	_stat(WIDE_SWING, "WIDE SWING", "+12% reach on your basic attack", &"arc", R.UNCOMMON, C.STAT, 4,
		[{"stat": RunState.ATTACK_RANGE, "kind": M, "per_level": 0.12}])
	_stat(QUICK_RECOVERY, "QUICK RECOVERY", "-10% dash and weapon cooldowns", &"hourglass", R.UNCOMMON, C.STAT, 3,
		[{"stat": RunState.DASH_COOLDOWN, "kind": M, "per_level": -0.10},
		 {"stat": RunState.WEAPON_COOLDOWN, "kind": M, "per_level": -0.10}])
	_stat(CAT_WHISPERER, "CAT WHISPERER", "+15% reach when grabbing cats", &"paw", R.COMMON, C.HUNT, 3,
		[{"stat": RunState.CATCH_RANGE, "kind": M, "per_level": 0.15}])
	# 15 % less grab time per level: the pace is 1 / 0.85 per level, compounding.
	_stat(GENTLE_HANDS, "GENTLE HANDS", "-15% time to grab a cat", &"hand", R.UNCOMMON, C.HUNT, 3,
		[{"stat": RunState.CATCH_SPEED, "kind": M, "per_level": 1.0 / 0.85 - 1.0, "compound": true}])
	_stat(STRONG_ARMS, "STRONG ARMS", "-20% of the slow-down when carrying a cat", &"arms", R.UNCOMMON, C.HUNT, 3,
		[{"stat": RunState.CARRY_RELIEF, "kind": F, "per_level": 0.20}])
	_stat(SOUL_MAGNET, "SOUL MAGNET", "+35% reach of the pull on experience", &"magnet", R.COMMON, C.XP, 3,
		[{"stat": RunState.XP_MAGNET, "kind": M, "per_level": 0.35}])
	_weapon(ORBITING_SIGIL, "ORBITING SIGIL", &"sigil", [
		"A sigil circles you, cutting what it crosses",
		"Sigil damage 8 -> 11",
		"A second sigil",
		"Wider and faster circle",
		"A third sigil, damage 11 -> 14",
	])
	_weapon(SPIRIT_BOLT, "SPIRIT BOLT", &"bolt", [
		"A bolt seeks the nearest enemy",
		"Bolt damage 10 -> 14",
		"Two bolts a volley",
		"Volleys 1.5 s -> 1.15 s apart",
		"Three bolts a volley, damage 14 -> 18",
	])
	_weapon(WARDING_PULSE, "WARDING PULSE", &"pulse", [
		"A pulse of warding slows enemies around you",
		"Stronger slow: 25% -> 35%, lasting longer",
		"The pulse also shoves enemies back",
		"Slow deepens to 45%, lasting longer",
		"Widest pulse yet, and quicker to recharge",
	])

	_weapon(GRAVE_SEAL, "GRAVE SEAL", &"grave_seal", [
		"Dash plants a seal: 10 damage (boss 8); 2.2 s recharge",
		"Seal damage 10 -> 12 (boss 8 -> 9)",
		"Wider seals, live 4 s; up to 3",
		"Seal recharge 2.2 s -> 1.8 s",
		"Seal damage 12 -> 16 (boss 9 -> 12)",
	], 0.9, true)
	_weapon(OATHFANG, "OATHFANG", &"oathfang", [
		"Ritual marks one foe; dagger breaks it (+10, 2 s)",
		"Oath bonus 10 -> 13",
		"Mark lasts 2 s -> 3 s",
		"Oath bonus 13 -> 16",
		"Oath bonus 16 -> 20",
	], 0.9, true)

	_weapon(LUNAR_SICKLE, "LUNAR SICKLE", &"arc", [
		"Ritual throws a returning crescent: 8 per pass (boss 6)",
	], 0.9, true)
	_all[LUNAR_SICKLE].max_level = 1

	_weapon(PILGRIM_CENSER, "PILGRIM'S CENSER", &"pilgrim_censer", [
		"Walk 1 m to leave an ember for 1.4 s: 7 damage (boss 4)",
	], 0.9, true)
	_all[PILGRIM_CENSER].max_level = 1

	_weapon(BELL_OF_THE_VOW, "BELL OF THE VOW", &"hourglass", [
		"Dagger after 1.4 s without swinging: +10 to first hit; a miss spends it",
	], 0.9, true)
	_all[BELL_OF_THE_VOW].max_level = 1
