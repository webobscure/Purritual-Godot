extends Node3D
## D15-N: the interaction cue must describe exactly the old E-catch choice and
## its actual windup/result, never steer, recalculate or choose a gameplay target.
## Exercise the shipped Player/Cat/HUD and signals, plus exact legacy sound requests.
const MAIN := preload("res://scenes/world/ritual_clearing.tscn")
const CAT := preload("res://scenes/entities/cat.tscn")
const DT_MS := 1000.0 / 60.0
const EPS := 0.006

var checks := 0
var failures := 0
var main: Node
var p: CharacterBody3D
var hud: Node
var fb: CatchFeedback
var cat: CharacterBody3D
var statuses: Array[StringName] = []
var started: Array = []
var results: Array = []
var captured: Array[int] = []
var escaped: Array[int] = []
var interrupted: Array[String] = []
var resources: Array = []
var home := Vector3(0, 0, 6.5)

func check(label: String, ok: bool, detail := "") -> void:
	checks += 1
	if not ok: failures += 1
	print("  [%s] %s%s" % ["PASS" if ok else "FAIL", label, "   " + detail if detail else ""])

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()

func _run() -> void:
	print("=== CAPTURE FEEDBACK / HUD ===")
	Events.catch_feedback_changed.connect(func(state: StringName) -> void: statuses.append(state))
	Events.cat_captured.connect(func(c: Node3D) -> void: captured.append(c.get_instance_id()))
	Events.cat_escaped.connect(func(c: Node3D) -> void: escaped.append(c.get_instance_id()))
	await _start(RunState.Mode.RUN)
	await _nearest_and_success()
	await _range_and_perks()
	await _misses()
	await _interruptions()
	await _lifecycle()
	await _dispose()
	await _start(RunState.Mode.SLICE)
	await _slice_and_boss()
	await _dispose()
	print("checks: %d    failures: %d\nRESULT: %s" % [checks, failures, "ALL PASS" if failures == 0 else "FAILURES PRESENT"])
	TestExit.quit(get_tree(), 0 if failures == 0 else 1)

func _ticks(n: int) -> void:
	for i in n: await get_tree().physics_frame

func _frames(n: int) -> void:
	for i in n: await get_tree().process_frame

func _near(a: float, b: float, epsilon := EPS) -> bool:
	return absf(a - b) <= epsilon

func _status() -> StringName:
	return statuses[-1] if not statuses.is_empty() else &"hidden"

func _settle() -> void:
	await _ticks(2)
	await _frames(2)

func _place() -> void:
	p.global_position = main.pit.global_position + home
	p.velocity = Vector3.ZERO
	p._knockback = Vector3.ZERO
	p.model_root.rotation = Vector3.ZERO
	await _settle()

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

func _audio_clean() -> void:
	AudioManager.stop_all()
	AudioManager.reset_stats()
	AudioManager.clock_override_ms = 10000
	AudioManager.voice_ms_override = 1000

func _audio_restore() -> void:
	AudioManager.clock_override_ms = -1
	AudioManager.voice_ms_override = -1
	AudioManager.stop_all()

func _sound_exact(names: Array) -> bool:
	if AudioManager.admitted != names.size() or AudioManager.dropped != 0 or AudioManager._last_start.size() != names.size():
		return false
	for name in names:
		if AudioManager.instances(name) != 1: return false
	return true

func _clear_cats() -> void:
	# Dispose actual loose/held cats without inventing capture behavior.
	if is_instance_valid(p) and p.is_carrying():
		p._drop_carried()
	for c in get_tree().get_nodes_in_group("cats"): c.queue_free()
	await _settle()

func _dispose() -> void:
	Pause.clear_all()
	HitStop.reset()
	_audio_restore()
	for action in ["move_right", "move_up", "move_left", "move_down", "interact", "dash"]: Input.action_release(action)
	if is_instance_valid(main):
		if is_instance_valid(main.flow.boss): main.flow.boss.queue_free()
		main.enemy_spawner.clear()
		main.queue_free()
		while is_instance_valid(main): await _ticks(1)
	for c in get_tree().get_nodes_in_group("cats"): c.queue_free()
	await _frames(1)

