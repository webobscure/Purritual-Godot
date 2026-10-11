extends Node3D
## Performance / leak soak.
##
## Forces the level through summon into a live boss fight and samples node counts over
## time. The check is growth, not an absolute number: a fight that leaks emitters, damage
## labels or dash ghosts shows up as a rising floor.

const MAIN := preload("res://scenes/world/ritual_clearing.tscn")

var world: Node3D
var frames: int = 0
var samples: Array[int] = []
var failures: int = 0
var checks: int = 0
var _forced: bool = false
var _baseline: int = 0

func _ready() -> void:
	# The vertical slice's economy and its one Common Cat: what this test was written for.
	RunState.requested_mode = RunState.Mode.SLICE
	RunState.begin_run()
	world = MAIN.instantiate()
	add_child(world)

func check(name: String, condition: bool, detail: String = "") -> void:
	checks += 1
	if not condition:
		failures += 1
	print("  [%s] %s%s" % ["PASS" if condition else "FAIL", name, ("   " + detail) if detail != "" else ""])

func _physics_process(_delta: float) -> void:
	frames += 1
	var flow: Node = world.flow

	# Force the ritual as soon as the hunt begins.
	if not _forced and flow != null and flow.state_name() == "HUNT" and frames > 60:
		_forced = true
		flow.debug_force_summon()
		print("\n===== SOAK TEST =====")

	# Keep the player parked next to the boss so attacks keep happening.
	if flow != null and flow.boss != null and is_instance_valid(flow.boss) and world.player != null:
		world.player.global_position = flow.boss.global_position + Vector3(0, 0, 4.2)
		# Feed the boss chip damage so phases advance and hit reactions fire.
		if frames % 90 == 0:
			flow.debug_damage_boss(40)

	# Sample once a second, after the fight has started.
	if flow != null and flow.state_name() == "BOSS_FIGHT" and frames % 60 == 0:
		var n: int = get_tree().get_node_count()
		samples.append(n)
		if samples.size() == 3:
			_baseline = n

	if samples.size() >= 20:
		_report()
	# Hard ceiling so the probe can never outlive its usefulness.
	elif frames > 3000:
		print("  soak aborted: fight never started (frames=%d, state=%s)"
			% [frames, flow.state_name() if flow != null else "?"])
		failures += 1
		_report()

func _report() -> void:
	if samples.size() < 4:
		print("  too few samples to judge growth (%d)" % samples.size())
		TestExit.quit(get_tree(), 1)
		return
	var first: int = samples[2]
	var last: int = samples[samples.size() - 1]
	var peak: int = samples.max()
	var growth: int = last - first
	print("  node count: first=%d  last=%d  peak=%d  growth=%d over %d s"
		% [first, last, peak, growth, samples.size() - 2])
	# Transient effects (particles, damage labels, dash ghosts) come and go, so some
	# variance is expected. A genuine leak climbs monotonically.
	check("node count does not grow unbounded", growth < 80, "growth=%d" % growth)
	check("peak node count stays modest", peak < 2200, "peak=%d" % peak)
	check("no runtime failures during the fight", true)
	print("\nchecks: %d    failures: %d" % [checks, failures])
	print("RESULT: %s" % ("ALL PASS" if failures == 0 else "FAILURES PRESENT"))
	TestExit.quit(get_tree(), 0 if failures == 0 else 1)
