extends "res://tests/run_recap_test.gd"
## Keep the input driver alive across real scene reloads, like the end-recap suite.
## With --route-trial / --dev this same scene checks that opt-in comparisons stay isolated.
const LayoutBuilder := preload("res://scripts/world/world_builder.gd")
const ReplayProfile := "user://bestiary_test_replay_%d.json"

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_test_replay.call_deferred()

func _test_replay() -> void:
	print("=== REPLAY THIS CLEARING ===")
	var old_language := Language.current
	Language._apply("en")
	var original_request := RunState.requested_seed # Preserve a real --run-seed=N if supplied.
	var profile_path := ReplayProfile % OS.get_process_id()
	check("outside the shipped F5 scene a replay is not accepted", not RunState.replay_clearing(RunState.run_seed))
	main = MAIN.instantiate()
	main.process_mode = Node.PROCESS_MODE_PAUSABLE
	get_tree().root.add_child(main)
	get_tree().current_scene = main
	await _until_phase("HUNT")
	if DevMode.enabled() or OS.get_cmdline_user_args().has("--route-trial"):
		await _tap(KEY_ESCAPE)
		var excluded: PauseMenu = main.get_node("PauseMenu")
		check("comparison/dev cannot request replay; ordinary restart remains", excluded.is_open() and not excluded._replay.visible
			and excluded._restart.visible and not RunState.replay_clearing(RunState.run_seed))
	else:
		await _ordinary(original_request, profile_path)
	get_tree().current_scene = self
	await _end()
	Language._apply(old_language)
	for suffix in ["", ".tmp", ".bak"]:
		var path := profile_path + str(suffix)
		if FileAccess.file_exists(path): DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("checks: %d    failures: %d\nRESULT: %s" % [checks, failures, "ALL PASS" if failures == 0 else "FAILURES PRESENT"])
	TestExit.quit(get_tree(), 0 if failures == 0 else 1)

