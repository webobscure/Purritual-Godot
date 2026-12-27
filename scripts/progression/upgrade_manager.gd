class_name UpgradeManager
extends RefCounted
## What the player has taken this run, and the offers. RunState makes a new one in every
## begin_run(), so nothing carries over; the UpgradeDefinitions are never written.
##
## Offers: up to three different upgrades from the eligible ones (not at max level, every
## prerequisite met if any are listed, no exclusion owned), drawn without replacement by
## rarity weight (COMMON 60, UNCOMMON 28, RARE 10, EPIC 2) times each upgrade's own weight,
## from the run's "upgrade_offers" stream in id order — one seed and one sequence of
## choices give the same cards. Luck does not touch the offers in C1 (UPGRADE_LUCK_INFLUENCE
## is 0): the cats' luck effects stay the cats' until that is decided.
##
## Taking an upgrade sets its modifiers to this level's value: one modifier per effect, with
## a fixed id ("upgrade:<id>:<n>"), added on the first level and changed in place after —
## one change per level, so a stat never dips and comes back (max HP would clip the player's
## health, then heal it) and a level is never applied twice. A new run (a new StatBlock)
## clears them all.

signal taken(id: StringName, level: int)

const RARITY_WEIGHT := {
	UpgradeDefinition.Rarity.COMMON: 60.0,
	UpgradeDefinition.Rarity.UNCOMMON: 28.0,
	UpgradeDefinition.Rarity.RARE: 10.0,
	UpgradeDefinition.Rarity.EPIC: 2.0,
}
const UPGRADE_LUCK_INFLUENCE := 0.0

var _levels: Dictionary = {}
## One refusal earned through a real manual delivery. This manager belongs to
## one run; restarting replaces it along with levels and the seeded streams.
var reroll_used := false
## The pool offers draw from; tests swap in their own.
var pool: Callable = UpgradeRegistry.all

func level_of(id: StringName) -> int:
	return _levels.get(id, 0)

func owned() -> Dictionary:
	return _levels.duplicate()

func is_eligible(d: UpgradeDefinition) -> bool:
	if d.run_only and RunState.is_slice():
		return false
	if level_of(d.id) >= d.max_level:
		return false
	if not d.prerequisites.is_empty() and not d.prerequisites.any(func(p: StringName) -> bool: return level_of(p) > 0):
		return false
	if d.exclusions.any(func(x: StringName) -> bool: return level_of(x) > 0):
		return false
	return true

func eligible() -> Array:
	return pool.call().filter(is_eligible)

func offers(count: int = 3) -> Array:
	var rng := RunState.rng(RunState.STREAM_UPGRADES)
	return _draw(count, eligible(), rng)

## Same weighted, without-replacement draw as ordinary offers. Calling this
## is the only part of the reroll transaction that advances the stream.
func _draw(count: int, left: Array, rng: RandomNumberGenerator) -> Array:
	var out := []
	while out.size() < count and not left.is_empty():
		var total := 0.0
		for d: UpgradeDefinition in left:
			total += _weight(d)
		var roll := rng.randf() * total
		var pick: UpgradeDefinition = left[-1]
		for d: UpgradeDefinition in left:
			roll -= _weight(d)
			if roll <= 0.0:
				pick = d
				break
		out.append(pick)
		left.erase(pick)
	return out

## A pure check: no RNG access, no spending or snapshot changes. Only the
## live ordinary F5 clearing may grant a refusal; a practice, comparison or
## terminal scene cannot use it, even if a stale button is still referenced.
func reroll_status(current: Array) -> StringName:
	if RunState.upgrades != self or not RunState.is_ordinary_clearing():
		return &"hidden"
	var scene := RunState.get_tree().current_scene
	var flow := scene.get_node_or_null("LevelFlow")
	if flow == null or flow.state_name() not in ["HUNT", "BOSS_FIGHT"]:
		return &"hidden"
	if reroll_used:
		return &"used"
	if RunState.ledger.deliveries < 1:
		return &"locked"
	var old := _ids(current)
	var available := _unique_eligible()
	var live := _ids(available)
	if current.is_empty() or current.size() > 3 or old.size() != current.size() \
			or not old.all(func(id: StringName) -> bool: return live.has(id)):
		return &"unavailable"
	if not available.any(func(d: UpgradeDefinition) -> bool: return not old.has(d.id)):
		return &"unavailable"
	return &"ready"

func _ids(cards: Array) -> Array[StringName]:
	var ids: Array[StringName] = []
	for d in cards:
		if d is UpgradeDefinition and not ids.has(d.id):
			ids.append(d.id)
	return ids

func _unique_eligible() -> Array:
	var out := []
	var seen: Array[StringName] = []
	for d: UpgradeDefinition in eligible():
		if not seen.has(d.id):
			seen.append(d.id)
			out.append(d)
	return out

## The confirmation boundary. Draw exactly one new normal offer from the
## existing run stream. Only if the entire unordered set repeats, replace
## its last card with one weighted newcomer. At most one extra draw; never
## loop until lucky, consume on a cancellation, or charge a deck with no new
## eligible option. No effect is applied here: a card choice is still owed.
func reroll(current: Array) -> Array:
	if reroll_status(current) != &"ready":
		return []
	var old := _ids(current)
	var available := _unique_eligible()
	var outsiders := available.filter(func(d: UpgradeDefinition) -> bool: return not old.has(d.id))
	if outsiders.is_empty(): return []
	reroll_used = true
	var rng := RunState.rng(RunState.STREAM_UPGRADES)
	var replacement := _draw(3, available, rng)
	if replacement.size() == old.size() and _ids(replacement).all(func(id: StringName) -> bool: return old.has(id)):
		replacement[-1] = _draw(1, outsiders, rng)[0]
	return replacement

func _weight(d: UpgradeDefinition) -> float:
	var w: float = RARITY_WEIGHT[d.rarity] * d.weight
	if d.rarity != UpgradeDefinition.Rarity.COMMON:
		w *= 1.0 + UPGRADE_LUCK_INFLUENCE * RunState.value(RunState.LUCK)
	return w

## Takes one level of `d`; false if it is not eligible (nothing changes then).
func take(d: UpgradeDefinition) -> bool:
	if not is_eligible(d):
		return false
	var level := level_of(d.id) + 1
	_levels[d.id] = level
	var source := StringName("upgrade:%s" % d.id)
	var s: StatBlock = RunState.stats
	for i in d.effects.size():
		var e: Dictionary = d.effects[i]
		var mod_id := StringName("upgrade:%s:%d" % [d.id, i])
		var value := UpgradeDefinition.value_at(e, level)
		if not s.set_modifier_value(mod_id, value):
			s.add_modifier(e["stat"], e["kind"], value, source, -1.0, mod_id)
	taken.emit(d.id, level)
	Events.upgrade_taken.emit(d.id, level)
	return true
