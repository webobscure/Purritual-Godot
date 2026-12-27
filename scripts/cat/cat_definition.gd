class_name CatDefinition
extends Resource
## One species of cat, as data: how it moves, how hard it is to hold, what it is worth,
## how it behaves and what it looks like. cat.gd reads a definition and never asks which
## species it is; a new species is a new entry in CatRegistry, not a branch in code.
##
## The fields are the 2D build's CatDefinition (src/cats/CatTypes.ts), in its own units —
## speeds in 2D pixels per second, converted by Scale where they are used — plus what 3D
## adds: a throw multiplier, ability modules and a look for the shared Common Cat rig.

enum Rarity { COMMON, UNCOMMON, RARE, EPIC, LEGENDARY }

@export var id: StringName
@export var display_name: String
@export var rarity: Rarity = Rarity.COMMON
@export_multiline var description: String

## Ambling speed and flight speed, 2D px/s.
@export var movement_speed_px: float = 90.0
@export var flee_speed_px: float = 210.0
## 0 = trivial to hold, 1 = clings on. In RUN it lengthens the catch wind-up and how long
## the cat sprints before it tires, as in 2D.
@export_range(0.0, 1.0) var catch_difficulty: float = 0.2
## The carrier's speed while holding this cat, as a share of their carrying speed.
@export var carry_speed_multiplier: float = 1.0
## How far it flies when thrown, as a share of an ordinary throw. 3D only.
@export var throw_multiplier: float = 1.0
## Ritual energy in RUN, the 2D table's value.
@export var ritual_energy: int = 3
@export var spawn_weight: float = 100.0
## Optional birth territory: the species still occupies its original dormant
## rarity share elsewhere, so releasing it does not change other districts.
@export var native_spawn_zone: StringName = &""

## Personality ids (CatPersonality) this species may roll; empty means any.
@export var allowed_personalities: Array[StringName] = []
@export var forced_personality: StringName = &""

## Ability modules, each {"id": StringName, ...parameters}. See CatAbility.
@export var abilities: Array[Dictionary] = []
## What the sacrifice does beyond the energy (SacrificeEffects id), or empty.
@export var sacrifice_effect: StringName = &""

## How it looks on the shared Common Cat rig — never a different rig. Keys (all optional):
##   fur, marking, pink, eye: Color         the rig's material slots, recoloured
##   eye_glow: float                         eye emission
##   glow: Color, glow_energy: float         a faint emission on the fur
##   alpha: float                            < 1 makes the fur see-through
##   scale: Vector3                          on the rig as a whole
##   anim_speed: float                       playback rate multiplier
##   trail: Color                            motes left behind while it moves
##   sparkle: Color                          motes around it always
##   shadow: bool                            casts a shadow (default true)
@export var look: Dictionary = {}

@export var announce_on_spawn: bool = false
@export var announce_text: String = ""
## At most once per run.
@export var unique: bool = false
@export var unlocked_by_default: bool = true
## Built and tested in 3D. A species that is not yet implemented is in the registry with
## its 2D data but is never spawned.
@export var implemented: bool = false

func wander_speed() -> float:
	return Scale.px(movement_speed_px)

func flee_speed() -> float:
	return Scale.px(flee_speed_px)

func can_spawn_in(zone: StringName) -> bool:
	return native_spawn_zone == &"" or native_spawn_zone == zone

func has_ability(ability_id: StringName) -> bool:
	for a in abilities:
		if a.get("id", &"") == ability_id:
			return true
	return false
