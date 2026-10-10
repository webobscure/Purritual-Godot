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
##
## Two modes. RUN is the game: the 2D build's cats, energies and ritual target. SLICE is
## the vertical slice as it was — one Common Cat worth 10, a target of 30 — kept for the
## slice's tests and demos. `requested_mode` survives a reload (this is an autoload), so
## R restarts in the same mode; F10 switches (DebugOverlay).

signal stat_changed(stat: StringName)
signal run_started

enum Mode { SLICE, RUN }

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
const LUCK := &"luck"                       # pushes cat rarity rolls, as in 2D
const RITUAL_ENERGY_GAIN := &"ritual_energy_gain"   # multiplies energy from each sacrifice
const CAT_DETECTION := &"cat_detection"     # how far away cats notice the player

var requested_mode: Mode = Mode.RUN
var mode: Mode = Mode.RUN
## Unique species already out in this run.
var unique_spawned: Dictionary = {}

var stats: StatBlock
var run_number: int = 0

func _ready() -> void:
	begin_run()

## Fresh stats at their defaults. Listeners hear run_started, then nothing else: a new
## block has no modifiers, so every value is its default.
func begin_run(run_mode: Mode = requested_mode) -> void:
	mode = run_mode
	unique_spawned.clear()
	if stats != null and stats.changed.is_connected(_relay):
		stats.changed.disconnect(_relay)
	stats = StatBlock.new(default_stats())
	stats.changed.connect(_relay)
	run_number += 1
	run_started.emit()

func value(stat: StringName) -> float:
	return stats.value(stat)

func is_slice() -> bool:
	return mode == Mode.SLICE

func mode_name() -> String:
	return Mode.keys()[mode]

func ritual_target() -> int:
	return Balance.RITUAL_TARGET if is_slice() else Balance.RUN_RITUAL_TARGET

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
		LUCK: 0.0,
		RITUAL_ENERGY_GAIN: 1.0,
		CAT_DETECTION: 1.0,
	}

func _process(delta: float) -> void:
	stats.update(delta * 1000.0)

func _relay(stat: StringName) -> void:
	stat_changed.emit(stat)