func _start(mode: int) -> void:
	RunState.requested_mode = mode
	RunState.requested_seed = 821
	main = MAIN.instantiate()
	main.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(main)
	for i in 180:
		if main.flow.state_name() == "HUNT": break
		await _ticks(1)
	check("%s: real shipped stage reached HUNT" % RunState.mode_name(), main.flow.state_name() == "HUNT")
	p = main.player
	hud = main.get_node("HUD")
	fb = p.get_node("CatchFeedback")
	p.auto_attack = false
	main.waves.active = false
	main.spawner.set_enabled(false)
	main.enemy_spawner.clear()
	for c in get_tree().get_nodes_in_group("cats"): c.queue_free()
	started.clear()
	results.clear()
	captured.clear()
	escaped.clear()
	interrupted.clear()
	p.catch_started.connect(func(c: Node3D, ms: float) -> void:
		started.append([c.get_instance_id() if is_instance_valid(c) else -1, ms, _status()]))
	p.catch_resolved.connect(func(c: Node3D, outcome: StringName) -> void:
		results.append([c.get_instance_id() if is_instance_valid(c) else -1, outcome, _status()]))
	p.interaction_interrupted.connect(func(reason: String) -> void: interrupted.append(reason))
	await _place()
	resources = _resource_ids()
	check("%s: exactly three retained depth-tested ground meshes, two shared geometries and three lifetime materials" % RunState.mode_name(),
		resources.size() == 3 and fb.get_child_count() == 3 and fb.find_children("*", "Decal", true, false).is_empty()
		and fb._candidate.mesh != fb._windup.mesh and fb._windup.mesh == fb._flash.mesh
		and fb._candidate.material_override != fb._windup.material_override and fb._candidate.material_override != fb._flash.material_override
		and fb._windup.material_override != fb._flash.material_override and not fb._candidate.material_override.no_depth_test
		and not fb._windup.material_override.no_depth_test and not fb._flash.material_override.no_depth_test)
	check("%s: no cats means hidden interaction row and no candidate, never a generic popup" % RunState.mode_name(),
		_status() == &"hidden" and not hud.carry_label.visible and fb.indicator_target() == null and not fb.is_winding())

func _spawn(id: StringName, offset: Vector3) -> CharacterBody3D:
	var c: CharacterBody3D = CAT.instantiate()
	c.definition = CatRegistry.get_species(id)
	c.serial = RunState.next_serial(&"cat")
	main.add_child(c)
	c.global_position = p.global_position + offset
	# The real gameplay capture logic remains live; freezing the target's autonomous
	# random walk isolates each old target-selection, distance, phase and timer boundary.
	c.set_physics_process(false)
	await _settle()
	return c

func _await_result(count: int) -> void:
	for i in 150:
		if results.size() >= count: break
		await _ticks(1)
	await _frames(1)

func _resource_ids() -> Array:
	var ids := []
	for m in fb.find_children("*", "MeshInstance3D", true, false):
		ids.append([m.get_instance_id(), m.mesh.get_instance_id(), m.material_override.get_instance_id()])
	return ids

func _nearest_and_success() -> void:
	# Real old distance selection chooses the nearest available target, not camera
	# cursor, look direction, species worth, or any new marker.
	var far := await _spawn(CatRegistry.GOLDEN, Vector3(0, 0, -1.35))
	cat = await _spawn(CatRegistry.NORMAL, Vector3(0.7, 0, 0))
	check("nearer normal cat beats golden/cursor/facing; original candidate and ready readout agree",
		p.catch_candidate() == cat and p._nearest_catchable() == cat and fb.indicator_target() == cat
		and _status() == &"ready" and _hud_matches())
	_check_candidate_geometry(cat)
	var unavailable := await _spawn(CatRegistry.BLACK, Vector3(0.2, 0, 0))
	unavailable.state = unavailable.State.CAPTURED
	await _settle()
	check("truly unavailable nearer cat is ignored by both original target choice and new observer",
		not unavailable.is_available() and p._nearest_catchable() == cat and p.catch_candidate() == cat
		and fb.indicator_target() == cat and _status() == &"ready")
	unavailable.queue_free()
	await _settle()
	var old_count := statuses.size()
	var before := RunState.stats.snapshot()
	var energy: int = main.pit.energy
	_audio_clean()
	await _ticks(12)
	check("stable ready status emits once, no preview sound/stat/energy side effects",
		statuses.size() == old_count and AudioManager.admitted == 0 and RunState.stats.snapshot() == before
		and main.pit.energy == energy and captured.is_empty())
	var want: float = 180.0 * (0.5 + 2.2 * cat.definition.catch_difficulty)
	_press_e()
	await _ticks(2)
	_release_e()
	check("actual E starts one real timed catch on the nearer cat, exact old formula",
		started.size() == 1 and started[-1][0] == cat.get_instance_id() and _near(started[-1][1], want)
		and p.catch_target() == cat and p._catch_windup > 0.0
		and fb.is_winding() and fb.indicator_target() == null and _status() == &"catching" and _hud_matches())
	_check_windup_geometry(cat)
	var n := started.size()
	var cd: float = p._catch_windup
	for i in 12: p._try_catch()
	check("repeated E attempts while busy are refused; no extra reach audio/status or timer rewrite",
		started.size() == n and _near(p._catch_windup, cd) and AudioManager.admitted == 1 and _status() == &"catching")
	await _await_result(1)
	check("actual result caught once, original success flash and carry attachment; carry offering cue wins immediately",
		results.size() == 1 and results[-1][1] == &"caught" and captured == [cat.get_instance_id()]
		and fb.last_outcome == &"caught" and fb.is_flashing() and not fb.is_winding()
		and p.is_carrying() and cat.get_parent() == p.carry_anchor and _status() == &"hidden"
		and hud.carry_label.visible and hud.carry_label.text == "E  THROW INTO PIT · FEED RITUAL"
		and p._offering_aim.state == &"lined_up", str(results))
	check("catch still plays exactly one reach and capture meow; no sacrifice or perk changes",
		_sound_exact(["catch_reach", "cat_meow"]) and RunState.stats.snapshot() == before
		and main.pit.energy == energy and RunState.ledger.offerings == 0)
	_audio_restore()
	await _ticks(28)
	check("success flash expires in game time but carry offering advice remains",
		not fb.is_flashing() and _status() == &"hidden" and hud.carry_label.text == hud.Hints.text(hud.OFFERING_CARRY_TEXT[p.get_node("OfferingAim").state]))
	far.queue_free()
	await _clear_cats()
	await _place()

