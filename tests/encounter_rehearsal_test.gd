extends "res://tests/training_clearing_test.gd"
## Use disposable journal fixtures; never read, overwrite or remove the player's
## archive to arrange a known boss. Picks, pause, retries and exits are actual UI.
const ARENA := "res://scenes/training/rehearsal_arena.tscn"
const IDS := [&"great_one", &"veiled_oracle", &"briar_regent"]
var fixture: ProfileFile
var fixture_path := ""
var last_wound := ""
var last_move := ""

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_test_encounters.call_deferred()

func _test_encounters() -> void:
	var locale := Language.current
	Language._apply("ru")
	main = MAIN.instantiate()
	get_tree().root.add_child(main)
	get_tree().current_scene = main
	await _until_phase("HUNT")
	var menu: Node = main.get_node("PauseMenu")
	await _tap(KEY_ESCAPE)
	await _click_recap(menu._practice)
	await _click_recap(menu.find_child("PracticeStart", true, false))
	var yard := await _wait_scene(PRACTICE_PATH)
	if yard:
		fixture_path = "user://bestiary_test_rehearsal_%d_%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
		fixture = ProfileFile.new(fixture_path)
		yard.archive = ProfileFile.new(fixture_path)
		await _exercise(yard)
	get_tree().current_scene = self
	if main != self and is_instance_valid(main):
		main.queue_free()
		await _frames(3)
	Language._apply(locale)
	for suffix in ["", ".bak", ".tmp", ".next", ".corrupt"]:
		if fixture_path and FileAccess.file_exists(fixture_path + suffix):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(fixture_path + suffix))
	print("checks: %d    failures: %d\nRESULT: %s" % [checks, failures, "ALL PASS" if failures == 0 else "FAILURES PRESENT"])
	TestExit.quit(get_tree(), 0 if failures == 0 else 1)

func _exercise(yard: Node) -> void:
	var ui: Node = yard.get_node("TrainingHUD")
	await _tap(KEY_ESCAPE)
	await _click_recap(ui._pick)
	check("clean journal: no names, no locked placeholders, no encounter art or control", ui._encounters.visible and ui._back.has_focus()
		and ui._encounters.get_child_count() == 3 and not FileAccess.file_exists(fixture_path) and get_tree().get_nodes_in_group("boss").is_empty())
	check("forged locked ID cannot launch an actual scene", not yard.change_practice(ARENA, &"veiled_oracle") and get_tree().current_scene == yard)
	await _tap(KEY_ESCAPE)
	check("back is local to the chooser and restores focus without resuming", get_tree().paused and ui._pick.has_focus() and not ui._encounters.visible)
	for id: StringName in IDS:
		check("arrange an isolated genuine-format seen folio for " + String(id), fixture.stamp("boss/" + String(id), fixture.Catalog.SEEN) and fixture.flush() == OK)
		var evidence := _fixture_files()
		await _click_recap(ui._pick)
		var pick := ui._encounters.find_child("Boss_" + String(id), true, false) as Button
		check("chooser has only previously stamped bosses, no inferred future names", pick != null and ui._encounters.get_child_count() == 3 + IDS.find(id) + 1)
		if pick == null: return
		for lang in ["ru", "en"]:
			Language._apply(lang)
			for sz in [Vector2i(800, 600), Vector2i(1280, 720)]:
				get_window().size = sz
				await _frames(3)
				var clip := get_viewport().get_visible_rect()
				check("%s %s: %s and Back fit with the translated name" % [lang, sz, id], clip.encloses(ui._encounters.get_global_rect())
					and clip.encloses(pick.get_global_rect()) and clip.encloses(ui._back.get_global_rect())
					and (pick.tr(pick.text) == pick.text) == (lang == "en"))
		Pause.request(&"second_encounter_pause")
		check("foreign pause blocks scene transfer", not yard.change_practice(ARENA, id) and get_tree().current_scene == yard)
		Pause.release(&"second_encounter_pause")
		await _click_recap(pick)
		var arena := await _wait_scene(ARENA)
		if arena == null: return
		await _attack(arena, id, false)
		await _tap(KEY_ESCAPE)
		await _click_recap(arena.get_node("TrainingHUD").find_child("RepeatEncounter", true, false))
		arena = await _wait_scene(ARENA)
		if arena == null: return
		await _attack(arena, id, true)
		await _tap(KEY_ESCAPE)
		await _click_recap(arena.get_node("TrainingHUD").find_child("BackToPractice", true, false))
		yard = await _wait_scene(PRACTICE_PATH)
		if yard == null: return
		ui = yard.get_node("TrainingHUD")
		check("two actual drills changed no archive bytes, credits or XP", _fixture_files() == evidence and RunState.ledger.offerings == 0 and RunState.experience.total_xp == 0
			and get_tree().get_nodes_in_group("boss").is_empty() and not get_tree().paused)
		await _tap(KEY_ESCAPE)
	await _click_recap(ui.find_child("PracticeExit", true, false))
	main = await _wait_scene(RunState.MAIN_CLEARING)
	if main:
		await _until_phase("HUNT")
		check("full-health fresh normal run with no rehearsal enemy or reward", RunState.mode == RunState.Mode.RUN and main.player.health.hp == main.player.health.max_hp
			and main.player.auto_attack and RunState.ledger.offerings == 0 and RunState.experience.total_xp == 0 and get_tree().get_nodes_in_group("boss").is_empty())

