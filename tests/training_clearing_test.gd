extends "res://tests/run_recap_test.gd"
## Real F5 -> pause -> practice -> fresh F5. No teleport, artificial catch, direct
## consume or signal injection: the student moves with input, presses E and waits
## for the production ballistic cat/pit to resolve both outcomes.
const PRACTICE_PATH := "res://scenes/training/training_clearing.tscn"
const Recorder := preload("res://scripts/bestiary/recorder.gd")
const ProfileFile := preload("res://scripts/bestiary/profile.gd")
var practice_receipts := 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_test_practice.call_deferred()

func _test_practice() -> void:
	print("=== OPTIONAL PRACTICE CLEARING ===")
	var lang := Language.current
	Language._apply("ru")
	var seed_request := RunState.requested_seed
	var ordinary := MAIN.instantiate()
	get_tree().root.add_child(ordinary)
	get_tree().current_scene = ordinary
	main = ordinary
	await _until_phase("HUNT")
	# Leaving with the arms occupied can dispatch the old skeleton's final pose
	# after it has left the tree; no invalid global-transform reads are allowed.
	var held := _cat(CatRegistry.NORMAL, ordinary.player.global_position + Vector3.RIGHT * 0.5)
	await _tap(KEY_E)
	await _ticks(40)
	check("enter from a hunt with a physical cat in hand", ordinary.player.is_carrying() and held.is_carried())
	var before := RunState.run_number
	var menu: PauseMenu = ordinary.get_node("PauseMenu")
	await _tap(KEY_ESCAPE)
	await _click_recap(menu._practice)
	check("entry needs a second action; safe cancel has focus", menu._practice_page.visible and get_tree().paused and menu._practice_cancel.has_focus())
	await _tap(KEY_ESCAPE)
	check("cancel keeps the same paused hunt and its original seed", menu.is_open() and not menu._practice_page.visible and menu._practice.has_focus() and RunState.run_number == before and held.is_carried())
	await _click_recap(menu._practice)
	var start := menu.find_child("PracticeStart", true, false) as Button
	check("destructive confirm is explicit in Russian", "ЗАВЕРШИТЬ ЗАБЕГ" in start.tr(start.text))
	await _click_recap(start)
	var yard := await _wait_scene(PRACTICE_PATH)
	if yard != null:
		await _play(yard, seed_request)
	Language._apply(lang)
	main = get_tree().current_scene
	get_tree().current_scene = self
	if main != null and main != self:
		main.queue_free()
		await _frames(3)
	print("checks: %d    failures: %d\nRESULT: %s" % [checks, failures, "ALL PASS" if failures == 0 else "FAILURES PRESENT"])
	TestExit.quit(get_tree(), 0 if failures == 0 else 1)

