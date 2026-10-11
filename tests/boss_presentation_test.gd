extends Node3D
## THE GREAT ONE — presentation layer.
##
## Checks what can be checked headless about the chase clip, head tracking, cheek lag and
## the idle ear twitch: that each is wired to the right state and that none of them reaches
## into gameplay. Whether they LOOK right is for a person with the editor open.

const BOSS := preload("res://scenes/entities/great_one.tscn")

enum Phase { CHASE, TRACK_SIDE, TRACK_BEHIND, SWIPE, TWITCH, DONE }

var checks: int = 0
var failures: int = 0

var _phase: Phase = Phase.CHASE
var _frames: int = 0
var _world: Node3D
var _boss: Node
var _model: GreatOneModel
var _player: Node3D

# chase
var _chase_frame := -1
var _hips_lo := Vector3(INF, INF, INF)
var _hips_hi := Vector3(-INF, -INF, -INF)
var _back_to_idle := false
# swipe
var _swipe_frame := -1
var _locked := 0.0
var _weight_seen_during_swipe := 0.0
var _tracking_seen_during_swipe := 0.0
var _yaw_drift := 0.0
var _twitch_during_swipe := false
var _resumed := false
# twitch
var _snapshot := {}
var _ear_before := Quaternion.IDENTITY
## Bone rotations captured in Skeleton3D.skeleton_updated, where the pose INCLUDES the
## modifiers. In Godot 4.3+ a modifier's result is reverted after it is applied, so a read
## from _physics_process sees the clip alone; this is the only place the layer shows.
var _modified := {}

func check(name: String, condition: bool, detail: String = "") -> void:
	checks += 1
	if not condition:
		failures += 1
	print("  [%s] %s%s" % ["PASS" if condition else "FAIL", name,
		("   " + detail) if detail != "" else ""])

func _ready() -> void:
	print("=== THE GREAT ONE — PRESENTATION ===")
	_new_world(Vector3(0, 0, -12.0), true)

func _new_world(player_at: Vector3, with_boss: bool) -> void:
	if _world != null:
		_world.queue_free()
	_world = Node3D.new()
	add_child(_world)
	_player = Node3D.new()
	_player.add_to_group("player")
	_world.add_child(_player)
	_player.global_position = player_at
	_boss = null
	if with_boss:
		_boss = BOSS.instantiate()
		_world.add_child(_boss)
		_model = _boss.get_node("ModelRoot/GreatOneModel")
	else:
		_model = GreatOneModel.new()
		_world.add_child(_model)
	_model._skeleton.skeleton_updated.connect(_on_skeleton_updated)
	_frames = 0

func _on_skeleton_updated() -> void:
	var sk := _model._skeleton
	for bone in ["Head", "Ear_L"]:
		_modified[bone] = sk.get_bone_global_pose(sk.find_bone(bone)).basis.get_rotation_quaternion()

func _physics_process(_delta: float) -> void:
	_frames += 1
	match _phase:
		Phase.CHASE: _chase()
		Phase.TRACK_SIDE: _track(Vector3(8.0, 0, 0), "beside", Phase.TRACK_BEHIND, Vector3(0, 0, 8.0))
		Phase.TRACK_BEHIND: _track(Vector3(0, 0, 8.0), "behind", Phase.SWIPE, Vector3.ZERO)
		Phase.SWIPE: _swipe()
		Phase.TWITCH: _twitch()

# --- chase -------------------------------------------------------------------------------

