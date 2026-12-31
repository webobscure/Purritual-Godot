extends RefCounted
## Sample the committed clock, never advance combat from a pose.
## 0 windup, 1 release (or takeoff), 2 recovery (or landing), 3 rest.
const Roster := preload("res://scripts/bosses/boss_roster.gd")

var stance := 0.
var strike := 0.
var charge := 0.
var shift := Vector3.ZERO
var pitch := 0.
var twist := 0.
var gaze := 0.
var pivot := 0.
var tuck := 0.
var draw := 0.
var vibration := 0.
var roll := 0.
var hands: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var axes: Array[Vector3] = [Vector3.UP, Vector3.UP]

func sample(id: StringName, boss: Node, t: float, quiet: bool) -> void:
	var load_up := smoothstep(0., .54, t)
	var recovery := smoothstep(2.12, 3., t)
	stance = load_up * (1.-recovery)
	charge = smoothstep(.08,.88,t) * (1.-smoothstep(1.,1.61,t))
	strike = smoothstep(.73,1.,t) * (1.-recovery)
	var shock := 0. if quiet else _kick(t-1.)
	match id:
		Roster.GREAT_ONE: _hammer(t, shock)
		Roster.ORACLE: _staff(t, shock, boss.last_pulse_kind == &"outer")
		Roster.REGENT: _lance(t, quiet)
		Roster.BENGAL: _blades(t, quiet, -1. if boss.counter_jump() else 1.)
		Roster.LUNAR: _bow(t, quiet, boss.volley_gap_side*.48)

# One short rebound after contact, quickly damped under load.
static func _kick(age: float) -> float:
	if age <= 0. or age >= .46: return 0.
	return sin(age*19.) * exp(-age*6.)

func _hammer(t: float, shock: float) -> void:
	# Plant first. The shoulder turns before the wrist, then the head
	# overtakes it and stays down until the active window has closed.
	var drive := smoothstep(.61,.99,t)
	var swing := smoothstep(.695,1.,t)
	var arc := pow(clampf((t-.73)/.27,0.,1.),1.8)
	var lift := smoothstep(1.48,2.38,t)
	stance = smoothstep(0.,.56,t) * (1.-smoothstep(1.7,3.,t))
	strike = drive * (1.-smoothstep(1.42,2.74,t))
	shift = Vector3(-.23*stance+.32*strike, -.24*stance-.32*strike-.17*shock, .26*stance-.69*strike)
	pitch = -.30*stance+.82*strike+.10*shock
	twist = .49*stance-.94*strike
	var palm := Vector3(-1.75,4.76,-.62)
	var blow := Vector3(-.18,1.435,-2.72)
	hands[0] = palm.lerp(blow, swing) + Vector3(-.14,1.24,-1.)*sin(swing*PI)
	hands[0] += Vector3(-.78,.76,.58)*lift + Vector3.UP*.14*maxf(0.,shock)
	hands[1] = Vector3(.38,2.66,-2.19).lerp(Vector3(2.04,1.68,-.06),drive)
	var angle := lerpf(.44,-1.67,arc) + .36*lift
	axes[0] = Vector3(lerpf(-.22,.095,arc),cos(angle),sin(angle))
	roll = stance * lerpf(.38,PI*.5,arc)

func _staff(t: float, shock: float, outer: bool) -> void:
	var snap := smoothstep(.72,1.,t)
	shift = Vector3(.14*stance,-.16*stance-.32*strike-.11*shock,-.25*strike)
	pitch = -.14*stance+.42*strike+.09*shock
	twist = (.31 if outer else -.26)*(stance-strike)
	if outer:
		# The annulus closes around the victim.
		hands[0] = Vector3(-2.87,3.21,-.65).lerp(Vector3(-.69,2.52,-2.02),snap)
		hands[1] = Vector3(2.85,3.21,-.65).lerp(Vector3(.5,2.55,-2.12),snap)
		axes[0] = Vector3(-.84,.33,-.55).lerp(Vector3(-.24,1.,-.08),snap)
	else:
		# Butt of the staff strikes the floor as the disc expands.
		hands[0] = Vector3(-1.53,4.19,-.7).lerp(Vector3(-1.36,1.70,-1.69),snap)
		hands[1] = Vector3(.35,2.83,-1.2).lerp(Vector3(2.91,2.92,-1.03),snap)
		axes[0] = Vector3(-.27,1.,.15).lerp(Vector3.UP,snap)

