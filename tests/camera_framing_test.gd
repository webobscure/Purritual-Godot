extends Node3D
## Camera framing probe.
##
## Drives the player to every edge of the arena and measures where they actually land in
## the frame, by projecting their world position through the live Camera3D. This is the
## check the screenshot problem needed: "is the player near the bottom edge" is a
## viewport-space question, not a world-space one.
##
## Also verifies the rig keeps up without jerking, and that the pit never pulls the frame
## during the hunt.

const MAIN := preload("res://scenes/world/ritual_clearing.tscn")

var world: Node3D
var cam: Camera3D
var rig: Node3D
var player: Node3D
var frames: int = 0
var checks: int = 0
var failures: int = 0

var _probe := 0
var _settle := 0
var _worst_off_centre: float = 0.0
var _max_step: float = 0.0
var _last_rig := Vector3.ZERO
var _results: Array[String] = []

# Eight compass points at the arena rim, plus the centre.
var _spots: Array[Vector3] = []

func _ready() -> void:
	# The vertical slice's economy and its one Common Cat: what this test was written for.
	RunState.requested_mode = RunState.Mode.SLICE
	RunState.begin_run()
	world = MAIN.instantiate()
	add_child(world)
	var r := 12.0
	for i in range(8):
		var a := TAU * float(i) / 8.0
		_spots.append(Vector3(cos(a) * r, 0.0, sin(a) * r))
	_spots.append(Vector3.ZERO)

func check(name: String, ok: bool, detail: String = "") -> void:
	checks += 1
	if not ok:
		failures += 1
	print("  [%s] %s%s" % ["PASS" if ok else "FAIL", name, ("   " + detail) if detail != "" else ""])

func _physics_process(_delta: float) -> void:
	frames += 1
	if player == null:
		player = world.player
		rig = world.camera_rig
		cam = rig.get_node("Pivot/Camera3D") as Camera3D
		_last_rig = rig.global_position
		return
	if world.flow.state_name() != "HUNT":
		return

	# Measure how far the rig moved this frame — a jerk shows up as a spike. The first
	# frames after a teleport are excluded: catching up to a repositioned player is not
	# the jerkiness this is looking for.
	var step := rig.global_position.distance_to(_last_rig)
	if _settle > 25:
		_max_step = maxf(_max_step, step)
	_last_rig = rig.global_position

	if _probe >= _spots.size():
		_report()
		return

	# Teleport to the spot, let the rig settle, then measure.
	if _settle == 0:
		player.global_position = _spots[_probe]
	_settle += 1

	if _settle == 90:
		var vp := cam.get_viewport().get_visible_rect().size
		var screen := cam.unproject_position(player.global_position + Vector3.UP * 1.0)
		var nx := screen.x / vp.x
		var ny := screen.y / vp.y
		var off := Vector2(nx - 0.5, ny - 0.5).length()
		_worst_off_centre = maxf(_worst_off_centre, off)
		var on_screen := nx > 0.08 and nx < 0.92 and ny > 0.08 and ny < 0.92
		_results.append("    spot %d (%.0f,%.0f): screen x=%.2f y=%.2f  %s"
			% [_probe, _spots[_probe].x, _spots[_probe].z, nx, ny,
			   "ok" if on_screen else "OFF-FRAME"])
		if not on_screen:
			failures += 1
		_probe += 1
		_settle = 0

func _report() -> void:
	set_physics_process(false)
	print("\n===== CAMERA FRAMING =====")
	for line in _results:
		print(line)
	print("")
	check("player stays well inside the frame at every arena edge",
		failures == 0, "worst off-centre = %.3f (0 = dead centre)" % _worst_off_centre)
	check("player sits near the centre, not at an edge",
		_worst_off_centre < 0.22, "worst = %.3f" % _worst_off_centre)
	check("rig follows without jerking",
		_max_step < 0.35, "largest settled single-frame move = %.3f m" % _max_step)
	# The pit is at the origin; if it were pulling the frame, the rig would sit between
	# the player and the origin rather than on the player.
	var rig_flat := Vector2(rig.global_position.x, rig.global_position.z)
	var player_flat := Vector2(player.global_position.x, player.global_position.z)
	check("pit does not pull the framing during HUNT",
		rig_flat.distance_to(player_flat) < 2.5,
		"rig is %.2f m from the player" % rig_flat.distance_to(player_flat))
	print("\nchecks: %d    failures: %d" % [checks, failures])
	print("RESULT: %s" % ("ALL PASS" if failures == 0 else "FAILURES PRESENT"))
	# Quitting directly from inside a physics callback trips an engine stack
	# underflow, so hand the exit to the next idle frame.
	get_tree().quit.call_deferred(0 if failures == 0 else 1)
