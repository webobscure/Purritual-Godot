extends Node
## Brief time freeze on impact. 40-70 ms for a normal hit, as the brief asks; the 2D build
## uses 45 ms small / 130 ms big and those numbers are reused.
##
## Uses Engine.time_scale rather than pausing, so tweens and animations slow with the game
## instead of stopping dead. Always restores to 1.0, including if two hits overlap.
##
## It counts real milliseconds and runs while the game is paused, so a freeze that began
## just before a pause has run out by the time the pause ends: a pause never inherits a
## slow-down.

var _left_ms: float = 0.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Events.hit_stop.connect(request)

## Back to full speed with nothing pending. A new run calls this, so a hit landing in the
## frame before a restart cannot carry the slow-down into the next run.
func reset() -> void:
	_left_ms = 0.0
	Engine.time_scale = 1.0

func request(milliseconds: float) -> void:
	_left_ms = maxf(_left_ms, milliseconds)
	Engine.time_scale = 0.08

func _process(delta: float) -> void:
	if _left_ms <= 0.0:
		return
	# delta is already scaled, so unscale it to count real milliseconds.
	var real_ms := delta * 1000.0 / maxf(Engine.time_scale, 0.001)
	_left_ms -= real_ms
	if _left_ms <= 0.0:
		_left_ms = 0.0
		Engine.time_scale = 1.0
