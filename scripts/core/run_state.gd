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
## Upgrades and run statistics arrive with the stages that need them.
##
## Every run has a seed, and every random decision in it draws from a named stream derived
## from that seed (see rng() and make_rng()), so one seed replays one run's choices.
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
const XP_MAGNET := &"xp_magnet"             # m: how far experience is pulled to the player
const CARRY_RELIEF := &"carry_relief"       # share of the carrying slow-down taken away
const WEAPON_COOLDOWN := &"weapon_cooldown" # multiplier on the extra weapons' cooldowns

## Named random streams. One stream per system that makes a sequence of decisions in turn
## (rng()); per-entity streams are made from a tag and the entity's serial (make_rng()).
const STREAM_CATS_SPAWN := &"cats_spawn"             # which species, in spawn order
const STREAM_CATS_SPAWN_POINT := &"cats_spawn_point" # where a cat appears
const STREAM_CATS_PERSONALITY := &"cats_personality" # per cat: temperament, speed variance
const STREAM_CATS_BEHAVIOR := &"cats_behavior"       # per cat: idle, wander, reactions
const STREAM_CAT_ABILITIES := &"cat_abilities"       # per cat and ability: blink, phase
const STREAM_SACRIFICE_EFFECTS := &"sacrifice_effects"
const STREAM_ENEMIES := &"enemies"                   # placement; per enemy: its own rolls
const STREAM_WAVES := &"future_waves"             # the wave schedule
const STREAM_WAVE_KINDS := &"enemy_type_selection"  # which enemy kind each spawn is
const STREAM_ENEMY_ABILITIES := &"enemy_abilities"    # per enemy: its timing jitter, choices
const STREAM_CAT_THREATS := &"cat_threats"            # per thief: when it re-decides
const STREAM_WAVE_POINTS := &"wave_points"          # where each wave spawn appears
const STREAM_WAVE_RELOCATE := &"wave_relocate"      # where a stuck or far enemy is moved to
const STREAM_UPGRADES := &"upgrade_offers"          # which cards a level-up offers
const STREAM_BLESSINGS := &"blessing_offers"        # which tablets a Ritual Blessing offers
const STREAM_XP_VISUALS := &"xp_visuals"              # orb shimmer phases (looks only)

var requested_mode: Mode = Mode.RUN
var mode: Mode = Mode.RUN
## The seed the next runs start from; -1 draws a fresh one every run. Tests and debug set
## it, and so does `-- --run-seed=N` on the command line.
var requested_seed: int = -1
## This run's seed.
var run_seed: int = 0
var _streams: Dictionary = {}
var _serials: Dictionary = {}
## Unique species already out in this run.
var unique_spawned: Dictionary = {}

var stats: StatBlock
var run_number: int = 0
## This run's experience and the upgrades taken (Stage C1); both new in every begin_run().
var experience: ExperienceSystem
var upgrades: UpgradeManager
## The ritual's progression (Stage D1): offerings and blessing thresholds, and the Ritual
## Blessings taken. Both new in every begin_run(); SLICE has no thresholds (DR-3).
var ledger: RitualLedger
var blessings: BlessingManager
var leash: SpectralLeashState

func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--run-seed="):
			requested_seed = int(arg.get_slice("=", 1))
	begin_run()

## The restart R and the pause panel's RESTART RUN both make: unpaused and at full speed
## first, so the reloaded scene does not start frozen (begin_run clears both again,
## whatever reloads the scene), then the level scene reloaded — a fresh run in the mode
## `requested_mode` says.
func restart_run() -> void:
	Pause.clear_all()
	HitStop.reset()
	get_tree().reload_current_scene()

## Fresh stats at their defaults, a seed, and every random stream back at its start.
## Listeners hear run_started, then nothing else: a new block has no modifiers, so every
## value is its default. A run also starts unpaused and at full speed, whatever the last
## one was doing when it ended.
func begin_run(run_mode: Mode = requested_mode, seed: int = requested_seed) -> void:
	mode = run_mode
	run_seed = seed if seed >= 0 else _fresh_seed()
	_streams.clear()
	_serials.clear()
	Pause.clear_all()
	HitStop.reset()
	Enemy.reset_totals()
	unique_spawned.clear()
	if stats != null and stats.changed.is_connected(_relay):
		stats.changed.disconnect(_relay)
	stats = StatBlock.new(default_stats())
	stats.changed.connect(_relay)
	experience = ExperienceSystem.new()
	upgrades = UpgradeManager.new()
	ledger = RitualLedger.new(run_mode == Mode.SLICE, ritual_target())
	blessings = BlessingManager.new()
	leash = SpectralLeashState.new()
	# This listener is installed before scene/UI listeners. Manager emits this local signal
	# after changing its level, and publishes Events.blessing_taken only after it returns.
	blessings.taken.connect(_apply_ritual_upgrade)
	run_number += 1
	run_started.emit()

func _apply_ritual_upgrade(id: StringName, _level: int) -> void:
	ledger.refresh_harmony_unlock()
	var definition := BlessingRegistry.get_blessing(id)
	if definition != null and definition.requires_leash:
		leash.refresh_upgrades(blessings)

func value(stat: StringName) -> float:
	return stats.value(stat)

## The run's stream for `tag`: the same generator on every call, so successive draws carry
## on one sequence (they do not start it again). Different tags never share numbers.
func rng(tag: StringName) -> RandomNumberGenerator:
	if not _streams.has(tag):
		_streams[tag] = make_rng(tag)
	return _streams[tag]

## A new generator for one thing's own sequence — `index` is its serial — seeded from the
## run, the tag and the index only. The caller keeps it: asking again starts it again.
func make_rng(tag: StringName, index: int = -1) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = hash("%d:%s:%d" % [run_seed, tag, index])
	return r

## 0, 1, 2 ... per kind, in the order things of that kind are made in this run: a stable
## identity for a cat or an enemy, unlike an instance id.
func next_serial(kind: StringName) -> int:
	var n: int = _serials.get(kind, 0)
	_serials[kind] = n + 1
	return n

static func _fresh_seed() -> int:
	var r := RandomNumberGenerator.new()
	r.randomize()
	return r.randi() & 0x7fffffff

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
		XP_MAGNET: 3.0,
		CARRY_RELIEF: 0.0,
		WEAPON_COOLDOWN: 1.0,
	}

## Timed modifiers run out on game time (physics ticks; see Health), never on frame time.
func _physics_process(delta: float) -> void:
	stats.update(delta * 1000.0)

func _relay(stat: StringName) -> void:
	stat_changed.emit(stat)