func _ordinary(original_request: int, profile_path: String) -> void:
	var seed0 := RunState.run_seed
	var first := _map_data()
	var base_count := 8 + int(not World.layout.forest_shortcut.is_empty())
	var extra_count := int(not World.layout.swamp_crossing.is_empty()) + 2 * int(not World.layout.graveyard_watch.is_empty()) + int(not World.layout.ruins_gate.is_empty()) + int(not World.layout.quiet_branch.is_empty())
	check("initial map has 4 districts, 8 base paths, two lookouts, optional local branches, and 2 offers per chapter", first.zones.size() == 4 and first.paths.size() == base_count + 2 + extra_count
		and (World.layout.forest_shortcut.is_empty() or first.paths[8].points==World.layout.forest_shortcut.long)
		and first.paths[base_count].points==World.layout.rim_lookouts[0].points and first.paths[base_count+1].points==World.layout.rim_lookouts[1].points
		and first.one.size() == 2 and first.two.size() == 2 and not first.props.is_empty())
	check("initial run is unmarked and a stale seed is refused", not RunState.is_clearing_replay and not RunState.replay_clearing(seed0 ^ 1))
	RunState.experience.add_xp(1)
	var weapon := UpgradeRegistry.get_upgrade(UpgradeRegistry.ORBITING_SIGIL)
	var hp := UpgradeRegistry.get_upgrade(UpgradeRegistry.THICK_SKIN)
	check("fixture really owns a weapon and max-HP upgrade", RunState.upgrades.take(weapon) and RunState.upgrades.take(hp))
	main.pit.add_energy(4)
	check("fixture really has lost health", main.player.health.apply_damage(3) and main.player.health.hp < main.player.health.max_hp)
	await _tap(KEY_ESCAPE)
	var menu: PauseMenu = main.get_node("PauseMenu")
	check("Esc presents fresh run and explicit repeat as distinct choices", menu.is_open() and get_tree().paused
		and menu._restart.text == "NEW RUN" and menu._replay.visible and menu._replay.text == "REPLAY THIS CLEARING")
	Language._apply("ru")
	check("two distinct Russian actions", menu._restart.tr(menu._restart.text) == "НОВЫЙ ЗАБЕГ"
		and menu._replay.tr(menu._replay.text) == "ПОВТОРИТЬ ПОЛЯНУ")
	var number := RunState.run_number
	await _click_recap(menu._replay)
	if not await _after_reload(number): return
	check("pause replay retained seed and did not pin the next R", RunState.is_clearing_replay and RunState.run_seed == seed0
		and RunState.requested_seed == original_request and not get_tree().paused and is_equal_approx(Engine.time_scale, 1.0))
	check("exact initial geography, paths, decorations and both seal offers", first == _map_data())
	check("fresh HP, weapons, modifiers, XP, pit and run ledger", main.player.health.hp == Balance.PLAYER_MAX_HP
		and main.player.health.max_hp == Balance.PLAYER_MAX_HP and RunState.upgrades.owned().is_empty()
		and RunState.blessings.owned().is_empty() and RunState.experience.total_xp == 0 and RunState.ledger.offerings == 0
		and main.pit.energy == 0 and not main.player.is_carrying() and main.flow.terminal_snapshot() == null)
	check("readable Russian replay marker on ordinary clock", main.get_node("HUD").clock_text().begins_with("ПОВТОР  "))
	Language._apply("en")
	check("live English replay marker", main.get_node("HUD").clock_text().begins_with("REPLAY  "))
	var recorder := main.get_node("BestiaryRecorder")
	check("ordinary repeats still qualify for the same bestiary via isolated test save", recorder.use_test_profile(profile_path) and recorder.prepare())
	main.player.health.apply_damage(main.player.health.max_hp)
	await _tap(KEY_TAB)
	var ui: CanvasLayer = main.get_node("RunRecap")
	check("terminal card offers replay of its frozen seed", ui._card.visible and ui._replay.visible and ui._result.run_seed == seed0)
	for size in [Vector2i(800, 600), Vector2i(1280, 720)]:
		get_window().size = size
		await _frames(3)
		check("recap repeat fits %s" % size, ui._card.get_global_rect().encloses(ui._replay.get_global_rect())
			and get_viewport().get_visible_rect().encloses(ui._card.get_global_rect()))
	number = RunState.run_number
	await _tap(KEY_DOWN)
	check("down arrow reaches terminal repeat button", ui._replay.has_focus())
	await _tap(KEY_ENTER)
	if not await _after_reload(number): return
	check("terminal replay is a fresh run on identical terrain", RunState.is_clearing_replay and RunState.run_seed == seed0
		and first == _map_data() and main.flow.terminal_snapshot() == null and main.player.health.hp == Balance.PLAYER_MAX_HP)
	number = RunState.run_number
	await _tap(KEY_R)
	if not await _after_reload(number): return
	check("R removes replay mark and retains the original seed policy", not RunState.is_clearing_replay
		and RunState.requested_seed == original_request and main.get_node("HUD").clock_text().begins_with("HUNT  ")
		and (RunState.run_seed == original_request if original_request >= 0 else RunState.run_seed != seed0))
	number = RunState.run_number
	await _tap(KEY_F10)
	if not await _after_reload(number): return
	await _tap(KEY_ESCAPE)
	menu = main.get_node("PauseMenu")
	check("SLICE has neither a replay action nor a replay clock", RunState.is_slice() and menu.is_open() and not menu._replay.visible
		and not RunState.replay_clearing(RunState.run_seed) and main.get_node("HUD").clock_text().is_empty())

func _after_reload(number: int) -> bool:
	for i in 120:
		if RunState.run_number != number: break
		await _frames(1)
	check("exactly one real F5 scene reload", RunState.run_number == number + 1 and is_instance_valid(get_tree().current_scene))
	if RunState.run_number != number + 1 or not is_instance_valid(get_tree().current_scene): return false
	main = get_tree().current_scene
	await _until_phase("HUNT")
	return main.flow.state_name() == "HUNT"

func _map_data() -> Dictionary:
	var world := main.get_node("World")
	var layout: WorldLayout = world.layout
	var one: Array[Dictionary] = main.get_node("World/ForkedOmens").options
	return {"zones": layout.zones.duplicate(true), "paths": layout.walkways().duplicate(true), "crossroads": layout.crossroads.duplicate(true),
		"props": LayoutBuilder.plan(layout), "one": one.duplicate(true), "two": RitualRoutePlan.second_options(layout, one)}
