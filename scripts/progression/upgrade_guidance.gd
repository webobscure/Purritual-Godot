extends RefCounted
## Pure, deliberately qualitative build advice. These are playstyle labels, NOT
## stat categories. The link table lists only real, existing interactions between
## two distinct upgrade IDs; it never adds effects, eligibility, weights or RNG.
## Order is authored priority, so a card shows at most one owned connection.
const MOVEMENT := &"MOVEMENT"
const STRIKE := &"STRIKE"
const RITUAL := &"RITUAL"

const DIRECTIONS := {
	&"ritual_strength": STRIKE,
	&"frenzy": STRIKE,
	&"swift_feet": MOVEMENT,
	&"thick_skin": MOVEMENT,
	&"wide_swing": STRIKE,
	&"quick_recovery": MOVEMENT,
	&"cat_whisperer": MOVEMENT,
	&"gentle_hands": MOVEMENT,
	&"strong_arms": MOVEMENT,
	&"soul_magnet": MOVEMENT,
	&"orbiting_sigil": STRIKE,
	&"spirit_bolt": STRIKE,
	&"warding_pulse": MOVEMENT,
	&"grave_seal": MOVEMENT,
	&"oathfang": RITUAL,
	&"lunar_sickle": RITUAL,
	&"pilgrim_censer": MOVEMENT,
	&"bell_of_the_vow": STRIKE,
}

# Mechanics at this version:
# - Oathfang can resolve on the same accepted charged dagger as Bell; a Sickle
#   shares the real ritual release, but its projectile doesn't mark for Oathfang.
# - Carry relief and walk speed only affect physical movement, not ember damage,
#   step distance, lifetime or the spell's hit cooldown.
# - Quick Recovery really applies WEAPON_COOLDOWN to the four older arms below.
#   It does NOT reduce Bell's quiet interval or the ritual-cast cooldown.
# - Dagger stats affect its normal attack, not the fixed magic addends.
const LINKS := [
	[&"bell_of_the_vow", &"oathfang", "Charge and mark can stack on a hit"],
	[&"lunar_sickle", &"oathfang", "Same ritual, separate effects"],
	[&"pilgrim_censer", &"strong_arms", "Carry: quicker ember walk"],
	[&"pilgrim_censer", &"swift_feet", "Faster walks lay embers sooner"],
	[&"grave_seal", &"quick_recovery", "Quicker seal recharge"],
	[&"spirit_bolt", &"quick_recovery", "Quicker bolt volleys"],
	[&"orbiting_sigil", &"quick_recovery", "Quicker sigil re-hits"],
	[&"warding_pulse", &"quick_recovery", "Quicker ward pulses"],
	[&"bell_of_the_vow", &"ritual_strength", "Stronger base hit; bonus unchanged"],
	[&"oathfang", &"ritual_strength", "Stronger base hit; bonus unchanged"],
	[&"bell_of_the_vow", &"wide_swing", "Wider dagger reach"],
	[&"oathfang", &"wide_swing", "Wider dagger reach"],
	[&"cat_whisperer", &"gentle_hands", "Wider and quicker catches"],
	[&"oathfang", &"frenzy", "Quicker dagger readiness"],
	[&"bell_of_the_vow", &"frenzy", "Bell still needs a pause"],
]

static func direction(id: StringName) -> StringName:
	return DIRECTIONS.get(id, &"")

## Only the opposite member of an explicit pair and positive ownership count.
## Ownership of the card itself cannot manufacture a relationship.
static func link_for(id: StringName, owned: Dictionary) -> Dictionary:
	for link in LINKS:
		var other: StringName = &""
		if link[0] == id: other = link[1]
		elif link[1] == id: other = link[0]
		if other != &"" and int(owned.get(other, 0)) > 0 and UpgradeRegistry.get_upgrade(other) != null:
			return {"id": other, "note": link[2]}
	return {}
