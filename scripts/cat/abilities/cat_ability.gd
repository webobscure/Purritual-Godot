class_name CatAbility
extends RefCounted
## Something a species can do that an ordinary cat cannot. cat.gd runs whatever modules
## its CatDefinition lists, through these hooks, and never asks which species it is.
##
## A module keeps its own timers and reaches the cat only through `cat`'s public methods.

var cat: CharacterBody3D
var params: Dictionary = {}
## This ability's own random numbers, for this cat (RunState.make_rng with the cat's serial),
## so its chances do not depend on anything else that is random.
var rng: RandomNumberGenerator

## Ability ids to scripts. Adding an ability is adding a line here and a file beside it.
const MODULES := {
	&"blink": "res://scripts/cat/abilities/blink_ability.gd",
	&"phase": "res://scripts/cat/abilities/phase_ability.gd",
	&"orange_burst": "res://scripts/cat/abilities/orange_burst_ability.gd",
}

static func create(spec: Dictionary, owner_cat: CharacterBody3D, stream: RandomNumberGenerator = null) -> CatAbility:
	var path: String = MODULES.get(spec.get("id", &""), "")
	if path == "":
		push_error("CatAbility: no module '%s'" % spec.get("id", &""))
		return null
	var ability: CatAbility = load(path).new()
	ability.cat = owner_cat
	ability.params = spec
	ability.rng = stream if stream != null else RunState.make_rng(RunState.STREAM_CAT_ABILITIES)
	ability.setup()
	return ability

func setup() -> void:
	pass

## Every AI frame (not while held, thrown or gone).
func physics(_delta: float) -> void:
	pass

## Temporary motion constraint after ordinary steering/edge containment. Only
## the ability which deliberately entered stationary recovery requests this.
func stops_motion() -> bool:
	return false

## Whether a catch that finishes now may close on the cat.
func can_be_caught() -> bool:
	return true

## Whether it moves through the world's obstacles rather than round them.
func ignores_obstacles() -> bool:
	return false

## The cat has been picked up, thrown, or has landed; abilities reset what they must.
func on_captured() -> void:
	pass

func on_landed() -> void:
	pass
