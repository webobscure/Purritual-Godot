class_name EnemyDefinition
extends Resource
## One kind of enemy, as data: the 2D build's EnemyDefinition (src/enemies/EnemyTypes.ts)
## plus what the 3D build needs to show it. enemy.gd reads everything from here and never
## asks which enemy it is, so a new kind is a new definition, not a new script.
##
## Distances and speeds are kept in the 2D build's pixels and converted where they are used
## (Scale.px), as Balance does, so a value can be checked against the 2D table by eye.

## What an enemy may want. The 2D targeting (src/enemies/EnemyTargeting.ts) chooses among
## these by weight; only PLAYER is acted on today. Cat theft belongs to special kinds
## (Tiny Demon) and arrives with them.
enum Target { PLAYER, CARRIED_CAT, LOOSE_CAT, PIT_ROUTE }

@export var id: StringName
@export var display_name: String = ""
@export var max_hp: int = 30
## Contact damage per strike.
@export var damage: int = 1
## 2D moveSpeed (wandering) and chaseSpeed, px/s.
@export var move_speed_px: float = 55.0
@export var chase_speed_px: float = 175.0
## 2D detectionRadius, px: how far away it notices the player.
@export var detection_radius_px: float = 380.0
## 2D attackRange, px: how close it gets before it commits to a strike.
@export var attack_range_px: float = 52.0
@export var attack_windup_ms: float = 320.0
@export var attack_cooldown_ms: float = 1100.0
## [3D] A short stagger after each strike, so the strike reads as a strike.
@export var recovery_ms: float = 260.0
## 2D bodyRadius, px.
@export var body_radius_px: float = 22.0
## 2D knockbackResistance: the share of a hit's shove it ignores.
@export var knockback_resistance: float = 0.2
## Experience for killing it (2D essenceValue, which the 2D game never spent).
@export var xp_value: int = 1
## How often the WaveDirector picks this kind, relative to the others.
@export var wave_weight: float = 1.0
## Relative appetite per Target, as 2D targetWeights. Unlisted targets weigh nothing.
@export var target_weights: Dictionary = {Target.PLAYER: 1.0}

@export_group("Behaviour")
## A survivors-like horde does not lose interest: once it has noticed the player it
## pursues across the map. False keeps the 2D rule of giving up beyond 1.5x detection.
@export var pursue_beyond_detection: bool = true
## The strike lands on a player within this arc of where it was aimed when the wind-up
## began, and within attack range times `strike_reach_share` — so stepping aside or
## dashing during the wind-up is how it is dodged.
@export var strike_arc_deg: float = 120.0
@export var strike_reach_share: float = 1.35
## How often it re-plans its way round obstacles, in physics frames (staggered per enemy).
@export var steer_every_frames: int = 4

@export_group("Look")
## body, accent, eyes (the 2D palette), plus `height` and `width` in metres.
@export var look: Dictionary = {}

func chase_speed() -> float:
	return Scale.px(chase_speed_px)

func move_speed() -> float:
	return Scale.px(move_speed_px)

func detection_radius() -> float:
	return Scale.px(detection_radius_px)

func attack_range() -> float:
	return Scale.px(attack_range_px)

func body_radius() -> float:
	return Scale.px(body_radius_px)

func weight_of(target: Target) -> float:
	return float(target_weights.get(target, 0.0))
