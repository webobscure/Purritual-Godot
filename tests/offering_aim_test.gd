extends Node3D
## D15-M: an observational offering aid must never become a second throwing/scoring
## authority. Use the actual shipped Player, Cat, Pit, input and HUD. The independent
## trajectory oracle below implements the old cat integrator literally, for comparison.
const MAIN := preload("res://scenes/world/ritual_clearing.tscn")
const CAT := preload("res://scenes/entities/cat.tscn")
const ENEMY := preload("res://scenes/entities/enemy.tscn")
const DT := 1.0 / 60.0
const EPS := 0.006

var checks := 0
var failures := 0
var main: Node
var p: CharacterBody3D
var pit: Node3D
var hud: Node
var aim: Node3D
var feedback: CatchFeedback
var cat: CharacterBody3D
var statuses: Array[StringName] = []
var launches: Array = []
var offerings: Array = []
var sacrificed: Array = []
var captures: Array = []
var capture_cues: Array = []
var catch_results: Array[StringName] = []
var resource_ids: Array = []
var stops: Array[float] = []
var shakes: Array[float] = []

func check(label: String, ok: bool, detail := "") -> void:
	checks += 1
	if not ok: failures += 1
	print("  [%s] %s%s" % ["PASS" if ok else "FAIL", label, "   " + detail if detail else ""])

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()

func _run() -> void:
	print("=== OFFERING AIM ===")
	Events.offering_aim_changed.connect(func(status: StringName) -> void: statuses.append(status))
	Events.cat_captured.connect(func(c: Node3D) -> void:
		captures.append(c.get_instance_id())
		capture_cues.append([_status(), aim.dot_count, p.is_carrying()]))
	Events.cat_thrown.connect(func(c: Node3D) -> void:
		launches.append({"id": c.get_instance_id(), "origin": c.global_position, "velocity": c._throw_velocity,
			"status": _status(), "visible": aim.dot_count > 0}))
	Events.cat_sacrificed.connect(func(c: Node3D, n: int) -> void: sacrificed.append([c.get_instance_id(), n]))
	Events.offering_made.connect(func(receipt: Dictionary) -> void: offerings.append(receipt.duplicate(true)))
	Events.hit_stop.connect(func(ms: float) -> void: stops.append(ms))
	Events.camera_shake.connect(func(strength: float) -> void: shakes.append(strength))
	await _start()
	await _candidate_and_prediction()
	await _three_offerings()
	await _lifecycle()
	await _dispose()
	print("checks: %d    failures: %d\nRESULT: %s" % [checks, failures, "ALL PASS" if failures == 0 else "FAILURES PRESENT"])
	TestExit.quit(get_tree(), 0 if failures == 0 else 1)

func _ticks(n: int) -> void:
	for i in n: await get_tree().physics_frame

func _frames(n: int) -> void:
	for i in n: await get_tree().process_frame

func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)

func _near(a: float, b: float, epsilon := EPS) -> bool:
	return absf(a - b) <= epsilon

func _face(dir: Vector3) -> void:
	p.model_root.rotation = Vector3(0, atan2(-dir.x, -dir.z), 0)

func _place(x: float, z: float, dir := Vector3.FORWARD) -> void:
	p.global_position = pit.global_position + Vector3(x, 0, z)
	p.velocity = Vector3.ZERO
	p._knockback = Vector3.ZERO
	_face(dir)
	await _ticks(2)

func _press_e() -> void:
	var key := InputEventKey.new()
	key.physical_keycode = KEY_E
	key.pressed = true
	Input.parse_input_event(key)

func _release_e() -> void:
	var key := InputEventKey.new()
	key.physical_keycode = KEY_E
	key.pressed = false
	Input.parse_input_event(key)

func _dispose() -> void:
	Pause.clear_all()
	HitStop.reset()
	AudioManager.clock_override_ms = -1
	AudioManager.voice_ms_override = -1
	AudioManager.stop_all()
	for action in ["move_right", "move_up", "move_left", "move_down", "interact"]: Input.action_release(action)
	if is_instance_valid(main):
		if is_instance_valid(main.flow.boss): main.flow.boss.queue_free()
		main.enemy_spawner.clear()
		main.queue_free()
		while is_instance_valid(main): await _ticks(1)
	for c in get_tree().get_nodes_in_group("cats"): c.queue_free()
	await _frames(1)

