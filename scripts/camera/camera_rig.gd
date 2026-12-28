extends Node3D
## Stylized top-down / three-quarter action camera.
##
## The rig sits AT the look target and the camera booms away from it, so whatever the rig
## follows is what ends up in the middle of the screen.
##
## This is the fix for the framing bug found after the readability pass: the rig used to be
## placed at `height` while the camera aimed at the rig's own origin, which meant the
## screen centre was a point 11.6 m above the player's head and the player was pushed
## toward the bottom edge. `height` and `distance` now describe the camera's offset FROM
## the target, which is what they always read as.
##
## Deliberately fixed orientation — it never rotates, which is what preserves the 2D
## game's readability and rules out the spinning-camera kind of motion sickness.

@export_group("Framing")
## Camera offset above the look target.
@export var height: float = 11.6:
	set(v):
		height = v
		if is_inside_tree(): _apply_rig()
## Camera offset behind the look target, on the ground plane.
@export var distance: float = 13.2:
	set(v):
		distance = v
		if is_inside_tree(): _apply_rig()
## When true the down-angle is derived from height/distance so the target lands dead
## centre. Turn it off to dial the angle by hand, accepting that the target drifts off
## centre as a result.
@export var auto_pitch: bool = true:
	set(v):
		auto_pitch = v
		if is_inside_tree(): _apply_rig()
## Manual down-angle, used only when `auto_pitch` is off. Also reports the angle the rig
## is actually using, for reference.
@export_range(20.0, 70.0, 0.5) var pitch_degrees: float = 37.0:
	set(v):
		pitch_degrees = v
		if is_inside_tree(): _apply_rig()
@export_range(30.0, 80.0, 1.0) var fov: float = 46.0:
	set(v):
		fov = v
		if is_inside_tree(): _apply_rig()
## The rig tracks this height off the ground — roughly the player's chest, so the centre
## of the screen sits on the character rather than on their feet.
@export var focus_height: float = 1.05
## Pushes the target slightly below the geometric centre, which leaves more room ahead of
## the player. 0 = dead centre.
@export_range(0.0, 0.25, 0.005) var below_centre: float = 0.06

@export_group("Follow")
@export_range(1.0, 14.0, 0.1) var follow_smoothing: float = 4.2
## The target can drift this far before the rig reacts at all. Stops micro-movements
## jittering the whole scene.
@export_range(0.0, 3.0, 0.05) var dead_zone: float = 0.5
## How far the view leads the player's motion, in metres at full speed.
@export_range(0.0, 5.0, 0.1) var look_ahead: float = 1.8
@export_range(0.5, 8.0, 0.1) var look_ahead_smoothing: float = 2.6

@export_group("Boss framing")
## Extra pull-back once the fight starts, so a 6 m cat and the player both fit.
@export var boss_extra_height: float = 7.4
@export var boss_extra_distance: float = 8.6
@export_range(0.5, 6.0, 0.1) var boss_frame_smoothing: float = 1.4
## How far the fight's framing leans from the player toward the boss.
## Applied ONLY during BOSS_SUMMON and BOSS_FIGHT — never while hunting.
@export_range(0.0, 1.0, 0.05) var boss_bias: float = 0.34
## How quickly the summon pans from the player across to the pit.
@export_range(0.2, 4.0, 0.05) var summon_pan_smoothing: float = 1.1

@export_group("Showcase")
## How quickly the rig moves and zooms onto a showcased point, and back to the player
## when it lets go. Faster than the fight's framing: a showcase is a beat, not a drift.
@export_range(1.0, 12.0, 0.1) var showcase_smoothing: float = 5.0

@export_group("Shake")
@export_range(0.0, 1.0, 0.01) var shake_strength: float = 0.20
@export_range(0.5, 8.0, 0.1) var shake_decay: float = 2.6
@export_range(10.0, 80.0, 1.0) var shake_frequency: float = 38.0
@export_range(0.05, 1.5, 0.05) var shake_max_offset: float = 0.55

## SHOWCASE: the rig looks at one point the level asked for — the falling god, then the
## kitten — instead of the player. Set by showcase(), ended by release().
enum Mode { PLAYER, SUMMON, BOSS, SHOWCASE }

@onready var pivot: Node3D = $Pivot
@onready var camera: Camera3D = $Pivot/Camera3D

var _target: Node3D
var _boss: Node3D
var _pit: Node3D
var _mode: Mode = Mode.PLAYER
var _look_ahead_offset := Vector3.ZERO
var _shake: float = 0.0
var _shake_seed: float = 0.0
var _height_offset: float = 0.0
var _distance_offset: float = 0.0
## 0 = framed on the player, 1 = framed on the summon/boss focus.
var _focus_blend: float = 0.0
var _showcase_point := Vector3.ZERO
## Total boom length wanted while showcasing; negative keeps the fight's pull-back.
var _showcase_boom: float = -1.0
## After a showcase the zoom returns at the showcase rate, not the fight's slow one.
var _returning: bool = false
## Guards the property setters against re-entering _apply_rig(), which would otherwise
## recurse: _apply_rig() writes the derived angle back into `pitch_degrees`, whose setter
## calls _apply_rig() again.
var _applying: bool = false

