class_name CatRegistry
extends RefCounted
## Every cat species, in one place: the 2D build's twelve (src/cats/CatRegistry.ts), with
## their 2D numbers, plus the 3D look and abilities of the ones built so far. Adding a
## species is adding an entry here (and, if it needs one, an ability module).
##
## A species marked `implemented` spawns; the rest wait with their 2D data until they are
## built. Locked species (not unlocked by default) never spawn in a run without meta
## progression, which 3D does not have yet.
##
## SLICE mode does not use this table: its one cat is slice_common(), the Common Cat
## exactly as the vertical slice has always had it.

const NORMAL := &"normal_cat"
const ORANGE := &"orange_cat"
const FAT := &"fat_cat"
const BLACK := &"black_cat"
const VOID := &"void_kitten"
const SKELETON := &"skeleton_cat"
const MUSHROOM := &"mushroom_cat"
const GHOST := &"ghost_cat"
const GREGORY := &"gregory"
const GOLDEN := &"golden_cat"
const SHADOW := &"shadow_cat"
const STAR := &"star_cat"

const R := CatDefinition.Rarity

static var _all: Array[CatDefinition] = []
static var _by_id: Dictionary = {}
static var _slice_common: CatDefinition

static func all() -> Array[CatDefinition]:
	if _all.is_empty():
		_build()
	return _all

static func get_species(species_id: StringName) -> CatDefinition:
	if _all.is_empty():
		_build()
	return _by_id.get(species_id)

static func spawnable() -> Array[CatDefinition]:
	return all().filter(func(d: CatDefinition) -> bool: return d.implemented and d.unlocked_by_default)

## The vertical slice's Common Cat: its own numbers (78 px/s amble, 330 px/s flight, worth
## 10), its own flat behaviour, no catch-difficulty scaling.
static func slice_common() -> CatDefinition:
	if _slice_common == null:
		var d := get_species(NORMAL).duplicate() as CatDefinition
		d.movement_speed_px = Balance.CAT_WANDER_SPEED_PX
		d.flee_speed_px = Balance.CAT_FLEE_SPEED_PX
		d.ritual_energy = Balance.ENERGY_PER_COMMON_CAT
		d.forced_personality = CatPersonality.SLICE_DEFAULT
		d.allowed_personalities = []
		_slice_common = d
	return _slice_common

## The species an un-told cat becomes in the current mode (the victory's kitten, tests).
static func default_for_mode() -> CatDefinition:
	return slice_common() if RunState.is_slice() else get_species(NORMAL)

static func _def(data: Dictionary) -> CatDefinition:
	var d := CatDefinition.new()
	for key in data:
		if key == "allowed_personalities":
			d.allowed_personalities.assign(data[key])
		elif key == "abilities":
			d.abilities.assign(data[key])
		else:
			d.set(key, data[key])
	return d

