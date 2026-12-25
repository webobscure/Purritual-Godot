extends Node3D
## D15-L: the new visible dash is only a consequence of the shipped 170 ms move.
## Exercise the same Player scene with an empty floor, real colliders, Health, upgrades
## and cats; then use the shipped stage for actual input, notifications and HUD layout.
const MAIN := preload("res://scenes/world/ritual_clearing.tscn")
const PLAYER := preload("res://scenes/entities/player.tscn")
const CAT := preload("res://scenes/entities/cat.tscn")
const DT_MS := 1000.0 / 60.0
const DASH_STEP := 5.2 / 0.17 / 60.0
const EPS := 0.003

var checks := 0
var failures := 0
var fixture: Node3D
var main: Node
var p: CharacterBody3D
var hud: Node
var events: Array = []
var interruptions: Array[String] = []
var path: Array[Vector3] = []
var cat: CharacterBody3D
var pool_identity: Array = []

func check(label: String, ok: bool, detail := "") -> void:
	checks += 1
	if not ok: failures += 1
	print("  [%s] %s%s" % ["PASS" if ok else "FAIL", label, "   " + detail if detail else ""])

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()

func _run() -> void:
	print("=== DASH FEEDBACK / HUD ===")
	Events.dash_changed.connect(func(left: float, total: float, available: bool, carrying: bool) -> void:
		events.append([left, total, available, carrying]))
	await _open_floor()
	await _normal_dash()
	await _wall_and_slide()
	await _carry_and_drop()
	await _lifecycle()
	await _dispose()
	await _main_hud()
	await _dispose()
	print("checks: %d    failures: %d\nRESULT: %s" % [checks, failures, "ALL PASS" if failures == 0 else "FAILURES PRESENT"])
	TestExit.quit(get_tree(), 0 if failures == 0 else 1)

func _ticks(n: int) -> void:
	for i in n: await get_tree().physics_frame

func _frames(n: int) -> void:
	for i in n: await get_tree().process_frame

func _near(a: float, b: float, epsilon := EPS) -> bool:
	return absf(a - b) <= epsilon

func _flatten(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)

func _face(dir: Vector3) -> void:
	p.model_root.rotation = Vector3(0, atan2(-dir.x, -dir.z), 0)

func _place(at: Vector3, dir: Vector3 = Vector3.FORWARD) -> void:
	p.global_position = at
	p.velocity = Vector3.ZERO
	p._knockback = Vector3.ZERO
	_face(dir)
	path = [p.global_position]

func _box(at: Vector3, size: Vector3) -> StaticBody3D:
	var b := StaticBody3D.new()
	var c := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	c.shape = shape
	b.add_child(c)
	fixture.add_child(b)
	b.position = at
	return b

func _dispose() -> void:
	Pause.clear_all()
	HitStop.reset()
	for action in ["move_right", "move_up", "move_left", "move_down", "dash"]:
		Input.action_release(action)
	if is_instance_valid(main):
		if is_instance_valid(main.flow.boss): main.flow.boss.queue_free()
		main.enemy_spawner.clear()
		main.queue_free()
		while is_instance_valid(main): await _ticks(1)
	if is_instance_valid(fixture):
		fixture.queue_free()
		while is_instance_valid(fixture): await _ticks(1)
	for c in get_tree().get_nodes_in_group("cats"): c.queue_free()
	await _frames(1)

func _open_floor() -> void:
	await _dispose()
	RunState.begin_run(RunState.Mode.RUN, 1927)
	fixture = Node3D.new()
	fixture.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(fixture)
	_box(Vector3(0, -0.5, 0), Vector3(100, 1, 100))
	p = PLAYER.instantiate()
	fixture.add_child(p)
	p.auto_attack = false
	p.interaction_interrupted.connect(func(why: String) -> void: interruptions.append(why))
	Events.level_state_changed.emit("HUNT")
	_place(Vector3.ZERO)
	await _ticks(2)
	pool_identity = _pool_ids()
	check("pool retains exactly twelve mesh nodes and a shared geometry",
		pool_identity.size() == 12 and p._dash_trail.segments_showing() == 0
		and p._dash_trail.slots.all(func(slot: Dictionary) -> bool: return slot.node.mesh == p._dash_trail.slots[0].node.mesh))
	check("real Player scene owns original 0.4m capsule, no gameplay collision changes",
		_near((p.get_node("Collision").shape as CapsuleShape3D).radius, 0.4)
		and p.collision_layer == 2 and p.collision_mask == 1)

func _latest() -> Array:
	return events[-1] if not events.is_empty() else [-1.0, -1.0, false, false]

func _report(left: float, total: float, available: bool, carrying: bool) -> bool:
	var a := _latest()
	return _near(a[0], left) and _near(a[1], total) and a[2] == available and a[3] == carrying

