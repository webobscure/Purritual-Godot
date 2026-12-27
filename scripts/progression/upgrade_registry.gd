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

const PILGRIM_CENSER := &"pilgrim_censer"
const BELL_OF_THE_VOW := &"bell_of_the_vow"

const R := UpgradeDefinition.Rarity
const C := UpgradeDefinition.Category

static var _all: Dictionary = {}

static func all() -> Array:
	if _all.is_empty():
		_build()
	var out := _all.values()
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
	d.max_level = notes.size()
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

	# All three now have their complete, measured five-rank progression. Their
	# RUN-only flag leaves the original SLICE pool unaltered.
	_weapon(LUNAR_SICKLE, "LUNAR SICKLE", &"lunar_sickle", _lunar_notes(), 0.9, true)
	_weapon(PILGRIM_CENSER, "PILGRIM'S CENSER", &"pilgrim_censer", _censer_notes(), 0.9, true)
	_weapon(BELL_OF_THE_VOW, "BELL OF THE VOW", &"bell_of_the_vow", _bell_notes(), 0.9, true)

## The actual English card keys are assembled from the same immutable tables
## used by combat. The ordinary Label localization resolves each complete key;
## localization_test exercises every rank in RU, so table drift cannot silently
## leave stale translated numbers or English fallbacks.
static func _lunar_notes() -> Array:
	var s := Balance.LUNAR_SICKLE_LEVELS
	return [
		"Ritual throws a returning crescent: %d per pass (boss %d)" % [s[1].damage, s[1].boss_damage],
		"Damage per pass %d → %d (boss %d → %d)" % [s[1].damage, s[2].damage, s[1].boss_damage, s[2].boss_damage],
		"Outbound reach %.0f → %.0f m" % [s[2].reach, s[3].reach],
		"Damage per pass %d → %d (boss %d → %d)" % [s[3].damage, s[4].damage, s[3].boss_damage, s[4].boss_damage],
		"Damage %d → %d (boss %d → %d), reach %.0f → %.0f m" % [s[4].damage, s[5].damage, s[4].boss_damage, s[5].boss_damage, s[4].reach, s[5].reach],
	]

static func _censer_notes() -> Array:
	var s := Balance.CENSER_LEVELS
	return [
		"Walk %.0f m to leave an ember for %.1f s: %d damage (boss %d)" % [Balance.CENSER_STEP_M, s[1].life, s[1].damage, s[1].boss_damage],
		"Ember damage %d → %d (boss %d → %d)" % [s[1].damage, s[2].damage, s[1].boss_damage, s[2].boss_damage],
		"Ember life %.1f → %.1f s" % [s[2].life, s[3].life],
		"Ember radius %.2f → %.2f m" % [s[3].radius, s[4].radius],
		"Ember damage %d → %d (boss %d → %d)" % [s[4].damage, s[5].damage, s[4].boss_damage, s[5].boss_damage],
	]

static func _bell_notes() -> Array:
	var s := Balance.VOW_BELL_LEVELS
	return [
		"Dagger after %.1f s without swinging: +%d to first hit; a miss spends it" % [s[1].quiet_s, s[1].bonus],
		"First-hit bonus +%d → +%d" % [s[1].bonus, s[2].bonus],
		"Quiet window %.1f → %.1f s" % [s[2].quiet_s, s[3].quiet_s],
		"First-hit bonus +%d → +%d" % [s[3].bonus, s[4].bonus],
		"Bonus +%d → +%d; quiet %.1f → %.1f s" % [s[4].bonus, s[5].bonus, s[4].quiet_s, s[5].quiet_s],
	]
