extends RefCounted
## A scene-local result captured exactly once by LevelFlow before announcing a terminal state.
## Value fields only: independent of the lifetime of the boss, ledger and route controller.
var outcome: StringName
var elapsed_ms: int
var district_id: StringName
var offerings: int
var manual_deliveries: int
var boss_id: StringName
var run_seed: int
var run_mode: int
## Last accepted hit. Empty kind means this run ended unhurt. IDs outlive all actors.
var last_attacker: StringName
var last_wound: StringName
## Captured in the terminal transition, before any victory choreography.
var report_line: String
