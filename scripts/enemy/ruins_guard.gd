extends RefCounted
## Front of the shield is local -Z; compare horizontal world directions, not
## the caster's facing or the camera. A lateral or rear strike is unreduced.
const FRONT_DOT := 0.5 # ±60 degrees
const DAMAGE_SHARE := 0.40
const TURN_SPEED := 2.4 # rad/s; a locked swing leaves ample time to step behind

static func resolve(amount: int, centre: Vector3, forward: Vector3, origin: Vector3) -> int:
	if not origin.is_finite(): return amount
	var offset := origin - centre
	offset.y = 0.0
	forward.y = 0.0
	# Point-blank/omnidirectional impact and unattributed damage aren't frontal.
	if offset.length_squared() < .0001 or forward.length_squared() < .0001: return amount
	if offset.normalized().dot(forward.normalized()) + .000001 < FRONT_DOT: return amount
	return maxi(1, roundi(float(amount) * DAMAGE_SHARE))