func _start() -> void:
	await _dispose()
	RunState.requested_mode = RunState.Mode.RUN
	RunState.requested_seed = 821
	main = MAIN.instantiate()
	main.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(main)
	for i in 180:
		if main.flow.state_name() == "HUNT": break
		await _ticks(1)
	check("actual shipped stage reaches HUNT with original scoring radius", main.flow.state_name() == "HUNT"
		and _near(main.pit.pit_radius, 1.84) and _near(Balance.pit_interact_range(), 3.0))
	p = main.player
	pit = main.pit
	hud = main.get_node("HUD")
	aim = p.get_node("OfferingAim")
	feedback = p.get_node("CatchFeedback")
	p.auto_attack = false
	main.waves.active = false
	main.spawner.set_enabled(false)
	main.enemy_spawner.clear()
	for c in get_tree().get_nodes_in_group("cats"): c.queue_free()
	p.catch_resolved.connect(func(_target: Node3D, outcome: StringName) -> void: catch_results.append(outcome))
	await _place(0, 6.5)
	check("unladen player starts with invisible aim and no carry HUD", _hidden() and not hud.carry_label.visible)
	resource_ids = _resources()
	check("fourteen retained dots share exactly one mesh and three depth-tested materials, no shadows",
		aim.dots.size() == 14 and aim.get_child_count() == 14 and resource_ids.size() == 15
		and aim.dots.all(func(n: MeshInstance3D) -> bool: return n.mesh == aim.dots[0].mesh and n.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
		and aim._slate != aim._amber and aim._slate != aim._bone and aim._amber != aim._bone)


## A nominal 60Hz flight, independently derived from the unchanged integrator. Pit
## checks the current THROWN position first, never a FLEE ground endpoint; y is absolute.
func _oracle(origin: Vector3, direction: Vector3, multiplier: float, center: Vector3, radius: float) -> Dictionary:
	var pos := origin
	var vel := _flat(direction).normalized() * 11.0 * multiplier + Vector3.UP * 5.2
	var hit_ticks := 0
	var high_ticks := 0
	var last := pos
	var peak := pos.y
	for i in 180:
		if pos.y <= 0.0: break
		if _flat(pos - center).length() <= radius:
			if pos.y <= 1.6: hit_ticks += 1
			else: high_ticks += 1
		last = pos
		peak = maxf(peak, pos.y)
		vel.y -= 18.0 * DT
		pos += vel * DT
	return {"hit_ticks": hit_ticks, "high_ticks": high_ticks, "last": last, "landing": pos, "peak": peak}

func _facing() -> Vector3:
	return _flat(-p.model_root.global_transform.basis.z).normalized()

func _live_oracle() -> Dictionary:
	return _oracle(p.carry_anchor.global_position, _facing(), cat.definition.throw_multiplier, pit.global_position, pit.pit_radius)

func _spawn(id: StringName) -> CharacterBody3D:
	var c: CharacterBody3D = CAT.instantiate()
	c.definition = CatRegistry.get_species(id)
	c.serial = RunState.next_serial(&"cat")
	main.add_child(c)
	c.global_position = p.global_position + Vector3(0.7, 0, 0)
	c.set_physics_process(false)
	await _ticks(2)
	return c

func _catch(id: StringName, input := false) -> CharacterBody3D:
	cat = await _spawn(id)
	await _frames(3)
	check("%s: original CatchFeedback candidate follows actual catch choice, no arc before capture" % id,
		p.catch_candidate() == cat and feedback.indicator_target() == cat and _hidden())
	var heard := captures.size()
	var before := catch_results.size()
	if input:
		_press_e()
		await _ticks(2)
		_release_e()
	else:
		p._try_catch()
		await _ticks(2)
	check("%s: original timed catch windup still shows, not a throw preview" % id,
		p.catch_target() == cat and feedback.is_winding() and _hidden())
	for i in 120:
		if p.is_carrying(): break
		await _ticks(1)
	await _frames(2)
	check("%s: actual capture/attach happens once; caught feedback and carry state remain original" % id,
		p.is_carrying() and cat.get_parent() == p.carry_anchor and cat.state == cat.State.CARRIED
		and captures.size() == heard + 1 and catch_results.size() == before + 1
		and capture_cues[-1] == [&"hidden", 0, false]
		and catch_results[-1] == &"caught" and feedback.last_outcome == &"caught"
		and feedback.indicator_target() == null and not feedback.is_winding() and hud.carry_label.visible)
	cat.set_physics_process(true)
	return cat

func _status() -> StringName:
	return statuses[-1] if not statuses.is_empty() else &"hidden"

func _hidden() -> bool:
	return _status() == &"hidden" and aim.state == &"hidden" and aim.dot_count == 0 and aim.sample_count == 0

func _resources() -> Array:
	# Active materials may swap between cached palette variants, so compare stable
	# object/mesh identities, and test the complete material cache separately.
	var ids := []
	for n: MeshInstance3D in aim.dots:
		ids.append([n.get_instance_id(), n.mesh.get_instance_id()])
	ids.append([aim._slate.get_instance_id(), aim._amber.get_instance_id(), aim._bone.get_instance_id()])
	return ids

func _candidate_and_prediction() -> void:
	await _catch(CatRegistry.NORMAL, true)
	var before := RunState.stats.snapshot()
	var energy: int = pit.energy
	var sounds: int = AudioManager.admitted
	var marks := statuses.size()
	await _ticks(10)
	check("stationary preview never offers, heals, changes stats or emits sound/duplicate status",
		pit.energy == energy and RunState.ledger.offerings == 0 and offerings.is_empty() and launches.is_empty()
		and RunState.stats.snapshot() == before and AudioManager.admitted == sounds and statuses.size() == marks)
	await _place(0, 6.5)
	check("ordinary cat is lined up at 6.5m, beyond the unused 3m interaction range",
		_status() == &"lined_up" and (aim.dot_count > 0) and _live_oracle().hit_ticks >= 3, str(_live_oracle()))
	_geometry("normal")
	var sample_before: Vector3 = aim.samples[mini(4, aim.sample_count - 1)]
	HitStop.request(200.0)
	await _ticks(4)
	check("scaled hit-stop does not redefine nominal throw curve/cue or spend the cat",
		_status() == &"lined_up" and _near(aim.nominal_step, DT, 0.000001)
		and (aim.samples[mini(4, aim.sample_count - 1)] as Vector3).distance_to(sample_before) < EPS
		and p.is_carrying())
	HitStop.reset()
	# Actual pointer action must not aim E; only the player's current body facing.
	var cursor := InputEventMouseMotion.new()
	cursor.position = Vector2(30, 50)
	cursor.global_position = cursor.position
	get_viewport().push_input(cursor)
	await _ticks(2)
	check("moving cursor alone never changes throw heading or status", _status() == &"lined_up" and _facing().is_equal_approx(Vector3.FORWARD))
	await _place(0, 6.5, Vector3.RIGHT)
	check("same near cat aimed away is ADJUST, not falsely lined-up", _status() == &"adjust" and (aim.dot_count > 0)
		and _live_oracle().hit_ticks == 0)
	await _place(1.50, 3.30)
	check("high apex alone inside pit cannot be confidently lined up", _live_oracle().hit_ticks == 0
		and _live_oracle().high_ticks > 0 and _status() != &"lined_up", str(_live_oracle()) + " " + str(_status()))
	await _place(1.82, 6.0)
	check("grazing near the rim can nominally score but never receives a strong certainty cue",
		_live_oracle().hit_ticks > 0 and _status() != &"lined_up", str(_live_oracle()))
	await _place(0, 10.7)
	var o: Vector3 = p.carry_anchor.global_position
	var max_time: float = (5.2 + sqrt(5.2 * 5.2 + 36.0 * o.y)) / 18.0
	var max_reach: float = max_time * 11.0 * cat.definition.throw_multiplier
	check("outside even continuous maximum airborne reach plus rim prompts MOVE TO PIT, not ADJUST",
		_flat(o - pit.global_position).length() > max_reach + pit.pit_radius
		and _flat(o - pit.global_position).length() < max_reach + pit.pit_radius + 3.0
		and _status() == &"distant" and aim.dot_count == 0 and _hud_matches())
	await _place(0, 8.5)
	check("ordinary cat remains within reachable distance at 8.5m", _status() == &"lined_up" and aim.dot_count > 0)
	await _place(0, 20.0)
	await _ticks(35)
	var compass: PitCompass = hud.get_node("PitCompass")
	check("distant carried cat shows no arc and original PitCompass still points home",
		_status() == &"distant" and not (aim.dot_count > 0) and compass.strength() > 0.8, "%.2f" % compass.strength())
	await _place(0, 6.5)
	await _ticks(35)
	check("returning near restores aim and fades out original far compass",
		_status() == &"lined_up" and (aim.dot_count > 0) and compass.strength() < 0.1)
	# A directly positioned enemy may turn the body on that very physics tick through
	# the actual auto attack. The throw preview must use the final yaw, not yesterday's
	# pose, movement input or mouse. No enemy itself moves or attacks in this fixture.
	var e: Enemy = ENEMY.instantiate()
	main.add_child(e)
	e.global_position = p.global_position + Vector3(1.4, 0, 0)
	e.set_active(true)
	e.set_physics_process(false)
	p.auto_attack = true
	var attacks: int = p._view.attacks
	await _ticks(1)
	p.auto_attack = false
	check("same tick auto attack turns player and advisory follows new facing",
		p._view.attacks == attacks + 1 and _facing().dot(Vector3.RIGHT) > 0.9 and _status() == &"adjust")
	_geometry("auto-turn")
	e.queue_free()
	await _frames(2)
	for i in 90:
		if p._attack_cooldown <= 0.0: break
		await _ticks(1)
	await _place(0, 6.5)
	p._try_attack(PI * 0.5)
	check("accepted manual attack yaw refreshes held-cat estimate synchronously, before any next physics tick",
		p._attack_windup > 0.0 and _facing().dot(Vector3.LEFT) > 0.99
		and aim.launch_direction.distance_to(_facing()) < EPS and _status() == &"adjust")
	await _ticks(25)
	await _place(0, 6.5)
	check("inspection did not spend the cat or offer; resources are retained", p.is_carrying()
		and cat.get_parent() == p.carry_anchor and pit.energy == energy and offerings.is_empty() and resource_ids == _resources())

func _geometry(label: String) -> void:
	var count: int = aim.sample_count
	var dot_count: int = aim.dot_count
	var origin: Vector3 = aim.launch_origin
	var facing: Vector3 = aim.launch_direction
	var expected: Vector3 = p.carry_anchor.global_position
	check("%s: arc origin and direction are actual current launch transform, not decorative cat or cursor" % label,
		origin.distance_to(expected) < EPS and facing.distance_to(_facing()) < EPS
		and _near(aim.throw_multiplier, cat.definition.throw_multiplier) and _near(aim.nominal_step, DT, 0.000001))
	var good: bool = count >= 2 and count <= 257 and aim.samples.size() == 257
	var dt: float = aim.nominal_step
	var previous := Vector3.ZERO
	for i in count:
		var t: float = i * dt
		var point: Vector3 = origin + facing * 11.0 * cat.definition.throw_multiplier * t
		point.y = maxf(0.0, origin.y + 5.2 * t - 0.5 * 18.0 * t * (t + dt))
		var sample: Vector3 = aim.samples[i]
		good = good and sample.is_finite() and sample.distance_to(point) < EPS
		if i > 0:
			good = good and _flat(sample - previous).dot(facing) >= 0.0
		previous = sample
	check("%s: %d finite nominal samples exactly follow old semi-implicit ballistic equation" % [label, count], good)
	var index: int = aim.opportunity_index
	var opportunity_ok := true
	if _status() == &"lined_up":
		opportunity_ok = index >= 1 and index < count
		if opportunity_ok:
			for n in [index - 1, index]:
				var world_sample: Vector3 = aim.samples[n]
				var t: float = n * dt
				var continuous_y: float = origin.y + 5.2 * t - 9.0 * t * t
				opportunity_ok = opportunity_ok and world_sample.y > 0.08 and continuous_y <= 1.55001 \
					and _flat(world_sample - pit.global_position).length() <= pit.pit_radius - 0.119
			var apex := clampf(5.2 / 18.0, (index - 1) * dt, index * dt)
			opportunity_ok = opportunity_ok and origin.y + 5.2 * apex - 9.0 * apex * apex <= 1.55001
	else:
		opportunity_ok = index == -1 and _near(previous.y, 0.0)
	check("%s: strong cue only after two conservative airborne nominal points and continuous height bound" % label,
		opportunity_ok, "index %d" % index)
	var dot_ok: bool = dot_count > 1 and dot_count <= 14 and aim.dots.size() == 14 and aim.dot_samples.size() >= dot_count
	var actual_dots := 0
	var last_index := -1
	for i in aim.dots.size():
		var n: MeshInstance3D = aim.dots[i]
		if not n.visible: continue
		actual_dots += 1
		var sample_index: int = aim.dot_samples[i]
		dot_ok = dot_ok and sample_index >= 0 and sample_index < count and sample_index > last_index
		if sample_index >= 0 and sample_index < count:
			var sample: Vector3 = aim.samples[sample_index]
			dot_ok = dot_ok and _flat(n.global_position - sample).length() < EPS \
				and absf(n.global_position.y - (0.08 if sample.y <= 0.0 else sample.y)) < EPS and n.top_level \
				and n.global_transform.is_finite() and not n.material_override.no_depth_test \
				and n.material_override == ((aim._bone if i == dot_count - 1 else aim._amber) if _status() == &"lined_up" else aim._slate)
		last_index = sample_index
	check("%s: world-locked visible dots are bounded actual sample indices with no wall-through projection" % label,
		dot_ok and actual_dots == dot_count and resource_ids == _resources(), "%d dots" % dot_count)

func _wall_between() -> StaticBody3D:
	var b := StaticBody3D.new()
	b.collision_layer = 1
	var c := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(3.0, 4.0, 0.30)
	c.shape = shape
	b.add_child(c)
	main.add_child(b)
	b.global_position = pit.global_position + Vector3(0, 2.0, 3.1)
	World.add_obstacle(b.global_position, 1.5)
	await _ticks(2)
	return b

func _launch_score(id: StringName, energy: int, input: bool) -> void:
	var origin: Vector3 = p.carry_anchor.global_position
	var heading := _facing()
	var known := _live_oracle()
	var serial: int = cat.serial
	var cat_id: int = cat.get_instance_id()
	var multiplier: float = cat.definition.throw_multiplier
	var old_offers: int = p._view.offers
	var old_count: int = offerings.size()
	var old_energy: int = pit.energy
	var old_stats := RunState.stats.snapshot()
	var old_hp: int = p.health.hp
	var old_max: int = p.health.max_hp
	var old_launches := launches.size()
	stops.clear()
	shakes.clear()
	AudioManager.stop_all()
	AudioManager.reset_stats()
	AudioManager.clock_override_ms = 10000
	AudioManager.voice_ms_override = 1000
	check("%s: safe interior nominal trajectory, unchanged before release" % id, _status() == &"lined_up"
		and known.hit_ticks >= 3 and not RunState.ledger.has_offering(serial) and pit.energy == old_energy)
	if input:
		# A physical tap can land wholly within one rendered frame. While E is
		# already down, neither an unrelated key nor an OS repeat is a new E.
		var old_results := catch_results.size()
		await _frames(1)
		for spec in [[KEY_E, true, false], [KEY_V, true, false], [KEY_V, false, false],
				[KEY_E, true, true], [KEY_E, false, false]]:
			var event := InputEventKey.new()
			event.physical_keycode = spec[0]
			event.pressed = spec[1]
			event.echo = spec[2]
			Input.parse_input_event(event)
			Input.flush_buffered_events()
		check("one fast E-down/up dispatches one throw, never a second empty-hand catch or false refusal",
			launches.size() == old_launches + 1 and catch_results.size() == old_results and p.catch_target() == null,
			"throws %d, extra catch results %s" % [launches.size() - old_launches, catch_results.slice(old_results)])
	else:
		p._throw_cat()
	check("%s: actual throw publishes once from carry anchor and facing, original vertical and species speed" % id,
		launches.size() == old_launches + 1 and launches[-1].id == cat_id
		and (launches[-1].origin as Vector3).distance_to(origin) < 0.02
		and (launches[-1].velocity as Vector3).distance_to(heading * 11.0 * multiplier + Vector3.UP * 5.2) < EPS
		and p._view.offers == old_offers + 1 and not p.is_carrying(), str(launches[-1]) if launches.size() > old_launches else "no launch event")
	check("%s: launch callback itself has no stale aiming cue; carry HUD hides immediately" % id,
		launches.size() > old_launches and launches[-1].status == &"hidden" and not launches[-1].visible and _hidden() and not hud.carry_label.visible)
	check("%s: real throw is not an immediate score; stats unchanged until actual pit contact" % id,
		pit.energy == old_energy and offerings.size() == old_count and RunState.stats.snapshot() == old_stats
		and p.health.hp == old_hp and p.health.max_hp == old_max)
	for i in 100:
		if offerings.size() > old_count: break
		await _ticks(1)
	check("%s: actual ballistic arrival scores exactly one %d-energy manual receipt" % [id, energy],
		offerings.size() == old_count + 1 and sacrificed[-1] == [cat_id, energy] and pit.energy == old_energy + energy
		and RunState.ledger.has_offering(serial) and RunState.ledger.offerings == offerings.size()
		and offerings[-1].id == serial and offerings[-1].species == id and offerings[-1].source == &"manual_throw"
		and offerings[-1].before == old_energy and offerings[-1].after == old_energy + energy, str(offerings[-1]) if offerings.size() > old_count else "not offered")
	var stats_expected := old_stats.duplicate()
	if id == CatRegistry.FAT: stats_expected[RunState.MAX_HP] += 1
	if id == CatRegistry.BLACK: stats_expected[RunState.LUCK] += 0.1
	check("%s: exact original sacrifice stat effects only" % id, RunState.stats.snapshot() == stats_expected
		and p.health.max_hp == old_max + (1 if id == CatRegistry.FAT else 0)
		and p.health.hp == old_hp + (1 if id == CatRegistry.FAT else 0))
	await _ticks(12)
	check("%s: no duplicates; original throw, sacrifice meow, accept audio and feedback exactly once" % id,
		offerings.size() == old_count + 1 and pit.energy == old_energy + energy and not is_instance_valid(cat)
		and AudioManager.admitted == 3 and AudioManager.dropped == 0 and AudioManager._last_start.size() == 3
		and AudioManager.instances("cat_throw") == 1 and AudioManager.instances("cat_meow") == 1 and AudioManager.instances("ritual_accept") == 1
		and stops == [Balance.HIT_STOP_SMALL_MS] and shakes == [0.30],
		"admitted %d, dropped %d %s hit-stop %s shake %s" % [AudioManager.admitted, AudioManager.dropped, AudioManager._last_start.keys(), stops, shakes])
	AudioManager.clock_override_ms = -1
	AudioManager.voice_ms_override = -1
	AudioManager.stop_all()

func _three_offerings() -> void:
	await _place(0, 6.5)
	var wall := await _wall_between()
	check("real solid obstacle across the airborne arc is not a nonexistent throw blocker",
		_status() == &"lined_up" and _live_oracle().hit_ticks >= 3
		and not World.segment_clear(p.carry_anchor.global_position, pit.global_position))
	await _launch_score(CatRegistry.NORMAL, 3, true)
	wall.queue_free()
	await _frames(2)
	await _place(0, 4.8)
	await _catch(CatRegistry.FAT)
	check("Fat Cat really uses shorter air speed; conservative cue still works close enough",
		_near(cat.definition.throw_multiplier, 0.72) and _status() == &"lined_up"
		and _live_oracle().hit_ticks >= 3)
	_geometry("fat")
	await _place(0, 8.5)
	check("Fat Cat is distant at the very same 8.5m where Normal was lined-up; live species multiplier matters",
		_status() == &"distant" and aim.dot_count == 0 and _live_oracle().hit_ticks == 0)
	await _place(0, 4.8)
	await _launch_score(CatRegistry.FAT, 6, false)
	await _place(0, 6.5)
	await _catch(CatRegistry.BLACK)
	_geometry("black")
	await _launch_score(CatRegistry.BLACK, 9, false)
	check("three actual E-equivalent offerings add to 18, three receipts and two original species buffs",
		pit.energy == 18 and RunState.ledger.offerings == 3 and RunState.ledger.deliveries == 3
		and _near(RunState.value(RunState.MAX_HP), 11) and _near(RunState.value(RunState.LUCK), 0.1))

func _miss_without_score(x: float, z: float, label: String) -> void:
	await _place(0, 6.5)
	await _catch(CatRegistry.NORMAL)
	await _place(x, z)
	var predicted := _live_oracle()
	var prior: int = pit.energy
	var count := offerings.size()
	check("%s: real miss candidate cannot show lined-up" % label, predicted.hit_ticks == 0 and _status() != &"lined_up", str(predicted))
	var old_serial: int = cat.serial
	p._throw_cat()
	check("%s: E is not gated by advisory; actual old THROWN state starts" % label,
		cat.state == cat.State.THROWN and not p.is_carrying() and _hidden())
	for i in 100:
		if not is_instance_valid(cat) or cat.state != cat.State.THROWN: break
		await _ticks(1)
	check("%s: actual cat lands FLEE rather than being offered, even if its ground endpoint is inside pit" % label,
		is_instance_valid(cat) and cat.state == cat.State.FLEE and _near(cat.global_position.y, 0.0)
		and pit.energy == prior and offerings.size() == count and not RunState.ledger.has_offering(old_serial))
	if is_instance_valid(cat): cat.queue_free()
	await _frames(2)

func _hud_matches() -> bool:
	var expected := {"hidden": "CARRYING CAT", "distant": "CARRY CAT TO THE CENTRAL PIT",
		"adjust": "FACE THE PIT · LINE UP THE ARC", "lined_up": "E  THROW INTO PIT · FEED RITUAL"}
	return hud.carry_label.text == expected.get(String(_status()), "")

func _fits_label(label: Label) -> bool:
	var f: Font = label.get_theme_font("font")
	var width: float = f.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
		label.get_theme_font_size("font_size")).x + 2.0 * label.get_theme_constant("outline_size")
	return width <= label.size.x + 0.5

