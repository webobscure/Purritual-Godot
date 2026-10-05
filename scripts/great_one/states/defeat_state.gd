extends GreatOneState
## Terminal. Once entered, nothing returns the boss to another state — the controller
## refuses further transitions, which is the 3D equivalent of the 2D rule that a defeated
## boss must never be resurrected by a pending attack timer.

var _left_ms: float = 0.0

func enter(_previous: String) -> void:
	_left_ms = Balance.BOSS_DEFEAT_COLLAPSE_MS
	boss.close_hitbox()
	boss.model_play(BossModel.STATE_DEFEAT, _left_ms)
	boss.on_defeated()

func physics_update(delta: float) -> void:
	boss.drive(Vector3.ZERO, 0.0, delta)
	_left_ms = maxf(0.0, _left_ms - delta * 1000.0)

func on_damaged(_amount: int) -> bool:
	return true  # swallow everything; dead is dead
