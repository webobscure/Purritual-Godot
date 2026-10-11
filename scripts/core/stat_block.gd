class_name StatBlock
extends RefCounted
## A character's numbers as a base plus modifiers.
##
## The rules are the 2D build's (src/core/StatBlock.ts), unchanged: a stat is
##
##     (base + every flat modifier) * product of (1 + every mult modifier)
##
## so two +20 % modifiers make 1.44x, not 1.4x. A modifier may be timed; update() ticks
## it and drops it when it runs out. Values are cached until something touching that stat
## changes, and every such change is announced through `changed`.
##
## Unlike the 2D block, the base values here are 3D units — metres, m/s, milliseconds —
## supplied by whoever creates the block (RunState), not a fixed table in this file.

signal changed(stat: StringName)

const FLAT := &"flat"
const MULT := &"mult"

var _base: Dictionary = {}
var _modifiers: Array[Dictionary] = []
var _cache: Dictionary = {}
var _next_id: int = 0

func _init(base: Dictionary = {}) -> void:
	for stat in base:
		_base[StringName(stat)] = float(base[stat])

func has_stat(stat: StringName) -> bool:
	return _base.has(stat)

func stat_ids() -> Array:
	return _base.keys()

func get_base(stat: StringName) -> float:
	if not _known(stat):
		return 0.0
	return _base[stat]

func set_base(stat: StringName, value: float) -> void:
	if not _known(stat):
		return
	_base[stat] = value
	_invalidate(stat)

func add_base(stat: StringName, delta: float) -> void:
	if _known(stat):
		set_base(stat, _base[stat] + delta)

## Adds a modifier and returns its id, so the caller can take it off early. `kind` is FLAT
## or MULT; a MULT of 0.2 means +20 %. A negative duration means it lasts until removed.
func add_modifier(stat: StringName, kind: StringName, value: float, source: StringName = &"",
		duration_ms: float = -1.0, id: StringName = &"") -> StringName:
	if not _known(stat):
		return &""
	if kind != FLAT and kind != MULT:
		push_error("StatBlock: modifier kind must be flat or mult, not '%s'" % kind)
		return &""
	var mod_id := id if id != &"" else StringName("mod_%d" % _next_id)
	_next_id += 1
	_modifiers.append({"id": mod_id, "stat": stat, "kind": kind, "value": value,
		"source": source, "remaining_ms": duration_ms})
	_invalidate(stat)
	return mod_id

## Sets an existing modifier's value in place (one change, one `changed`); false if there is
## no modifier with that id.
func set_modifier_value(id: StringName, new_value: float) -> bool:
	for mod in _modifiers:
		if mod["id"] == id:
			mod["value"] = new_value
			_invalidate(mod["stat"])
			return true
	return false

func remove_modifier(id: StringName) -> void:
	for i in _modifiers.size():
		if _modifiers[i]["id"] == id:
			var stat: StringName = _modifiers[i]["stat"]
			_modifiers.remove_at(i)
			_invalidate(stat)
			return

func remove_by_source(source: StringName) -> void:
	var touched := {}
	var remaining: Array[Dictionary] = []
	for mod in _modifiers:
		if mod["source"] == source:
			touched[mod["stat"]] = true
		else:
			remaining.append(mod)
	_modifiers = remaining
	for stat in touched:
		_invalidate(stat)

## Ticks timed modifiers; returns the ones that ran out this tick.
func update(delta_ms: float) -> Array[Dictionary]:
	var expired: Array[Dictionary] = []
	if _modifiers.is_empty():
		return expired
	var remaining: Array[Dictionary] = []
	for mod in _modifiers:
		if mod["remaining_ms"] < 0.0:
			remaining.append(mod)
			continue
		mod["remaining_ms"] -= delta_ms
		if mod["remaining_ms"] <= 0.0:
			expired.append(mod)
		else:
			remaining.append(mod)
	_modifiers = remaining
	for mod in expired:
		_invalidate(mod["stat"])
	return expired

## The stat's current value. (Named value(), since get() is Object's.)
func value(stat: StringName) -> float:
	if _cache.has(stat):
		return _cache[stat]
	if not _known(stat):
		return 0.0
	var flat := 0.0
	var mult := 1.0
	for mod in _modifiers:
		if mod["stat"] != stat:
			continue
		if mod["kind"] == FLAT:
			flat += mod["value"]
		else:
			mult *= 1.0 + mod["value"]
	var result: float = (_base[stat] + flat) * mult
	_cache[stat] = result
	return result

func modifiers() -> Array[Dictionary]:
	return _modifiers

func snapshot() -> Dictionary:
	var out := {}
	for stat in _base:
		out[stat] = value(stat)
	return out

func _invalidate(stat: StringName) -> void:
	_cache.erase(stat)
	changed.emit(stat)

func _known(stat: StringName) -> bool:
	if _base.has(stat):
		return true
	push_error("StatBlock: no stat '%s'" % stat)
	return false
