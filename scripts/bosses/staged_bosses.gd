extends RefCounted
## Explicit-only encounter trials. These records are not a second ordinary
## roster, are never drawn randomly, and do not register archive pages.
## A completed encounter is moved into the released BossRoster separately.
const STAGED := {}

static func definition(id: StringName) -> Dictionary:
	return (STAGED.get(id, {}) as Dictionary).duplicate(true)
