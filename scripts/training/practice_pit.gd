extends "res://scripts/world/ritual_pit.gd"
## Reuse the shipped pit's THROWN scan, radius, height threshold and appearance.
## Swap only the scoring transaction: no ledger, sacrifice, XP, reward or archive events.
signal practice_landed(cat: Node3D)

func _swallow(cat: Node3D, source: StringName = &"manual_throw") -> bool:
	if source != &"manual_throw" or not is_instance_valid(cat) or cat.is_queued_for_deletion() \
			or not cat.is_thrown() or not cat.consume():
		return false
	_sacrifice_effect(cat.global_position)
	practice_landed.emit(cat)
	cat.queue_free()
	return true
