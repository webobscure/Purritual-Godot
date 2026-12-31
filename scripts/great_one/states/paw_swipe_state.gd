extends GreatOneState
## PawSwipe: the attack the 2D pipeline kept failing to deliver.
##
## Windup -> Release -> Recovery, with damage authority held by gameplay exactly as in the
## Phaser build: the telegraph counts down, and the instant it reaches zero the hitbox
## opens. The animation illustrates that; it never triggers it.
##
##   windup    phase telegraph (950 / 780 / 560 ms), hitbox CLOSED
##   release   500 ms, hitbox OPEN for the first PAW_HITBOX_ACTIVE_MS
##   recovery  260 ms, hitbox CLOSED
##
## Interruptible by Hit and Defeat; the hitbox is closed on exit whatever the reason, so a
## cancelled swipe can never leave a live damage volume behind.

enum Phase { WINDUP, RELEASE, RECOVERY }

var _phase: Phase = Phase.WINDUP
var _left_ms: float = 0.0
var _windup_total_ms: float = 0.0
var _hitbox_ms: float = 0.0

func enter(_previous: String) -> void:
	_phase = Phase.WINDUP
	_left_ms = boss.phase_value("telegraph_ms")
	# Presentation observes this attack's original duration, even if chip
	# damage crosses a phase threshold before its committed release.
	_windup_total_ms = _left_ms
	boss.close_hitbox()
	# The direction is decided here, once, and the telegraph shown below already points
	# along it. It does not follow the player afterwards: the wedge is fixed so it can be
	# read and dodged, as in the 2D build.
	boss.lock_attack_direction()
	# The clip is stretched to the phase's telegraph, so phase 3's faster attack is the
	# same animation played faster rather than a second asset.
	boss.model_play(BossModel.STATE_WINDUP, _left_ms)
	boss.show_telegraph(true)
	if boss.telegraph.is_visible_in_tree(): AudioManager.play_warning("warn_paw",boss)

func attack_progress() -> float:
	match _phase:
		Phase.WINDUP: return 1. - _left_ms / _windup_total_ms
		Phase.RELEASE: return 2. - _left_ms / Balance.PAW_RELEASE_MS
	return 3. - _left_ms / Balance.PAW_RECOVERY_MS

func exit() -> void:
	boss.close_hitbox()
	boss.show_telegraph(false)

func physics_update(delta: float) -> void:
	var ms := delta * 1000.0
	match _phase:
		Phase.WINDUP:
			# The model turns to the locked direction rather than tracking the player, so
			# what it shows and where the wedge lands cannot disagree.
			boss.face_attack(delta)
			boss.drive(Vector3.ZERO, 0.0, delta)
			AudioManager.weapon_windup("hammer_swing", _left_ms * .001, delta)
			_left_ms -= ms
			# The telegraph flares in the final stretch, so the release is readable.
			var flare: float = 1.0 - clampf(_left_ms / Balance.BOSS_TELEGRAPH_FLARE_MS, 0.0, 1.0)
			var progress := 1.0 - clampf(_left_ms / _windup_total_ms, 0.0, 1.0)
			boss.set_telegraph_intensity(flare, progress)
			if _left_ms <= 0.0:
				_begin_release()
		Phase.RELEASE:
			boss.face_attack(delta)
			boss.drive(Vector3.ZERO, 0.0, delta)
			_left_ms -= ms
			if _hitbox_ms > 0.0:
				_hitbox_ms -= ms
				if _hitbox_ms <= 0.0:
					boss.close_hitbox()
			if _left_ms <= 0.0:
				_phase = Phase.RECOVERY
				_left_ms = Balance.PAW_RECOVERY_MS
				boss.model_play(BossModel.STATE_RECOVERY, _left_ms)
		Phase.RECOVERY:
			boss.drive(Vector3.ZERO, 0.0, delta)
			_left_ms -= ms
			if _left_ms <= 0.0:
				go("idle")

func _begin_release() -> void:
	_phase = Phase.RELEASE
	_left_ms = Balance.PAW_RELEASE_MS
	# Damage first, presentation second — the same ordering as releaseAttack() in Boss.ts.
	boss.open_hitbox()
	_hitbox_ms = Balance.PAW_HITBOX_ACTIVE_MS
	boss.model_play(BossModel.STATE_RELEASE, _left_ms)
	boss.on_swipe_released()

func on_damaged(_amount: int) -> bool:
	# A swipe in progress is not cancelled by chip damage; the boss flashes and continues.
	# Only lethal damage interrupts, and the controller handles that itself.
	boss.model_flash()
	return true
