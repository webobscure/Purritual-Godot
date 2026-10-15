extends Node3D
## One rigged cat through its whole life, driven by the real gameplay code. The model
## is the one the game shows (CatVisualModel); rig_test.gd keeps the Common Cat's contract.
##
## Nothing here sets the cat's state. A stand-in "player" — a marker in the player group —
## walks up to it, follows it while it runs and stands off while it tires, exactly what
## cat.gd reacts to; capture, carrying and the throw go through the same calls player.gd
## makes. The test only watches, and checks that the presentation followed:
##
##   spawn -> idle -> wander -> alert -> flee -> tired -> capture -> carried -> thrown
##   -> landing -> flee again
##
## plus, on the way: the capture startle fires exactly once on entering CARRIED and then
## gives way to the carried loop; F9 mid-flee, mid-carry and mid-air changes the picture
## and nothing else; the flee speed is the same whichever view is showing; the throw spins
## the cat once, not twice; exactly one contact shadow is ever visible.

const CAT := preload("res://scenes/entities/cat.tscn")

enum Step { SPAWN, WANDERING, APPROACH, FLEEING, TIRING, CARRIED, THROWN, LANDED, DONE }

var checks: int = 0
var failures: int = 0

var _cat: CharacterBody3D
var _host: CatPresentation
var _marker: Node3D
var _hands: Node3D
var _step: Step = Step.SPAWN
var _frames: int = 0
var _step_frames: int = 0

# observations
var _seen := {}                    # gameplay state name -> requested pose names seen
var _mismatches: Array[String] = []
var _last_state: String = ""
var _react_fires: int = 0
var _was_reacting: bool = false
var _carried_frames: int = 0
var _speed_rigged: float = 0.0
var _speed_procedural: float = 0.0
var _spin_errors: int = 0
var _last_spin: float = 0.0
var _shadow_errors: int = 0
var _f9_flee_ok := false
var _f9_carried_ok := false
var _f9_thrown_ok := false

func check(name: String, condition: bool, detail: String = "") -> void:
	checks += 1
	if not condition:
		failures += 1
	print("  [%s] %s%s" % ["PASS" if condition else "FAIL", name,
		("   " + detail) if detail != "" else ""])

func _ready() -> void:
	# The vertical slice's economy and its one Common Cat: what this test was written for.
	RunState.requested_mode = RunState.Mode.SLICE
	RunState.begin_run()
	print("=== COMMON CAT — FULL CYCLE, ONE RIGGED CAT ===")
	# This test's one cat is the only cat in the process, so the global switch selects
	# rigged for it and for nothing else.
	ViewModes.set_rigged_cats(true)

	_marker = Node3D.new()
	_marker.name = "StandInPlayer"
	_marker.add_to_group("player")
	add_child(_marker)
	_marker.global_position = Vector3(0, 0, 40)      # far outside detection

	_hands = Node3D.new()
	_hands.name = "Hands"
	add_child(_hands)
	_hands.global_position = Vector3(0, 1.0, 0)

	_cat = CAT.instantiate()
	add_child(_cat)
	_cat.global_position = Vector3.ZERO
	_host = _cat.get("_view") as CatPresentation
	check("the cat builds a CatPresentation", _host != null)
	check("the presentation starts rigged for this test", _host != null and _host.is_rigged())

	# All cats share the imported mesh and materials; only skeleton and player are per cat.
	# The Common Cat keeps its imported materials; C2 shares one coat per species.
	var other := CatPresentation.new()
	add_child(other)
	var mine := _find(_host, "MeshInstance3D") as MeshInstance3D
	var theirs := _find(other, "MeshInstance3D") as MeshInstance3D
	var shared_material := false
	if mine != null and theirs != null:
		var override := mine.get_surface_override_material(0)
		shared_material = override == null if _rigged().model == CatVisualModel.COMMON \
			else override != null and override == theirs.get_surface_override_material(0)
	check("cats share one imported mesh and its materials",
		mine != null and theirs != null and mine.mesh == theirs.mesh and shared_material,
		"model %s" % _rigged().model)
	other.queue_free()

	# The procedural view is a full fallback, not legacy: it answers to every pose cat.gd
	# can ask for, and startles once on capture the way the rigged view does.
	var fallback := CatView.new()
	add_child(fallback)
	var unanswered: Array[String] = []
	for pose in CatPose.ALL:
		fallback.set_pose(pose, 0.8)
		fallback._process(1.0 / 60.0)
		if fallback.current_pose() != pose:
			unanswered.append(pose)
	check("the procedural view answers every pose in CatPose.ALL", unanswered.is_empty(),
		str(unanswered) if not unanswered.is_empty() else "%d poses" % CatPose.ALL.size())
	fallback.set_pose(CatPose.FLEE)
	fallback.set_pose(CatPose.CARRIED)
	var startled := fallback.is_reacting()
	fallback.set_pose(CatPose.CARRIED)
	fallback._process(0.3)
	check("the procedural view startles once on capture, then settles",
		startled and not fallback.is_reacting())
	fallback.queue_free()

