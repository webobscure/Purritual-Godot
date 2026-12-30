class_name GreatOnePoseLayer
extends SkeletonModifier3D
## Small, continuous life layered over THE GREAT ONE's clips, after they are applied.
##
##   head tracking   Neck and Head turn toward the player, within limits, in idle and
##                   chase only. During a PawSwipe, a hit or the defeat the layer lets
##                   go and the clip alone shows the boss — so the head can never look
##                   somewhere the locked attack direction says it is not.
##   cheek lag       the mane's cheeks swing a little behind a turn, and once when a
##                   swipe is released: a damped spring, one soft overshoot, not jelly.
##   ear twitch      rarely, in idle only, one ear flicks.
##
## Presentation only. This writes bone poses on the model's own skeleton and nothing
## else: no gameplay node, no body or model transform, no attack direction. It reads the
## player's position and the state the model was last asked to show, never the reverse.
##
## Every rotation is built in skeleton space — up is +Y, the model faces +Z there — and
## converted into each bone's local frame, so it does not depend on how the glTF export
## oriented the bones' own axes.

const TRACK_STATES: Array[String] = [BossModel.STATE_IDLE, BossModel.STATE_CHASE]
const MAX_YAW := deg_to_rad(25.0)
const MAX_PITCH := deg_to_rad(12.0)
const NECK_SHARE := 0.4
const TRACK_RESPONSE := 5.0          # how quickly the head settles on a new aim, 1/s
const TRACK_FADE_S := 0.25           # blend in and out of tracking
const AIM_HEIGHT := 1.0              # look at the player's chest, not their feet

const CHEEK_STIFFNESS := 70.0
const CHEEK_DAMPING := 13.0          # a little under critical (16.7): one soft overshoot
const CHEEK_LAG := 0.07              # rad of lag per rad/s of turning
const CHEEK_MAX := deg_to_rad(7.0)
const CHEEK_RELEASE_KICK := 1.4      # rad/s, once, on a swipe's release

const TWITCH_MIN_S := 6.0
const TWITCH_MAX_S := 12.0
const TWITCH_S := 0.35
const TWITCH_ANGLE := deg_to_rad(14.0)

var model: Node3D                    ## the GreatOneModel; set by it
const StandingGait := preload("res://scripts/great_one/great_one_standing_gait.gd")
var _standing_gait: RefCounted
var _standing_failed := false

var _neck := -1
var _head := -1
var _cheeks: Array[int] = []
var _ears: Array[int] = []
var _track_weight := 0.0
var _yaw := 0.0
var _pitch := 0.0
var _cheek_angle := 0.0
var _cheek_speed := 0.0
var _last_model_yaw := 0.0
var _last_state := ""
var _twitch_left := 0.0
var _twitch_ear := 0
var _next_twitch := 8.0
var _rng := RandomNumberGenerator.new()

func _ready() -> void:
	_rng.randomize()
	_next_twitch = _rng.randf_range(TWITCH_MIN_S, TWITCH_MAX_S)

func _skeleton_changed(_old: Skeleton3D, _new: Skeleton3D) -> void:
	_resolve()

func _resolve() -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	_neck = sk.find_bone("Neck")
	_head = sk.find_bone("Head")
	_cheeks = [sk.find_bone("Cheek_L"), sk.find_bone("Cheek_R")]
	_ears = [sk.find_bone("Ear_L"), sk.find_bone("Ear_R")]

func _process_modification_with_delta(delta: float) -> void:
	var sk := get_skeleton()
	if sk == null or model == null:
		return
	if _head < 0:
		_resolve()
	var state: String = model.current_state()
	# Only the accepted native standing rig uses measured four-chain
	# contact. Old 25-bone fallback retains its exact original pose layer.
	if model._using_standing and not model._freed_visual and model.is_visible_in_tree() and not _standing_failed:
		if _standing_gait == null:
			_standing_gait = StandingGait.new()
			if not _standing_gait.initialize(sk, model):
				_standing_failed = true
				push_error("GreatOne standing native skin/rig invalid: %s" % str(_standing_gait.kin.errors))
		if not _standing_failed:
			_standing_gait.step(model, state, delta, is_instance_valid(model._walking_body), model._walking_body)
	_track(sk, state, delta)
	_cheek_secondary(sk, state, delta)
	_twitch(sk, state, delta)
	_last_state = state

# --- head tracking ------------------------------------------------------------------------