func _ready_again() -> void:
	for i in 180:
		if p._dash_cooldown <= 0.0 and p._dash_left <= 0.0: break
		await _ticks(1)
	check("dash is ready from the original timers", p._dash_cooldown <= 0.0 and p._dash_left <= 0.0)

func _record(n: int) -> void:
	for i in n:
		await _ticks(1)
		path.append(p.global_position)

func _shift() -> void:
	var press := InputEventKey.new()
	press.physical_keycode = KEY_SHIFT
	press.pressed = true
	Input.parse_input_event(press)

func _shift_up() -> void:
	var press := InputEventKey.new()
	press.physical_keycode = KEY_SHIFT
	press.pressed = false
	Input.parse_input_event(press)

func _normal_dash() -> void:
	check("initial signal exposes real 1s readiness, no carried cat", _report(0.0, 1.0, true, false), str(_latest()))
	var count := events.size()
	await _ticks(9)
	check("unchanged idle state does not emit repeated dash notifications", events.size() == count)
	Pause.request(&"dash_feedback_test")
	check("pause at zero remaining shows unavailable LOCKED, not ready", not p.dash_available() and _report(0, 1, false, false))
	Pause.release(&"dash_feedback_test")
	check("resuming at zero remaining publishes ready without spending anything", p.dash_available() and _report(0, 1, true, false))
	_place(Vector3.ZERO, Vector3.FORWARD)
	interruptions.clear()
	var original_attack: float = p._attack_cooldown
	var original_spell: float = p.ritual_cast.remaining
	p._try_dash()
	check("acceptance is same 170ms, 1000ms, 220ms; no false attack/cast",
		_near(p._dash_left, 170) and _near(p._dash_cooldown, 1000)
		and _near(p.health._invuln_left, 220) and interruptions == ["dash"]
		and p._attack_cooldown == original_attack and p.ritual_cast.remaining == original_spell)
	check("acceptance publishes the spent 1s countdown synchronously", _report(1.0, 1.0, false, false), str(_latest()))
	var saved_dir: Vector3 = p._dash_dir
	var hp: int = p.health.hp
	check("real Health rejects damage during dash i-frames", not p.health.apply_damage(1) and p.health.hp == hp)
	_face(Vector3.RIGHT)
	count = events.size()
	p._try_dash()
	check("rejected repeated dash does not touch direction, timers, i-frames or signal",
		p._dash_dir == saved_dir and _near(p._dash_left, 170) and _near(p._dash_cooldown, 1000)
		and _near(p.health._invuln_left, 220) and interruptions.size() == 1 and events.size() == count)
	Input.action_press("move_right")
	await _record(4)
	check("first four ticks move along accepted facing, not new input or model rotation",
		p._dash_dir.is_equal_approx(Vector3.FORWARD) and _near(p.global_position.x, 0.0)
		and _near(-p.global_position.z, 4.0 * DASH_STEP, 0.025)
		and p._view.pose == PlayerView.POSE_DASH and p.model_root.rotation.y < -0.05, str(p.global_position))
	check("original timers spend exactly four scaled physics deltas",
		_near(p._dash_left, 170 - 4.0 * DT_MS) and _near(p._dash_cooldown, 1000 - 4.0 * DT_MS)
		and _near(p.health._invuln_left, 220 - 4.0 * DT_MS)
		and _report(p._dash_cooldown / 1000.0, 1.0, false, false))
	# QUICK RECOVERY must not rewrite this spent cooldown or denominator.
	var remaining: float = p._dash_cooldown
	check("real QUICK RECOVERY upgrades the next dash and extra weapons only",
		RunState.upgrades.take(UpgradeRegistry.get_upgrade(UpgradeRegistry.QUICK_RECOVERY))
		and _near(RunState.value(RunState.DASH_COOLDOWN), 900)
		and _near(RunState.value(RunState.WEAPON_COOLDOWN), 0.9)
		and _near(RunState.value(RunState.DASH_DISTANCE), 5.2))
	check("mid-dash upgrade preserves committed cooldown and ratio denominator",
		_near(p._dash_cooldown, remaining) and _report(remaining / 1000.0, 1.0, false, false))
	Input.action_release("move_right")
	await _record(6)
	_check_path("unblocked")
	check("no transient ghost siblings are allocated during unblocked dash", fixture.get_child_count() == 2)
	check("legacy pre-movement timer ordering gives ten full steps, not an extra tick",
		_near(p._dash_left, 170.0 - 10.0 * DT_MS) and _near(p.global_position.x, 0.0)
		and _near(-p.global_position.z, 10.0 * DASH_STEP, 0.03), str(p.global_position))
	await _ticks(1)
	check("eleventh tick ends the dash and begins ordinary deceleration, not full-speed dash",
		p._dash_left == 0.0 and p._view.pose != PlayerView.POSE_DASH
		and _near(-p.velocity.z, 5.2 / 0.17 - p.deceleration / 60.0, 0.025))
	await _ticks(2)
	check("220ms protect after the 170ms move has finished", p.health.is_invulnerable()
		and not p.health.apply_damage(1) and _near(p.health._invuln_left, 220.0 - 13.0 * DT_MS))
	await _ticks(1)
	check("dash i-frames expire on the fourteenth tick; damage lands normally",
		not p.health.is_invulnerable() and p.health.apply_damage(1) and p.health.hp == hp - 1)
	HitStop.reset()
	await _ready_again()
	check("ready state uses new 900ms future denominator", _report(0, 0.9, true, false), str(_latest()))
	_place(Vector3.ZERO)
	p._try_dash()
	check("the next accepted dash actually uses 900ms", _near(p._dash_cooldown, 900) and _report(0.9, 0.9, false, false))
	await _ready_again()