func _chase() -> void:
	if _chase_frame < 0 and _model.current_state() == BossModel.STATE_CHASE:
		_chase_frame = _frames
	if _chase_frame > 0 and _frames > _chase_frame + 20 and _frames <= _chase_frame + 80:
		# In place: Hips, in the skeleton's own space, may only rise and fall.
		var sk := _model._skeleton
		var hips := sk.get_bone_global_pose(sk.find_bone("Hips")).origin
		_hips_lo = _hips_lo.min(hips)
		_hips_hi = _hips_hi.max(hips)
	if _chase_frame > 0 and _frames == _chase_frame + 80:
		check("chase_state asks the model for chase, and the chase clip plays",
			_model.current_state() == BossModel.STATE_CHASE
			and _model._anim.current_animation == BossModel.STATE_CHASE,
			"state %s, clip %s" % [_model.current_state(), _model._anim.current_animation])
		var spread := _hips_hi - _hips_lo
		check("the chase clip is in place: no horizontal travel, only a bob",
			spread.x < 0.001 and spread.z < 0.001 and spread.y > 0.02,
			"hips moved x %.4f  z %.4f  y %.3f m" % [spread.x, spread.z, spread.y])
		var velocity: Vector3 = _boss.velocity
		var speed := Vector2(velocity.x, velocity.z).length()
		check("chase speed is GreatOne.drive()'s, not the clip's",
			absf(speed - float(_boss.phase_speed())) < 0.05,
			"%.2f m/s, phase speed %.2f" % [speed, _boss.phase_speed()])
		_player.global_position = _boss.global_position + Vector3(0, 0, -4.0)
	if _chase_frame > 0 and _frames > _chase_frame + 80 and not _back_to_idle \
			and _model.current_state() == BossModel.STATE_IDLE:
		_back_to_idle = true
		check("in range again, the model is back to idle", true)
		_phase = Phase.TRACK_SIDE
		_new_world(Vector3(8.0, 0, 0), false)
	if _frames > 60 * 12 and not _back_to_idle:
		check("the boss chases and returns to idle", false, "state %s" % _model.current_state())
		_finish()

# --- head tracking ------------------------------------------------------------------------

func _track(_at: Vector3, label: String, next: Phase, next_player: Vector3) -> void:
	if _frames != 90:
		return
	var layer := _model._layer
	var applied := layer.applied_tracking()
	# The head as drawn (with the layer) against the head as the clip alone poses it.
	var sk := _model._skeleton
	var clip_only := sk.get_bone_global_pose(sk.find_bone("Head")).basis.get_rotation_quaternion()
	var drawn: Quaternion = _modified.get("Head", clip_only)
	var turned := rad_to_deg(clip_only.angle_to(drawn))
	check("the head is actually turned toward the player %s, within the limits" % label,
		turned > 15.0 and turned <= rad_to_deg(GreatOnePoseLayer.MAX_YAW + GreatOnePoseLayer.MAX_PITCH) + 1.0,
		"head turned %.1f deg from the clip's pose" % turned)
	check("head tracking is limited with the player %s" % label,
		absf(applied.x) <= GreatOnePoseLayer.MAX_YAW + 1e-4
		and absf(applied.y) <= GreatOnePoseLayer.MAX_PITCH + 1e-4
		and absf(applied.x) > GreatOnePoseLayer.MAX_YAW * 0.9,
		"yaw %.1f deg (limit %.0f), pitch %.1f deg (limit %.0f)" % [rad_to_deg(applied.x),
			rad_to_deg(GreatOnePoseLayer.MAX_YAW), rad_to_deg(applied.y), rad_to_deg(GreatOnePoseLayer.MAX_PITCH)])
	if next == Phase.SWIPE:
		_phase = Phase.SWIPE
		_new_world(Vector3(0, 0, -4.8), true)
	else:
		_phase = next
		_new_world(next_player, false)

# --- PawSwipe: tracking lets go, attack_yaw stays put --------------------------------------