func _range_and_perks() -> void:
	cat = await _spawn(CatRegistry.NORMAL, Vector3(1.95, 0, 0))
	check("default 1.84m range refuses cat at 1.95m and has no ready cue",
		_near(RunState.value(RunState.CATCH_RANGE), 1.84) and p.catch_candidate() == null and _status() == &"hidden")
	check("real CAT WHISPERER upgrade extends exact effective catch distance to 2.116m",
		RunState.upgrades.take(UpgradeRegistry.get_upgrade(UpgradeRegistry.CAT_WHISPERER))
		and _near(RunState.value(RunState.CATCH_RANGE), 1.84 * 1.15))
	await _settle()
	check("same formerly unreachable cat becomes current ready candidate without a different target",
		p.catch_candidate() == cat and fb.indicator_target() == cat and _status() == &"ready" and _hud_matches())
	check("real GENTLE HANDS preserves the old speed× formula",
		RunState.upgrades.take(UpgradeRegistry.get_upgrade(UpgradeRegistry.GENTLE_HANDS))
		and _near(p.catch_windup_ms(cat), 180.0 * (0.5 + 2.2 * cat.definition.catch_difficulty) * 0.85))
	var count := results.size()
	_audio_clean()
	p._try_catch()
	var full: float = started[-1][1]
	var remaining: float = p._catch_windup
	check("new actual catch accepts reduced windup and same target", _near(remaining, full) and _status() == &"catching")
	check("taking another speed upgrade never retroactively rewrites committed catch timer",
		RunState.upgrades.take(UpgradeRegistry.get_upgrade(UpgradeRegistry.GENTLE_HANDS))
		and _near(p._catch_windup, remaining) and p.catch_target() == cat)
	await _await_result(count + 1)
	check("upgraded real catch succeeds once, audio unchanged", results.size() == count + 1
		and results[-1][1] == &"caught" and p.is_carrying() and _sound_exact(["catch_reach", "cat_meow"]))
	_audio_restore()
	await _clear_cats()
	await _place()
	check("real PURRING SNARE blessing taken normally", RunState.blessings.take(BlessingRegistry.get_blessing(BlessingRegistry.PURRING_SNARE)))
	cat = await _spawn(CatRegistry.FAT, Vector3(0.8, 0, 0))
	cat.state = cat.State.TIRED
	cat._tired_ms = 100000.0
	await _settle()
	check("tired cat still honest ready before input", _status() == &"ready" and p.catch_candidate() == cat)
	count = results.size()
	var num := started.size()
	var status_count := statuses.size()
	_audio_clean()
	p._try_catch()
	check("actual SNARE instant blessing accepts start=0 and resolves synchronously with no false winding",
		started.size() == num + 1 and started[-1][1] == 0.0 and results.size() == count + 1
		and results[-1][1] == &"caught" and not fb.is_winding() and p._catch_windup <= 0.0
		and p.is_carrying() and not statuses.slice(status_count).has(&"catching") and _status() == &"hidden")
	check("instant capture uses original exact reach and meow, not a second new reward",
		_sound_exact(["catch_reach", "cat_meow"]) and main.pit.energy == 0)
	_audio_restore()
	await _clear_cats()
	await _place()

