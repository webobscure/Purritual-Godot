class_name BlessingRules
extends RefCounted
## The Ritual Blessings' numbers (Stage D1, decided in D1-A / D1-B), and the one question
## every place they act asks: how many levels of it this run has. Index = level (0 = none).

## Normal reaction duration and the once-per-cat Patient Pilgrim opening.
const CAT_ALERT_S := 0.18
const PATIENT_ALERT_S := 0.60

const SCENT_COUNT: Array[int] = [0, 2, 3]
const SCENT_SECONDS: Array[float] = [0.0, 6.0, 9.0]
const SCENT_RADIUS_M := 30.0
## PURRING SNARE level 2: a tired cat stays tired this long (Balance.CAT_TIRED_MS otherwise).
const SNARE_TIRED_MS := 2800.0
const HEAVY_RADIUS_M: Array[float] = [0.0, 6.0, 8.0]
const HEAVY_STUN_S: Array[float] = [0.0, 0.6, 1.0]
const CONSECRATED_RADIUS_M := 6.0
const CONSECRATED_SLOW := 0.4              # 40 % slower
const CONSECRATED_SECONDS: Array[float] = [0.0, 4.0, 6.0]
const SALT_RADIUS_M: Array[float] = [0.0, 8.0, 10.0]
const BELL_SLOW := 0.3                     # a thief with a cat, 30 % slower
const BELL_HOLD_S := 6.0                   # level 2: hold time instead of 12 s

static func level(id: StringName) -> int:
	return RunState.blessings.level_of(id) if RunState.blessings != null else 0

static func at(table: Array, id: StringName):
	return table[mini(level(id), table.size() - 1)]

## How long a cat that has just tired stays tired.
static func tired_ms() -> float:
	return SNARE_TIRED_MS if level(BlessingRegistry.PURRING_SNARE) >= 2 else Balance.CAT_TIRED_MS

## Natural noticing only; the cat owns the per-identity used flag.
static func patient_alert_enabled() -> bool:
	return RunState.mode == RunState.Mode.RUN and level(BlessingRegistry.PATIENT_PILGRIM) > 0
