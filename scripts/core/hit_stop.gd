extends Node
## Brief time freeze on impact. 40-70 ms for a normal hit, as the brief asks; the 2D build
## uses 45 ms small / 130 ms big and those numbers are reused.
##
## Uses Engine.time_scale rather than pausing, so tweens and animations slow with the game
## instead of stopping dead. Always restores to 1.0, including if two hits overlap.
##
## It counts unscaled milliseconds and runs while the game is paused, so a freeze that began
## just before a pause has run out by the time the pause ends: a pause never inherits a
## slow-down. It counts them on physics ticks (Stage D0), each one a fixed step of game time
## whatever the time scale: a freeze lasts the same number of ticks at any frame rate, where
## frame time made it longer or shorter in ticks with the speed of the machine.

## Ordinary kills in a crowd ask for a short freeze through request_minor(), which is
## rate-limited: a minor freeze never extends one that is running, and none starts within
## MINOR_GAP_MS of the last minor one, so ten enemies dying together freeze the game once,
## not ten times in a row. The boss and the player keep the plain request().
const MINOR_GAP_MS := 150.0

var _left_ms: float = 0.0
var _since_minor_ms: float = INF

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Events.hit_stop.connect(request)
	Events.hit_stop_minor.connect(request_minor)

## Back to full speed with nothing pending. A new run calls this, so a hit landing in the
## frame before a restart cannot carry the slow-down into the next run.
func reset() -> void:
	_left_ms = 0.0
	_since_minor_ms = INF
	Engine.time_scale = 1.0

## A rate-limited freeze; returns whether it happened.
func request_minor(milliseconds: float) -> bool:
	if _left_ms > 0.0 or _since_minor_ms < MINOR_GAP_MS:
		return false
	_since_minor_ms = 0.0
	request(milliseconds)
	return true

func request(milliseconds: float) -> void:
	_left_ms = maxf(_left_ms, milliseconds)
	Engine.time_scale = 0.08

func _physics_process(_delta: float) -> void:
	# One unscaled physics step, whatever Engine.time_scale did to this tick's delta.
	var real_ms := 1000.0 / float(Engine.physics_ticks_per_second)
	_since_minor_ms += real_ms
	if _left_ms <= 0.0:
		return
	_left_ms -= real_ms
	if _left_ms <= 0.0:
		_left_ms = 0.0
		Engine.time_scale = 1.0
