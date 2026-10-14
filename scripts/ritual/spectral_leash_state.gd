class_name SpectralLeashState
extends RefCounted
## Only completed, unique pit offerings feed this resource. No clock refills charges.
var config := SpectralLeashConfig.new()
var unlocked := false
var charges := 0
var recharge_progress := 0
var cooldown := 0.0
var launches := 0
var cancelled_windups := 0
var cancelled_flights := 0
var _seen: Dictionary = {}

## An upgrade changes capacity/range/speed only: inventory, refill progress and cooldown
## survive untouched. Existing flights already hold their own duration snapshot.
func refresh_upgrades(blessings: BlessingManager) -> void:
	config.refresh_upgrades(blessings)

func refresh_unlock() -> bool:
	if unlocked or RunState.is_slice() or RunState.ledger.closed:
		return false
	if RunState.ledger.deliveries < 3 or RunState.blessings.order.is_empty():
		return false
	unlocked = true
	charges = mini(config.initial_charges, config.maximum_charges)
	return true

func on_offering(o: Dictionary) -> void:
	if o.get("run", -1) != RunState.run_number or _seen.has(o.get("id")):
		return
	_seen[o.get("id")] = true
	if refresh_unlock() or not unlocked or RunState.ledger.closed or not o.get("manual", false):
		return
	if charges >= config.maximum_charges:
		recharge_progress = 0
		return
	recharge_progress += 1
	if recharge_progress >= maxi(1, config.recharge_requirement):
		charges = mini(charges + 1, config.maximum_charges)
		recharge_progress = 0

func spend(cost: int) -> bool:
	if not unlocked or cost <= 0 or charges < cost or cooldown > 0.0:
		return false
	charges -= cost
	cooldown = config.cooldown_seconds
	launches += 1
	return true

func tick(delta: float) -> void:
	cooldown = maxf(0.0, cooldown - delta)