func _ready() -> void:
	add_to_group("camera_rig")
	_apply_rig()
	Events.camera_shake.connect(impulse)
	Accessibility.changed.connect(_clear_reduced_shake)
	Events.boss_spawned.connect(func(b: Node3D) -> void: _boss = b)
	Events.level_state_changed.connect(_on_level_state)

func _on_level_state(state_name: String) -> void:
	match state_name:
		"BOSS_SUMMON":
			_mode = Mode.SUMMON
		"BOSS_FIGHT":
			_mode = Mode.BOSS
		"VICTORY":
			# The victory stages its own framing through showcase()/release(); a frame
			# with no showcase asked for is player-centric, as before.
			if _mode != Mode.SHOWCASE:
				_mode = Mode.PLAYER
		_:
			# INTRO, HUNT and RITUAL_COMPLETE are player-centric.
			_mode = Mode.PLAYER

## Points the rig at `point`. `boom` is the camera's distance from it in metres; leave it
## negative to keep the current fight pull-back (used to hold the falling god in frame).
func showcase(point: Vector3, boom: float = -1.0, locked := false) -> void:
	_showcase_point = point
	_showcase_boom = boom
	if locked:
		# Reduced-motion cut: arrive on a fixed frame before it is drawn.
		global_position = point
		if boom >= 0.0:
			_distance_offset = boom - sqrt(height * height + distance * distance)
			camera.position.z = boom
		pivot.position = Vector3.ZERO
		_shake = 0.0
	_mode = Mode.SHOWCASE
	_returning = false

## Ends a showcase: back to the player, at the showcase rate.
func release(locked := false) -> void:
	if _mode == Mode.SHOWCASE:
		_mode = Mode.PLAYER
		_returning = true
		if locked and is_instance_valid(_target):
			_distance_offset = 0.0
			_focus_blend = 0.0
			_look_ahead_offset = Vector3.ZERO
			global_position = _focus_point()
			camera.position.z = sqrt(height * height + distance * distance)
			_returning = false

func is_showcasing() -> bool:
	return _mode == Mode.SHOWCASE

## Where the camera would sit looking at `point` from `boom` metres. The rig never
## rotates, so this is exact; the victory uses it to check a point is unobstructed from
## the camera that will actually look at it.
func camera_position_for(point: Vector3, boom: float) -> Vector3:
	var angle := deg_to_rad(pitch_degrees)
	return point + Vector3(0.0, sin(angle), cos(angle)) * boom

## The boom length in use right now.
func current_boom() -> float:
	return sqrt(height * height + distance * distance) + _distance_offset

func _apply_rig() -> void:
	if _applying:
		return
	_applying = true
	# Boom length and angle both come from the offset, so the target is always what the
	# camera is pointed at.
	var boom := sqrt(height * height + distance * distance)
	var angle := rad_to_deg(atan2(height, distance)) if auto_pitch else pitch_degrees
	if auto_pitch:
		# Keep the inspector honest about the angle actually in use. The guard above is
		# what stops this write re-entering through the setter.
		pitch_degrees = angle
	pivot.rotation_degrees = Vector3(-angle, 0.0, 0.0)
	camera.position = Vector3(0.0, 0.0, boom + _distance_offset)
	# A small downward nudge puts the target just under the geometric centre.
	camera.rotation_degrees = Vector3(below_centre * -30.0, 0.0, 0.0)
	camera.fov = fov
	_applying = false

## Where the camera would be with the rig at `focus`: the boom and angle as set, no shake.
func view_from(focus: Vector3) -> Transform3D:
	var boom := Transform3D(pivot.transform.basis, Vector3.ZERO) * camera.transform
	return Transform3D(global_transform.basis, focus) * boom

## Stage D0: the look targets the follow camera can be at while it tracks the player, worked
## out from the player alone — standing on them, led the full look-ahead, or trailing by the
## dead zone and the follow's lag — and never from the smoothed rig, which moves on frame
## time. The WaveDirector asks whether a spawn point is on screen through these, so a run
## replays the same at any frame rate; the real camera sits between them. Empty outside the
## plain follow (the summon, the fight, a showcase), where no wave spawns.
func steady_focuses() -> Array[Vector3]:
	var out: Array[Vector3] = []
	if _mode != Mode.PLAYER or _target == null or not is_instance_valid(_target):
		return out
	var at := _target.global_position
	at.y = focus_height
	out.append(at)
	if _target is CharacterBody3D:
		var v: Vector3 = (_target as CharacterBody3D).velocity
		v.y = 0.0
		if v.length() > 0.01:
			var top := maxf(Balance.player_speed(), 0.001)
			out.append(at + v.limit_length(top) / top * look_ahead)
			out.append(at - v.normalized() * (dead_zone + v.length() / maxf(follow_smoothing, 0.1)))
	return out

func set_target(target: Node3D) -> void:
	_target = target
	if _target != null:
		global_position = _focus_point()
		if _target.has_method("set_camera_yaw"):
			_target.set_camera_yaw(global_rotation.y)

