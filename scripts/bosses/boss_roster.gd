extends RefCounted
## Stable, value-only boss catalog. Nothing here spawns a boss or consumes another
## system's RNG. All released encounters are live in RUN; SLICE keeps its original boss.
const GREAT_ONE := &"great_one"
const ORACLE := &"veiled_oracle"
const REGENT := &"briar_regent"
const BENGAL := &"bengal_huntress"
const LUNAR := &"lunar_guardian"
const STREAM := &"boss_roster"
const CATALOG := [
	{"id": GREAT_ONE, "name": "The Great One", "breed": "Scottish Fold",
		"description": "The enormous god of the pit. Step clear of its marked paw strikes, then return to the fight.",
		"scene": "res://scenes/entities/great_one.tscn", "trial_only": false,
		"routes": [&"hearth"], "zones": [&"forest", &"swamp"]},
	{"id": ORACLE, "name": "The Veiled Oracle", "breed": "Sphynx",
		"description": "A hairless keeper of seals. Alternates a marked inner blast with a marked outer ring. Move to the unmarked ground.",
		"scene": "res://scenes/entities/bosses/veiled_oracle.tscn", "trial_only": false,
		"routes": [&"whisper"], "zones": [&"graveyard", &"ruins"]},
	{"id": REGENT, "name": "The Briar Regent", "breed": "Maine Coon",
		"description": "A forest sovereign crowned with thorns. Step out of the lit lane before it charges.",
		"scene": "res://scenes/entities/bosses/briar_regent.tscn", "trial_only": false,
		"routes": [], "zones": [&"forest"]},
	{"id": BENGAL, "name": "The Bengal Huntress", "breed": "Bengal",
		"description": "A spotted hunter. Leave the fixed landing mark; watch for a follow-up pounce in her second phase.",
		"scene": "res://scenes/entities/bosses/bengal_huntress.tscn", "trial_only": false,
		"routes": [], "zones": [&"forest"]},
	{"id": LUNAR, "name": "The Lunar Guardian", "breed": "Russian Blue",
		"description": "A silver guardian of ancient seals. Follow the open gap in each expanding crescent; phase two alternates swift narrow waves with broad ones.",
		"scene": "res://scenes/entities/bosses/lunar_guardian.tscn", "trial_only": false,
		"routes": [], "zones": [&"ruins"]},
]

static func definition(id: StringName) -> Dictionary:
	for entry in CATALOG:
		if entry.id == id:
			return entry.duplicate(true)
	return {}

## Only actual implemented definitions, stable order independent of Dictionary hashing.
static func eligible(trial: bool, slice: bool = false) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for entry in CATALOG:
		if slice and entry.id != GREAT_ONE:
			continue
		if entry.trial_only and not trial:
			continue
		out.append(entry.duplicate(true))
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return String(a.id) < String(b.id))
	return out

## Each eligible boss remains possible. Route OR zone affinity doubles one weight
## (matching both does not multiply it twice). One private fresh stream per seed.
static func select(trial: bool, route: StringName = &"", zone: StringName = &"",
		override_id: StringName = &"") -> StringName:
	var pool := eligible(trial, RunState.is_slice())
	if RunState.is_slice():
		return GREAT_ONE
	if trial and override_id != &"":
		for entry in pool:
			if entry.id == override_id:
				return override_id
		push_warning("BossRoster: unknown/unavailable trial override '%s'; using Great One." % override_id)
		return GREAT_ONE
	var total := 0
	var weights: Array[int] = []
	for entry in pool:
		var affinity: bool = route in entry.routes or zone in entry.zones
		var weight := 2 if affinity else 1
		weights.append(weight)
		total += weight
	if total <= 0:
		return GREAT_ONE
	var rng := RunState.make_rng(STREAM)
	var roll := rng.randi_range(0, total - 1)
	for i in pool.size():
		if roll < weights[i]:
			return pool[i].id
		roll -= weights[i]
	return GREAT_ONE