func _layout() -> void:
	var w := get_window()
	var saved := w.size
	for size in [Vector2i(1280, 720), Vector2i(800, 600), Vector2i(1024, 768), Vector2i(1600, 900), Vector2i(1920, 1080)]:
		w.size = size
		await _place(0, 6.5)
		await _frames(4)
		var view_rect := Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size)
		var scale: float = get_viewport().get_final_transform().get_scale().x
		var rect: Rect2 = hud.carry_label.get_global_rect()
		var altar: Rect2 = hud._altar.get_global_rect()
		var cast_plate: Rect2 = hud._cast_plate.get_global_rect()
		check("%s: summon goal and startup help fit their original slots even with the grimoire closed" % size,
			hud.energy_label.text.begins_with("SUMMON BOSS") and _fits_label(hud.energy_label) and _fits_label(hud.hints)
			and view_rect.encloses(hud.hints.get_global_rect()) and hud.hints.text.contains("FEED THE PIT TO SUMMON THE BOSS"))
		check("%s: existing carry label is visible, >=12px, within viewport and apart from altar/abilities" % size,
			w.size == size and hud.carry_label.visible and _hud_matches() and _fits_label(hud.carry_label)
			and hud.carry_label.get_theme_font_size("font_size") * scale >= 12.0 and view_rect.encloses(rect)
			and not rect.intersects(altar) and not rect.intersects(cast_plate)
			and hud.find_children("Carry", "Label", true, false).size() == 1, "%s vs altar %s, ability %s" % [rect, altar, cast_plate])
		await _place(0, 6.5, Vector3.RIGHT)
		await _frames(3)
		check("%s: actual aim-at-pit copy fits and preserves identical carry-label layout" % size,
			_status() == &"adjust" and _hud_matches() and _fits_label(hud.carry_label)
			and hud.carry_label.get_global_rect().is_equal_approx(rect))
		await _place(0, 20.0)
		await _frames(3)
		check("%s: actual carry-to-central-pit copy fits same width/rect, no extra node" % size,
			_status() == &"distant" and _hud_matches() and _fits_label(hud.carry_label)
			and hud.carry_label.get_global_rect().is_equal_approx(rect))
	w.size = saved
	await _place(0, 6.5)
	await _frames(3)