# --- the run ----------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if _cat == null or _host == null:
		return
	_frames += 1
	_step_frames += 1
	# player.gd calls this every frame it holds a cat; do it before looking, as the player
	# does it before anything reads the cat.
	if _step == Step.CARRIED:
		_cat.carried_animate(delta)
	_observe(delta)

	match _step:
		Step.SPAWN:
			if _step_frames > 2:
				_next(Step.WANDERING)
		Step.WANDERING:
			# Let the cat's own timers take it through idle and wander at least once each.
			if _saw("IDLE", CatPose.IDLE) and _saw("WANDER", CatPose.WALK):
				_next(Step.APPROACH)
			elif _step_frames > 60 * 12:
				check("the cat idles and wanders on its own", false, str(_seen))
				_finish()
		Step.APPROACH:
			_marker.global_position = _cat.global_position + Vector3(2.0, 0, 0)
			if _state() == "FLEE":
				_next(Step.FLEEING)
			elif _step_frames > 120:
				check("walking up alerts the cat and it bolts", false, "state=%s" % _state())
				_finish()
		Step.FLEEING:
			_follow(2.5)
			_flee_phase()
			if _state() == "TIRED":
				_next(Step.TIRING)
		Step.TIRING:
			_follow(3.0)
			if _step_frames == 12:
				_capture()
		Step.CARRIED:
			_carried_phase()
		Step.THROWN:
			_thrown_phase()
			if _state() == "FLEE":
				_next(Step.LANDED)
		Step.LANDED:
			if _step_frames == 6:
				_landed_checks()
				_finish()

	if _frames > 60 * 40 and _step != Step.DONE:
		check("the cycle completes", false, "stuck at step %s" % Step.keys()[_step])
		_finish()

# --- what is watched every frame -----------------------------------------------------------

func _observe(_delta: float) -> void:
	var state := _state()
	var asked := _host._pose
	if not _seen.has(state):
		_seen[state] = {}
	_seen[state][asked] = true

	# The mapping: every gameplay state asks the presentation for its pose. One frame of
	# grace right after a state change — the frame the player throws, the cat is moved
	# between parents and does not process — and none after that.
	var want := _expected_pose(state)
	var just_changed := state != _last_state
	_last_state = state
	if want != "" and asked != want and not just_changed and _mismatches.size() < 8:
		_mismatches.append("%s asked %s, want %s" % [state, asked, want])

	# The capture startle: count rising edges, on whichever view is showing.
	var reacting: bool = _host.active_view().is_reacting()
	if reacting and not _was_reacting:
		_react_fires += 1
	_was_reacting = reacting

	# Exactly one contact shadow is visible at any moment.
	if _visible_shadows() != 1:
		_shadow_errors += 1

## cat.gd's _animate(), restated as the spec this test holds it to.
func _expected_pose(state: String) -> String:
	var planar := Vector3(_cat.velocity.x, 0.0, _cat.velocity.z).length()
	var speed01 := clampf(planar / maxf(_cat.flee_speed, 0.001), 0.0, 1.0)
	match state:
		"ALERT": return CatPose.ALERT
		"FLEE": return CatPose.FLEE
		"TIRED": return CatPose.TIRED
		"THROWN": return CatPose.THROWN
		"CARRIED", "CAPTURED": return CatPose.CARRIED
		"IDLE", "WANDER":
			if planar < 0.15:
				return CatPose.IDLE
			return CatPose.RUN if speed01 > 0.45 else CatPose.WALK
	return ""

# --- phases --------------------------------------------------------------------------------

