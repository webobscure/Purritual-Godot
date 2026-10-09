extends GreatOneState
## CHASE: close to striking distance, then hand back to Idle which owns the attack timer.
##
## Split out of Idle so "repositioning" is visible in the debug overlay and so the boss can
## be given different approach behaviour per phase later without touching the attack logic.

func enter(_previous: String) -> void:
	boss.model_play(BossModel.STATE_CHASE)

func physics_update(delta: float) -> void:
	var target: Node3D = boss.get_target()
	if target == null:
		boss.drive(Vector3.ZERO, 0.0, delta)
		go("idle")
		return

	boss.face_target(delta)
	var to_target := target.global_position - boss.global_position
	to_target.y = 0.0
	var distance := to_target.length()
	var preferred: float = boss.preferred_range()

	if distance <= preferred:
		boss.drive(Vector3.ZERO, 0.0, delta)
		go("idle")
		return

	var speed: float = boss.phase_speed()
	boss.drive(to_target.normalized(), speed, delta)

func on_damaged(_amount: int) -> bool:
	return false