func _wall_and_slide() -> void:
	# A wall whose blocking plane is x=1.9; player radius is 0.4.
	var wall := _box(Vector3(2, 1, 0), Vector3(0.2, 2, 30))
	_place(Vector3.ZERO, Vector3.RIGHT)
	await _ticks(2)
	p._try_dash()
	await _record(10)
	check("head-on wall physically blocks movement at x≈1.50, not nominal 5.2m",
		p.global_position.x > 1.45 and p.global_position.x < 1.52 and absf(p.global_position.z) < 0.02, str(p.global_position))
	# Every visible segment/mark must be rooted on a swept position produced by physics.
	_check_path("wall")
	await _ready_again()
	_place(Vector3.ZERO, Vector3(1, 0, -1).normalized())
	await _ticks(1)
	p._try_dash()
	await _record(10)
	check("diagonal dash really slides down the wall while locked direction stays diagonal",
		p.global_position.x > 1.45 and p.global_position.x < 1.52 and p.global_position.z < -2.9
		and p._dash_dir.is_equal_approx(Vector3(1, 0, -1).normalized()), str(p.global_position))
	_check_path("slide")
	await _ready_again()
	wall.queue_free()
	await _frames(2)

func _give_cat() -> CharacterBody3D:
	var c: CharacterBody3D = CAT.instantiate()
	c.definition = CatRegistry.get_species(CatRegistry.NORMAL)
	c.serial = RunState.next_serial(&"cat")
	(p.get_parent() as Node3D).add_child(c)
	c.global_position = p.global_position + Vector3(0.7, 0, 0)
	await _ticks(2)
	var held: bool = c.capture() and c.attach_to(p.carry_anchor)
	if held:
		p._carried_cat = c
		Events.player_carry_changed.emit(true)
	check("actual Normal Cat captured and attached to live cradle", held and p.is_carrying())
	await _ticks(32)
	return c

func _carry_and_drop() -> void:
	_place(Vector3.ZERO)
	cat = await _give_cat()
	_place(Vector3.ZERO)
	var original_anchor: Vector3 = p.carry_anchor.position
	check("carry notification updates immediately to shortened ready dash", _report(0, 0.9, true, true), str(_latest()))
	check("real carried dash speed is 0.55x, not regular carry walking multiplier",
		_near(p._dash_speed(), 5.2 / 0.17 * 0.55))
	p._try_dash()
	await _record(10)
	check("carry dash covers exactly 0.55x the same ten original full steps",
		_near(-p.global_position.z, 10 * DASH_STEP * 0.55, 0.03)
		and _near(p._dash_left, 170.0 - 10 * DT_MS), str(p.global_position))
	check("carried dash preserves cat gameplay anchor and its live two-handed picture",
		cat.get_parent() == p.carry_anchor and p._view.held() == cat.presentation()
		and p._view.carrying and p.carry_anchor.position.is_equal_approx(original_anchor)
		and cat.global_position.distance_to(p.carry_anchor.global_position) < 0.0005
		and cat.presentation().global_position.distance_to(p._view.hold_transform().origin) < 0.03)
	_check_path("carried")
	await _ready_again()
	_place(Vector3.ZERO)
	p._try_dash()
	await _record(4)
	var before: Vector3 = p.global_position
	var left: float = p._dash_left
	var cd: float = p._dash_cooldown
	var old_dir: Vector3 = p._dash_dir
	check("actual snatch drops the held cat during dash, no damage",
		p.knock_cat_loose(null) and not p.is_carrying() and cat.get_parent() != p.carry_anchor and cat.state == cat.State.IDLE)
	check("drop keeps live dash direction/timers and i-frame extension exactly as before",
		_near(p._dash_left, left) and _near(p._dash_cooldown, cd) and p._dash_dir == old_dir
		and _near(p.health._invuln_left, 900) and _report(cd / 1000.0, 0.9, false, false))
	await _record(6)
	check("same dash accelerates from carrying to full-speed immediately on real drop",
		_near(before.z - p.global_position.z, 6 * DASH_STEP, 0.035)
		and _near(-p.global_position.z, 4 * DASH_STEP * 0.55 + 6 * DASH_STEP, 0.035), str(p.global_position))
	check("drop clears grip and original anchor remains intact", not p._view.carrying and p._view.held() == null
		and p.carry_anchor.position.is_equal_approx(original_anchor))
	_check_path("mid-drop")
	cat.queue_free()
	await _ready_again()