static func _build() -> void:
	_all = [
		_def({
			"id": NORMAL, "display_name": "Normal Cat", "rarity": R.COMMON,
			"movement_speed_px": 90.0, "flee_speed_px": 210.0, "ritual_energy": 3, "spawn_weight": 100.0,
			"catch_difficulty": 0.15, "implemented": true,
			"description": "A cat. Alarmingly normal. Suspiciously normal. Look at it. Just look.",
		}),
		_def({
			"id": ORANGE, "display_name": "Orange Cat", "rarity": R.UNCOMMON,
			"movement_speed_px": 130.0, "flee_speed_px": 305.0, "ritual_energy": 5, "spawn_weight": 60.0,
			"catch_difficulty": 0.35, "sacrifice_effect": &"speed_surge",
			"allowed_personalities": [CatPersonality.CHAOTIC, CatPersonality.CURIOUS, CatPersonality.AGGRESSIVE],
			"abilities": [{"id": &"orange_burst"}], "implemented": true,
			"look": {"fur": Color("f08a3c"), "marking": Color("c25c1b"), "eye": Color("2ecf8f")},
			"description": "Contains exactly one thought at a time, and it is moving very fast.",
		}),
		_def({
			"id": FAT, "display_name": "Fat Cat", "rarity": R.UNCOMMON,
			"movement_speed_px": 46.0, "flee_speed_px": 108.0, "ritual_energy": 6, "spawn_weight": 46.0,
			"catch_difficulty": 0.08, "carry_speed_multiplier": 0.62, "throw_multiplier": 0.72,
			"sacrifice_effect": &"hearty_offering", "allowed_personalities": [CatPersonality.LAZY, CatPersonality.CURIOUS],
			"implemented": true,
			"look": {"fur": Color("9d8fd6"), "marking": Color("6b5ba8"), "pink": Color("dcd3ff"),
				"eye": Color("ffd166"), "scale": Vector3(1.32, 0.94, 1.2), "anim_speed": 0.78},
			"description": "Structurally a beanbag. Emotionally a landlord. Weighs like an apology.",
		}),
		_def({
			"id": BLACK, "display_name": "Black Cat", "rarity": R.RARE,
			"movement_speed_px": 155.0, "flee_speed_px": 360.0, "ritual_energy": 9, "spawn_weight": 100.0,
			"catch_difficulty": 0.55, "sacrifice_effect": &"fortune_favours",
			"allowed_personalities": [CatPersonality.SNEAKY, CatPersonality.COWARD, CatPersonality.CHAOTIC],
			# 2D Cat.ts: blink 190 px, every 2.6 s at most, 55 % when it gets the chance.
			"abilities": [{"id": &"blink", "cooldown": 2.6, "distance": 3.8, "chance": 0.55}],
			"implemented": true,
			"look": {"fur": Color("241f33"), "marking": Color("3a3050"), "pink": Color("7b5cff"),
				"eye": Color("ffe066"), "eye_glow": 3.0, "trail": Color("7b5cff"), "scale": Vector3(0.96, 0.96, 1.04),
				# Just enough sheen that its outline holds in a moon shadow; it stays black.
				"glow": Color("4a3d80"), "glow_energy": 0.25},
			"description": "Blinks out of reality briefly when annoyed, which is most of the time.",
		}),
		_def({
			"id": VOID, "display_name": "Void Kitten", "rarity": R.RARE,
			"movement_speed_px": 140.0, "flee_speed_px": 330.0, "ritual_energy": 10, "spawn_weight": 70.0,
			"catch_difficulty": 0.5, "sacrifice_effect": &"void_step",
			"allowed_personalities": [CatPersonality.SNEAKY, CatPersonality.CHAOTIC],
			"abilities": [{"id": &"blink", "cooldown": 2.6, "distance": 3.8, "chance": 0.55}],
			"look": {"fur": Color("160f2b"), "marking": Color("2a1d52"), "eye": Color("c7f5ff"), "eye_glow": 2.0,
				"glow": Color("9d5cff"), "glow_energy": 0.3, "trail": Color("9d5cff"), "scale": Vector3(0.75, 0.75, 0.75)},
			"description": "Small hole in the world, shaped like a kitten. Purrs in reverse.",
		}),
		_def({
			"id": SKELETON, "display_name": "Skeleton Cat", "rarity": R.RARE,
			"movement_speed_px": 120.0, "flee_speed_px": 290.0, "ritual_energy": 9, "spawn_weight": 80.0,
			"catch_difficulty": 0.45, "sacrifice_effect": &"sharpened_bones", "forced_personality": CatPersonality.AGGRESSIVE,
			"look": {"fur": Color("e8e4d8"), "marking": Color("9aa08c"), "eye": Color("64ffcf"), "eye_glow": 2.0},
			"description": "Died. Got bored of it. Came back with fewer opinions and no skin.",
		}),
		_def({
			"id": MUSHROOM, "display_name": "Mushroom Cat", "rarity": R.UNCOMMON,
			"movement_speed_px": 70.0, "flee_speed_px": 165.0, "ritual_energy": 5, "spawn_weight": 50.0,
			"catch_difficulty": 0.25, "sacrifice_effect": &"spore_mend",
			"allowed_personalities": [CatPersonality.CURIOUS, CatPersonality.LAZY, CatPersonality.SNEAKY],
			"implemented": true, "native_spawn_zone": &"swamp",
			"look": {"fur": Color("718272"), "marking": Color("4d5550"), "eye": Color("cedd86"), "mushroom_mantle": true},
			"description": "Botanically a cat. Zoologically a problem. Smells like wet library.",
		}),
		_def({
			"id": GHOST, "display_name": "Ghost Cat", "rarity": R.EPIC,
			"movement_speed_px": 105.0, "flee_speed_px": 250.0, "ritual_energy": 14, "spawn_weight": 100.0,
			"catch_difficulty": 0.65, "sacrifice_effect": &"wild_magic",
			"allowed_personalities": [CatPersonality.COWARD, CatPersonality.SNEAKY, CatPersonality.CURIOUS],
			# Passes through the world while ethereal and cannot be held then; solid between.
			"abilities": [{"id": &"phase", "solid_time": Vector2(1.7, 2.5), "ethereal_time": Vector2(2.0, 3.0)}],
			"implemented": true,
			"look": {"fur": Color("8fd8ff"), "marking": Color("4aa8d8"), "pink": Color("dff4ff"), "eye": Color("ffffff"),
				"eye_glow": 2.5, "glow": Color("8fd8ff"), "glow_energy": 0.55, "alpha": 0.62, "shadow": false},
			"description": "Already dead, so the pit finds it a bit of a formality. Still counts.",
		}),
		_def({
			"id": GREGORY, "display_name": "Gregory", "rarity": R.EPIC,
			"movement_speed_px": 96.0, "flee_speed_px": 232.0, "ritual_energy": 16, "spawn_weight": 26.0,
			"catch_difficulty": 0.4, "sacrifice_effect": &"gregory_knows", "forced_personality": CatPersonality.CURIOUS,
			"unique": true, "announce_on_spawn": true, "announce_text": "GREGORY HAS ARRIVED.",
			"look": {"fur": Color("6f6152"), "marking": Color("3d3327"), "eye": Color("ff5c7a"), "eye_glow": 1.5},
			"description": "Gregory knows what you did. Gregory has always known. Gregory waits.",
		}),
		_def({
			"id": GOLDEN, "display_name": "Golden Cat", "rarity": R.LEGENDARY,
			"movement_speed_px": 190.0, "flee_speed_px": 420.0, "ritual_energy": 24, "spawn_weight": 100.0,
			"catch_difficulty": 0.8, "sacrifice_effect": &"golden_blessing",
			"allowed_personalities": [CatPersonality.COWARD, CatPersonality.CHAOTIC],
			"announce_on_spawn": true, "announce_text": "A GOLDEN CAT HAS APPEARED.",
			"implemented": true,
			"look": {"fur": Color("ffc93c"), "marking": Color("c48a06"), "pink": Color("fff2b8"), "eye": Color("2b1a00"),
				"glow": Color("ffc93c"), "glow_energy": 0.35, "trail": Color("ffd75e"), "sparkle": Color("fff2b8")},
			"description": "Worth an unspeakable amount. The pit does not care. The pit is not an economy.",
		}),
		_def({
			"id": SHADOW, "display_name": "Shadow Cat", "rarity": R.EPIC,
			"movement_speed_px": 165.0, "flee_speed_px": 380.0, "ritual_energy": 15, "spawn_weight": 55.0,
			"catch_difficulty": 0.7, "sacrifice_effect": &"umbral_pact",
			"allowed_personalities": [CatPersonality.SNEAKY, CatPersonality.AGGRESSIVE], "unlocked_by_default": false,
			"abilities": [{"id": &"phase", "solid_time": Vector2(1.7, 2.5), "ethereal_time": Vector2(2.0, 3.0)}],
			"look": {"fur": Color("0d0a18"), "marking": Color("1d1631"), "eye": Color("ff3d6e"), "eye_glow": 2.5,
				"alpha": 0.7, "trail": Color("5a3fd6"), "shadow": false},
			"description": "It is not the cat that is dark. It is the space where the cat should be.",
		}),
		_def({
			"id": STAR, "display_name": "Star Cat", "rarity": R.LEGENDARY,
			"movement_speed_px": 175.0, "flee_speed_px": 400.0, "ritual_energy": 28, "spawn_weight": 40.0,
			"catch_difficulty": 0.75, "sacrifice_effect": &"constellation",
			"allowed_personalities": [CatPersonality.CURIOUS, CatPersonality.LAZY], "unlocked_by_default": false,
			"announce_on_spawn": true, "announce_text": "A STAR CAT HAS FALLEN.",
			"look": {"fur": Color("2b2f6e"), "marking": Color("9fb6ff"), "eye": Color("ffffff"), "eye_glow": 2.5,
				"sparkle": Color("fff3a8")},
			"description": "Fell out of the sky on purpose. Has been sulking about it ever since.",
		}),
	]
	_by_id.clear()
	for d in _all:
		_by_id[d.id] = d

