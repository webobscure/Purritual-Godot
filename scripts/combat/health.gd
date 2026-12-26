class_name Health
extends Node
## Hit points plus invulnerability window. Deliberately a plain Node with no knowledge of
## meshes, animations or who is attacking — so a model swap can never affect survivability.

## Value-only provenance at acceptance, before a damaged/died listener can end the run.
## A generic, unannotated hit is still a real wound, not the previous attacker's hit.
signal wound_accepted(attacker_id: StringName, kind: StringName, attack_run: int)
signal damaged(amount: int, remaining: int, source: Node)
signal healed(amount: int, remaining: int)
signal died

@export var max_hp: int = 10
@export var invulnerable_ms: float = 0.0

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
func apply_damage(amount: int, source: Node = null) -> bool:
	return apply_described_damage(amount, source, &"", &"unattributed", -1)

## Same health gate and signal contract; attack sites supply stable, untranslated values.
func apply_described_damage(amount: int, source: Node, attacker_id: StringName, kind: StringName, attack_run: int) -> bool:
	if not is_alive() or is_invulnerable() or amount <= 0:
		return false
	hp = maxi(0, hp - amount)
	_invuln_left = invulnerable_ms
	wound_accepted.emit(attacker_id, kind, attack_run)
	damaged.emit(amount, hp, source)
	if hp == 0:
		died.emit()
	return true

## Grant i-frames without taking damage — used by the dash.
func grant_invulnerability(milliseconds: float) -> void:
	_invuln_left = maxf(_invuln_left, milliseconds)

func heal(amount: int) -> void:
	if not is_alive() or amount <= 0:
		return
	hp = mini(max_hp, hp + amount)
	healed.emit(amount, hp)