func _pool_ids() -> Array:
	var result := []
	for slot: Dictionary in p._dash_trail.slots:
		var n: MeshInstance3D = slot.node
		result.append([n.get_instance_id(), n.mesh.get_instance_id()])
	return result

func _shown() -> Array:
	var visible_slots := []
	for slot: Dictionary in p._dash_trail.slots:
		if slot.node.visible: visible_slots.append(slot)
	return visible_slots

func _trail_snapshot() -> Array:
	var result := []
	for slot: Dictionary in _shown():
		var n: MeshInstance3D = slot.node
		result.append([slot.serial, slot.from, slot.to, slot.age, n.global_transform,
			n.material_override.get_instance_id()])
	return result

func _check_path(label: String) -> void:
	var all_on_path := true
	var longest := 0.0
	for slot: Dictionary in _shown():
		var from := _flatten(slot.from)
		var to := _flatten(slot.to)
		var n: MeshInstance3D = slot.node
		var matched := false
		for i in range(1, path.size()):
			if from.distance_to(_flatten(path[i-1])) < 0.006 and to.distance_to(_flatten(path[i])) < 0.006:
				matched = true
				break
		longest = maxf(longest, from.distance_to(to))
		var actual_start := _flatten(n.global_position)
		var actual_tip := _flatten(n.global_transform * Vector3(0, 0, -1))
		all_on_path = all_on_path and matched and n.top_level and n.global_position.y >= 0.07 \
			and from.distance_to(to) <= DASH_STEP + 0.03 and n.global_transform.is_finite() \
			and actual_start.distance_to(from) < 0.006 and actual_tip.distance_to(to) < 0.006 \
			and n.material_override in p._dash_trail._inks and not n.material_override.no_depth_test
	var visible_count: int = p._dash_trail.segments_showing()
	check("%s: every visible segment is world-locked on consecutive actual move_and_slide endpoints" % label,
		all_on_path and visible_count == _shown().size() and visible_count <= 12,
		"%d segments, longest %.3f m" % [visible_count, longest])
	if label in ["unblocked", "slide", "carried", "mid-drop"]:
		check("%s: actual movement produces a visible trail (not just no ghosts)" % label, visible_count > 0)