func bind_pit(pit: Node3D) -> void:
	_pit = pit

func impulse(strength: float) -> void:
	# Keep the original random draw even when no visual impulse is applied.
	_shake_seed = randf() * 100.0
	if not Accessibility.reduced: _shake = maxf(_shake, strength)

func _clear_reduced_shake() -> void:
	if Accessibility.reduced:
		_shake = 0.0
		pivot.position = Vector3.ZERO

func _process(delta: float) -> void:
	if _target == null or not is_instance_valid(_target):
		_target = get_tree().get_first_node_in_group("player") as Node3D
		if _target == null:
			return

	_tick_look_ahead(delta)
	_tick_framing(delta)

	var goal := _focus_point()

	# Dead zone on the ground plane only — vertical always tracks, so the rig never
	# lags behind a change of framing.
	var flat := Vector3(goal.x - global_position.x, 0.0, goal.z - global_position.z)
	var fast := _mode == Mode.SHOWCASE or _returning
	var k := clampf((showcase_smoothing if fast else follow_smoothing) * delta, 0.0, 1.0)
	# A showcase lands exactly on its point; the dead zone is for a player's footsteps.
	var zone := 0.0 if _mode == Mode.SHOWCASE else dead_zone
	if flat.length() > zone:
		var reduced := flat.normalized() * (flat.length() - zone)
		var aim := global_position + reduced
		global_position.x = lerpf(global_position.x, aim.x, k)
		global_position.z = lerpf(global_position.z, aim.z, k)
	global_position.y = lerpf(global_position.y, goal.y, k)

	_tick_shake(delta)

## Where the camera should be pointed, in world space.
##
## HUNT and INTRO: the player, plus look-ahead. Nothing else pulls on it — the pit has no
## influence at all, which is the whole point of this pass.
func _tick_look_ahead(delta: float) -> void:
	var desired := Vector3.ZERO
	if _mode == Mode.PLAYER and _target is CharacterBody3D:
		var v: Vector3 = (_target as CharacterBody3D).velocity
		v.y = 0.0
		var top := maxf(Balance.player_speed(), 0.001)
		desired = v.limit_length(top) / top * look_ahead
	_look_ahead_offset = _look_ahead_offset.lerp(desired, clampf(look_ahead_smoothing * delta, 0.0, 1.0))

func _focus_point() -> Vector3:
	var player_point := _target.global_position + _look_ahead_offset
	player_point.y = focus_height

	match _mode:
		Mode.SUMMON:
			# Pan across to the pit while the god comes up.
			var pit_point := _pit.global_position if _pit != null and is_instance_valid(_pit) else Vector3.ZERO
			pit_point.y = focus_height
			return player_point.lerp(pit_point, _focus_blend)
		Mode.SHOWCASE:
			return _showcase_point
		Mode.BOSS:
			var boss_point := player_point
			if _boss != null and is_instance_valid(_boss):
				boss_point = _boss.global_position
				boss_point.y = focus_height
			# Dynamic framing: lean from the player toward the boss so both stay on screen.
			return player_point.lerp(boss_point, boss_bias * _focus_blend)
		_:
			return player_point

func _tick_framing(delta: float) -> void:
	# Blend into and out of the boss framing rather than snapping.
	var want_blend := 0.0 if _mode == Mode.PLAYER else 1.0
	_focus_blend = lerpf(_focus_blend, want_blend, clampf(summon_pan_smoothing * delta, 0.0, 1.0))

	var pulled := _mode == Mode.BOSS or _mode == Mode.SUMMON \
		or (_mode == Mode.SHOWCASE and _showcase_boom < 0.0)
	var want_height := boss_extra_height if pulled else 0.0
	var want_distance := boss_extra_distance if pulled else 0.0
	var want_offset := sqrt(want_height * want_height + want_distance * want_distance)
	var rate := boss_frame_smoothing
	if _mode == Mode.SHOWCASE:
		rate = showcase_smoothing
		if _showcase_boom >= 0.0:
			want_offset = _showcase_boom - sqrt(height * height + distance * distance)
	elif _returning:
		rate = showcase_smoothing
		if absf(_distance_offset - want_offset) < 0.02:
			_returning = false
	var k := clampf(rate * delta, 0.0, 1.0)
	_height_offset = lerpf(_height_offset, want_height, k)
	var before := _distance_offset
	# Pull-back rides the boom, so the aim point does not move when the frame widens.
	_distance_offset = lerpf(_distance_offset, want_offset, k)
	if absf(_distance_offset - before) > 0.001:
		camera.position.z = sqrt(height * height + distance * distance) + _distance_offset

func _tick_shake(delta: float) -> void:
	if _shake <= 0.0:
		pivot.position = Vector3.ZERO
		return
	_shake = maxf(0.0, _shake - delta * shake_decay)
	var t := Time.get_ticks_msec() * 0.001 + _shake_seed
	var amp: float = minf(_shake * shake_strength, shake_max_offset)
	pivot.position = Vector3(
		sin(t * shake_frequency) * amp,
		cos(t * (shake_frequency * 0.87)) * amp,
		0.0)