func _result_is(expected: StringName, count: int) -> bool:
	return results.size() == count + 1 and results[-1][1] == expected and fb.last_outcome == expected

func _misses() -> void:
	# A nearest ethereal Ghost is AVAILABLE to old target selection but cannot be
	# caught when the window closes. Do not silently skip it to promise a farther cat.
	var farther := await _spawn(CatRegistry.NORMAL, Vector3(0, 0, -1.3))
	cat = await _spawn(CatRegistry.GHOST, Vector3(0.65, 0, 0))
	cat.abilities[0]._set_ethereal(true)
	await _settle()
	check("nearest ethereal Ghost blocks optimistic ready; no fallback to farther catchable cat",
		cat.is_available() and not cat.can_be_caught() and farther.can_be_caught()
		and p._nearest_catchable() == cat and p.catch_candidate() == null and fb.indicator_target() == null
		and _status() == &"hidden")
	var count := results.size()
	var n := escaped.size()
	_audio_clean()
	p._try_catch()
	check("actual old E-equivalent still picks the nearest ethereal target, not false alternate",
		p.catch_target() == cat and started[-1][0] == cat.get_instance_id() and p._catch_windup > 0.0)
	await _await_result(count + 1)
	check("ethereal target resolves actual ESCAPED and exactly one original escape+miss sound",
		_result_is(&"escaped", count) and escaped.size() == n + 1 and not p.is_carrying()
		and _status() == &"escaped" and _hud_matches() and hud.toast_text() != "SLIPPED AWAY!"
		and _sound_exact(["catch_reach", "catch_miss"]))
	_audio_restore()
	await _miss_timeout()
	await _clear_cats()

	# A solid Ghost hunted first, then phases during the real commitment.
	cat = await _spawn(CatRegistry.GHOST, Vector3(0.7, 0, 0))
	check("solid Ghost starts a genuine ready candidate", cat.can_be_caught() and _status() == &"ready")
	count = results.size()
	_audio_clean()
	p._try_catch()
	await _ticks(2)
	cat.abilities[0]._set_ethereal(true)
	await _await_result(count + 1)
	check("Ghost phasing during committed old windup resolves ESCAPED, no captured/score",
		_result_is(&"escaped", count) and _status() == &"escaped" and not p.is_carrying()
		and _sound_exact(["catch_reach", "catch_miss"]) and main.pit.energy == 0)
	_audio_restore()
	await _miss_timeout()
	await _clear_cats()

	cat = await _spawn(CatRegistry.NORMAL, Vector3(0.7, 0, 0))
	count = results.size()
	_audio_clean()
	p._try_catch()
	# Original finishing tolerance is 1.35× live catch range, not readiness radius.
	cat.global_position = p.global_position + Vector3(RunState.value(RunState.CATCH_RANGE) * 1.35 + 0.1, 0, 0)
	await _await_result(count + 1)
	check("actual catch goes beyond original finishing tolerance: OUT_OF_RANGE, distinct miss, no capture",
		_result_is(&"out_of_range", count) and _status() == &"out_of_range" and _hud_matches()
		and not p.is_carrying() and _sound_exact(["catch_reach", "catch_miss"]))
	_audio_restore()
	await _miss_timeout()
	await _clear_cats()

	cat = await _spawn(CatRegistry.NORMAL, Vector3(0.7, 0, 0))
	count = results.size()
	_audio_clean()
	p._try_catch()
	cat.global_position = p.global_position + Vector3(RunState.value(RunState.CATCH_RANGE) * 1.2, 0, 0)
	await _await_result(count + 1)
	check("within original 1.35× finishing tolerance still captured although ready radius no longer reaches",
		_result_is(&"caught", count) and p.is_carrying() and _status() == &"hidden" and _sound_exact(["catch_reach", "cat_meow"]))
	_audio_restore()
	await _clear_cats()

	cat = await _spawn(CatRegistry.NORMAL, Vector3(0.7, 0, 0))
	count = results.size()
	_audio_clean()
	p._try_catch()
	cat.free()
	await _await_result(count + 1)
	check("freed target produces actual LOST, no stale reference or frame-inferred success",
		_result_is(&"lost", count) and _status() == &"lost" and _hud_matches()
		and not p.is_carrying() and not fb.is_winding() and _sound_exact(["catch_reach", "catch_miss"]))
	_audio_restore()
	await _miss_timeout()

	# Nothing in range: actual E produces the old no_target outcome. Repeated direct
	# calls preserve old per-attempt events and the old audio rate limit, but the
	# observer must deduplicate identical HUD state.
	count = results.size()
	var signals := statuses.size()
	_audio_clean()
	_press_e()
	await _ticks(2)
	_release_e()
	check("actual E with no cat shows truthful NO CAT IN REACH, no false windup",
		_result_is(&"no_target", count) and _status() == &"no_target" and _hud_matches() and not fb.is_winding())
	for i in 9: p._try_catch()
	check("ten old no_target attempts produce ten results, one HUD state and only one admitted miss sound",
		results.size() == count + 10 and statuses.size() == signals + 1
		and AudioManager.admitted == 1 and AudioManager.dropped == 9 and AudioManager.instances("catch_miss") == 1
		and not p.is_carrying() and _resource_ids() == resources)
	_audio_restore()
	await _miss_timeout()
	# Isolate the true presentation timer (no real frame can slip across the exact
	# boundary). The old E outcome is still the source of the notice.
	p._try_catch()
	fb.set_process(false)
	fb._process(1.09)
	check("actual miss notice remains just before exact 1.10 game-time seconds", _status() == &"no_target"
		and _near(fb._miss_left, 0.01, 0.0001) and not fb.is_flashing())
	fb._process(0.0101)
	check("actual notice clears at its own exact game-time boundary, no HUD-local timer", _status() == &"hidden"
		and fb._miss_left == 0.0 and not hud.carry_label.visible)
	fb.set_process(true)
	p._try_catch()
	cat = await _spawn(CatRegistry.NORMAL, Vector3(0.7, 0, 0))
	check("newly reachable cat during a prior miss shows only real candidate; reason remains briefly truthful",
		_status() == &"no_target" and p.catch_candidate() == cat and fb.indicator_target() == cat)
	count = results.size()
	p._try_catch()
	check("new accepted E immediately replaces old miss with actual committed catching",
		_status() == &"catching" and fb._miss_left == 0.0 and p.catch_target() == cat and fb.is_winding())
	await _await_result(count + 1)
	check("later actual catch wins cleanly, no stale miss after success",
		_result_is(&"caught", count) and p.is_carrying() and _status() == &"hidden")
	await _clear_cats()
	await _place()