## Saturate the exact retained renderer with diagnostic inputs (separate from
## physics integration above). Oldest samples may be replaced, but never spawn
## a new mesh/material, interpolate across a teleport or draw a wall-contact tick.
func _pool_saturation() -> void:
	var trail: Node3D = p._dash_trail
	trail.cancel()
	var geometry: ArrayMesh = trail.slots[0].node.mesh
	var vertices: PackedVector3Array = geometry.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var within := true
	for v in vertices:
		within = within and v.z >= -1.0001 and v.z <= 0.0001 and absf(v.x) <= 0.216 and absf(v.y) < 0.00001
	check("retained mesh occupies exactly local 0..−1 path, narrow enough for player's actual capsule",
		within and not vertices.is_empty() and _near(geometry.get_aabb().size.z, 1)
		and geometry.get_aabb().size.x <= 0.432)
	var ink_ids := []
	var materials_ok: bool = trail._inks.size() == 6
	var previous_alpha := INF
	for ink: StandardMaterial3D in trail._inks:
		ink_ids.append(ink.get_instance_id())
		materials_ok = materials_ok and ink.albedo_color.a > 0 and ink.albedo_color.a < previous_alpha \
			and ink.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA and not ink.no_depth_test
		previous_alpha = ink.albedo_color.a
	check("six distinct shared immutable fade steps are depth-tested and decreasing alpha",
		materials_ok and ink_ids.size() == 6)
	trail.begin_dash()
	var count: int = trail.samples_shown
	check("blocked, stopped, oversized, vertical and nonfinite samples are rejected",
		not trail.record_segment(Vector3.ZERO, Vector3.FORWARD * 0.3, 0.5, true)
		and not trail.record_segment(Vector3.ZERO, Vector3.ZERO, 0.5)
		and not trail.record_segment(Vector3.ZERO, Vector3.FORWARD * 7.0, 0.5)
		and not trail.record_segment(Vector3.ZERO, Vector3(0, 2, -0.3), 0.5)
		and not trail.record_segment(Vector3.INF, Vector3.ZERO, 0.5)
		and trail.samples_shown == count and trail.segments_showing() == 0)
	var recorded := true
	for i in 30:
		var start := Vector3(0, 0, -0.3 * i)
		recorded = trail.record_segment(start, start + Vector3.FORWARD * 0.3, 0.5) and recorded
	var oldest := INF
	for slot: Dictionary in _shown(): oldest = minf(oldest, slot.serial)
	check("thirty accepted diagnostic samples saturate twelve reusable slots, retaining newest serials",
		recorded and trail.segments_showing() == 12 and trail.samples_shown == count + 30
		and trail.get_child_count() == 12 and _pool_ids() == pool_identity and oldest >= trail._serial - 11)
	trail.end_dash()
	check("ended trail refuses new segments yet existing fade remains", not trail.record_segment(Vector3.ZERO,
		Vector3.FORWARD * 0.3, 0.5) and trail.segments_showing() == 12)
	# Exercise exact logical age separately; no actual frame drift may affect this check.
	trail.set_process(false)
	trail._process(0.08)
	check("half-life remains visible using shared middle opacity resource",
		trail.segments_showing() == 12 and _shown().all(func(slot: Dictionary) -> bool:
			return _near(slot.age, 0.08) and slot.node.material_override == trail._inks[3]))
	trail._process(0.079)
	check("all segments remain until just before .160s",
		trail.segments_showing() == 12 and _shown().all(func(slot: Dictionary) -> bool: return _near(slot.age, 0.159)))
	trail._process(0.0011)
	check("expiry at .160s hides all without new allocations or changed materials",
		trail.segments_showing() == 0 and _pool_ids() == pool_identity
		and trail._inks.map(func(ink: StandardMaterial3D) -> int: return ink.get_instance_id()) == ink_ids)
	trail.cancel()