func _swipe() -> void:
	var state: String = _boss.current_state_name()
	if _swipe_frame < 0 and state == "paw_swipe":
		_swipe_frame = _frames
		_locked = _boss.attack_yaw
	if _swipe_frame < 0:
		if _frames > 60 * 8:
			check("the boss starts a swipe", false)
			_finish()
		return
	var since := _frames - _swipe_frame
	if since == 8:
		# Walk round the boss during the wind-up; nothing may follow.
		_player.global_position = Vector3(4.8, 0, 0)
	if since == 10:
		_model._layer.force_twitch(0)
		_twitch_during_swipe = _model._layer.is_twitching()
	if state == "paw_swipe" and since >= 20:
		var layer := _model._layer
		_weight_seen_during_swipe = maxf(_weight_seen_during_swipe, layer.tracking_weight())
		_tracking_seen_during_swipe = maxf(_tracking_seen_during_swipe, layer.applied_tracking().length())
		_yaw_drift = maxf(_yaw_drift, absf(angle_difference(_boss.attack_yaw, _locked)))
		_twitch_during_swipe = _twitch_during_swipe or layer.is_twitching()
	if state == "paw_swipe" and since == 50:
		check("during the swipe the model faces the locked attack direction",
			absf(angle_difference(_model.rotation.y, _locked)) < deg_to_rad(3.0),
			"%.1f deg off" % rad_to_deg(absf(angle_difference(_model.rotation.y, _locked))))
	if state == "idle" and not _resumed:
		_resumed = true
		check("head tracking lets go for the whole swipe",
			_weight_seen_during_swipe < 1e-3 and _tracking_seen_during_swipe < 1e-3,
			"max weight %.3f, max head turn %.3f rad" % [_weight_seen_during_swipe, _tracking_seen_during_swipe])
		check("presentation never moves attack_yaw, though the player walked round",
			_yaw_drift < 1e-6, "drift %.6f rad" % _yaw_drift)
		check("no ear twitch over an attack", not _twitch_during_swipe)
	if _resumed and state == "idle" and since > 0 and _model._layer.tracking_weight() > 0.5:
		check("after the swipe, head tracking comes back", true)
		_phase = Phase.TWITCH
		_new_world(Vector3(0, 0, -4.8), true)

# --- idle ear twitch changes nothing but an ear ------------------------------------------

func _twitch() -> void:
	var sk := _model._skeleton
	var ear := sk.find_bone("Ear_L")
	if _frames == 30:
		_snapshot = _gameplay()
		_ear_before = _modified.get("Ear_L", sk.get_bone_global_pose(ear).basis.get_rotation_quaternion())
		_model._layer.force_twitch(0)
	if _frames == 30 + 10:
		var now: Quaternion = _modified.get("Ear_L", Quaternion.IDENTITY)
		var moved := rad_to_deg(_ear_before.angle_to(now))
		var after := _gameplay()
		var same := true
		for key in _snapshot:
			if str(_snapshot[key]) != str(after[key]):
				same = false
		check("the idle ear twitch moves the ear", moved > 4.0, "%.1f deg" % moved)
		check("and changes no gameplay state or transform", same,
			"" if same else "before %s, after %s" % [_snapshot, after])
		_finish()

func _gameplay() -> Dictionary:
	var hitbox: Node3D = _boss.get_node("PawAttackArea")
	var telegraph: Node3D = _boss.get_node("TelegraphDecal")
	return {
		"state": _boss.current_state_name(),
		"position": _boss.global_position.snapped(Vector3.ONE * 1e-4),
		"velocity": _boss.velocity.snapped(Vector3.ONE * 1e-4),
		"body_basis": _boss.global_transform.basis,
		"attack_yaw": snappedf(_boss.attack_yaw, 1e-6),
		"hitbox": hitbox.global_transform,
		"telegraph": telegraph.global_transform,
		"hp": _boss.get_node("Health").hp,
	}

func _finish() -> void:
	_phase = Phase.DONE
	set_physics_process(false)
	print("\n=================================")
	print("checks: %d    failures: %d" % [checks, failures])
	print("RESULT: %s" % ("ALL PASS" if failures == 0 else "FAILURES PRESENT"))
	print("=================================")
	TestExit.quit(get_tree(), 0 if failures == 0 else 1)