func _track(sk: Skeleton3D, state: String, delta: float) -> void:
	var want := 1.0 if state in TRACK_STATES else 0.0
	_track_weight = move_toward(_track_weight, want, delta / TRACK_FADE_S)

	var target_yaw := 0.0
	var target_pitch := 0.0
	var player := model.get_tree().get_first_node_in_group("player") as Node3D
	if player != null:
		var aim := sk.global_transform.affine_inverse() * (player.global_position + Vector3.UP * AIM_HEIGHT)
		var to := aim - sk.get_bone_global_pose(_head).origin
		var flat := Vector2(to.x, to.z).length()
		if flat > 0.01:
			target_yaw = clampf(atan2(to.x, to.z), -MAX_YAW, MAX_YAW)
			target_pitch = clampf(atan2(-to.y, flat), -MAX_PITCH, MAX_PITCH)
	var k := 1.0 - exp(-TRACK_RESPONSE * delta)
	_yaw = lerpf(_yaw, target_yaw, k)
	_pitch = lerpf(_pitch, target_pitch, k)

	var yaw := _yaw * _track_weight
	var pitch := _pitch * _track_weight
	if absf(yaw) < 1e-5 and absf(pitch) < 1e-5:
		return
	for pair in [[_neck, NECK_SHARE], [_head, 1.0 - NECK_SHARE]]:
		var share: float = pair[1]
		var turn := Quaternion(Vector3.UP, yaw * share) * Quaternion(Vector3.RIGHT, pitch * share)
		_rotate_in_skeleton_space(sk, pair[0], turn)

## The yaw and pitch the head is actually being turned by right now, after the limits and
## the fade. For tests.
func applied_tracking() -> Vector2:
	return Vector2(_yaw, _pitch) * _track_weight

func tracking_weight() -> float:
	return _track_weight

# --- cheeks -------------------------------------------------------------------------------

func _cheek_secondary(sk: Skeleton3D, state: String, delta: float) -> void:
	var model_yaw := model.rotation.y
	var turn_rate := angle_difference(_last_model_yaw, model_yaw) / maxf(delta, 1e-4)
	_last_model_yaw = model_yaw
	if state == BossModel.STATE_RELEASE and _last_state != BossModel.STATE_RELEASE:
		_cheek_speed += CHEEK_RELEASE_KICK
	var target := clampf(-turn_rate * CHEEK_LAG, -CHEEK_MAX, CHEEK_MAX)
	var accel := CHEEK_STIFFNESS * (target - _cheek_angle) - CHEEK_DAMPING * _cheek_speed
	_cheek_speed += accel * delta
	_cheek_angle = clampf(_cheek_angle + _cheek_speed * delta, -CHEEK_MAX, CHEEK_MAX)
	if absf(_cheek_angle) < 1e-5:
		return
	for bone in _cheeks:
		_rotate_in_skeleton_space(sk, bone, Quaternion(Vector3.UP, _cheek_angle))

# --- ear twitch ---------------------------------------------------------------------------

func _twitch(sk: Skeleton3D, state: String, delta: float) -> void:
	if state != BossModel.STATE_IDLE:
		# Never over an attack, a hit or the defeat; those clips pose the ears.
		_twitch_left = 0.0
		return
	if _twitch_left <= 0.0:
		_next_twitch -= delta
		if _next_twitch <= 0.0:
			force_twitch(_rng.randi_range(0, 1))
		return
	_twitch_left = maxf(0.0, _twitch_left - delta)
	var envelope := sin((1.0 - _twitch_left / TWITCH_S) * PI)
	_rotate_in_skeleton_space(sk, _ears[_twitch_ear], Quaternion(Vector3.RIGHT, TWITCH_ANGLE * envelope))

## Starts a twitch now, if the boss is idle; outside idle it does nothing, since a twitch
## must never land over an attack, a hit or the defeat. The layer calls it on its own
## timer; tests call it directly.
func force_twitch(ear: int) -> void:
	if model == null or model.current_state() != BossModel.STATE_IDLE:
		return
	_twitch_ear = clampi(ear, 0, 1)
	_twitch_left = TWITCH_S
	_next_twitch = _rng.randf_range(TWITCH_MIN_S, TWITCH_MAX_S)

func is_twitching() -> bool:
	return _twitch_left > 0.0

# --- helpers ------------------------------------------------------------------------------

## Rotates a bone about its own origin by `turn`, given in skeleton space.
func _rotate_in_skeleton_space(sk: Skeleton3D, bone: int, turn: Quaternion) -> void:
	if bone < 0:
		return
	var parent := sk.get_bone_parent(bone)
	var parent_rot := Quaternion.IDENTITY
	if parent >= 0:
		parent_rot = sk.get_bone_global_pose(parent).basis.get_rotation_quaternion()
	var local := sk.get_bone_pose_rotation(bone)
	sk.set_bone_pose_rotation(bone, (parent_rot.inverse() * turn * parent_rot * local).normalized())
