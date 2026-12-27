extends CatAbility
## Orange Cat: a brief real running burst, followed by a stationary TIRED
## opening. No invulnerable/collisionless phase, no teleport, no artificial grab
## radius or reward. Ordinary personalities still decide when it actually flees.
const EPS := 0.00001
var _wait_s := 0.0
var _burst_left := 0.0
var _resting := false
var _heading := Vector3.ZERO
var bursts := 0
var rests := 0

func setup() -> void:
	_rearm()

func _rearm() -> void:
	# Re-arm on this ability's own per-cat stream, never the personality,
	# behavior, spawn, XP or sacrifice streams. Game-time chase only.
	var delay: Vector2 = params.get("cooldown", Balance.ORANGE_BURST_WAIT_S)
	_wait_s = rng.randf_range(delay.x, delay.y)

func is_bursting() -> bool:
	return _burst_left > EPS

func is_resting() -> bool:
	return _resting and cat.is_tired()

func stops_motion() -> bool:
	return is_resting()

func physics(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0:
		return
	if _resting:
		# The real TIRED clock, pose, blessings and capture rules belong to Cat.
		if cat.is_tired():
			return
		_resting = false
		_rearm()
		return # Never start another burst on the recovery's last tick.
	if is_bursting():
		_burst_left = maxf(0.0, _burst_left - delta)
		if _burst_left <= EPS or cat.is_tired():
			_finish_burst()
			return
		_move_burst()
		return
	if cat.state != cat.State.FLEE:
		return # preserve naturally curious approaches, lazy paws, and wandering
	_wait_s = maxf(0.0, _wait_s - delta)
	if _wait_s > EPS:
		return
	_heading = cat.away_from_player()
	_heading.y = 0.0
	if not _heading.is_finite() or _heading.length_squared() <= EPS:
		_rearm()
		return
	_heading = _heading.normalized()
	_burst_left = float(params.get("duration", Balance.ORANGE_BURST_S))
	bursts += 1
	_move_burst()

func _move_burst() -> void:
	# Keep the committed heading, but use the very same world steering and
	# CharacterBody3D solid collision as all other cats. Never assign position,
	# never change a layer or mask, never slip through an obstacle.
	var wish := World.steer(cat.global_position, _heading, Balance.cat_radius(), 2.4, false)
	cat.velocity = wish * float(cat.flee_speed) * float(params.get("speed_multiplier", Balance.ORANGE_BURST_SPEED_MULTIPLIER))
	cat.velocity.y = 0.0

func _finish_burst() -> void:
	_burst_left = 0.0
	_heading = Vector3.ZERO
	# If ordinary stamina already ran out during the burst, the original,
	# possibly longer tired time wins. Never shorten a rescue grace either.
	_resting = cat.begin_ability_rest(float(params.get("rest", Balance.ORANGE_REST_S)))
	if _resting:
		rests += 1
	else:
		_rearm()

func on_captured() -> void:
	_burst_left = 0.0
	_resting = false
	_heading = Vector3.ZERO

func on_landed() -> void:
	on_captured()
	_rearm()
