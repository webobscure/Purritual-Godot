extends GreatOneState
## Idle: breathe, face the player, close distance, and start an attack when the phase's
## attack interval elapses. The 2D build's numbers drive both timings.

var _next_attack_ms: float = 0.0

func enter(_previous: String) -> void:
	boss.model_play(BossModel.STATE_IDLE)
	_next_attack_ms = boss.phase_value("attack_interval_ms")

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
	return false
