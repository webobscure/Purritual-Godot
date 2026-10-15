class_name CatchFeedback
extends Node3D
## How the catch reads (Stage D5-A). Presentation only: it asks the player which cat a
## catch would go for and listens to what the catch decided; it never decides anything.
##
##   candidate   a thin warm ring under the one cat the interact key would catch now —
##               player.catch_candidate(), the catch's own target choice and eligibility
##   wind-up     the ring tightens onto the cat over the real wind-up time, brighter
##   caught      a bright ring bursts outward where the cat was taken
##   failed      a short ring by cause: escaped (a cold flicker where the cat was), out of
##               range (a dull ring that stays behind), lost / nothing in reach / the
##               player died (a small grey blip at the player's feet). One quiet tone,
##               spaced by AudioManager, so a held or mashed key does not spam it.
##
## Marks are decals on the ground: walls and trees in front of them hide them. Three
## decals, made once and reused; nothing is created per attempt.

## The player's catch outcomes (player.gd CATCH_*), by name.
const CAUGHT := &"caught"
const NO_TARGET := &"no_target"
const ESCAPED := &"escaped"
const OUT_OF_RANGE := &"out_of_range"
const LOST := &"lost"
const INTERRUPTED := &"interrupted"

const CANDIDATE_RADIUS := 0.42
const CANDIDATE := Color(1.0, 0.90, 0.66, 0.5)
const WINDUP_FROM := 0.62
const WINDUP_TO := 0.30
const WINDUP := Color(1.0, 0.74, 0.34, 0.85)
const FLASH_S := {
	CAUGHT: 0.24, ESCAPED: 0.32, OUT_OF_RANGE: 0.28,
	LOST: 0.18, NO_TARGET: 0.18, INTERRUPTED: 0.18,
}
const FLASH_COLOUR := {
	CAUGHT: Color(1.0, 0.95, 0.78, 1.0),
	ESCAPED: Color(0.56, 0.86, 1.0, 0.9),
	OUT_OF_RANGE: Color(0.78, 0.46, 0.26, 0.8),
	LOST: Color(0.62, 0.60, 0.66, 0.6),
	NO_TARGET: Color(0.62, 0.60, 0.66, 0.6),
	INTERRUPTED: Color(0.62, 0.60, 0.66, 0.6),
}

var player: Node3D

var _candidate: Decal
var _windup: Decal
var _flash: Decal
var _shown_on: Node3D = null
var _windup_target: Node3D = null
var _windup_total := 0.0
var _windup_left := 0.0
var _flash_kind: StringName = &""
var _flash_total := 0.0
var _flash_left := 0.0
var _flash_from := 0.3
var _flash_to := 0.7
var _t := 0.0

## The last outcome shown, and how many attempts were shown, for tests.
var last_outcome: StringName = &""
var outcomes_shown := 0

func _ready() -> void:
	top_level = true
	_candidate = _mark(GroundMark.ring(CANDIDATE_RADIUS, CANDIDATE, 0.9))
	_windup = _mark(GroundMark.ring(WINDUP_FROM, WINDUP, 1.2))
	_flash = _mark(GroundMark.ring(0.5, Color.WHITE, 1.8))
	player.catch_started.connect(_on_started)
	player.catch_resolved.connect(_on_resolved)

func _mark(decal: Decal) -> Decal:
	decal.size.y = 0.3
	decal.visible = false
	add_child(decal)
	return decal

## The cat the candidate ring is under, or null. For tests.
func indicator_target() -> Node3D:
	return _shown_on if _candidate.visible else null

func is_winding() -> bool:
	return _windup.visible

func is_flashing() -> bool:
	return _flash.visible

func _on_started(target: Node3D, windup_ms: float) -> void:
	_windup_target = target
	_windup_total = maxf(windup_ms / 1000.0, 0.0001)
	_windup_left = _windup_total
	_windup.visible = windup_ms > 0.0 and is_instance_valid(target)
	_candidate.visible = false
	AudioManager.play("catch_reach")

func _on_resolved(target: Node3D, outcome: StringName) -> void:
	_windup.visible = false
	_windup_target = null
	last_outcome = outcome
	outcomes_shown += 1
	var at: Vector3 = player.global_position + (-player.model_root.global_transform.basis.z) * 0.6
	_flash_from = 0.18
	_flash_to = 0.42
	if is_instance_valid(target) and outcome in [CAUGHT, ESCAPED, OUT_OF_RANGE]:
		at = target.global_position if outcome != CAUGHT else player.global_position
		_flash_from = 0.30 if outcome != CAUGHT else 0.4
		_flash_to = 0.80 if outcome == CAUGHT else 0.58
	_flash.global_position = Vector3(at.x, 0.0, at.z)
	_flash.modulate = FLASH_COLOUR.get(outcome, FLASH_COLOUR[LOST])
	_flash_kind = outcome
	_flash_total = float(FLASH_S.get(outcome, FLASH_S[LOST]))
	_flash_left = _flash_total
	_flash.visible = true
	if outcome != CAUGHT:
		AudioManager.play("catch_miss")

func _process(delta: float) -> void:
	_t += delta
	if _windup.visible:
		_windup_left = maxf(0.0, _windup_left - delta)
		if is_instance_valid(_windup_target):
			var u := 1.0 - _windup_left / _windup_total
			var r := lerpf(WINDUP_FROM, WINDUP_TO, u)
			_windup.size = Vector3(r * 2.0, 0.3, r * 2.0)
			_windup.global_position = Vector3(_windup_target.global_position.x, 0.0, _windup_target.global_position.z)
		else:
			_windup.visible = false
	if _flash.visible:
		_flash_left -= delta
		if _flash_left <= 0.0:
			_flash.visible = false
		else:
			var u := 1.0 - _flash_left / _flash_total
			var r := lerpf(_flash_from, _flash_to, sqrt(u))
			_flash.size = Vector3(r * 2.0, 0.3, r * 2.0)
			var a := float(FLASH_COLOUR.get(_flash_kind, FLASH_COLOUR[LOST]).a) * (1.0 - u)
			# An escape flickers: it was there, then it was not.
			if _flash_kind == ESCAPED and u < 0.7 and int(u * 8.0) % 2 == 1:
				a = 0.0
			_flash.modulate.a = a
	var cat: Node3D = null if _windup.visible else player.catch_candidate()
	_shown_on = cat
	_candidate.visible = cat != null
	if cat != null:
		_candidate.global_position = Vector3(cat.global_position.x, 0.0, cat.global_position.z)
		_candidate.modulate.a = CANDIDATE.a * (0.85 + 0.15 * sin(_t * 4.0))
