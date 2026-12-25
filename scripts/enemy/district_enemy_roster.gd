extends RefCounted
## RUN's native roaming formations, by the ground that the spawn actually found.
## Multipliers are additional to each EnemyDefinition's existing time/ritual,
## breather and legacy zone weights. An absent district/entry is neutral. These
## do not change a living actor's type when it pursues or relocates across a border.
##
## Feral always has positive weight, even at minute zero and all specialty caps.
## A rare roaming thief remains possible outside its swamp home, so carrying
## a cat is never categorically safe. Unknown future districts remain neutral.
const WEIGHTS := {
	&"forest": {
		&"shadow_creature": 1.45,
		&"fast_shadow": 1.70,
		&"skeleton_cultist": 0.0,
		&"tiny_demon": 0.30,
	},
	&"swamp": {
		&"shadow_creature": 1.0,
		&"fast_shadow": 0.0,
		&"skeleton_cultist": 0.0,
		&"tiny_demon": 4.0,
	},
	&"graveyard": {
		&"shadow_creature": 0.90,
		&"fast_shadow": 0.0,
		&"skeleton_cultist": 4.0,
		&"tiny_demon": 0.45,
	},
	&"ruins": {
		&"shadow_creature": 0.85,
		&"fast_shadow": 2.35,
		&"skeleton_cultist": 2.30,
		&"tiny_demon": 0.65,
	},
}

static func multiplier(zone: StringName, kind: StringName) -> float:
	if not WEIGHTS.has(zone):
		return 1.0
	return float(WEIGHTS[zone].get(kind, 1.0))
