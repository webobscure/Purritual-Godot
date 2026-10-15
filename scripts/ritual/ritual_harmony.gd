class_name RitualHarmony
extends RefCounted
## Bounded, derived state. Only RitualLedger feeds accepted offerings; no serial journal.
var enabled := true
var in_hunt := false
var unlocked := false
var ready := false
var closed := false
var earned := 0
var spent := 0
var hold_seconds := 0.0
var spent_hold_seconds := 0.0
var _window: Array[Dictionary] = []

func _init(run_enabled: bool = true) -> void:
	enabled = run_enabled

func unlock() -> bool:
	if not enabled or not in_hunt or closed or unlocked:
		return false
	unlocked = true
	return true

## Called within the Ledger transaction, after its uniqueness gate and completion guard.
func accept(species: StringName, manual: bool) -> void:
	if not unlocked or not in_hunt or closed or ready or species == &"":
		return
	_window.append({"species": species, "manual": manual})
	if _window.size() > Balance.HARMONY_WINDOW:
		_window.pop_front()
	if unique_species() >= Balance.HARMONY_SPECIES and manual_count() >= Balance.HARMONY_MANUAL:
		ready = true
		earned += 1
		hold_seconds = 0.0

func unique_species() -> int:
	var kinds := {}
	for o in _window: kinds[o["species"]] = true
	return kinds.size()

func manual_count() -> int:
	var n := 0
	for o in _window:
		if o["manual"]: n += 1
	return n

func snapshot() -> Dictionary:
	return {"unlocked": unlocked, "ready": ready, "closed": closed,
		"window": _window.duplicate(true), "species": unique_species(), "manual": manual_count()}

func tick(delta: float) -> void:
	if ready and in_hunt and not closed: hold_seconds += delta

## World placement must succeed before this is called. Failure never changes inventory.
func spend() -> bool:
	if not enabled or not unlocked or not in_hunt or not ready or closed: return false
	ready = false
	spent += 1
	spent_hold_seconds += hold_seconds
	hold_seconds = 0.0
	_window.clear()
	return true

func close() -> void:
	closed = true
	in_hunt = false
	ready = false
	_window.clear()
	hold_seconds = 0.0