func _lifecycle() -> void:
	await _miss_without_score(1.50, 3.30, "high-apex crossing")
	await _miss_without_score(0, 10.30, "ground-only landing")
	await _place(0, 6.5)
	await _catch(CatRegistry.NORMAL)
	check("actual carried cat status is lined-up and existing carry label is explicit but not a promise",
		_status() == &"lined_up" and _hud_matches() and hud.carry_label.text.ends_with("FEED RITUAL"))
	await _layout()
	p.control_enabled = false
	check("losing control synchronously removes arc/positive hint; still physically carrying",
		_hidden() and p.is_carrying() and _hud_matches())
	p.control_enabled = true
	await _ticks(2)
	check("restoring control refreshes current held cat and aim", _status() == &"lined_up" and _hud_matches())
	Pause.request(&"offering_test")
	check("pause synchronously hides arc and positive cue; no independent visual clock", _hidden() and _hud_matches())
	var count := statuses.size()
	await _ticks(15)
	check("paused tree emits no stale/repeated statuses or phantom denials", statuses.size() == count and _hidden())
	Pause.release(&"offering_test")
	await _ticks(2)
	check("actual unpause recomputes valid aligned path", _status() == &"lined_up" and _hud_matches())
	RunState.experience.add_xp(RunState.experience.to_next())
	for i in 120:
		if main.level_up.is_open(): break
		await _ticks(1)
	await _frames(3)
	check("real level-up modal suppresses advisory while held, no positive label behind choice",
		main.level_up.is_open() and get_tree().paused and p.is_carrying() and _hidden() and _hud_matches())
	if main.level_up.is_open(): main.level_up.choose(0)
	await _ticks(3)
	check("real modal close re-evaluates, no stale old trajectory or HUD label",
		not main.level_up.is_open() and _status() == &"lined_up" and _hud_matches())
	pit._scoring = true
	await _ticks(2)
	check("pit scoring transaction unavailable: no positive cue", _hidden())
	pit._scoring = false
	pit.set_accepting(false)
	await _ticks(2)
	check("closed pit suppresses arc/positive status", _hidden() and p.is_carrying())
	pit.set_accepting(true)
	await _ticks(2)
	check("open accepting pit re-establishes real cue", _status() == &"lined_up")
	Events.level_state_changed.emit("BOSS_SUMMON")
	check("phase exit synchronously clears arc and contextual text, no cat auto-thrown", _hidden() and p.is_carrying() and _hud_matches())
	Events.level_state_changed.emit("HUNT")
	await _ticks(2)
	check("valid HUNT re-evaluates anchor after phase transition", _status() == &"lined_up")
	var energy: int = pit.energy
	var receipts := offerings.size()
	var hp: int = p.health.hp
	check("actual enemy snatch immediately drops cat and replaces carry advice with truthful capture readiness",
		p.knock_cat_loose(null) and not p.is_carrying() and _hidden()
		and cat.get_parent() != p.carry_anchor and cat.state == cat.State.IDLE and p.health.hp == hp
		and hud.carry_label.visible and hud.carry_label.text == "E CATCH" and feedback.state == &"ready"
		and p.catch_candidate() == cat and feedback.indicator_target() == cat)
	await _ticks(5)
	check("snatch is never an offering, no stale aim after former held cat becomes loose",
		offerings.size() == receipts and pit.energy == energy and _hidden())
	cat.queue_free()
	await _frames(2)
	await _place(0, 6.5)
	await _catch(CatRegistry.NORMAL)
	RunState.begin_run(RunState.Mode.RUN, 822)
	p.auto_attack = false
	check("same-player run reset hides previous held cat's advisory immediately without altering legacy ownership",
		p.is_carrying() and cat.get_parent() == p.carry_anchor and _hidden())
	await _ticks(8)
	check("old held cat cannot resurrect the reset preview; pooled resources stay retained",
		_hidden() and p.is_carrying() and resource_ids == _resources())
	p._drop_carried()
	check("actual drop-after-reset leaves offering arc hidden, cat loose and actual recapture ready",
		_hidden() and not p.is_carrying() and cat.get_parent() != p.carry_anchor and cat.state == cat.State.IDLE
		and hud.carry_label.visible and hud.carry_label.text == "E CATCH" and feedback.state == &"ready"
		and p.catch_candidate() == cat and feedback.indicator_target() == cat
		and pit.energy == energy and offerings.size() == receipts)
	cat.queue_free()
	await _frames(2)
	await _place(0, 6.5)
	await _catch(CatRegistry.NORMAL)
	check("new catch after reset replaces stale identity and restores cue", _status() == &"lined_up" and _hud_matches())
	# Sweep real player headings and positions against an independent nominal integrator.
	var false_positives := 0
	var positives := 0
	var finite := true
	var before := RunState.stats.snapshot()
	for z in [3.3, 5.0, 6.5, 9.0, 10.3, 20.0]:
		for x in [0.0, 1.82]:
			for dir in [Vector3.FORWARD, Vector3.RIGHT]:
				await _place(x, z, dir)
				if _status() == &"lined_up":
					positives += 1
					if _live_oracle().hit_ticks < 2: false_positives += 1
				finite = finite and aim.dot_count <= 14 and aim.sample_count <= 257 and resource_ids == _resources()
	check("24 real origin/facing changes: bounded reusable nodes, no nominal false-positive strong cue or stat change",
		false_positives == 0 and positives >= 2 and finite and RunState.stats.snapshot() == before,
		"positive %d, false %d" % [positives, false_positives])
	await _place(0, 6.5)
	p.health._invuln_left = 0.0
	check("real lethal hit removes cue immediately, drops held cat without scoring and hides HUD",
		p.health.apply_damage(p.health.hp) and not p.is_carrying() and _hidden() and not hud.carry_label.visible
		and cat.get_parent() != p.carry_anchor and cat.state != cat.State.THROWN)
	HitStop.reset()
	await _ticks(10)
	check("DEFEAT cannot re-show an arc or change pit/receipt after death", _hidden() and pit.energy == energy
		and offerings.size() == receipts and resource_ids == _resources())