func _flee_phase() -> void:
	var planar := Vector3(_cat.velocity.x, 0.0, _cat.velocity.z).length()
	if _step_frames == 10:
		check("ALERT played the alert clip on the rigged view", _saw("ALERT", CatPose.ALERT))
	if _step_frames == 30:
		check("FLEE shows the flee clip, not run", _rigged().current_pose() == CatPose.FLEE,
			"blend tree in %s" % _rigged().current_pose())
		_speed_rigged = planar
		ViewModes.set_rigged_cats(false)          # F9, mid-flee
	if _step_frames == 34:
		_speed_procedural = planar
		var procedural := _host.active_view() as CatView
		_f9_flee_ok = _state() == "FLEE" and not _host.is_rigged() \
			and procedural != null and procedural.current_pose() == CatPose.FLEE
		ViewModes.set_rigged_cats(true)           # and back
	if _step_frames == 40:
		check("F9 mid-flee: still FLEE, procedural view flees too, then back to rigged",
			_f9_flee_ok and _state() == "FLEE" and _host.is_rigged()
			and _rigged().current_pose() == CatPose.FLEE)
		check("flee speed is cat.gd's whichever view is showing",
			absf(_speed_rigged - _speed_procedural) < 0.05 and _speed_rigged > _cat.wander_speed,
			"rigged %.2f m/s, procedural %.2f m/s" % [_speed_rigged, _speed_procedural])
		var rate := float(_rigged()._tree.get("parameters/speed/scale"))
		var speed01 := clampf(planar / _cat.flee_speed, 0.0, 1.0)
		check("flee playback rate follows the cat's speed",
			absf(rate - lerpf(CatModelView.SLOWEST, CatModelView.FASTEST, speed01)) < 0.01,
			"rate %.2f at speed01 %.2f" % [rate, speed01])

func _capture() -> void:
	check("TIRED shows the tired clip", _rigged().current_pose() == CatPose.TIRED)
	_react_fires = 0
	_was_reacting = false
	# The hands are where the player is, as player.gd's carry anchor is. A first version
	# left them at the origin while the stand-in stood wherever the chase ended, and the
	# throw then landed the cat further from "the player" than it bothers fleeing.
	_hands.global_position = _marker.global_position + Vector3(0, 1.0, 0)
	# player.gd, catching a cat: capture, then attach to the hands, in one go.
	_cat.capture()
	_cat.attach_to(_hands)
	_next(Step.CARRIED)

func _carried_phase() -> void:
	_carried_frames += 1
	if _carried_frames == 4:
		check("CARRIED entry fires the capture startle", _rigged().is_reacting() and _react_fires == 1,
			"reacting=%s fires=%d" % [_rigged().is_reacting(), _react_fires])
		check("under the startle, the pose is already the carried loop",
			_rigged().current_pose() == CatPose.CARRIED, _rigged().current_pose())
	if _carried_frames == 30:
		check("the startle finishes and gives way to the carried loop",
			not _rigged().is_reacting() and _rigged().current_pose() == CatPose.CARRIED
			and _rigged()._player.get_animation(CatPose.CARRIED).loop_mode == Animation.LOOP_LINEAR)
		ViewModes.set_rigged_cats(false)          # F9, mid-carry
	if _carried_frames == 34:
		var procedural := _host.active_view() as CatView
		_f9_carried_ok = _state() == "CARRIED" and procedural != null \
			and procedural.current_pose() == CatPose.CARRIED and not procedural.is_reacting()
		ViewModes.set_rigged_cats(true)
	if _carried_frames == 40:
		check("F9 mid-carry: still CARRIED, and neither view replays the capture",
			_f9_carried_ok and _state() == "CARRIED" and not _rigged().is_reacting())
	if _carried_frames == 90:
		check("over 90 carried frames the startle fired exactly once", _react_fires == 1,
			"fires=%d" % _react_fires)
		# player.gd's throw.
		_last_spin = 0.0
		_cat.throw_from(_hands.global_transform, Vector3.FORWARD)
		_next(Step.THROWN)