func _hud_matches() -> bool:
	var words := {"hidden": "", "ready": "E CATCH", "catching": "CATCHING...",
		"no_target": "NO CAT IN REACH", "escaped": "CAT SLIPPED AWAY", "out_of_range": "CAT OUT OF REACH", "lost": "CAT LOST"}
	var key := String(_status())
	return not p.is_carrying() and hud.carry_label.text == words.get(key, "<unexpected>") \
		and hud.carry_label.visible == (key != "hidden")

func _ground_mark(m: MeshInstance3D, at: Vector3) -> bool:
	return Vector2(m.global_position.x - at.x, m.global_position.z - at.z).length() < EPS \
		and _near(m.global_position.y, 0.075, 0.015) and m.global_transform.is_finite() \
		and not m.material_override.no_depth_test and m.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _check_candidate_geometry(c: CharacterBody3D) -> void:
	var m: MeshInstance3D = fb._candidate
	check("candidate mark world-locked on exact cat, visible and modest, not a cursor or enlarged gameplay radius",
		m.visible and _ground_mark(m, c.global_position) and _near(m.global_basis.get_scale().x, 0.58, 0.03)
		and fb.top_level and not fb._windup.visible)
	var mesh: ArrayMesh = m.mesh
	var vertices: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var bounded := not vertices.is_empty()
	for v in vertices:
		var r := Vector2(v.x, v.z).length()
		bounded = bounded and v.is_finite() and r < 1.02 and r > 0.65
	check("retained candidate brackets use narrow finite ring geometry, no solid false capture area", bounded)

func _check_windup_geometry(c: CharacterBody3D) -> void:
	var m: MeshInstance3D = fb._windup
	var progress: float = clampf(1.0 - p._catch_windup / float(started[-1][1]), 0.0, 1.0)
	check("real committed catch ring tightens by actual timer at same target",
		m.visible and not fb._candidate.visible and _ground_mark(m, c.global_position)
		and _near(m.global_basis.get_scale().x, lerpf(0.62, 0.30, progress), 0.045))

func _miss_timeout() -> void:
	# Observe the real presentation clock rather than manufacture a timer in HUD.
	var left: float = fb._miss_left
	var state := _status()
	check("actual miss notice owns a bounded 1.1-second game-time span", left > 0.90 and left <= 1.10
		and _near(fb.MISS_S, 1.1) and state in [&"no_target", &"escaped", &"out_of_range", &"lost"])
	await _ticks(20)
	check("notice persists briefly after ground flash, still same actual reason", fb._miss_left > 0.55
		and fb._miss_left < left and _status() == state and _hud_matches())
	await _ticks(70)
	check("short miss clears on its own and leaves no popup without a candidate", _status() == &"hidden"
		and not hud.carry_label.visible and not fb.is_flashing())