func _lifecycle() -> void:
	_pool_saturation()
	_place(Vector3.ZERO, Vector3.FORWARD)
	p._try_dash()
	await _record(4)
	check("accepted dash records real segments, not old temporary capsule ghosts",
		p._dash_trail.recording and p._dash_trail.segments_showing() > 0 and _pool_ids() == pool_identity
		and p._dash_trail.get_child_count() == 12)
	# At one instant pause holds all of gameplay, each retained transform, age and material.
	var frozen := _trail_snapshot()
	var cd: float = p._dash_cooldown
	var left: float = p._dash_left
	var hp_left: float = p.health._invuln_left
	var at: Vector3 = p.global_position
	Pause.request(&"dash_feedback_test")
	await _ticks(20)
	check("a real pause spends no dash, cooldown, i-frames, movement or trail fade",
		_near(p._dash_cooldown, cd) and _near(p._dash_left, left)
		and _near(p.health._invuln_left, hp_left) and p.global_position == at and _trail_snapshot() == frozen)
	Pause.release(&"dash_feedback_test")
	# HitStop is the real 0.08 speed engine clock. Compare the scaled amount spent.
	HitStop.request(350.0)
	# The scale is applied on the next rendered frame; then sample an actual 4-tick span.
	await _frames(2)
	cd = p._dash_cooldown
	left = p._dash_left
	hp_left = p.health._invuln_left
	at = p.global_position
	var ages := _trail_snapshot()
	await _record(4)
	var spent: float = cd - p._dash_cooldown
	check("hit-stop slows all original timers and physical dash displacement together",
		spent > 0.0 and spent < 4 * DT_MS * 0.3 and _near(left - p._dash_left, spent)
		and _near(hp_left - p.health._invuln_left, spent)
		and _near(at.distance_to(p.global_position), 5.2 / 0.17 * spent / 1000.0, 0.01),
		"%.3f ms, %.3f m" % [spent, at.distance_to(p.global_position)])
	var found := 0
	var age_ok := true
	for old: Array in ages:
		for now: Array in _trail_snapshot():
			if now[0] == old[0]:
				found += 1
				age_ok = age_ok and _near(now[3] - old[3], spent / 1000.0, 0.004) and now[4] == old[4]
	check("existing retained trail ages use the same slowed game clock and world anchors", age_ok and found > 0,
		"%d unchanged segments; %.2fms" % [found, spent])
	HitStop.reset()
	# Teleport between actual ticks, not part of move_and_slide: no strip bridging old and new points.
	frozen = _trail_snapshot()
	at = p.global_position
	p.global_position += Vector3(20, 0, 0)
	var new_origin: Vector3 = p.global_position
	await _ticks(1)
	var no_bridge := true
	var old_preserved := 0
	for now: Array in _trail_snapshot():
		var segment_from: Vector3 = now[1]
		var segment_to: Vector3 = now[2]
		no_bridge = no_bridge and segment_from.distance_to(segment_to) < DASH_STEP + 0.04
		if absf(segment_from.x - at.x) < 0.01:
			for old: Array in frozen:
				if now[0] == old[0] and now[4] == old[4]: old_preserved += 1
		else:
			no_bridge = no_bridge and absf(segment_from.x - new_origin.x) < 0.03
	check("teleport outside move_and_slide cannot stretch a ghost across the gap; prior samples stay in world",
		no_bridge and old_preserved > 0)
	cd = p._dash_cooldown
	left = p._dash_left
	p.control_enabled = false
	check("control lock clears and stops trail synchronously, preserving committed gameplay timers",
		not p._dash_trail.recording and p._dash_trail.segments_showing() == 0
		and _near(p._dash_cooldown, cd) and _near(p._dash_left, left) and not p.dash_available())
	at = p.global_position
	p.control_enabled = true
	await _ticks(2)
	check("control re-enable during same dash cannot resurrect trail or cancel committed displacement",
		not p._dash_trail.recording and p._dash_trail.segments_showing() == 0
		and p.global_position.distance_to(at) > 0.01 and p._dash_cooldown < cd)
	await _ready_again()
	_place(Vector3.ZERO)
	p._try_dash()
	await _ticks(3)
	check("next real accepted dash reuses pool and can show trail again",
		p._dash_trail.recording and p._dash_trail.segments_showing() > 0 and _pool_ids() == pool_identity)
	# A phase exit is presentation cancellation, not an edit to the committed move.
	cd = p._dash_cooldown
	left = p._dash_left
	Events.level_state_changed.emit("BOSS_SUMMON")
	check("non-playing phase clears old trail without editing active/cooldown clocks",
		not p._dash_trail.recording and p._dash_trail.segments_showing() == 0
		and _near(cd, p._dash_cooldown) and _near(left, p._dash_left))
	Events.level_state_changed.emit("HUNT")
	await _ticks(3)
	check("returning to play does not resurrect the interrupted dash trail", p._dash_trail.segments_showing() == 0)
	await _ready_again()
	p._try_dash()
	await _ticks(3)
	cd = p._dash_cooldown
	left = p._dash_left
	RunState.begin_run(RunState.Mode.RUN, 1928)
	p.auto_attack = false
	check("run replacement synchronously clears visuals but leaves original dash commitment clocks",
		p._dash_trail.segments_showing() == 0 and not p._dash_trail.recording
		and _near(cd, p._dash_cooldown) and _near(left, p._dash_left) and _near(RunState.value(RunState.DASH_COOLDOWN), 1000))
	check("reset mid-cooldown keeps accepted 900ms denominator, not reset default",
		_report(cd / 1000.0, 0.9, false, false), str(_latest()))
	await _ticks(3)
	check("no pre-reset segment resurrects", p._dash_trail.segments_showing() == 0 and _pool_ids() == pool_identity)
	await _ready_again()
	check("new run readiness uses default 1000ms", _report(0, 1, true, false), str(_latest()))
	p.control_enabled = false
	interruptions.clear()
	_shift()
	await _ticks(2)
	_shift_up()
	check("actual Shift while controls locked cannot start a dash or draw trail",
		p._dash_left == 0 and p._dash_cooldown == 0 and interruptions.is_empty()
		and p._dash_trail.segments_showing() == 0 and not p.dash_available() and _report(0, 1, false, false))
	p.control_enabled = true
	_place(Vector3.ZERO)
	p._try_dash()
	await _ticks(4)
	check("actual accepted dash produces bounded reusable geometry even after many cycles",
		p._dash_trail.segments_showing() > 0 and _pool_ids() == pool_identity and p._dash_trail.get_child_count() == 12)
	# Last visible strips should fade only on scaled game time after actual dash ends.
	await _ticks(7)
	check("dash ends on original tick eleven; trail stops emission but can still fade",
		p._dash_left == 0 and not p._dash_trail.recording and p._dash_trail.segments_showing() > 0)
	await _ticks(11)
	check("all segments expired within .16 game-time seconds of final move, without freeing pool",
		p._dash_trail.segments_showing() == 0 and _pool_ids() == pool_identity)
	await _ready_again()
	p._try_dash()
	await _ticks(3)
	cd = p._dash_cooldown
	p.health._invuln_left = 0.0
	check("real lethal Health hit is accepted during the fixture's forced i-frame gap", p.health.apply_damage(p.health.hp))
	check("death clears trail and stops dash exactly like legacy, spends no extra cooldown",
		p._dash_left == 0 and _near(p._dash_cooldown, cd) and p._view.dead and not p.dash_available()
		and p._dash_trail.segments_showing() == 0 and not p._dash_trail.recording)
	HitStop.reset()
	await _ready_again()
	interruptions.clear()
	_shift()
	await _ticks(2)
	_shift_up()
	check("dead real input never starts another dash or re-shows old trail",
		p._dash_left == 0 and p._dash_cooldown == 0 and interruptions.is_empty()
		and p._dash_trail.segments_showing() == 0 and not p.dash_available())

