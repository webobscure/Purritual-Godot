class_name BlessingDefinition
extends Resource
## One Ritual Blessing, described (Stage D1): never changed while the game runs. Its level
## this run lives in BlessingManager (RunState.blessings).
##
## A blessing is not a stat: what it does is code that asks RunState.blessings.level_of(id)
## at the point it changes — the catch, the pit, the thief's choice — so taking a level is
## the whole of "applying" it, and nothing can be applied twice.

enum Tag { HUNT, CARRY, RITUAL, PROTECT, LEASH }

@export var id: StringName
@export var title: String = ""
## What it does, per level: index = level reached (1-based; 0 unused).
@export var level_text: Array[String] = []
## One line of the pit's humour.
@export var flavor: String = ""
@export var tags: Array[Tag] = []
@export var max_level: int = 1
## These cards join the ritual pool only after its first choice and Leash unlock.
@export var requires_leash: bool = false
## Joins the ordinary RUN pool after the first original blessing; never in SLICE/practice.
@export var requires_prior_blessing: bool = false
## Relative chance among the eligible blessings.
@export var weight: float = 1.0
## Which effect the game runs for it (the blessing's own id for all eight of D1).
@export var effect_id: StringName = &""

## What the next level does, `owned` levels already taken.
func text_for(owned: int) -> String:
	var at := mini(owned + 1, max_level)
	return level_text[at] if at < level_text.size() else ""

static func tag_name(t: Tag) -> String:
	return Tag.keys()[t]