func _interruptions() -> void:
	# Legacy interaction_interrupted signals cancel the spectral channel, not an
	# already accepted ordinary catch. Keep that distinction, even with new UI.
	cat = await _spawn(CatRegistry.GOLDEN, Vector3(0.8, 0, 0))
	var count := results.size()
	interrupted.clear()
	_audio_clean()
	p._try_catch()
	var left: float = p._catch_windup
	p._try_dash()
	check("real dash reports interruption but preserves the accepted ordinary catch timer",
		interrupted == ["catch", "dash"] and _near(p._catch_windup, left)
		and p.catch_target() == cat and _status() == &"catching" and p._dash_left > 0.0)
	await _await_result(count + 1)
	check("dash physically carries player beyond original finish range, resolves real OUT_OF_RANGE rather than fake cancellation",
		_result_is(&"out_of_range", count) and _status() == &"out_of_range" and not p.is_carrying()
		and _sound_exact(["catch_reach", "catch_miss"]))
	_audio_restore()
	await _miss_timeout()
	await _clear_cats()
	await _place()
	p.health._invuln_left = 0.0
	cat = await _spawn(CatRegistry.GOLDEN, Vector3(0.8, 0, 0))
	count = results.size()
	interrupted.clear()
	_audio_clean()
	p._try_catch()
	left = p._catch_windup
	var hp: int = p.health.hp
	check("nonlethal real Health damage triggers interruption event but doesn't cancel accepted catch",
		p.health.apply_damage(1) and p.health.hp == hp - 1 and p.catch_target() == cat
		and _near(p._catch_windup, left) and interrupted == ["catch", "damage"] and _status() == &"catching")
	await _await_result(count + 1)
	check("ordinary catch completes through nonlethal hitstop; only original reach/player_hit/meow sounds",
		_result_is(&"caught", count) and p.is_carrying() and _status() == &"hidden"
		and _sound_exact(["catch_reach", "player_hit", "cat_meow"]))
	_audio_restore()
	HitStop.reset()
	await _clear_cats()
	await _place()

func _layout() -> void:
	var win := get_window()
	var saved := win.size
	for size in [Vector2i(1280, 720), Vector2i(800, 600), Vector2i(1600, 900), Vector2i(1920, 1080)]:
		win.size = size
		await _settle()
		var view_rect := Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size)
		var scale: float = get_viewport().get_final_transform().get_scale().x
		var rect: Rect2 = hud.carry_label.get_global_rect()
		var altar: Rect2 = hud._altar.get_global_rect()
		var cast_plate: Rect2 = hud._cast_plate.get_global_rect()
		check("%s: genuine ready label fits >=12px in same single existing carry row, no overlap" % size,
			win.size == size and _status() == &"ready" and _hud_matches()
			and hud.carry_label.get_theme_font_size("font_size") * scale >= 12.0 and view_rect.encloses(rect)
			and not rect.intersects(altar) and not rect.intersects(cast_plate)
			and hud.find_children("Carry", "Label", true, false).size() == 1, "%s vs altar %s, abilities %s" % [rect, altar, cast_plate])
		# Suppress actual presentation processing briefly, test only observer-driven
		# HUD on all real labels. No independent HUD timer or duplicate popup can
		# advance these states while no new event arrives.
		p.set_physics_process(false)
		fb.set_process(false)
		var fits := true
		for state in [&"catching", &"no_target", &"escaped", &"out_of_range", &"lost", &"ready"]:
			Events.catch_feedback_changed.emit(state)
			await _frames(3)
			var label: Label = hud.carry_label
			var width: float = label.get_theme_font("font").get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
				label.get_theme_font_size("font_size")).x + 2.0 * label.get_theme_constant("outline_size")
			fits = fits and _hud_matches() and width <= label.size.x + 0.5 and label.get_global_rect().is_equal_approx(rect)
		check("%s: all six truthful visible copy states fit stable reserved layout, same event-only row" % size, fits)
		p.set_physics_process(true)
		fb.set_process(true)
		p.control_enabled = false
		p.control_enabled = true
		await _settle()
	win.size = saved
	await _settle()

