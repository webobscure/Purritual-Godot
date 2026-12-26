extends RefCounted
## Pure, local terrain descriptor. Zone names alone are not evidence of a
## generated feature: a seed may reject a conflicting fork during preflight.
## The text describes a place, not live guard status, guaranteed safety,
## future loot, or the state of a movable door.
static func feature_key(layout: RefCounted, zone: StringName) -> String:
	if layout == null or not layout.expanded_run: return ""
	match zone:
		&"forest":
			if not layout.forest_shortcut.is_empty(): return "Windfall: cut / cover"
		&"swamp":
			if not layout.swamp_crossing.is_empty(): return "Muddy ford / dry bank"
		&"graveyard":
			if not layout.graveyard_watch.is_empty(): return "Watch aisle / detour"
		&"ruins":
			if not layout.ruins_gate.is_empty(): return "Postern from far side"
	return ""
