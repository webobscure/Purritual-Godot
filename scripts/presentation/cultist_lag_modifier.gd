class_name CultistLagModifier
extends SkeletonModifier3D
## Secondary motion for the player's cultist (Stage D12-B2, reworked in D12-B2.1, in the game
## since D12-B3):
## the scarf's three bones and the hood's tip trail the body's motion. No cloth simulation.
##
## Each scarf bone has its own damped spring, softer toward the tip, so the scarf bends from
## base to tip instead of swinging as one board: the base lifts with speed, the middle
## follows, the end hangs back down (gravity) and arrives last. A direction change reaches
## the base first and the tip a beat later; a stop lets the chain fall and settle with a
## small overshoot. A travelling wave runs base to tip and grows with speed. The total lift
## is capped so the scarf never stands out level.
##
## Presentation only: the owner feeds the body's velocity in the skeleton's own space
## (`body_velocity`) and its turn rate; nothing here reads or changes gameplay.

## The body's velocity, in the skeleton's space (+Z is the cultist's front).
var body_velocity := Vector3.ZERO
## The body's turn rate, rad/s (+ is a turn to the left seen from above).
var turn_rate: float = 0.0

const SCARF := ["scarf_1", "scarf_2", "scarf_3"]
## How much of the whole chain's lift each bone takes: the base lifts, the end droops.
const LIFT_SHARE := [0.70, 0.40, -0.25]
## Sideways swing per bone (cumulative down the chain).
const SWING_SHARE := [0.45, 0.35, 0.30]
## Springs, base to tip: the tip is softer (it lags and settles last).
const STIFFNESS := [46.0, 30.0, 18.0]
const DAMPING := [10.5, 7.0, 4.6]
## Lift of the whole chain at a full run (rad), and its cap.
const LIFT_PER_MS := 0.075
const LIFT_MAX := 0.42
const SWING_MAX := 0.42
const HOOD_STIFFNESS := 40.0
const HOOD_DAMPING := 8.0

var _bones: Dictionary = {}
var _pitch := [0.0, 0.0, 0.0]
var _pitch_v := [0.0, 0.0, 0.0]
var _roll := [0.0, 0.0, 0.0]
var _roll_v := [0.0, 0.0, 0.0]
var _hood := Vector2.ZERO
var _hood_v := Vector2.ZERO
var _t := 0.0

func _ready() -> void:
	active = true

func _process_modification_with_delta(delta: float) -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	if _bones.is_empty():
		for n in SCARF + ["hood_tip"]:
			_bones[n] = sk.find_bone(n)
	_t += delta
	var dt := minf(delta, 1.0 / 30.0)
	var forward := body_velocity.z
	var lateral := body_velocity.x
	var speed := Vector2(body_velocity.x, body_velocity.z).length()
	var run01 := clampf(speed / 6.0, 0.0, 1.0)
	# Moving in any direction lifts the scarf back from the way the body goes: forward speed
	# lifts it, sideways speed and turning swing it.
	var lift := clampf(maxf(forward, 0.0) * LIFT_PER_MS + absf(lateral) * LIFT_PER_MS * 0.5, -0.2, LIFT_MAX)
	var swing := clampf(-lateral * 0.07 - turn_rate * 0.10, -SWING_MAX, SWING_MAX)
	for i in 3:
		var wave := sin(_t * 12.0 - float(i) * 1.3) * (0.03 + 0.05 * float(i)) * run01
		var target_p: float = lift * LIFT_SHARE[i] + wave
		var target_r: float = swing * SWING_SHARE[i]
		_pitch_v[i] += (STIFFNESS[i] * (target_p - _pitch[i]) - DAMPING[i] * _pitch_v[i]) * dt
		_pitch[i] += _pitch_v[i] * dt
		_roll_v[i] += (STIFFNESS[i] * (target_r - _roll[i]) - DAMPING[i] * _roll_v[i]) * dt
		_roll[i] += _roll_v[i] * dt
		_rotate(sk, _bones[SCARF[i]], Vector3.RIGHT, _pitch[i])
		_rotate(sk, _bones[SCARF[i]], Vector3.BACK, _roll[i])
	# The hood's tip: a quarter of the lift, a third of the swing, its own spring.
	var hood_target := Vector2(lift * 0.35, swing * 0.35)
	_hood_v += (HOOD_STIFFNESS * (hood_target - _hood) - HOOD_DAMPING * _hood_v) * dt
	_hood += _hood_v * dt
	_rotate(sk, _bones["hood_tip"], Vector3.RIGHT, _hood.x)
	_rotate(sk, _bones["hood_tip"], Vector3.BACK, _hood.y)

## Rotates `bone` about a skeleton-space axis through its own head, on top of its pose.
func _rotate(sk: Skeleton3D, bone: int, axis: Vector3, angle: float) -> void:
	if bone < 0 or absf(angle) < 1e-5:
		return
	var parent := sk.get_bone_parent(bone)
	var p := Quaternion.IDENTITY if parent < 0 else sk.get_bone_global_pose(parent).basis.get_rotation_quaternion()
	var r := Quaternion(axis.normalized(), angle)
	var local := sk.get_bone_pose_rotation(bone)
	sk.set_bone_pose_rotation(bone, (p.inverse() * r * p) * local)

## The chain's lag, for tests: x = total lift (rad), y = total swing (rad).
func lag() -> Vector2:
	return Vector2(_pitch[0] + _pitch[1] + _pitch[2], _roll[0] + _roll[1] + _roll[2])

## Each bone's own lift (rad), base to tip, for tests.
func lifts() -> Array:
	return _pitch.duplicate()