func _lifecycle() -> void:
	cat = await _spawn(CatRegistry.GOLDEN, Vector3(0.8, 0, 0))
	await _layout()
	hud.set_hints_hidden(true)
	check("direct HUD suppression hides row without modifying live observer or candidate",
		not hud.carry_label.visible and _status() == &"ready" and fb.indicator_target() == cat)
	hud.set_hints_hidden(false)
	check("direct HUD toggle restores same deduplicated ready state without needing a new observer signal",
		_hud_matches() and hud.carry_label.text == "E CATCH")
	check("all layout changes preserved live cue and retained nodes/materials", _status() == &"ready"
		and _hud_matches() and _resource_ids() == resources)
	var count := results.size()
	p._try_catch()
	var left: float = p._catch_windup
	Pause.request(&"capture_test")
	check("pause synchronously hides active ring and status, but keeps actual pending catch timer",
		_status() == &"hidden" and not hud.carry_label.visible and not fb.is_winding()
		and _near(p._catch_windup, left) and p.catch_target() == cat)
	await _ticks(25)
	check("actual pause spends no catch game time and emits no phantom resolution",
		_near(p._catch_windup, left) and results.size() == count and _status() == &"hidden")
	Pause.release(&"capture_test")
	await _settle()
	check("resume recognizes still-committed actual catch, not invented new windup",
		p.catch_target() == cat and _status() == &"catching" and fb.is_winding()
		and p._catch_windup < left and results.size() == count)
	await _await_result(count + 1)
	check("resumed actual catch finishes once and carry priority wins", _result_is(&"caught", count)
		and p.is_carrying() and _status() == &"hidden")
	await _clear_cats()
	await _place()

	# New modal during windup uses the actual XP choice, not a simulated HUD toggle.
	cat = await _spawn(CatRegistry.GOLDEN, Vector3(0.8, 0, 0))
	count = results.size()
	p._try_catch()
	RunState.experience.add_xp(RunState.experience.to_next())
	for i in 120:
		if main.level_up.is_open(): break
		await _ticks(1)
	await _frames(2)
	left = p._catch_windup
	check("real modal hides catching cue/ring and pauses committed gameplay clock",
		main.level_up.is_open() and get_tree().paused and left > 0 and _status() == &"hidden"
		and not hud.carry_label.visible and not fb.is_winding())
	await _ticks(15)
	check("modal spends no catch timer and shows no new hint", _near(p._catch_windup, left) and results.size() == count)
	if main.level_up.is_open(): main.level_up.choose(0)
	await _settle()
	check("actual level-up dismissal resumes same catch status and target", not main.level_up.is_open()
		and p.catch_target() == cat and _status() == &"catching" and _hud_matches())
	await _await_result(count + 1)
	check("postmodal catch completes once", _result_is(&"caught", count) and p.is_carrying())
	await _clear_cats()
	await _place()

	# Misses disappear promptly under pause, rather than resurfacing as stale advice.
	p._try_catch()
	check("actual no_target creates brief visible miss before pause", _status() == &"no_target")
	Pause.request(&"capture_test")
	check("pause clears transient miss notice and hides shared row", _status() == &"hidden" and not hud.carry_label.visible
		and not fb.is_flashing() and fb._miss_left <= 0.0)
	Pause.release(&"capture_test")
	await _settle()
	check("resume does not resurrect stale no-target notice", _status() == &"hidden" and not hud.carry_label.visible)

	cat = await _spawn(CatRegistry.GOLDEN, Vector3(0.8, 0, 0))
	count = results.size()
	p._try_catch()
	left = p._catch_windup
	p.control_enabled = false
	check("control lock immediately hides cue/ring without changing legacy ordinary catch timer",
		_status() == &"hidden" and not hud.carry_label.visible and not fb.is_winding()
		and _near(p._catch_windup, left) and p.catch_target() == cat)
	p.control_enabled = true
	await _ticks(2)
	check("re-enabling control restores genuine still-committed same-run catching, not a fictional new attempt",
		_status() == &"catching" and fb.is_winding() and p.catch_target() == cat and results.size() == count)
	await _await_result(count + 1)
	check("old committed catch still resolves as before, cue is carrying not stale catching or failure",
		_result_is(&"caught", count) and p.is_carrying() and _status() == &"hidden"
		and hud.carry_label.text == hud.Hints.text(hud.OFFERING_CARRY_TEXT[p.get_node("OfferingAim").state]))
	await _clear_cats()
	await _place()

	cat = await _spawn(CatRegistry.GOLDEN, Vector3(0.8, 0, 0))
	count = results.size()
	p._try_catch()
	left = p._catch_windup
	Events.level_state_changed.emit("BOSS_SUMMON")
	check("phase exit clears new visual state synchronously but never edits accepted catch timer",
		_status() == &"hidden" and not fb.is_winding() and _near(p._catch_windup, left))
	Events.level_state_changed.emit("HUNT")
	await _ticks(2)
	check("HUNT phase return restores actual same-run commitment, no new attempt",
		_status() == &"catching" and fb.is_winding() and p.catch_target() == cat and results.size() == count)
	await _await_result(count + 1)
	check("legacy phase-transition catch still finishes once", _result_is(&"caught", count) and p.is_carrying())
	await _clear_cats()
	await _place()

	cat = await _spawn(CatRegistry.GOLDEN, Vector3(0.8, 0, 0))
	count = results.size()
	p._try_catch()
	left = p._catch_windup
	RunState.begin_run(RunState.Mode.RUN, 822)
	p.auto_attack = false
	check("same-player run reset suppresses old visuals but preserves original in-flight catch timer",
		_status() == &"hidden" and not fb.is_winding() and _near(p._catch_windup, left)
		and p.catch_target() == cat and _near(RunState.value(RunState.CATCH_RANGE), 1.84))
	await _ticks(3)
	check("reset cannot re-show old catching cue on next tick", _status() == &"hidden" and not fb.is_winding())
	await _await_result(count + 1)
	check("legacy same-player reset still lets old accepted capture finish with no stale cue",
		_result_is(&"caught", count) and p.is_carrying() and _status() == &"hidden" and _resource_ids() == resources)
	await _clear_cats()
	await _place()

	cat = await _spawn(CatRegistry.GOLDEN, Vector3(0.8, 0, 0))
	count = results.size()
	_audio_clean()
	p._try_catch()
	RunState.begin_run(RunState.Mode.RUN, 823)
	p.auto_attack = false
	cat.free()
	await _await_result(count + 1)
	check("real old-run LOST outcome remains gameplay/audio event, never stale failure popup or mark in replacement run",
		_result_is(&"lost", count) and _status() == &"hidden" and not fb.is_winding()
		and not fb.is_flashing() and not hud.carry_label.visible and fb._miss_left <= 0.0
		and _sound_exact(["catch_reach", "catch_miss"]))
	_audio_restore()
	await _place()

	cat = await _spawn(CatRegistry.GOLDEN, Vector3(0.8, 0, 0))
	count = results.size()
	p._try_catch()
	p.health._invuln_left = 0.0
	check("real lethal hit interrupts actual pending catch exactly once and hides all interaction cues",
		p.health.apply_damage(p.health.hp) and _result_is(&"interrupted", count) and not p.is_carrying()
		and p.catch_target() == null and _status() == &"hidden" and not hud.carry_label.visible and not fb.is_winding())
	HitStop.reset()
	await _ticks(20)
	check("DEFEAT cannot cause stale ready/miss or any old target capture, resources remain bounded",
		results.size() == count + 1 and cat.is_available() and _status() == &"hidden" and not hud.carry_label.visible
		and _resource_ids() == resources and main.pit.energy == 0)

