class_name SpectralLeashConfig
extends RefCounted
## Per-run parameters; future upgrades may adjust these without changing cat definitions.
var initial_charges := Balance.LEASH_INITIAL_CHARGES
var maximum_charges := Balance.LEASH_MAX_CHARGES
var recharge_requirement := Balance.LEASH_RECHARGE_OFFERINGS
var cooldown_seconds := Balance.LEASH_COOLDOWN_S
var windup_seconds := Balance.LEASH_WINDUP_S
var ranges: Dictionary = {CatRegistry.NORMAL: Balance.LEASH_RANGE_M, CatRegistry.BLACK: Balance.LEASH_RANGE_M,
	CatRegistry.FAT: Balance.LEASH_FAT_RANGE_M, CatRegistry.GHOST: Balance.LEASH_GHOST_RANGE_M}
var costs: Dictionary = {CatRegistry.NORMAL: 1, CatRegistry.BLACK: 1, CatRegistry.FAT: 2, CatRegistry.GHOST: 2}
var speeds: Dictionary = {CatRegistry.NORMAL: Balance.LEASH_SPEED_M, CatRegistry.BLACK: Balance.LEASH_SPEED_M,
	CatRegistry.GHOST: Balance.LEASH_SPEED_M, CatRegistry.FAT: Balance.LEASH_FAT_SPEED_M}

## Effective parameters only. Levels remain in BlessingManager; each application starts
## from D2's bases, so repeating this operation cannot accumulate a multiplier.
func refresh_upgrades(blessings: BlessingManager) -> void:
	var reach := Balance.LEASH_REACH_LEVELS[clampi(blessings.level_of(BlessingRegistry.SPECTRAL_REACH), 0, 2)]
	var current := Balance.LEASH_CURRENT_LEVELS[clampi(blessings.level_of(BlessingRegistry.PHANTOM_CURRENT), 0, 2)]
	maximum_charges = Balance.LEASH_CAPACITY_LEVELS[clampi(blessings.level_of(BlessingRegistry.SOUL_RESERVOIR), 0, 2)]
	ranges[CatRegistry.NORMAL] = Balance.LEASH_RANGE_M * reach
	ranges[CatRegistry.BLACK] = Balance.LEASH_RANGE_M * reach
	ranges[CatRegistry.FAT] = Balance.LEASH_FAT_RANGE_M * reach
	ranges[CatRegistry.GHOST] = Balance.LEASH_GHOST_RANGE_M * reach
	speeds[CatRegistry.NORMAL] = Balance.LEASH_SPEED_M * current
	speeds[CatRegistry.BLACK] = Balance.LEASH_SPEED_M * current
	speeds[CatRegistry.GHOST] = Balance.LEASH_SPEED_M * current
	speeds[CatRegistry.FAT] = Balance.LEASH_FAT_SPEED_M * current

func cost(species: StringName) -> int:
	return costs.get(species, 0)

func target_range(species: StringName) -> float:
	return ranges.get(species, 0.0)

func flight_speed(species: StringName) -> float:
	return speeds.get(species, 0.0)
