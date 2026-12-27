extends RefCounted
## Pure description of the ordinary hunt species, not the current pilgrim,
## cat actor, active run multipliers or the outcome of an offering. The book
## calls this only for an actually discovered cat folio.
const Effects := preload("res://scripts/cat/sacrifice_effects.gd")

static func from_species(d: CatDefinition) -> Dictionary:
	if d == null: return {}
	var ordinary := CatRegistry.get_species(CatRegistry.NORMAL)
	# Relative to the ordinary cat with the same unmodified carrier/thrower.
	# Strong Arms, terrain and energy gain belong to the run, not the species.
	var carry_percent := roundi(100.0 * d.carry_speed_multiplier / maxf(.001, ordinary.carry_speed_multiplier))
	var throw_percent := roundi(100.0 * d.throw_multiplier / maxf(.001, ordinary.throw_multiplier))
	return {
		"base_energy": d.ritual_energy,
		"carry_walk_percent": carry_percent,
		"throw_speed_percent": throw_percent,
		"effect_id": d.sacrifice_effect,
		"gift": gift_text(d.sacrifice_effect),
	}

static func _t(key: String) -> String:
	return TranslationServer.translate(key)

## Qualitative choices for random gifts, actual existing modifier values for
## fixed effects. The description cannot consume a sacrifice RNG roll.
static func gift_text(id: StringName) -> String:
	match id:
		&"":
			return _t("No extra gift")
		&"speed_surge":
			return _t("Speed modifier +%d%% for %d s") % [
				roundi(100.0 * Effects.SPEED_SURGE_SHARE), roundi(Effects.SPEED_SURGE_MS / 1000.0)]
		&"hearty_offering":
			return _t("+%d max HP base; heals by that increase") % Effects.HEARTY_MAX_HP_GAIN
		&"fortune_favours":
			return _t("Luck +%.1f") % Effects.FORTUNE_LUCK_GAIN
		&"spore_mend":
			# The original unreleased definition used .30; 052 exports the
			# same share as a constant for the live capped heal. This lookup
			# keeps the helper valid on both sides of that rollout.
			var effect_script: Script = load("res://scripts/cat/sacrifice_effects.gd")
			var share: float = effect_script.get_script_constant_map().get("SPORE_MEND_SHARE", .30)
			return _t("Heals about %d%% max HP; rounded, missing HP only") % roundi(100.0 * share)
		&"wild_magic":
			return _t("One random gift: speed, healing, luck, attack speed, extra energy or catch reach")
		&"golden_blessing":
			return _t("One random gift: max HP, damage, energy gain, luck or dash recharge")
	# A future released species without an authored gift description must
	# not be falsely advertised as having no effect or reveal a hidden roll.
	return _t("Gift not yet recorded")
