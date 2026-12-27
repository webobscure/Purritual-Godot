class_name BlessingManager
extends RefCounted
## The Ritual Blessings taken this run, and the offers (Stage D1). RunState makes a new one
## in every begin_run(), so nothing carries over; BlessingDefinitions are never written.
##
## Offers: up to three different blessings not yet at their max level, drawn without
## replacement by weight from the run's own "blessing_offers" stream, in id order — one seed
## and one sequence of choices give the same tablets, and the XP cards' stream is untouched.
## Taking one raises its level by one; the effects read the level where they act, so a
## level is "applied" exactly once by being taken once.

signal taken(id: StringName, level: int)

var _levels: Dictionary = {}
## In the order taken, for the HUD's runes.
var order: Array[StringName] = []
## The pool offers draw from; tests swap in their own.
var pool: Callable = BlessingRegistry.all

func level_of(id: StringName) -> int:
	return _levels.get(id, 0)

func owned() -> Dictionary:
	return _levels.duplicate()

func is_eligible(d: BlessingDefinition) -> bool:
	if d == null or level_of(d.id) >= d.max_level:
		return false
	if d.requires_prior_blessing and (RunState.mode != RunState.Mode.RUN or order.is_empty()):
		return false
	if d.requires_leash:
		return not RunState.is_slice() and not order.is_empty() and RunState.leash != null and RunState.leash.unlocked
	return true

func eligible() -> Array:
	return pool.call().filter(is_eligible)

func offers(count: int = 3) -> Array:
	var rng := RunState.rng(RunState.STREAM_BLESSINGS)
	var left := eligible()
	var out := []
	while out.size() < count and not left.is_empty():
		var total := 0.0
		for d: BlessingDefinition in left:
			total += d.weight
		var roll := rng.randf() * total
		var pick: BlessingDefinition = left[-1]
		for d: BlessingDefinition in left:
			roll -= d.weight
			if roll <= 0.0:
				pick = d
				break
		out.append(pick)
		left.erase(pick)
	return out

## Takes one level of `d`; false if it is already at its max (nothing changes then).
func take(d: BlessingDefinition) -> bool:
	if d == null or not is_eligible(d):
		return false
	var level := level_of(d.id) + 1
	_levels[d.id] = level
	if not order.has(d.id):
		order.append(d.id)
	taken.emit(d.id, level)
	Events.blessing_taken.emit(d.id, level)
	return true