func _thrown_phase() -> void:
	var root := _cat.get_node("ModelRoot") as Node3D
	if _step_frames >= 2 and _state() == "THROWN":
		# Gameplay spins ModelRoot at THROW_SPIN; the presentation must add nothing to it.
		var step := root.rotation.x - _last_spin
		if _step_frames > 2 and absf(step - Balance.THROW_SPIN / 60.0) > 0.002:
			_spin_errors += 1
	_last_spin = root.rotation.x
	if _step_frames == 6:
		check("THROWN shows the thrown clip", _rigged().current_pose() == CatPose.THROWN)
		# The clip itself must not turn the whole body: the skeleton's root stays put.
		# A bone's pose rotation includes its rest orientation, so compare against rest.
		# The body bones and their limits are the model's (CatVisualModel.MODELS).
		var sk := _find(_rigged(), "Skeleton3D") as Skeleton3D
		var limits: Dictionary = CatVisualModel.info(_rigged().model)["body_bones"]
		var spun: Array[String] = []
		var turns: Array[String] = []
		for bone in limits:
			if sk.find_bone(bone) < 0:
				spun.append(bone + " missing")
				continue
			var turn := _turn_from_rest(sk, bone)
			turns.append("%s %.3f rad" % [bone, turn])
			if turn >= float(limits[bone]):
				spun.append(bone)
		check("the thrown clip adds no spin of its own", spun.is_empty(), ", ".join(turns))
		ViewModes.set_rigged_cats(false)          # F9, mid-air
	if _step_frames == 9:
		_f9_thrown_ok = _state() == "THROWN" and not _host.is_rigged()
		ViewModes.set_rigged_cats(true)
	if _step_frames == 12:
		check("F9 mid-air: still THROWN, flight unchanged", _f9_thrown_ok and _state() == "THROWN")

func _landed_checks() -> void:
	var root := _cat.get_node("ModelRoot") as Node3D
	check("the throw spins the cat exactly at gameplay's rate", _spin_errors == 0,
		"frames off: %d" % _spin_errors)
	# Only the spin axis is reset on landing; yaw is _face_motion turning toward the run.
	check("landing: back to FLEE, flee clip, spin reset to zero",
		_state() == "FLEE" and _rigged().current_pose() == CatPose.FLEE
		and is_zero_approx(root.rotation.x),
		"state %s, pose %s, spin %.3f" % [_state(), _rigged().current_pose(), root.rotation.x])

func _finish() -> void:
	_next(Step.DONE)
	var states_wanted := ["IDLE", "WANDER", "ALERT", "FLEE", "TIRED", "CARRIED", "THROWN"]
	var missing: Array[String] = []
	for s in states_wanted:
		if not _seen.has(s):
			missing.append(s)
	check("the cycle visited idle, wander, alert, flee, tired, carried, thrown",
		missing.is_empty(), "missing %s" % str(missing) if not missing.is_empty() else "")
	check("every frame asked the presentation for its state's pose", _mismatches.is_empty(),
		str(_mismatches))
	check("exactly one contact shadow visible on every frame", _shadow_errors == 0,
		"frames with != 1: %d" % _shadow_errors)
	print("\n=================================")
	print("checks: %d    failures: %d" % [checks, failures])
	print("RESULT: %s" % ("ALL PASS" if failures == 0 else "FAILURES PRESENT"))
	print("=================================")
	TestExit.quit(get_tree(), 0 if failures == 0 else 1)

# --- helpers ---------------------------------------------------------------------------------

func _next(step: Step) -> void:
	_step = step
	_step_frames = 0

func _state() -> String:
	return _cat.State.keys()[_cat.state]

func _saw(state: String, pose: String) -> bool:
	return _seen.has(state) and _seen[state].has(pose)

func _rigged() -> CatModelView:
	return _host._rigged

## Stays this far behind the cat, along the line it is running on.
func _follow(distance: float) -> void:
	var away := _cat.global_position - _marker.global_position
	away.y = 0.0
	if away.length() > 0.01:
		_marker.global_position = _cat.global_position - away.normalized() * distance

func _turn_from_rest(sk: Skeleton3D, bone_name: String) -> float:
	var bone := sk.find_bone(bone_name)
	var rest := sk.get_bone_rest(bone).basis.get_rotation_quaternion()
	return (rest.inverse() * sk.get_bone_pose_rotation(bone)).get_angle()

func _visible_shadows() -> int:
	var count := 0
	for view in [_host._rigged, _host._procedural]:
		if view == null or not view.visible:
			continue
		for child in view.get_children():
			if child is Decal and child.visible:
				count += 1
	return count

func _find(node: Node, type_name: String) -> Node:
	if node.get_class() == type_name:
		return node
	for child in node.get_children():
		var found := _find(child, type_name)
		if found != null:
			return found
	return null
