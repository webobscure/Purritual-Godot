class_name NewcomerJourneyTree
extends SceneTree
## Test-only driver: the engine boots project.godot's configured F5 scene, not a fixture.
## Reads world state to steer the bot, but can change the game only through player inputs.
## See tools/ci/test-newcomer.sh (two independent launches with disposable profiles).
## This is not a rendering test or a claim that a person found the controls unaided.
const MAIN := "res://scenes/world/ritual_clearing.tscn"
const YARD := "res://scenes/training/training_clearing.tscn"
const KEYS := [KEY_A, KEY_D, KEY_W, KEY_S]
var held := {}
var checks := 0
var receipts: Array[Dictionary] = []
var requested_language := ""
var run_state: Node
var language: Node
var events: Node

func _initialize() -> void:
	# Only bridge the intentionally absent display. All real gate conditions (new profile,
	# correct scene, ordinary mode, unseen preference) and guide lifecycle stay intact.
	if _isolated():
		set_meta(&"disposable_first_launch_display", true)
	call_deferred("_journey")

func _isolated() -> bool:
	var sandbox := OS.get_environment("PURRITUAL_JOURNEY_USER").simplify_path()
	return DisplayServer.get_name() == "headless" and sandbox != "." and not sandbox.is_empty() and \
			OS.get_user_data_dir().simplify_path() == sandbox and FileAccess.file_exists("user://.disposable-journey")

func expect(ok: bool, label: String) -> bool:
	checks += 1
	print("%s %s" % ["[PASS]" if ok else "[FAIL]", label])
	if not ok:
		_stop_moving()
		print("checks: %d    failures: 1\nRESULT: FAILURES PRESENT" % checks)
		quit(1)
	return ok

func ticks(n: int) -> void:
	for _i in n: await physics_frame

