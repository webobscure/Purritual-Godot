extends GreatOneState
## A brief reaction, 140 ms, matching GameConfig.finalBoss.hitReactionMs.
## Presentation only: the damage was already applied before this state was entered.

var _left_ms: float = 0.0
var _return_to: String = "idle"

func enter(previous: String) -> void:
	_left_ms = Balance.BOSS_HIT_REACTION_MS
	_return_to = "idle" if previous == "defeat" else "idle"
	boss.close_hitbox()
	boss.model_play(BossModel.STATE_HIT)
	boss.model_flash()

func physics_update(delta: float) -> void:
	boss.drive(Vector3.ZERO, 0.0, delta)
	_left_ms -= delta * 1000.0
	if _left_ms <= 0.0:
		go(_return_to)

func on_damaged(_amount: int) -> bool:
	_left_ms = Balance.BOSS_HIT_REACTION_MS
	boss.model_flash()
	return true
