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

@export_group("Attack")
## How it attacks, as data (never its id): &"melee" — a wind-up, then one blow in an arc;
## &"lunge" — a wind-up aimed along a line, then a short dash that hits what it meets;
## &"ranged" — keeps its distance, winds up, fires a slow projectile at where the player is.
@export var attack_kind: StringName = &"melee"
## lunge: dash speed, dash time and how near the player must pass to be hit; and how close
## it must be to start one.
@export var lunge_speed_m: float = 11.0
@export var lunge_ms: float = 320.0
@export var lunge_hit_radius_m: float = 0.55
@export var lunge_trigger_m: float = 4.0
## ranged: the distance it keeps, and its projectile.
@export var preferred_range_px: float = 340.0
@export var projectile_speed_px: float = 260.0
@export var projectile_life_s: float = 2.6
@export var projectile_radius_m: float = 0.18

@export_group("Cats")
## Goes after cats: steals loose ones and knocks the one in the player's arms loose.
@export var steals_cats: bool = false
@export var steal_search_px: float = 620.0        # [2D] catThreat.looseCatSearchRadius
@export var steal_windup_ms: float = 650.0
@export var snatch_windup_ms: float = 450.0
## The rarest cat it will take (Golden, Legendary, is beyond it).
@export var steal_max_rarity: int = 3
## Its speed while carrying a stolen cat, as a share of its chase speed.
@export var carry_speed_share: float = 0.55
## Damage that makes it let go of a cat it is holding.
@export var drop_damage: int = 12
## The longest it holds a cat before it gives up and drops it.
@export var hold_max_s: float = 12.0

@export_group("Waves")
## How the WaveDirector weighs this kind: nothing before `from_s` of the run, rising to
## `weight` by `full_s`, plus `ritual_weight` times the ritual's progress; times
## `breather_mult` in a breather and the zone's entry in `zone_mult` (1 if absent). At most
## `cap` alive at once (0: no cap of its own).
@export var spawn: Dictionary = {"from_s": 0.0, "full_s": 0.0, "weight": 1.0, "ritual_weight": 0.0,
	"breather_mult": 1.0, "cap": 0, "zone_mult": {}}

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

func preferred_range() -> float:
	return Scale.px(preferred_range_px)

func projectile_speed() -> float:
	return Scale.px(projectile_speed_px)

func steal_search() -> float:
	return Scale.px(steal_search_px)

## Its share of the spawns at `t` seconds, ritual `progress`, in a breather or not, in
## zone `zone` (before any cap).
func spawn_weight(t: float, progress: float, breather: bool, zone: StringName) -> float:
	var from_s: float = spawn.get("from_s", 0.0)
	if t < from_s:
		return 0.0
	var full_s: float = spawn.get("full_s", 0.0)
	var ramp := 1.0 if full_s <= from_s else clampf((t - from_s) / (full_s - from_s), 0.0, 1.0)
	var w: float = float(spawn.get("weight", 1.0)) * ramp + float(spawn.get("ritual_weight", 0.0)) * clampf(progress, 0.0, 1.0)
	if breather:
		w *= float(spawn.get("breather_mult", 1.0))
	var zm: Dictionary = spawn.get("zone_mult", {})
	return w * float(zm.get(zone, 1.0))

func cap() -> int:
	return int(spawn.get("cap", 0))

func weight_of(target: Target) -> float:
	return float(target_weights.get(target, 0.0))
