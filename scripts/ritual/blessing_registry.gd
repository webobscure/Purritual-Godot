class_name BlessingRegistry
extends RefCounted
## The eight Ritual Blessings of Stage D1, three Leash cards (D3) and later hunting vows. None moves Ritual
## Energy (DR-7) or a combat stat, and none touches the XP cards' hunting stats (catch
## range, catch time, carry slow-down — DR-2): they change rules, not numbers.

const SCENT_OF_THE_OFFERED := &"scent_of_the_offered"
const PURRING_SNARE := &"purring_snare"
const GHOST_WHISPERER := &"ghost_whisperer"
const HEAVY_DEVOTION := &"heavy_devotion"
const THE_PIT_REMEMBERS := &"the_pit_remembers"
const CONSECRATED_GROUND := &"consecrated_ground"
const SALT_CIRCLE := &"salt_circle"
const WARDING_BELL := &"warding_bell"
const SPECTRAL_REACH := &"spectral_reach"
const SOUL_RESERVOIR := &"soul_reservoir"
const PHANTOM_CURRENT := &"phantom_current"
const PATIENT_PILGRIM := &"patient_pilgrim"

## Explicit historical cohort, independent of all later non-Leash cards.
const ORIGINAL_IDS := [SCENT_OF_THE_OFFERED, PURRING_SNARE, GHOST_WHISPERER, HEAVY_DEVOTION,
	THE_PIT_REMEMBERS, CONSECRATED_GROUND, SALT_CIRCLE, WARDING_BELL]

const T := BlessingDefinition.Tag

static var _all: Dictionary = {}

## Every blessing, in id order (the order offers draw in).
static func all() -> Array:
	if _all.is_empty():
		_build()
	var out := _all.values()
	out.sort_custom(func(a: BlessingDefinition, b: BlessingDefinition) -> bool: return String(a.id) < String(b.id))
	return out

static func get_blessing(id: StringName) -> BlessingDefinition:
	if _all.is_empty():
		_build()
	return _all.get(id)

## The original eight remain identifiable independently of the expanded registry.
static func original() -> Array:
	return all().filter(func(d: BlessingDefinition) -> bool: return d.id in ORIGINAL_IDS)

static func _add(id: StringName, title: String, flavor: String, tags: Array, max_level: int, texts: Array, requires_leash: bool = false, requires_prior_blessing: bool = false) -> void:
	var d := BlessingDefinition.new()
	d.id = id
	d.title = title
	d.flavor = flavor
	var typed_tags: Array[BlessingDefinition.Tag] = []
	for t in tags:
		typed_tags.append(t)
	d.tags = typed_tags
	d.max_level = max_level
	d.requires_leash = requires_leash
	d.requires_prior_blessing = requires_prior_blessing
	var typed: Array[String] = [""]
	for x in texts:
		typed.append(x)
	d.level_text = typed
	d.effect_id = id
	_all[id] = d

static func _build() -> void:
	_add(SCENT_OF_THE_OFFERED, "SCENT OF THE OFFERED", "The pit tells you where the next ones hide.", [T.HUNT], 2, [
		"After each offering, the 2 nearest loose cats within 30 m glow through everything for 6 s",
		"3 cats, for 9 s",
	])
	_add(PURRING_SNARE, "PURRING SNARE", "Exhausted cats surrender. Mostly with dignity.", [T.HUNT], 2, [
		"A tired cat is caught at once, no wind-up",
		"Cats stay tired longer: 1.9 s -> 2.8 s",
	])
	_add(GHOST_WHISPERER, "GHOST WHISPERER", "Ghosts hesitate when you reach for them.", [T.HUNT], 1, [
		"A Ghost Cat you start to grab while solid stays solid until the grab ends; you see when it will next phase",
	])
	_add(HEAVY_DEVOTION, "HEAVY DEVOTION", "The Fat Cat is a holy anchor. Possibly load-bearing.", [T.CARRY], 2, [
		"A Fat Cat in your arms cannot be knocked loose; offering one throws back and stuns enemies within 6 m of the pit for 0.6 s",
		"8 m, stunned for 1.0 s",
	])
	_add(THE_PIT_REMEMBERS, "THE PIT REMEMBERS", "Every fifth offering, it burps up the one before.", [T.RITUAL], 1, [
		"Every 5th offering repeats the previous offering's effect (never energy, never healing)",
	])
	_add(CONSECRATED_GROUND, "CONSECRATED GROUND", "Your offerings frighten the faithless.", [T.RITUAL], 2, [
		"After each offering, enemies within 6 m of the pit are pushed out and slowed by 40% for 4 s",
		"Slowed for 6 s",
	])
	_add(SALT_CIRCLE, "SALT CIRCLE", "Cats near you are under your protection. They are not grateful.", [T.PROTECT], 2, [
		"Loose cats within 8 m of you cannot be stolen by Tiny Demons",
		"Within 10 m",
	])
	_add(WARDING_BELL, "WARDING BELL", "Thieves jingle.", [T.PROTECT], 2, [
		"A stolen cat and its thief glow through everything; a thief carrying a cat is 30% slower",
		"A thief drops the cat after 6 s instead of 12 s",
	])
	_add(SPECTRAL_REACH, "SPECTRAL REACH", "The thread reaches. The cat still objects.", [T.LEASH], 2, [
		"Binding range\nNormal / Black: 6 -> 9 m\nFat: 3 -> 4.5 m\nGhost: 4 -> 6 m",
		"Binding range\nNormal / Black: 9 -> 12 m\nFat: 4.5 -> 6 m\nGhost: 6 -> 8 m",
	], true)
	_add(SOUL_RESERVOIR, "SOUL RESERVOIR", "Room for more unfinished business.", [T.LEASH], 2, [
		"Maximum charges: 2 -> 3\nDoes not refill charges",
		"Maximum charges: 3 -> 4\nDoes not refill charges",
	], true)
	_add(PHANTOM_CURRENT, "PHANTOM CURRENT", "The pit draws breath. The thread follows.", [T.LEASH], 2, [
		"Flight speed: +35% from base\nNormal / Black / Ghost: 12 -> 16.2 m/s\nFat: 8 -> 10.8 m/s",
		"Flight speed: +70% from base\nNormal / Black / Ghost: 16.2 -> 20.4 m/s\nFat: 10.8 -> 13.6 m/s",
	], true)
	_add(PATIENT_PILGRIM, "PATIENT PILGRIM", "A quiet breath before the chase.", [T.HUNT], 1, [
		"After taking: each cat's first alarm on noticing you lasts 0.6 s instead of 0.18 s. A catch may still fail.",
	], false, true)
