class_name RitualLedger
extends RefCounted
## The ritual's own progression (Stage D1): offerings counted, blessing thresholds crossed,
## blessings owed. RunState makes a new one in every begin_run().
##
## Fed by one call per offering — record(), from RitualPit, with the offering's whole
## context, after its energy is in — and by nothing else, so an offering is counted once
## however many signals it raises. A second record() with the same offering id is refused.
##
## Thresholds (RUN; DR-1): 19 / 52 / 86 / 121 energy of 155 (12 / 33 / 55 / 78 %). SLICE has
## none (DR-3). A threshold is crossed once, when an offering's energy-after reaches it.
## Crossing one owes a blessing; at most one owed blessing is granted per offering, and not
## before the third manual delivery — the rest wait for the next offerings. An offering
## that completes the ritual grants nothing, and the ritual's completion, DEFEAT and VICTORY
## cancel whatever is owed. A granted blessing waits in `ready` for the screen.

const RUN_THRESHOLDS: Array[int] = [19, 52, 86, 121]
const FIRST_AFTER_DELIVERIES := 3
const ECHO_EVERY := 5
const RECEIPT_LIMIT := 3

var thresholds: Array[int] = []
var target: int = 0
var deliveries: int = 0
var offerings: int = 0
var crossed: Array[int] = []
var owed: int = 0
var ready: int = 0
var granted: int = 0
var echoes: int = 0
var closed: bool = false
var harmony: RitualHarmony
## What happened, in order: [kind, detail] — for tests and the debug view.
var journal: Array = []
var _seen: Dictionary = {}
var _last_effect: StringName = &""
# Bounded scalar snapshots of actual accepted offers (newest first). These
# are not the public mutable offering event, nor another progression counter.
var _recent_receipts: Array[Dictionary] = []
var _history_enabled := false

func _init(slice: bool = false, ritual_target: int = 155) -> void:
	target = ritual_target
	_history_enabled = not slice
	harmony = RitualHarmony.new(not slice)
	if not slice:
		thresholds = RUN_THRESHOLDS.duplicate()

func next_threshold() -> int:
	for t in thresholds:
		if not crossed.has(t):
			return t
	return -1

func has_offering(id: int) -> bool:
	return _seen.has(id)

func refresh_harmony_unlock() -> bool:
	if closed or deliveries < FIRST_AFTER_DELIVERIES or RunState.blessings == null or RunState.blessings.order.is_empty():
		return false
	return harmony.unlock()

## One offering, completed: {id, species, effect, energy, before, after, manual}.
## Returns {duplicate, award, echo} — echo is the effect THE PIT REMEMBERS repeats, or &"".
func record(o: Dictionary) -> Dictionary:
	var out := {"duplicate": false, "award": false, "echo": &""}
	var id = o.get("id")
	if _seen.has(id):
		out["duplicate"] = true
		journal.append(["duplicate", id])
		return out
	_seen[id] = true
	offerings += 1
	_remember_receipt(o)
	if o.get("manual", true):
		deliveries += 1
	# THE PIT REMEMBERS: every ECHO_EVERY-th offering repeats the one before it.
	var effect: StringName = o.get("effect", &"")
	if RunState.blessings != null and RunState.blessings.level_of(BlessingRegistry.THE_PIT_REMEMBERS) > 0 \
			and offerings % ECHO_EVERY == 0 and SacrificeEffects.ECHO_SAFE.has(_last_effect):
		out["echo"] = _last_effect
		echoes += 1
	_last_effect = effect
	# Crossings are recorded whatever happens (the HUD lights them); they owe a blessing only
	# while the ritual is still open. The completing offering cancels the queue here before
	# the pit announces completion (after its record and public offering events).
	var after: int = o.get("after", 0)
	for t in thresholds:
		if after >= t and not crossed.has(t):
			crossed.append(t)
			journal.append(["crossed", t])
			if not closed and after < target:
				owed += 1
	if closed:
		return out
	if after >= target:
		cancel("complete")
		return out
	# No event listener counts offerings. The first unlock never backfills its receipt.
	if not refresh_harmony_unlock():
		harmony.accept(o.get("species", &""), o.get("manual", false))
	if owed > 0 and deliveries >= FIRST_AFTER_DELIVERIES:
		owed -= 1
		ready += 1
		granted += 1
		out["award"] = true
		journal.append(["granted", granted])
	return out

## Only the accepted record() path calls this. Keep the final meter endpoints
## and actual clipped credit, never recompute a cat's nominal species reward.
func _remember_receipt(o: Dictionary) -> void:
	if not _history_enabled or typeof(o.get("id")) != TYPE_INT or o.get("run", -1) != RunState.run_number \
			or typeof(o.get("before")) != TYPE_INT or typeof(o.get("after")) != TYPE_INT \
			or typeof(o.get("energy")) != TYPE_INT or typeof(o.get("run")) != TYPE_INT \
			or typeof(o.get("species")) not in [TYPE_STRING, TYPE_STRING_NAME] \
			or typeof(o.get("source")) not in [TYPE_STRING, TYPE_STRING_NAME]:
		return # older unit fixtures have no actual receipt context
	var before: int = o["before"]
	var after: int = o["after"]
	if before < 0 or after < before or after > target:
		return
	var credit := after - before
	var receipt := {"id": int(o["id"]), "run": int(o["run"]), "species": StringName(o["species"]),
		"source": StringName(o["source"]), "before": before, "after": after, "target": target,
		"credit": credit, "clipped": after == target and int(o["energy"]) > credit}
	receipt.make_read_only()
	_recent_receipts.push_front(receipt)
	if _recent_receipts.size() > RECEIPT_LIMIT:
		_recent_receipts.pop_back()

## Copy-only current-run history. A caller may clear/reorder/modify its copy;
## it cannot change the remembered receipt or the actual progression state.
func recent_offerings() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for receipt in _recent_receipts:
		result.append(receipt.duplicate())
	return result

## The screen takes one granted blessing; false if there is none.
func take_ready() -> bool:
	if ready <= 0:
		return false
	ready -= 1
	return true

## The ritual is over for blessings: nothing more is owed or granted.
func cancel(reason: String) -> void:
	if owed > 0 or ready > 0:
		journal.append(["cancelled", reason, owed, ready])
	owed = 0
	ready = 0
	closed = true
	harmony.close()