# --- choosing ---------------------------------------------------------------------------------

## Rarity weights for one roll, the 2D rule (RaritySelector.resolveRarityWeights) plus the
## 3D run's progress boost: every rarity can come from the first minute, the rare ones
## more often as the ritual fills.
static func rarity_weights(zone: Dictionary, luck: float, progress: float) -> Array[float]:
	var out: Array[float] = []
	var mods: Dictionary = zone.get("rarity_mods", {})
	for r in 5:
		var base: float = Balance.RARITY_WEIGHTS[r]
		var luck_factor := clampf(1.0 + luck * Balance.RARITY_LUCK_INFLUENCE[r], 0.15, 6.0)
		var boost := 1.0 + clampf(progress, 0.0, 1.0) * Balance.RARITY_PROGRESS_BOOST[r]
		out.append(base * luck_factor * boost * float(mods.get(r, 1.0)))
	return out

## Picks a species for a spawn in `zone`: a rarity by weight, then a species of that
## rarity by its spawn weight times the zone's liking for it — the 2D two-step roll.
## Never a species that is not implemented, is locked, is blocked by the zone, or is
## unique and already out this run.
##
## Species not built yet still count in their rarity's share, and their part of it is
## simply not rolled: each built species keeps the chance it has in 2D. Without that, the
## one built Epic (the Ghost Cat) would take the whole Epic share in every zone, and the
## ruins — the zone that most favours Epics, for Gregory — would have the most ghosts.
static func pick(zone: Dictionary, luck: float, progress: float, rng: RandomNumberGenerator,
		excluded: Dictionary = {}) -> CatDefinition:
	var built := {}       # rarity -> [[definition, weight], ...]
	var built_sum := {}   # rarity -> float
	var all_sum := {}     # rarity -> float, built or not
	for d in all():
		if not d.unlocked_by_default or d.id in zone.get("cat_blocklist", []) or excluded.has(d.id):
			continue
		var w: float = d.spawn_weight * float(zone.get("cat_weights", {}).get(d.id, 1.0))
		if w <= 0.0:
			continue
		all_sum[d.rarity] = all_sum.get(d.rarity, 0.0) + w
		# A native-only release stays in its original dormant denominator
		# outside its birth district. Other zone weights and RNG decisions
		# remain exactly as before this implementation.
		if d.implemented and d.can_spawn_in(StringName(zone.get("id", &""))):
			if not built.has(d.rarity):
				built[d.rarity] = []
			built[d.rarity].append([d, w])
			built_sum[d.rarity] = built_sum.get(d.rarity, 0.0) + w
	var weights := rarity_weights(zone, luck, progress)
	var effective: Array[float] = []
	var total := 0.0
	for r in 5:
		var e := 0.0
		if built.has(r):
			e = weights[r] * float(built_sum[r]) / float(all_sum[r])
		effective.append(e)
		total += e
	if total <= 0.0:
		return get_species(NORMAL)
	var roll := rng.randf() * total
	var rarity := 0
	for r in 5:
		if effective[r] <= 0.0:
			continue
		rarity = r
		roll -= effective[r]
		if roll <= 0.0:
			break
	var pool: Array = built[rarity]
	var t := rng.randf() * float(built_sum[rarity])
	for entry in pool:
		t -= entry[1]
		if t <= 0.0:
			return entry[0]
	return pool[-1][0]

## The personality a newborn cat of this species takes.
static func roll_personality(d: CatDefinition, rng: RandomNumberGenerator) -> StringName:
	if d.forced_personality != &"":
		return d.forced_personality
	var pool: Array[StringName] = d.allowed_personalities if not d.allowed_personalities.is_empty() else CatPersonality.ALL_2D
	return pool[rng.randi_range(0, pool.size() - 1)]
