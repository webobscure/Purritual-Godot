class_name UpgradeDefinition
extends Resource
## One upgrade, described: never changed while the game runs. How many times it has been
## taken this run lives in UpgradeManager (RunState.upgrades), not here, so a run cannot
## leak into the next.
##
## An upgrade is either a set of stat modifiers per level — `effects`, each
## {stat, kind (StatBlock.FLAT / MULT), per_level, compound} — or a weapon (`weapon`), whose
## level the weapon reads. A `compound` effect multiplies per level (time x 0.85 per level
## is a pace of 1 / 0.85^n); otherwise levels add up (+15 % per level is +15 % x level).

enum Rarity { COMMON, UNCOMMON, RARE, EPIC }
enum Category { STAT, HUNT, XP, WEAPON }

@export var id: StringName
@export var title: String = ""
## Card text; {value} is replaced with this level's change (see describe()).
@export var description: String = ""
## Which drawn icon the card shows (UpgradeIcon).
@export var icon: StringName = &""
@export var rarity: Rarity = Rarity.COMMON
@export var category: Category = Category.STAT
@export var max_level: int = 5
## Upgrades of which at least one must already be owned.
@export var prerequisites: Array[StringName] = []
## Upgrades whose ownership takes this one out of the offers.
@export var exclusions: Array[StringName] = []
## Relative chance among the eligible upgrades of the same rarity.
@export var weight: float = 1.0
## New RUN-only armaments do not alter the original SLICE offer stream.
@export var run_only: bool = false
@export var effects: Array[Dictionary] = []
@export var weapon: StringName = &""
## Per-level wording for weapons, index = level reached (1-based; 0 unused).
@export var level_notes: Array[String] = []

## The modifier value for `stat` effect `e` at `level`.
static func value_at(e: Dictionary, level: int) -> float:
	var per: float = e["per_level"]
	if e.get("compound", false):
		return pow(1.0 + per, level) - 1.0
	return per * level

## The card's line for taking it from `owned` to `owned + 1`.
func describe(owned: int) -> String:
	if weapon != &"" and owned + 1 < level_notes.size():
		return level_notes[owned + 1]
	return description
