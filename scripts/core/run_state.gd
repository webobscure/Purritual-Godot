extends Node
## The current run: for now, the player's numbers.
##
## Modelled on the 2D build's RunState (src/core/RunState.ts), which owns a StatBlock
## built from the player's base stats. Two deliberate differences:
##
##   - Hit points stay with the Health component, as everywhere else in 3D: attacks,
##     hitboxes and i-frames already go through it. RunState provides max_hp; Health keeps
##     the current value.
##   - The base values are the 3D build's own — metres, m/s, milliseconds, and its current
##     numbers (10 HP, 6 m/s, carrying at 0.82x) — not the 2D table, so starting a run
##     changes nothing about how the slice plays.
##
## Upgrades, run statistics and seeds arrive with the stages that need them.
##
## A run begins when the level scene starts (RitualClearing calls begin_run(), which also
## covers R-restart); the autoload starts one of its own as well, so a test that builds a
## player without the level still has stats to read.

signal stat_changed(stat: StringName)
signal run_started

const MAX_HP := &"max_hp"
const MOVE_SPEED := &"move_speed"           # m/s
const ATTACK_DAMAGE := &"attack_damage"
const ATTACK_SPEED := &"attack_speed"       # attacks per second
const ATTACK_RANGE := &"attack_range"       # m
const DASH_COOLDOWN := &"dash_cooldown"     # ms
const DASH_DISTANCE := &"dash_distance"     # m
const CATCH_RANGE := &"catch_range"         # m
const CATCH_SPEED := &"catch_speed"         # multiplier on the catch wind-up's pace
const CARRY_SPEED := &"carry_speed"         # move speed multiplier while carrying

var stats: StatBlock
var run_number: int = 0

func _ready() -> void:
	begin_run()

## Fresh stats at their defaults. Listeners hear run_started, then nothing else: a new
## block has no modifiers, so every value is its default.
func begin_run() -> void:
	if stats != null and stats.changed.is_connected(_relay):
		stats.changed.disconnect(_relay)
	stats = StatBlock.new(default_stats())
	stats.changed.connect(_relay)
	run_number += 1
	run_started.emit()

func value(stat: StringName) -> float:
	return stats.value(stat)

## The player's stats as the 3D build has them today. The source of each number is
## Balance (2D values converted by Scale) — nothing is restated here.
static func default_stats() -> Dictionary:
	return {
		MAX_HP: float(Balance.PLAYER_MAX_HP),
		MOVE_SPEED: Balance.player_speed(),
		ATTACK_DAMAGE: float(Balance.PLAYER_ATTACK_DAMAGE),
		ATTACK_SPEED: Balance.PLAYER_ATTACK_SPEED,
		ATTACK_RANGE: Balance.player_attack_range(),
		DASH_COOLDOWN: Balance.DASH_COOLDOWN_MS,
		DASH_DISTANCE: Balance.dash_distance(),
		CATCH_RANGE: Balance.catch_range(),
		CATCH_SPEED: 1.0,
		CARRY_SPEED: Balance.CARRY_SPEED_MULTIPLIER,
	}

func _process(delta: float) -> void:
	stats.update(delta * 1000.0)

func _relay(stat: StringName) -> void:
	stat_changed.emit(stat)
