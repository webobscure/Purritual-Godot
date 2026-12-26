class_name MotionJourney
extends "res://tests/newcomer_journey.gd"
## F5 + real settings UI. Two launches run the same isolated combat fixture: the
## shipping Oracle is placed in range of the actual player. No synthetic health,
## fake damage, timer changes or test hooks in the game. Compare tick transcripts.
const ORACLE := "res://scenes/entities/bosses/veiled_oracle.tscn"
var pref: Node
var menu: Node
var stage: String

func _initialize() -> void:
	call_deferred("_exercise")

func _exercise() -> void:
	var profile := OS.get_environment("PURRITUAL_MOTION_USER").simplify_path()
	if not expect(DisplayServer.get_name() == "headless" and profile == OS.get_user_data_dir().simplify_path()
			and FileAccess.file_exists("user://.motion-test"), "disposable exact profile"): return
	root.size = Vector2i(800, 600)
	stage = OS.get_environment("PURRITUAL_MOTION_STAGE")
	run_state = root.get_node("RunState")
	events = root.get_node("Events")
	pref = root.get_node("Accessibility")
	var main := await arrival(MAIN)
	if main == null or not await hunt(main): return
	menu = main.get_node("PauseMenu")
	if not expect(pref.reduced == (stage == "reduced"), "preference restored before game starts"): return
	await key(KEY_ESCAPE)
	if not await click(menu._settings): return
	var choice := menu.find_child("MotionEffects", true, false) as CheckButton
	if not expect(choice != null and choice.button_pressed == pref.reduced, "checkbox reflects saved value"): return
	if not await click(menu._russian): return
	for dims in [Vector2i(800,600), Vector2i(1280,720)]:
		root.size = dims
		await ticks(3)
		if not expect(choice.tr(choice.text) == "Без тряски, меньше вспышек" and root.get_visible_rect().encloses(menu._settings_page.get_global_rect()), "Russian effects / entire settings page fits %s" % dims): return
	if not await click(menu._english): return
	if not expect(choice.tr(choice.text) == "Reduce shake and flashes", "English setting label"): return
	var source := FileAccess.get_file_as_string(pref.FILE)
	if not await click(choice): return
	if not expect(paused and menu.is_open() and choice.button_pressed == pref.reduced, "setting applies inside the existing pause"): return
	if stage in ["future","oversize"]:
		if not expect(pref.reduced and pref.last_save_error != OK and menu._motion_note.is_visible_in_tree() and
				FileAccess.get_file_as_string(pref.FILE) == source, "future or oversized file unchanged; reduced mode available for this session"): return
		_finish_test()
		return
	if stage == "set":
		if not expect(pref.reduced and pref.last_save_error == OK and not menu._motion_note.visible
				and JSON.parse_string(FileAccess.get_file_as_string(pref.FILE)).get("keep_extra") == "v1", "regular preference saved without losing other v1 fields"): return
		_finish_test()
		return
	# Both regular comparison processes physically toggle twice, preserving their
	# initial option. The other process proves the choice also survives full restart.
	if not await click(choice): return
	if not expect(pref.reduced == (stage == "reduced") and not menu._motion_note.visible, "desired mode restored in the live menu"): return
	var clip := root.get_visible_rect()
	if not expect(clip.encloses(menu._settings_page.get_global_rect()) and clip.encloses(choice.get_global_rect()), "accessible controls fit English layout"): return
	await key(KEY_ESCAPE); await key(KEY_ESCAPE)
	if not expect(not paused and main == current_scene and main.flow.state_name() == "HUNT", "unchanged active hunt after leaving settings"): return

	# A real native boss is placed at 3.65m: inside its disc but outside body contact.
	# Hold regular autoattack off in BOTH fixtures so independent dagger hit-stop
	# cannot enter the timings. All Oracle states, warning and real hurt are normal.
	var player: Node = main.player
	player.auto_attack = false
	var boss: Node = (load(ORACLE) as PackedScene).instantiate()
	main.add_child(boss)
	boss.global_position = player.global_position + Vector3(3.65, 0, 0)
	boss.set_fight_active(true)
	var hp: Node = player.health
	var prior := int(hp.hp)
	var tick_wind := -1
	var tick_release := -1
	var tick_end := -1
	var ink_lit := true
	var largest_offset := 0.0
	var max_edge := 0.0
	var max_flash := 0.0
	var observed: Array = []
	var signal_frames: Array = []
	hp.wound_accepted.connect(func(id: StringName, kind: StringName, run: int) -> void: observed.append([id,kind,run]))
	events.hit_stop.connect(func(ms: float) -> void: signal_frames.append(ms))
	var tell: Node = boss.get_node("OracleSeal")
	var fx: Node = main.get_node("Effects/CombatFeedback")
	var rig: Node = main.camera_rig
	for i in 520:
		await ticks(1)
		largest_offset = maxf(largest_offset, rig.pivot.position.length())
		max_edge = maxf(max_edge, fx.edge_strength())
		max_flash = maxf(max_flash, player._view.flash_level())
		var phase: String = boss.current_state_name()
		if phase in ["pulse_windup", "pulse_active"]:
			ink_lit = ink_lit and tell.is_visible_in_tree() and tell.get_node("InnerSeal").is_visible_in_tree() and \
				not tell.get_node("OuterSeal").is_visible_in_tree() and tell.inner_radius == 0.0 and tell.outer_radius == 4.1 and tell._inks[0][1].albedo_color.a >= 0.80
		if phase == "pulse_windup" and tick_wind < 0: tick_wind = i
		if phase == "pulse_active" and tick_release < 0: tick_release = i
		if phase == "recovery":
			tick_end = i
			break
	if not expect(ink_lit and tick_wind >= 0 and tick_release > tick_wind and tick_end > tick_release and not tell.visible, "exact disc and high contrast boundary throughout warning and active; gone in recovery"): return
	if not expect(hp.hp == prior - 1 and boss.pulse_accepted_hits == 1 and observed.size() == 1 and observed[0] == [&"veiled_oracle",&"disc",run_state.run_number] and hp.is_invulnerable(), "true hit and i-frames exactly once"): return
	if not expect((largest_offset == 0.0 and max_edge == 0.0 and max_flash > 0.0 and max_flash < 0.2) if pref.reduced else
			(largest_offset > 0.002 and max_edge > 0.24 and max_flash > 0.65), "measured camera motion / screen edge / cloth, reduced=%s: %.3f / %.3f / %.3f" % [pref.reduced,largest_offset,max_edge,max_flash]): return
	print("TRACE warning=%d active=%d hit=%d stop=%s" % [tick_release-tick_wind,tick_end-tick_release,prior-hp.hp,str(signal_frames)])
	boss.set_fight_active(false)
	# Probe the production summon response at the same progress without advancing
	# the level. This is a material/light check, not an actual boss unlock.
	var pit: Node = main.pit
	pit.set_summon_progress(1.0)
	var energy: float = pit._pit_light.light_energy
	if not expect(energy < 23.0 if pref.reduced else energy == 56.0, "summon's real light at peak: %.2f" % energy): return
	pit.summon_finished()
	events.world_dim.emit(0.25)
	var ratio: float = main.get_node("Lighting/Moonlight").light_energy / main._moon_energy
	if not expect(ratio > 0.85 if pref.reduced else is_equal_approx(ratio,0.25), "global summon dim stays calm in reduced mode: %.3f" % ratio): return
	events.world_dim.emit(1.0)
	# Use the actual card manager and normal 1-key confirmation; the fixture
	# grants one pending blessing, not a bypass of real card selection.
	run_state.ledger.ready = 1
	var blessing: Node = main.blessing_screen
	for i in 60:
		if blessing.is_open(): break
		await ticks(1)
	if not expect(paused and blessing.is_open(), "real blessing choice pauses"): return
	var card: Node = blessing._tablets[0]
	await ticks(3)
	if not expect(card.position.distance_to(card.home) < 0.01 if pref.reduced else card.position.distance_to(card.home) > 40.0, "card enters in-place only in reduced mode"): return
	await key(KEY_1)
	await ticks(12)
	if not expect(blessing._closing and paused and (not pref.reduced or (card.position == card.home and card.scale == Vector2.ONE and card.rotation == 0.0)), "confirmation keeps its pause; no flight when reduced"): return
	await ticks(44)
	if not expect(not paused and not blessing.is_open() and run_state.blessings.order.size() == 1, "same single blessing granted and pause released"): return
	_finish_test()

func _finish_test() -> void:
	print("checks: %d    failures: 0\nRESULT: ALL PASS (%s)" % [checks,stage])
	quit(0)