func _attack(arena: Node, id: StringName, dodge: bool) -> void:
	var boss: CharacterBody3D = arena.boss
	var hp: Health = arena.get_node("Player/Health")
	var hud: Node = arena.get_node("TrainingHUD")
	var phase := {&"great_one": "paw_swipe", &"veiled_oracle": "pulse_windup", &"briar_regent": "charge_windup"}
	var glyph := {&"great_one": "TelegraphDecal", &"veiled_oracle": "OracleSeal", &"briar_regent": "ThornLane"}
	check("authentic %s scene, clean HP, no ledger observer or normal hunt systems" % id, is_instance_valid(boss)
		and boss.scene_file_path == Roster.definition(id).scene and hp.hp == hp.max_hp and RunState.mode == RunState.Mode.PRACTICE
		and not arena.has_node("LevelFlow") and not arena.has_node("BestiaryRecorder") and not arena.has_node("RitualPit"))
	if not is_instance_valid(boss): return
	last_wound = ""
	last_move = ""
	hp.wound_accepted.connect(func(attacker: StringName, kind: StringName, _run: int) -> void: last_wound = String(attacker); last_move = String(kind))
	for i in 500:
		if boss.current_state_name() == phase[id]: break
		await _ticks(1)
	check("actual %s tell precedes actual damage" % id, boss.current_state_name() == phase[id] and boss.get_node(glyph[id]).is_visible_in_tree() and hp.hp == hp.max_hp and not arena.finished)
	if dodge:
		await _tap(KEY_ESCAPE)
		var before: Vector3 = arena.get_node("Player").position
		await _ticks(80)
		check("pause freezes the committed warning", boss.current_state_name() == phase[id] and boss.get_node(glyph[id]).is_visible_in_tree()
			and hp.hp == hp.max_hp and arena.get_node("Player").position == before)
		await _tap(KEY_ESCAPE)
		Input.action_press("move_down" if id == &"veiled_oracle" else "move_right")
	for i in 420:
		if arena.finished: break
		await _ticks(1)
	for action in ["move_down", "move_right"]: Input.action_release(action)
	await _ticks(5)
	var move_name: String = {&"great_one":"paw", &"veiled_oracle":"disc", &"briar_regent":"trample"}[id]
	check("%s %s: real wound or clean evasion" % [id, "dodge" if dodge else "hold"], arena.finished and arena.took_hit == not dodge
		and (hp.hp == hp.max_hp and last_wound == "" if dodge else hp.hp < hp.max_hp and last_wound == String(id) and last_move == move_name)
		and not boss.get_node(glyph[id]).is_visible_in_tree())
	Language._apply("ru")
	check("understandable localized outcome", ("мимо" if dodge else "задел") in hud.instruction.tr(hud.instruction.text))
	var after := hp.hp
	await _ticks(220)
	check("one attempt only, no second attack or practice progression", hp.hp == after and not boss._fight_active and RunState.experience.total_xp == 0 and RunState.ledger.offerings == 0)

func _fixture_files() -> Array:
	var result := []
	for suffix in ["", ".bak", ".tmp", ".next", ".corrupt"]:
		result.append(FileAccess.get_sha256(fixture_path + suffix) if FileAccess.file_exists(fixture_path + suffix) else "")
	return result
