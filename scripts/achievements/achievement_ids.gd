extends RefCounted
## Public API names only. A new cohort gets a new name, never a renamed old one.
## This is an allow-list for delivery, not a way to earn achievements.
const NAMES := [
	"FIELD_ARCHIVIST_V1", "FIELD_FIVE_OFFERINGS_V1", "FIELD_FOUR_ADVERSARIES_V1", "FIELD_GODFALL_V1",
	"FIELD_PANTHEON_SEEN_V2", "FIELD_PANTHEON_DEFEATED_V2", "FIELD_FOUR_DISTRICTS_VISITED_V2",
]

static func allowed(api_name: String) -> bool:
	return api_name in NAMES

## Reject unknown/duplicate names in a stored list; preserve that file rather
## than silently losing a newer cohort's queue on an older executable.
static func valid_list(values: Variant) -> bool:
	if not values is Array or values.size() > NAMES.size(): return false
	var seen := {}
	for name: Variant in values:
		if not name is String or not allowed(name) or seen.has(name): return false
		seen[name] = true
	return true
