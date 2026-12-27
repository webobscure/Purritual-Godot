extends RefCounted
## RUN's native roaming formations, by the ground that the spawn actually found.
## Multipliers are additional to each EnemyDefinition's existing time/ritual,
## breather and legacy zone weights. An absent district/entry is neutral. These
## do not change a living actor's type when it pursues or relocates across a border.
##
## Feral always has positive weight, even at minute zero and all specialty caps.
## A rare roaming thief remains possible outside its swamp home. Newcomers
## below are native-only, even for unknown future zones. This is a birth
## gate, not a despawn rule for an actor already pursuing across a border.
const NATIVE_ONLY := {
	&"forest_rootsnarer": &"forest", &"marsh_lantern": &"swamp",
	&"graveyard_bellringer": &"graveyard", &"ruins_sentinel": &"ruins",
}
const WEIGHTS := {
	&"forest": {
		&"forest_rootsnarer": 1.0,
		&"shadow_creature": 1.45,
		&"fast_shadow": 1.70,
		&"skeleton_cultist": 0.0,
		&"tiny_demon": 0.30,
	},
	&"swamp": {
		&"marsh_lantern": 1.0,
		&"shadow_creature": 1.0,
		&"fast_shadow": 0.0,
		&"skeleton_cultist": 0.0,
		&"tiny_demon": 4.0,
	},
	&"graveyard": {
		&"graveyard_bellringer": 1.0,
		&"shadow_creature": 0.90,
		&"fast_shadow": 0.0,
		&"skeleton_cultist": 4.0,
		&"tiny_demon": 0.45,
	},
	&"ruins": {
		&"ruins_sentinel": 1.8,
		&"shadow_creature": 0.85,
		&"fast_shadow": 2.35,
		&"skeleton_cultist": 2.30,
		&"tiny_demon": 0.65,
	},
}

static func multiplier(zone: StringName, kind: StringName) -> float:
	if NATIVE_ONLY.has(kind) and zone != NATIVE_ONLY[kind]: return 0.0
	if not WEIGHTS.has(zone):
		return 1.0
	return float(WEIGHTS[zone].get(kind, 1.0))
