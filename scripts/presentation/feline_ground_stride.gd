extends RefCounted
## Model-side odometer. One metre on the floor advances one metre of stride;
## the same seconds spent pushing a wall do not keep the paws marching.
## The source of motion is the real CharacterBody, never input or intended speed.
const STANCE := .63
# Touchdown order: left hind, left fore, right hind, right fore.
const OFFSETS := [.80, .30, .0, .50]
var phase := 0.0
var speed := 0.0
var weight := 0.0
var _tracking := false
var _at := Vector2.ZERO

func update(at: Vector3, chase: bool, delta: float, stride: float) -> void:
	var current := Vector2(at.x, at.z)
	var step := current.distance_to(_at) if _tracking else 0.0
	_at = current
	_tracking = true
	if not chase or delta <= .00001 or delta > .30 or step > maxf(.75, 12.0 * delta):
		# Never accumulate a spawn, teleport, trial warp, pause or discontinuity.
		speed = 0.0
		weight = 0.0
		return
	phase = fposmod(phase + step / maxf(.01, stride), 1.0)
	speed = lerpf(speed, step / delta, 1.0 - exp(-14.0 * delta))
	weight = smoothstep(.025,.75,speed)

func paw(index: int, length_m: float, height_m: float) -> Vector2:
	# x = local fore/aft (forward = -Z); y = clean swing clearance.
	# Stance moves linearly backward for a world-stationary pad. Curved
	# return has matching endpoint derivatives; no pops at the seam.
	var t := fposmod(phase + float(OFFSETS[index]), 1.0)
	if t <= STANCE:
		return Vector2((t - STANCE*.5) * length_m, 0.) * weight
	var s := (t-STANCE)/(1.-STANCE)
	var return_z := (.5-smoothstep(0.,1.,s)) * STANCE
	return_z += (1.-STANCE)*s*(1.-s)*(1.-2.*s)
	var lift := 16.*s*s*(1.-s)*(1.-s)
	return Vector2(length_m*return_z, height_m*lift) * weight
