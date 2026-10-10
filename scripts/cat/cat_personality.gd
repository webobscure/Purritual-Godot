class_name CatPersonality
extends Resource
## How a cat carries itself, independent of its species: the 2D build's personality
## profiles (src/cats/CatAI.ts, PERSONALITY_PROFILES), as data. A species allows some of
## them; each cat rolls one when it is born.
##
## SLICE_DEFAULT is not from 2D. It is the vertical slice's Common Cat exactly as it was
## before species existed — idle 0.7-2.1 s, wander 1.1-2.8 s, no approaching, a flat
## flee speed, no stamina recovery between sprints — so the slice plays the same.

const LAZY := &"lazy"
const CURIOUS := &"curious"
const COWARD := &"coward"
const CHAOTIC := &"chaotic"
const AGGRESSIVE := &"aggressive"
const SNEAKY := &"sneaky"
const SLICE_DEFAULT := &"slice_default"

const ALL_2D: Array[StringName] = [LAZY, CURIOUS, COWARD, CHAOTIC, AGGRESSIVE, SNEAKY]

@export var id: StringName
@export var label: String
## Multiplies how far away the cat notices the player.
@export var detection_multiplier: float = 1.0
## How hard it runs when it does; scaled further by how close the player is.
@export var flee_intensity: float = 1.0
## Each time it reconsiders while nervous, the chance it walks TOWARD the player instead.
@export var approach_chance: float = 0.0
## How long between its decisions, seconds (randomised x0.7-1.3 each time).
@export var decision_interval: float = 1.5
## Spread of its flight heading, radians (applied at a quarter, as in 2D).
@export var jitter: float = 0.0
@export var wander_speed_multiplier: float = 1.0
## After a stretch of wandering, the chance it sits down instead of wandering on.
@export var idle_chance: float = 0.2
@export var seeks_cover: bool = false
## 2D flight: speed falls off with distance from the player, and stamina recovers while
## it is not running. Off for SLICE_DEFAULT, which flees flat out and recovers only by
## tiring.
@export var proximity_panic: bool = true
## Explicit idle and wander durations, seconds; zero means use decision_interval.
@export var idle_time := Vector2.ZERO
@export var wander_time := Vector2.ZERO

static var _table: Dictionary = {}

static func of(personality_id: StringName) -> CatPersonality:
	if _table.is_empty():
		_build()
	return _table.get(personality_id, _table[SLICE_DEFAULT])

static func _make(pid: StringName, label: String, detection: float, intensity: float, approach: float,
		interval_ms: float, jitter: float, wander_mult: float, idle: float, cover: bool) -> CatPersonality:
	var p := CatPersonality.new()
	p.id = pid
	p.label = label
	p.detection_multiplier = detection
	p.flee_intensity = intensity
	p.approach_chance = approach
	p.decision_interval = interval_ms / 1000.0
	p.jitter = jitter
	p.wander_speed_multiplier = wander_mult
	p.idle_chance = idle
	p.seeks_cover = cover
	return p

static func _build() -> void:
	# detection, flee intensity, approach, decision ms, jitter, wander x, idle, cover — 2D.
	_table[LAZY] = _make(LAZY, "Lazy", 0.5, 0.35, 0.05, 2600.0, 0.4, 0.45, 0.62, false)
	_table[CURIOUS] = _make(CURIOUS, "Curious", 0.85, 0.7, 0.38, 1500.0, 0.5, 0.8, 0.2, false)
	_table[COWARD] = _make(COWARD, "Coward", 1.85, 1.0, 0.0, 1100.0, 0.35, 0.9, 0.15, true)
	_table[CHAOTIC] = _make(CHAOTIC, "Chaotic", 1.1, 0.85, 0.18, 520.0, 1.9, 1.25, 0.08, false)
	_table[AGGRESSIVE] = _make(AGGRESSIVE, "Bold", 1.25, 0.45, 0.6, 1200.0, 0.3, 1.0, 0.1, false)
	_table[SNEAKY] = _make(SNEAKY, "Sneaky", 1.5, 0.95, 0.05, 1400.0, 0.7, 0.7, 0.3, true)
	var slice := _make(SLICE_DEFAULT, "Slice", 1.0, 1.0, 0.0, 1500.0, 0.0, 1.0, 1.0, false)
	slice.proximity_panic = false
	slice.idle_time = Vector2(0.7, 2.1)
	slice.wander_time = Vector2(1.1, 2.8)
	_table[SLICE_DEFAULT] = slice

func idle_duration(rng_value: float) -> float:
	if idle_time != Vector2.ZERO:
		return lerpf(idle_time.x, idle_time.y, rng_value)
	return decision_interval * lerpf(0.7, 1.3, rng_value)

func wander_duration(rng_value: float) -> float:
	if wander_time != Vector2.ZERO:
		return lerpf(wander_time.x, wander_time.y, rng_value)
	return decision_interval * lerpf(0.7, 1.3, rng_value)