func _lance(t: float, quiet: bool) -> void:
	var drive := smoothstep(.69,1.,t)
	var brake := 0. if quiet else _kick(t-2.)
	shift = Vector3(.13*stance,-.46*stance-.13*brake, .25*stance-.63*strike-.20*brake)
	pitch = .04*stance+.43*strike+.21*brake
	twist = .46*stance-.67*strike
	# Both grips share the same shaft. Keep the point in the lane
	# throughout the windup, thrust and braking step.
	var grip := Vector3(-.94,1.69,.55).lerp(Vector3(-.72,1.32,-.52),drive)
	var axis := Vector3(-grip.x,-.4,-3.42).normalized()
	axes[0] = axis
	hands[0] = grip
	hands[1] = grip + axis*1.42

func _blades(t: float, quiet: bool, side: float) -> void:
	var launch := smoothstep(.86,1.28,t)
	var land := smoothstep(1.65,2.,t)
	var compress := 0. if quiet else _kick(t-2.)
	tuck = launch-land
	charge = smoothstep(.09,.9,t)*(1.-smoothstep(2.,2.26,t))
	shift = Vector3(-.28*side*(stance-2.*strike),-.69*stance+.65*tuck-.24*compress,.29*stance-.59*strike)
	pitch = .14*stance-.34*tuck+.18*land*stance+.17*compress
	twist = side*(-.49*stance+1.02*land*stance)
	for i in 2:
		var s := -1. if i == 0 else 1.
		var lead := s == side
		var cut := smoothstep(1.52 if lead else 1.65, 2. if lead else 2.06, t)
		var rise := smoothstep(.92,1.51,t)
		var cross_guard := Vector3(.89*s,1.52,-2.01+.28*s*side)
		var high := Vector3(1.53*s,3.84 if lead else 3.18,-1.14)
		hands[i] = cross_guard.lerp(high,rise).lerp(Vector3(1.65*s,1.03,-1.85),cut)
		hands[i].z -= .82*sin(PI*cut)
		var blade := Vector3(-.70*s,.31,-.92).lerp(Vector3(-.42*s,.88,-.45),rise)
		axes[i] = blade.lerp(Vector3(1.02*s,-.34,-.81),cut)

func _bow(t: float, quiet: bool, cant: float) -> void:
	stance = smoothstep(.0,.36,t) * (1.-smoothstep(1.36,2.65,t))
	var pull := smoothstep(.23,.82,t)
	var release := smoothstep(1.,1.13,t)
	draw = smoothstep(.17,.36,t)*(1.-smoothstep(.955,1.,t))
	vibration = 0. if quiet else .18*_kick((t-1.)*2.)
	strike = release*stance
	# When the only reachable gap is straight ahead, turn the whole
	# stance to fire past its edge rather than point into safety.
	pivot = 1.04*stance if is_zero_approx(cant) else 0.
	gaze = -.5*cant*stance
	shift = Vector3(-.15*stance,-.27*stance,.18*stance*pull-.3*strike)
	pitch = -.12*pull*stance+.23*strike
	twist = (-.78*pull+.32*release)*stance+gaze
	var bow := Vector3(-.89,2.93,-2.16-.58*pull)
	var nock := bow + Vector3(.04,-.03,.62+1.47*pull)
	hands[0] = (bow + Vector3(-.42,-.22,.26)*release).rotated(Vector3.UP,-.5*cant)
	hands[1] = nock.lerp(Vector3(1.73,2.84,.33),release).rotated(Vector3.UP,-.5*cant)
	axes[0] = Vector3(cant-.24*release,1.,-.18*release)