func _play(yard: Node, seed_request: int) -> void:
	var p: CharacterBody3D = yard.get_node("Player")
	var hud: CanvasLayer = yard.get_node("TrainingHUD")
	var practice_run := RunState.run_number
	check("no hunt systems, real input-ready player, no pause or replay", not get_tree().paused and RunState.mode == RunState.Mode.PRACTICE
		and not RunState.can_replay_clearing() and not p.auto_attack and p.control_enabled and not yard.has_node("LevelFlow")
		and not yard.has_node("BestiaryRecorder") and not yard.has_node("WaveDirector") and not yard.has_node("XpField"))
	var archive_before := _fingerprints()
	Events.offering_made.connect(func(_r: Dictionary) -> void: practice_receipts += 1)
	for sz in [Vector2i(800, 600), Vector2i(1280, 720)]:
		get_window().size = sz
		await _frames(3)
		check("practice instruction and exit fit %s" % sz, get_viewport().get_visible_rect().encloses(hud._panel.get_global_rect())
			and get_viewport().get_visible_rect().encloses(hud._menu.get_global_rect()))
	check("initial prompt translated", "меловой" in hud.instruction.tr(hud.instruction.text))
	await _tap(KEY_E)
	await _ticks(40)
	check("real E completes the windup and picks up the cat", p.is_carrying() and yard.cat.is_carried() and "пунктирной" in hud.instruction.tr(hud.instruction.text))
	var first: Node3D = yard.cat
	# Face the OUTSIDE, then throw over the wall. The same cat must remain reachable.
	Input.action_press("move_down")
	await _ticks(28)
	Input.action_release("move_down")
	await _ticks(12)
	await _tap(KEY_E)
	await _ticks(90)
	check("real outward throw misses once; the same cat is reachable inside edging", yard.misses == 1
		and yard.landings == 0 and yard.cat == first and first.is_available() and not p.is_carrying()
		and World.distance_to_edge(first.global_position) > 1 and "Мимо" in hud.instruction.tr(hud.instruction.text))
	await _walk_toward(p, first.global_position, 0.9)
	await _tap(KEY_E)
	await _ticks(40)
	check("student can physically walk up and catch the missed cat again", p.is_carrying() and first.is_carried())
	await _walk_toward(p, Vector3.ZERO, 7.3)
	await _ticks(5)
	await _tap(KEY_E)
	await _ticks(90)
	check("return throw enters the actual pit once and a fresh cat is waiting", yard.misses == 1 and yard.landings == 1
		and not is_instance_valid(first) and is_instance_valid(yard.cat) and yard.cat.is_available())
	check("no real ritual receipt, sacrifice, experience or archive file changes", practice_receipts == 0
		and yard.get_node("RitualPit").energy == 0 and RunState.ledger.offerings == 0 and RunState.experience.total_xp == 0
		and RunState.upgrades.owned().is_empty() and _fingerprints() == archive_before)
	Language._apply("en")
	check("success instruction localizes live", hud.instruction.tr(hud.instruction.text).begins_with("In the pit!"))
	await _walk_toward(p, yard.cat.global_position, 0.8)
	await _tap(KEY_E)
	await _ticks(40)
	check("the practising player can also leave with a cat in hand", p.is_carrying() and yard.cat.is_carried())
	await _tap(KEY_ESCAPE)
	check("training menu stops play and focuses its safe action", get_tree().paused and hud._resume.has_focus())
	Pause.request(&"training_test_second")
	await _tap(KEY_ESCAPE)
	check("resume releases only the practice pause", get_tree().paused and Pause.holds(&"training_test_second") and not Pause.holds(hud.REASON))
	Pause.release(&"training_test_second")
	await _click_recap(hud._menu)
	await _click_recap(hud.find_child("PracticeExit", true, false))
	var fresh := await _wait_scene(RunState.MAIN_CLEARING)
	if fresh == null: return
	main = fresh
	await _until_phase("HUNT")
	check("exit returns exactly one fresh ordinary run, default seed policy and full health", RunState.run_number == practice_run + 1
		and RunState.mode == RunState.Mode.RUN and RunState.requested_seed == seed_request and not RunState.is_clearing_replay
		and not get_tree().paused and is_equal_approx(Engine.time_scale, 1) and RunState.ledger.offerings == 0
		and fresh.player.health.hp == fresh.player.health.max_hp and not fresh.player.is_carrying() and fresh.player.auto_attack
		and fresh.has_node("BestiaryRecorder") and not fresh.has_node("TrainingHUD") and World.layout.expanded_run)

	# Even if a future main-derived preview adds an archive observer, practice
	# must fail its positive mode allowlist. Use a throwaway test-only path.
	var probe := Recorder.new()
	fresh.add_child(probe)
	var fixture := probe.use_test_profile("user://bestiary_test_practice_mode_%d.json" % OS.get_process_id())
	var ordinary_eligible := probe._genuine()
	var original_mode := RunState.mode
	RunState.mode = RunState.Mode.PRACTICE
	var practice_rejected := not probe.prepare()
	RunState.mode = original_mode
	probe.free()
	check("archive mode gate positively admits RUN and rejects PRACTICE even on the genuine scene path",
		fixture and ordinary_eligible and practice_rejected)

func _wait_scene(path: String) -> Node:
	for i in 120:
		var scene := get_tree().current_scene
		if is_instance_valid(scene) and scene.scene_file_path == path:
			await _ticks(2)
			return scene
		await _frames(1)
	check("scene transition to " + path, false)
	return null

func _walk_toward(p: CharacterBody3D, goal: Vector3, within: float) -> void:
	for i in 240:
		var dir := goal - p.global_position
		dir.y = 0
		if dir.length() < within: break
		dir = dir.normalized()
		for action in ["move_left", "move_right", "move_up", "move_down"]: Input.action_release(action)
		if absf(dir.x) > 0.001: Input.action_press("move_right" if dir.x > 0 else "move_left", absf(dir.x))
		if absf(dir.z) > 0.001: Input.action_press("move_down" if dir.z > 0 else "move_up", absf(dir.z))
		await _ticks(1)
	for action in ["move_left", "move_right", "move_up", "move_down"]: Input.action_release(action)
	await _ticks(8)

func _fingerprints() -> Array:
	var result := []
	for suffix in ["", ".bak", ".tmp", ".next", ".corrupt"]:
		var path := ProfileFile.PATH + str(suffix)
		result.append(FileAccess.get_sha256(path) if FileAccess.file_exists(path) else "")
	return result