func key_state(code: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = down
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func key(code: Key) -> void:
	key_state(code, true)
	await ticks(2)
	key_state(code, false)
	await ticks(2)

func click(b: BaseButton) -> bool:
	if not expect(is_instance_valid(b) and b.is_visible_in_tree() and not b.disabled and root.get_visible_rect().grow(1).encloses(b.get_global_rect()), "reachable control: %s" % (b.name if is_instance_valid(b) else "<missing>")): return false
	var at := root.get_final_transform() * b.get_global_rect().get_center()
	var motion := InputEventMouseMotion.new()
	motion.position = at
	motion.global_position = at
	Input.parse_input_event(motion)
	Input.flush_buffered_events()
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.position = at
		e.global_position = at
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		Input.parse_input_event(e)
		Input.flush_buffered_events()
		await ticks(2)
	return true

func movement(wish: Vector3) -> void:
	var next := {}
	for axis in [0, 2]:
		var other := 2 if axis == 0 else 0
		if absf(wish[axis]) > 0.06 and absf(wish[axis]) > absf(wish[other]) * 0.48:
			var code: Key = (KEY_A if wish.x < 0 else KEY_D) if axis == 0 else (KEY_W if wish.z < 0 else KEY_S)
			next[code] = true
	for k: Key in KEYS:
		if held.has(k) != next.has(k): key_state(k, next.has(k))
	held = next

func _stop_moving() -> void:
	movement(Vector3.ZERO)

func walk_to(p: Node3D, at: Vector3, tolerance: float, limit := 600) -> bool:
	for i in limit:
		var diff := at - p.global_position
		diff.y = 0
		if diff.length() <= tolerance:
			_stop_moving()
			await ticks(5)
			return true
		movement(diff)
		await ticks(1)
	_stop_moving()
	return false

func arrival(path: String) -> Node:
	for _i in 200:
		if is_instance_valid(current_scene) and current_scene.scene_file_path == path: return current_scene
		await ticks(1)
	expect(false, "arrived at " + path)
	return null

func hunt(main: Node) -> bool:
	for _i in 240:
		if main.flow.state_name() == "HUNT": return true
		await ticks(1)
	return expect(false, "ordinary HUNT started")

func _pursue_cat(main: Node) -> bool:
	var p: Node3D = main.player
	for i in 1500:
		if p.is_carrying():
			_stop_moving()
			return true
		if not p.health.is_alive(): break
		var candidate: Node3D = p.catch_target()
		if not is_instance_valid(candidate):
			var nearest := INF
			for c: Node3D in get_nodes_in_group("cats"):
				if not c.is_available(): continue
				var distance := p.global_position.distance_squared_to(c.global_position)
				if distance < nearest:
					nearest = distance
					candidate = c
		if is_instance_valid(candidate):
			var diff := candidate.global_position - p.global_position
			movement(diff if diff.length() > 0.65 else Vector3.ZERO)
			if p.catch_candidate() != null and p.catch_target() == null:
				await key(KEY_E)
		await ticks(1)
	_stop_moving()
	return false

func _journey() -> void:
	# Fail closed on accidental invocation from an ordinary checkout/profile.
	if not expect(_isolated(), "disposable test profile verified"): return
	run_state = root.get_node("RunState")
	language = root.get_node("Language")
	events = root.get_node("Events")
	requested_language = OS.get_environment("PURRITUAL_JOURNEY_LANGUAGE")
	# DisplayServer's headless driver may reset the initial root to 64x64 even
	# with --resolution. Emulate the supported desktop window before any input.
	var test_size := Vector2i(1280, 720) if requested_language == "ru" else Vector2i(800, 600)
	root.size = test_size
	await ticks(3)
	if not expect(requested_language in ["en", "ru"] and not FileAccess.file_exists("user://first_run_guide.cfg") and
			not FileAccess.file_exists("user://language.cfg") and not FileAccess.file_exists("user://field_bestiary.json"), "no prior progress, language setting or guide preference"): return
	var main := await arrival(MAIN)
	if main == null: return
	await ticks(4)
	var guide: Node = get_first_node_in_group("first_run_guide")
	if not expect(is_instance_valid(guide) and guide.is_open() and guide.page_index == 0 and paused, "clean ordinary F5 starts on page one of the grimoire"): return
	print("START SIZE ", [root.size, root.get_visible_rect(), root.get_final_transform(), guide._book.get_global_rect(), guide._language.get_global_rect(), guide._language.get_combined_minimum_size()])
	if not expect(root.size == test_size and root.get_visible_rect().grow(1).encloses(guide._language.get_global_rect()),
			"first-run language switch is on the physical window"): return
	if language.current != requested_language:
		if not await click(guide.find_child("LanguageSwitch", true, false)): return
	if not expect(language.current == requested_language, "guide in " + requested_language): return
	for i in guide.PAGES.size():
		if not expect(guide.is_open() and guide.page_index == i and guide._title.tr(guide._title.text) != "" and
				(requested_language == "en" or guide._title.tr(guide._title.text) != guide._title.text), "visible translated grimoire page %d" % (i + 1)): return
		if i == guide.PAGES.size() - 1:
			var note: String = guide._note.tr(guide._note.text)
			var body: String = guide._body.tr(guide._body.text)
			if not expect(note.contains("Esc") and note.contains("Учебная поляна" if requested_language == "ru" else "Practice Clearing") and
					not body.contains(tr("The Great One")) and not body.contains(tr("The Briar Regent")) and not body.contains(tr("The Veiled Oracle")),
					"last page points to the practice menu without introducing unseen gods"): return
			var before_size := root.size
			for dimensions in [Vector2i(800, 600), Vector2i(1280, 720)]:
				root.size = dimensions
				await ticks(3)
				var book: Rect2 = guide._book.get_global_rect()
				print("LAYOUT ", [root.size, root.get_visible_rect(), book, guide._note.get_global_rect(), guide._body.get_visible_line_count(), guide._body.get_line_count(), guide._note.get_visible_line_count(), guide._note.get_line_count(), guide._note.position.y + guide._note.size.y, guide._rule.position.y])
				if not expect(root.get_visible_rect().grow(1).encloses(book) and book.encloses(guide._note.get_global_rect()) and
						guide._body.get_visible_line_count() >= guide._body.get_line_count() and
						guide._note.get_visible_line_count() >= guide._note.get_line_count() and
						guide._note.position.y + guide._note.size.y <= guide._rule.position.y + 0.01,
						"whole last-page route hint and attack instructions fit %s, %s" % [dimensions, requested_language]): return
			root.size = before_size
			await ticks(3)
		await key(KEY_RIGHT)
	if not expect(not guide.is_open() and guide.has_seen_guide() and not paused, "finish remembers the guide without leaving a pause"): return
	if not await hunt(main): return
	await key(KEY_ESCAPE)
	var menu: Node = main.get_node("PauseMenu")
	if not await click(menu.find_child("PracticeClearing", true, false)): return
	if not await click(menu.find_child("PracticeStart", true, false)): return
	var yard := await arrival(YARD)
	if yard == null: return
	await ticks(3)
	events.offering_made.connect(func(r: Dictionary) -> void: receipts.append(r.duplicate(true)))
	var p: Node3D = yard.get_node("Player")
	var first: Node3D = yard.cat
	await key(KEY_E)
	await ticks(42)
	if not expect(p.is_carrying() and first.is_carried(), "E catches practice cat after its real windup"): return
	movement(Vector3.BACK)
	await ticks(28)
	_stop_moving()
	await ticks(12)
	await key(KEY_E)
	await ticks(90)
	if not expect(yard.misses == 1 and yard.landings == 0 and first == yard.cat and first.is_available(), "outward throw misses and the same cat lands"): return
	if not expect(await walk_to(p, first.global_position, 0.90), "walk to the missed cat"): return
	await key(KEY_E)
	await ticks(42)
	if not expect(p.is_carrying() and first.is_carried(), "E recatches same cat"): return
	if not expect(await walk_to(p, Vector3.ZERO, 7.30), "walk back facing the pit"): return
	await key(KEY_E)
	await ticks(90)
	var instruction: Label = yard.find_child("Instruction", true, false)
	if not expect(yard.landings == 1 and not is_instance_valid(first) and instruction.is_visible_in_tree() and
			instruction.tr(instruction.text).begins_with("Точно в яму!" if requested_language == "ru" else "In the pit!"), "real arc scores once in practice; success instruction localizes"): return
	if not expect(receipts.is_empty() and yard.get_node("RitualPit").energy == 0 and run_state.ledger.offerings == 0 and
			run_state.experience.total_xp == 0, "practice is not a real offering or XP source"): return
	await key(KEY_ESCAPE)
	if not await click(yard.find_child("PracticeExit", true, false)): return
	main = await arrival(MAIN)
	if main == null: return
	if not await hunt(main): return
	if not expect(not get_first_node_in_group("first_run_guide").is_open() and not paused and
			run_state.is_ordinary_clearing() and main.pit.energy == 0 and run_state.ledger.offerings == 0 and
			run_state.experience.total_xp == 0 and main.player.health.hp == main.player.health.max_hp,
			"fresh normal HUNT with full HP, empty account and no repeated tutorial"): return
	if not expect(await _pursue_cat(main), "walk up to and catch a naturally spawned RUN cat with E"): return
	p = main.player
	var start := p.global_position
	# Line up a straight final approach. A keyboard has just eight directions; stepping
	# down a cardinal approach before turning toward the pit makes the aim reproducible.
	var approach := Vector3.ZERO
	var axis := 0 if absf(start.x) > absf(start.z) else 2
	approach[axis] = 10.0 * signf(start[axis])
	if not expect(await walk_to(p, approach, 0.40, 1000), "carry the catch to an approach to the actual pit"): return
	if not expect(await walk_to(p, Vector3.ZERO, 7.05), "turn toward the pit and release near the aim line"): return
	await key(KEY_E)
	await ticks(100)
	if not expect(run_state.ledger.offerings == 1 and run_state.ledger.deliveries == 1 and main.pit.energy > 0 and
			receipts.size() == 1 and receipts[0].get("source") == &"manual_throw" and receipts[0].get("before") == 0 and
			receipts[0].get("after") == main.pit.energy and receipts[0].get("run") == run_state.run_number,
			"one real hand delivery, credited energy %d, no practice receipt" % main.pit.energy): return
	# Ordinary game loss: stand near real opponents. Autoattacks remain live. Modal
	# card offers, if any, are accepted with the same numbered keys as a player.
	for i in 10800:
		if main.flow.state_name() == "DEFEAT": break
		if paused:
			await key(KEY_1)
		elif i % 30 == 0:
			var best: Node3D
			var d := INF
			for foe: Node3D in get_nodes_in_group("enemies"):
				if not foe.is_inside_tree() or not foe.health.is_alive(): continue
				var range2 := foe.global_position.distance_squared_to(p.global_position)
				if range2 < d:
					d = range2
					best = foe
			if is_instance_valid(best) and d > 2.0: movement(best.global_position - p.global_position)
			else: _stop_moving()
		await ticks(1)
	_stop_moving()
	var result: RefCounted = main.flow.terminal_snapshot()
	if not expect(is_instance_valid(result) and result.outcome == &"DEFEAT" and not p.health.is_alive() and
			not result.last_attacker.is_empty() and result.last_wound != &"unattributed", "actual enemy ends the run: %s" % (str([result.last_attacker, result.last_wound]) if is_instance_valid(result) else "none")): return
	await key(KEY_TAB)
	var card := main.find_child("RecapCard", true, false) as Control
	var recap: Node = main.find_child("RunRecap", true, false)
	if not expect(is_instance_valid(card) and card.is_visible_in_tree() and result.offerings == 1 and result.manual_deliveries == 1 and
			result.boss_id == &"" and is_instance_valid(recap) and recap._values[2].text == "1" and recap._values[3].text == "1" and
			recap._title.text == tr("Ritual broken") and (requested_language == "en" or recap._title.text != "Ritual broken"),
			"Tab shows the localized recap with exactly the real offering and no summoned boss"): return
	print("checks: %d    failures: 0\nRESULT: ALL PASS (%s)" % [checks, requested_language])
	quit(0)