func _slice_and_boss() -> void:
	# SLICE retains its original 180ms catch even for a supplied species with a
	# different RUN difficulty; the same UI observes it while hunting.
	cat = await _spawn(CatRegistry.NORMAL, Vector3(0.7, 0, 0))
	check("SLICE HUNT shows actual ready cue and retains the original exactly 180ms catch",
		_status() == &"ready" and p.catch_candidate() == cat and _near(p.catch_windup_ms(cat), 180.0) and _hud_matches())
	p.control_enabled = false
	var count := started.size()
	_press_e()
	await _ticks(2)
	_release_e()
	check("locked real E cannot start capture, candidate/HUD hidden",
		started.size() == count and p.catch_target() == null and _status() == &"hidden" and not hud.carry_label.visible)
	p.control_enabled = true
	await _settle()
	check("unlock re-publishes actual ready", _status() == &"ready" and _hud_matches())
	Events.level_state_changed.emit("BOSS_FIGHT")
	check("non-HUNT boss phase hides capture advice despite nearby actual candidate (not a gameplay filter)",
		_status() == &"hidden" and not hud.carry_label.visible and fb.indicator_target() == null and p.catch_candidate() == cat)
	Events.level_state_changed.emit("HUNT")
	await _settle()
	check("HUNT resumes truthful readiness; actual same SLICE target remains", _status() == &"ready" and p.catch_candidate() == cat)
	count = results.size()
	p._try_catch()
	check("SLICE actual accepted timer still 180ms and cue catching",
		_near(p._catch_windup, 180) and _status() == &"catching")
	await _await_result(count + 1)
	check("SLICE actual catch succeeds once with original common gameplay and no new scoring",
		_result_is(&"caught", count) and p.is_carrying() and _status() == &"hidden"
		and main.pit.energy == 0 and _resource_ids() == resources)