func _hud_observes() -> bool:
	var a := _latest()
	var expected := "READY" if a[2] else ("%.1fs" % maxf(a[0], 0.1) if a[0] > 0 else "LOCKED")
	return hud._dash_name.text == "SHIFT DASH" and hud._dash_status.text == expected 		and hud._dash_carry.text == ("SHORT" if a[3] else "") 		and _near(hud._dash_bar.value, clampf(1.0 - a[0] / maxf(a[1], 0.001), 0.0, 1.0))

func _hud_detail() -> String:
	return "event %s; status %s; bar %.6f (step %.6f); dash %.1f; interrupts %s; gesture %d; swinging %s; paused %s" % [
		str(_latest()), hud._dash_status.text, hud._dash_bar.value, hud._dash_bar.step,
		p._dash_left, interruptions, p._view.ritual_gesture_releases, p.is_swinging(), get_tree().paused]

func _fits_label(label: Label) -> bool:
	var font: Font = label.get_theme_font("font")
	var width: float = font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
		label.get_theme_font_size("font_size")).x
	return width <= label.size.x + 0.5

func _main_hud() -> void:
	RunState.requested_mode = RunState.Mode.RUN
	RunState.requested_seed = 821
	main = MAIN.instantiate()
	main.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(main)
	for i in 180:
		if main.flow.state_name() == "HUNT": break
		await _ticks(1)
	check("shipped stage reached HUNT", main.flow.state_name() == "HUNT")
	p = main.player
	p.auto_attack = false
	p.global_position = Vector3(0, 0, 11)
	main.waves.active = false
	main.spawner.set_enabled(false)
	main.enemy_spawner.clear()
	for c in get_tree().get_nodes_in_group("cats"): c.queue_free()
	hud = main.get_node("HUD")
	await _ticks(3)
	check("real HUNT starts with READY HUD and original cast section, not stale intro lock",
		p.dash_available() and _report(0, 1, true, false) and _hud_observes()
		and hud._cast_plate.visible and hud._cast_status.text == "READY")
	check("only one shared plate and one of every dash control",
		hud.find_children("RitualCastPlate", "PanelContainer", true, false).size() == 1
		and hud.find_children("DashStatus", "Label", true, false).size() == 1
		and hud._cast_plate.is_ancestor_of(hud._dash_status))
	interruptions.clear()
	p.interaction_interrupted.connect(func(why: String) -> void: interruptions.append(why))
	_shift()
	await _ticks(2)
	_shift_up()
	check("actual Shift in shipped scene accepts dash and drives HUD progress+time",
		p._dash_left > 0 and p._dash_cooldown > 0 and interruptions == ["dash"] and _hud_observes()
		and hud._dash_status.text != "READY" and hud._dash_bar.value < 0.2, _hud_detail())
	# Actual concurrent combat paths still start independently while displacing.
	var basic_attacks: int = p._view.attacks
	var cast_releases: int = p._view.ritual_gesture_releases
	p._try_attack(0)
	check("actual dagger and magic can start independently during an accepted dash",
		p.try_ritual_cast(Vector3.FORWARD) and p._attack_cooldown > 0 and p._attack_windup > 0
		and p._dash_left > 0 and p.ritual_cast.pending and p._view.attacks == basic_attacks + 1)
	await _ticks(24)
	check("dagger and cast play their own real windup/release clocks during and after dash",
		not p.ritual_cast.pending and p._view.ritual_gesture_releases == cast_releases + 1
		and not p.is_swinging() and p._view.attacks == basic_attacks + 1 and _hud_observes(), _hud_detail())
	# A real level-up modal pauses timer and hides both sections; restoration follows the
	# same signal-driven HUD state, not a local timer or extra status copy.
	var cd: float = p._dash_cooldown
	RunState.experience.add_xp(RunState.experience.to_next())
	for i in 120:
		if main.level_up.is_open(): break
		await _ticks(1)
	await _frames(2)
	check("actual level-up modal hides both ability readouts and pauses the game",
		main.level_up.is_open() and get_tree().paused and not hud._cast_plate.visible
		and not hud._dash_status.is_visible_in_tree() and not hud._cast_status.is_visible_in_tree())
	cd = p._dash_cooldown
	var progress: float = hud._dash_bar.value
	var status: String = hud._dash_status.text
	await _ticks(25)
	check("modal spends no committed cooldown or visible status behind it",
		_near(cd, p._dash_cooldown) and _near(progress, hud._dash_bar.value) and status == hud._dash_status.text)
	if main.level_up.is_open(): main.level_up.choose(0)
	await _ticks(2)
	check("close real choice restores same HUD, observing live countdown", not main.level_up.is_open()
		and not get_tree().paused and hud._cast_plate.visible and _hud_observes(), _hud_detail())
	await _ready_again()
	p.control_enabled = false
	check("real control lock at rest shows LOCKED not fake READY", _hud_observes() and hud._dash_status.text == "LOCKED")
	p.control_enabled = true
	check("unlock republishes READY synchronously", _hud_observes() and hud._dash_status.text == "READY")
	cat = await _give_cat()
	check("live held cat shows SHORT without changing ready/cooldown", _hud_observes() and hud._dash_carry.text == "SHORT"
		and hud._dash_status.text == "READY")
	var win := get_window()
	var original_size := win.size
	# Use actual viewport stretch and layouts, not mock dimensions.
	for size in [Vector2i(1280, 720), Vector2i(800, 600), Vector2i(1600, 900), Vector2i(1920, 1080)]:
		win.size = size
		await _ticks(3)
		await _frames(4)
		var screen := Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size)
		var scale: float = get_viewport().get_final_transform().get_scale().x
		var plate: Rect2 = hud._cast_plate.get_global_rect()
		var altar: Rect2 = hud._altar.get_global_rect()
		var vitals: Rect2 = hud._vitals.get_global_rect()
		var clock: Rect2 = hud._clock_plate.get_global_rect()
		check("%s: actual viewport keeps combined ability plate apart from altar, vitals and clock" % size,
			win.size == size and screen.encloses(plate) and screen.encloses(altar) and screen.encloses(vitals)
			and screen.encloses(clock) and not plate.intersects(altar) and not plate.intersects(vitals)
			and not plate.intersects(clock) and not altar.intersects(vitals) and not altar.intersects(clock),
			"%s vs altar %s, viewport %s" % [plate, altar, screen])
		var labels_ok := true
		var parts: Array = [hud._cast_name, hud._cast_bar, hud._cast_status, hud._dash_name,
			hud._dash_carry, hud._dash_bar, hud._dash_status]
		for part in parts:
			labels_ok = labels_ok and plate.encloses(part.get_global_rect())
			if part is Label:
				labels_ok = labels_ok and _fits_label(part) and part.get_theme_font_size("font_size") * scale >= 12.0
			for other in parts:
				if part != other: labels_ok = labels_ok and not part.get_global_rect().intersects(other.get_global_rect())
		check("%s: SHORT, dash and existing cast key/status fit without overlap, all >=12px" % size, labels_ok)
		# Synthetic signal isolates HUD responsiveness: no independent timer runs while
		# actual player physics is temporarily disabled, and positive 0.03 never says 0s/READY.
		p.set_physics_process(false)
		Events.dash_changed.emit(0.44, 0.88, false, true)
		await _frames(4)
		check("%s: event-only HUD holds half-filled 0.44/0.88 cooldown while no player tick arrives" % size,
			_hud_observes() and _near(hud._dash_bar.value, 0.5) and hud._dash_status.text == "0.4s")
		Events.dash_changed.emit(0.03, 0.9, false, true)
		check("%s: last fraction stays 0.1s, never premature READY" % size, hud._dash_status.text == "0.1s")
		Events.dash_changed.emit(0.0, 0.9, true, false)
		await _frames(3)
		check("%s: blank SHORT reserves the same plate and bar width" % size,
			hud._dash_carry.text == "" and hud._cast_plate.get_global_rect().is_equal_approx(plate))
		p.set_physics_process(true)
		# Restore live test readout, refreshing on an actual control transition, not an artificial clock.
		p.control_enabled = false
		p.control_enabled = true
	win.size = original_size
	await _ticks(3)
	check("real cat drop clears SHORT and leaves HUD readiness", p.knock_cat_loose(null) and _hud_observes()
		and hud._dash_carry.text == "" and hud._dash_status.text == "READY")
	cat.queue_free()
	# Phase notifications are the actual HUD lifecycle contract; boss and hunt are the
	# only shown states, and no synthetic fake player clock runs in a cinematic.
	for phase in ["RITUAL_COMPLETE", "BOSS_SUMMON", "BOSS_FIGHT", "VICTORY", "HUNT"]:
		Events.level_state_changed.emit(phase)
		check("phase %s uses shared cast/dash visibility" % phase,
			hud._cast_plate.visible == (phase in ["BOSS_FIGHT", "HUNT"])
			and hud._dash_status.is_visible_in_tree() == (phase in ["BOSS_FIGHT", "HUNT"]))
