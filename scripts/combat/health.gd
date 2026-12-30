class_name Health
extends Node
## Hit points plus invulnerability window. Deliberately a plain Node with no knowledge of
## meshes, animations or who is attacking — so a model swap can never affect survivability.

## Value-only provenance at acceptance, before a damaged/died listener can end the run.
## A generic, unannotated hit is still a real wound, not the previous attacker's hit.
signal wound_accepted(attacker_id: StringName, kind: StringName, attack_run: int)
## Optional default impact feedback. A fan or sweep may own a shared impact
## across receivers. Every accepted wound still emits damaged independently.
signal default_impact(amount: int)
signal damaged(amount: int, remaining: int, source: Node)
## Amount stopped by an accepted hit's target-side modifier, not a rejected hit.
signal damage_mitigated(saved: int)
signal healed(amount: int, remaining: int)
signal died

@export var max_hp: int = 10
@export var invulnerable_ms: float = 0.0

## Optional target-owned pure rule (amount, world impact origin) -> damage.
## Untouched on rejected hits; all other Health users keep the same gate.
var damage_modifier: Callable
var hp: int
var _invuln_left: float = 0.0

func _ready() -> void:
	hp = max_hp

## I-frames run on game time (Stage D0): physics ticks, whose delta Engine.time_scale already
## scales (a hit-stop slows them with everything else) and which stop while the tree is
## paused (a pause never spends them). Frame time would make them depend on the frame rate.
func _physics_process(delta: float) -> void:
	if _invuln_left > 0.0:
		_invuln_left = maxf(0.0, _invuln_left - delta * 1000.0)

func is_alive() -> bool:
	return hp > 0

func is_invulnerable() -> bool:
	return _invuln_left > 0.0

func fraction() -> float:
	return 0.0 if max_hp <= 0 else clampf(float(hp) / float(max_hp), 0.0, 1.0)

## Returns true when the hit actually landed. Callers use the return value rather than
## assuming, so i-frames cannot be bypassed by an attack that forgot to check.
func apply_damage(amount: int, source: Node = null, origin: Vector3 = Vector3.INF, default_feedback := true) -> bool:
	return apply_damage_amount(amount, source, origin, default_feedback) > 0

## Same health gate and signal contract; attack sites supply stable, untranslated values.
func apply_described_damage(amount: int, source: Node, attacker_id: StringName, kind: StringName, attack_run: int, origin: Vector3 = Vector3.INF) -> bool:
	return apply_described_damage_amount(amount, source, attacker_id, kind, attack_run, origin) > 0

## The accepted amount is returned as a value, not mutable "last damage" state
## which could be overwritten by a synchronous secondary wound.
func apply_damage_amount(amount: int, source: Node = null, origin: Vector3 = Vector3.INF, default_feedback := true) -> int:
	return apply_described_damage_amount(amount, source, &"", &"unattributed", -1, origin, default_feedback)

func apply_described_damage_amount(amount: int, source: Node, attacker_id: StringName, kind: StringName, attack_run: int, origin: Vector3 = Vector3.INF, default_feedback := true) -> int:
	if not is_alive() or is_invulnerable() or amount <= 0:
		return 0
	var actual := amount
	if damage_modifier.is_valid():
		if not origin.is_finite() and is_instance_valid(source) and source is Node3D:
			origin = (source as Node3D).global_position
		actual = clampi(int(damage_modifier.call(amount, origin)), 1, amount)
	hp = maxi(0, hp - actual)
	_invuln_left = invulnerable_ms
	wound_accepted.emit(attacker_id, kind, attack_run)
	if actual < amount:
		damage_mitigated.emit(amount - actual)
	if default_feedback:
		default_impact.emit(actual)
	damaged.emit(actual, hp, source)
	if hp == 0:
		died.emit()
	return actual

## Grant i-frames without taking damage — used by the dash.
func grant_invulnerability(milliseconds: float) -> void:
	_invuln_left = maxf(_invuln_left, milliseconds)

func heal(amount: int) -> void:
	if not is_alive() or amount <= 0:
		return
	hp = mini(max_hp, hp + amount)
	healed.emit(amount, hp)
