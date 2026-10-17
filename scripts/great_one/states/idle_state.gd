extends GreatOneState
## Idle: breathe, face the player, close distance, and start an attack when the phase's
## attack interval elapses. The 2D build's numbers drive both timings.
##
## The interval counts time spent in idle since the boss last arrived at the player (from
## chase), last attacked (from paw_swipe) or first stood up. A hit reaction that interrupts
## idle pauses that count rather than restarting it (Stage D10-FIX-01): before, every hit
## restarted the interval and a player hitting more often than the interval kept the boss
## from ever attacking. A hit taken while chasing still ends in a fresh interval, as an
## arrival does. Never more than the current phase's interval is left, so a hit that moves
## the boss into a faster phase does not hold it to the slower one's wait.

var _next_attack_ms: float = 0.0
## Set when damage interrupts idle (the controller then enters hit); read on the way back.
var _interrupted_by_hit: bool = false

func enter(previous: String) -> void:
	boss.model_play(BossModel.STATE_IDLE)
	var interval: float = boss.phase_value("attack_interval_ms")
	if previous == "hit" and _interrupted_by_hit:
		_next_attack_ms = minf(_next_attack_ms, interval)
	else:
		_next_attack_ms = interval
	_interrupted_by_hit = false

func physics_update(delta: float) -> void:
	var target: Node3D = boss.get_target()
	if target != null:
		boss.face_target(delta)
		var to_target := target.global_position - boss.global_position
		to_target.y = 0.0
		var distance := to_target.length()
		# Hold at a comfortable striking distance, as Boss.ts does with bodyRadius + 90.
		var preferred: float = boss.preferred_range()
		if distance > preferred * 1.35:
			# Too far to threaten: hand over to Chase, which owns approach.
			boss.drive(Vector3.ZERO, 0.0, delta)
			go("chase")
			return
		boss.drive(Vector3.ZERO, 0.0, delta)

	_next_attack_ms -= delta * 1000.0
	if _next_attack_ms <= 0.0 and target != null:
		go("paw_swipe")

func on_damaged(_amount: int) -> bool:
	_interrupted_by_hit = true
	return false
