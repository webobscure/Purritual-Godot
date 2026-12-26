extends Node
## Stage D7-A — playability: the developer-mode gate, the player's pause and how it sits
## with the level-up and the Ritual Blessing, restarting from it, the boss's health bar from
## its first frame, the victory's last line by mode, and the corner readouts and the
## Blessing tablets at small window sizes.
##
## The shipped level is the current scene and this node stands beside it, so R and RESTART
## RUN reload the real thing. Keys are sent as input events, the way a keyboard sends them.

const MAIN := "res://scenes/world/ritual_clearing.tscn"

var checks := 0
var failures := 0
var main: Node

func check(title: String, condition: bool, detail: String = "") -> void:
	checks += 1
	if not condition:
		failures += 1
	print("  [%s] %s%s" % ["PASS" if condition else "FAIL", title, ("   " + detail) if detail != "" else ""])

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	print("=== PLAYABILITY (D7-A) ===")
	RunState.requested_mode = RunState.Mode.RUN
	RunState.requested_seed = 11
	_boot.call_deferred()

func _boot() -> void:
	var root := get_tree().root
	get_parent().remove_child(self)
	root.add_child(self)
	var holder := Node.new()
	root.add_child(holder)
	get_tree().current_scene = holder
	get_tree().change_scene_to_file(MAIN)
	await _wait_hunt(0)
	await _dev_gate()
	await _pause_basics()
	await _pause_and_choices()
	await _restart_from_pause()
	await _boss_bar_and_victory()
	await _defeat_no_pause()
	await _small_windows()
	await _cycles()
	DevMode.override = -1
	RunState.requested_mode = RunState.Mode.RUN
	RunState.requested_seed = -1
	print("checks: %d    failures: %d\nRESULT: %s" % [checks, failures, "ALL PASS" if failures == 0 else "FAILURES PRESENT"])
	TestExit.quit(get_tree(), 0 if failures == 0 else 1)

# --- plumbing ---------------------------------------------------------------------------------

func _wait_hunt(old: int) -> void:
	while true:
		await get_tree().process_frame
		var s := get_tree().current_scene
		if s != null and s.get_instance_id() != old and s.get("flow") != null and s.is_node_ready() and s.flow.state_name() == "HUNT":
			main = s
			main.waves.active = false
			main.spawner.set_enabled(false)
			main.enemy_spawner.clear()
			return

func _phys(n: int) -> void:
	for i in n: await get_tree().physics_frame

func _real(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout

func _event(action: String, pressed: bool) -> void:
	var e := InputEventAction.new()
	e.action = action
	e.pressed = pressed
	Input.parse_input_event(e)

func _tap(action: String) -> void:
	_event(action, true)
	await get_tree().process_frame
	await get_tree().process_frame
	_event(action, false)
	await get_tree().process_frame

## A real key, as the keyboard sends it (the choice screens read InputEventKey).
func _key(code: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = down
		Input.parse_input_event(e)
		await get_tree().process_frame
		await get_tree().process_frame

func _menu() -> PauseMenu:
	return main.get_node("PauseMenu") as PauseMenu

func _hud() -> Node:
	return main.get_node("HUD")

func _cat(id: StringName, at: Vector3) -> Node3D:
	var c: Node3D = preload("res://scenes/entities/cat.tscn").instantiate()
	c.definition = CatRegistry.get_species(id)
	c.serial = RunState.next_serial(&"cat")
	main.add_child(c)
	c.global_position = at
	return c

func _restart() -> void:
	var old := main.get_instance_id()
	await _tap("restart")
	await _wait_hunt(old)

# --- developer mode ------------------------------------------------------------------------------

func _dev_gate() -> void:
	DevMode.override = 0
	var energy: int = main.pit.energy
	await _tap("debug_energy")
	await _phys(5)
	check("normal play: F2 adds no energy", main.pit.energy == energy)
	await _tap("debug_summon")
	await _phys(120)
	check("normal play: F3 summons nothing", main.flow.state_name() == "HUNT" and main.flow.boss == null)
	await _tap("toggle_debug")
	await _phys(2)
	check("normal play: F1 opens no debug readout", not main.debug_overlay.visible)
	var n: int = main.enemy_spawner.alive_count()
	main.debug_overlay.visible = true          # even with the readout forced open
	await _tap("debug_enemy_group")
	await _tap("debug_enemy_spawn")
	await _phys(3)
	check("normal play: N / J spawn no enemies, even with the readout forced open", main.enemy_spawner.alive_count() == n)
	main.enemy_spawner.spawn(EnemyRegistry.get_enemy(EnemyRegistry.SHADOW_CREATURE), main.player.global_position + Vector3(9, 0, 0))
	await _tap("debug_enemy_clear")
	await _phys(3)
	check("normal play: K clears no enemies", main.enemy_spawner.alive_count() == n + 1)
	main.enemy_spawner.clear()
	main.debug_overlay.visible = false
	var views := [ViewModes.simplified, ViewModes.lighting, ViewModes.props, ViewModes.particles, ViewModes.rigged_cats]
	for a in ["view_simplified", "view_lighting", "view_props", "view_particles", "view_cat_rig"]:
		await _tap(a)
	check("normal play: F5-F9 change no view", views == [ViewModes.simplified, ViewModes.lighting, ViewModes.props, ViewModes.particles, ViewModes.rigged_cats])
	DevMode.override = 1
	await _tap("toggle_debug")
	await _phys(2)
	check("developer mode: F1 shows the readout", main.debug_overlay.visible)
	await _tap("debug_energy")
	await _phys(3)
	check("developer mode: F2 adds its 10 energy", main.pit.energy == energy + 10, "%d -> %d" % [energy, main.pit.energy])
	DevMode.override = 0
	await _phys(2)
	check("leaving developer mode hides the readout", not main.debug_overlay.visible)
	await _restart()

# --- the pause ----------------------------------------------------------------------------------

func _pause_basics() -> void:
	var p: Node3D = main.player
	var e: Enemy = main.enemy_spawner.spawn(EnemyRegistry.get_enemy(EnemyRegistry.SHADOW_CREATURE), p.global_position + Vector3(6, 0, 0))
	var cat := _cat(CatRegistry.NORMAL, p.global_position + Vector3(0, 0, -1.0))
	await _phys(40)
	var shots := EnemyProjectiles.of(get_tree())
	shots.fire(p.global_position + Vector3(8, 1, 8), Vector3(1, 0, 0), 4.0, 5.0, 0.2, 1, e)
	main.waves.active = true          # the hunt's clock runs again for this block
	await _phys(10)
	AudioManager.stop_all()
	AudioManager.play("boss_summon")
	p.health._invuln_left = 0.0
	p.health.apply_damage(1, e)       # i-frames counting down when the pause lands
	await _tap("pause")
	check("the clock was running and the i-frames counting before it", main.waves.run_time > 0.0 and p.health._invuln_left > 0.0)
	check("ESC in play opens the pause", _menu().is_open() and Pause.holds(PauseMenu.REASON) and get_tree().paused)
	var at := {"player": p.global_position, "enemy": e.global_position, "cat": cat.global_position,
		"shot": shots._pos[0] if shots.count() > 0 else Vector3.INF, "hunt": main.waves.run_time,
		"iframes": p.health._invuln_left}
	_event("move_right", true)
	await _tap("interact")
	await _real(2.2)
	await _phys(30)
	_event("move_right", false)
	check("paused: the player does not move, even with a move key held", p.global_position.is_equal_approx(at["player"]))
	check("paused: enemies, cats and shots hold still", e.global_position.is_equal_approx(at["enemy"])
		and cat.global_position.is_equal_approx(at["cat"]) and (shots.count() == 0 or shots._pos[0].is_equal_approx(at["shot"])))
	check("paused: the hunt's clock and the i-frames stop", is_equal_approx(main.waves.run_time, at["hunt"])
		and is_equal_approx(p.health._invuln_left, at["iframes"]))
	check("paused: E catches nothing", not p.is_carrying() and p._catch_windup <= 0.0)
	check("paused: a sound already playing is held, not counted as finished",
		AudioManager.instances("boss_summon") == 1, "boss_summon voices %d" % AudioManager.instances("boss_summon"))
	await _tap("pause")
	check("ESC again resumes", not _menu().is_open() and not get_tree().paused and Pause.reasons().is_empty())
	check("…and the held sound goes on, once", AudioManager.instances("boss_summon") == 1
		and AudioManager.get_child_count() == AudioManager.MAX_VOICES)
	_menu().open()
	_menu().resume()
	check("RESUME closes it the same way", not get_tree().paused)
	await _phys(10)
	check("play goes on after resuming: the clock runs, the i-frames run out, the player moves",
		main.waves.run_time > float(at["hunt"]) and p.health._invuln_left < float(at["iframes"]))
	var from := p.global_position
	_event("move_right", true)
	await _phys(20)
	_event("move_right", false)
	check("…and a held move key moves the player again", p.global_position.distance_to(from) > 0.3)
	main.waves.active = false
	main.enemy_spawner.clear()
	e.queue_free()
	cat.queue_free()
	AudioManager.stop_all()

func _pause_and_choices() -> void:
	# A level-up open: ESC leaves it alone.
	RunState.experience.add_xp(RunState.experience.to_next())
	for i in 120:
		await _phys(1)
		if main.level_up.is_open(): break
	check("a level-up opens", main.level_up.is_open())
	var opened_before := _menu().opened
	await _key(KEY_ESCAPE)
	await _tap("pause")
	check("ESC over the level-up: the choice stays, no pause panel", main.level_up.is_open() and not _menu().is_open()
		and not Pause.holds(PauseMenu.REASON) and _menu().opened == opened_before)
	main.level_up.choose(0)
	for i in 120:
		await get_tree().process_frame
		if not get_tree().paused: break
	check("the level-up is answered and play resumes", not main.level_up.is_open() and not get_tree().paused)
	# A Blessing open: the same.
	for id in [CatRegistry.FAT, CatRegistry.BLACK, CatRegistry.GHOST]:
		main.pit._swallow(_cat(id, main.pit.global_position))
	for i in 120:
		await _phys(1)
		if main.blessing_screen.is_open(): break
	check("a Blessing opens", main.blessing_screen.is_open())
	opened_before = _menu().opened
	await _key(KEY_ESCAPE)
	await _tap("pause")
	check("ESC over the Blessing: the choice stays, no pause panel", main.blessing_screen.is_open() and not _menu().is_open()
		and _menu().opened == opened_before)
	main.blessing_screen.choose(0)
	for i in 300:
		await get_tree().process_frame
		if not get_tree().paused and not main.blessing_screen.is_open() and not main.level_up.is_open(): break
		if main.level_up.is_open(): main.level_up.choose(0)
	check("the Blessing is taken and play resumes", not main.blessing_screen.is_open() and not get_tree().paused)
	# Paused with a level-up due: it waits, then opens once play resumes.
	await _tap("pause")
	RunState.experience.add_xp(RunState.experience.to_next())
	await _phys(40)
	check("a level-up due during the pause waits behind it", not main.level_up.is_open() and _menu().is_open())
	await _tap("pause")
	for i in 60:
		await _phys(1)
		if main.level_up.is_open(): break
	check("…and opens once play resumes", main.level_up.is_open() and not _menu().is_open())
	main.level_up.choose(0)
	for i in 120:
		await get_tree().process_frame
		if not get_tree().paused: break

func _restart_from_pause() -> void:
	main.pit._swallow(_cat(CatRegistry.NORMAL, main.pit.global_position))
	var old := main.get_instance_id()
	await _tap("pause")
	_menu()._restart.pressed.emit()
	await _wait_hunt(old)
	await _phys(10)
	check("RESTART RUN: a fresh run, unpaused, energy 0, one pause panel",
		main.get_instance_id() != old and main.pit.energy == 0 and not get_tree().paused and Pause.reasons().is_empty()
		and not _menu().is_open() and get_tree().get_nodes_in_group("pause_menu").size() == 1)
	old = main.get_instance_id()
	await _tap("pause")
	await _tap("restart")
	await _wait_hunt(old)
	await _phys(10)
	check("R while paused: the same fresh run", main.get_instance_id() != old and not get_tree().paused and not _menu().is_open())

# --- the boss, the victory -----------------------------------------------------------------------

# Infer the expected HUD maximum from the actual summoned identity, not from the
# bar or Health values under test; an unknown archetype must not pass by accident.
func _expected_boss_max(boss: Node) -> int:
	match boss.boss_id():
		&"great_one": return Balance.BOSS_MAX_HP
		&"veiled_oracle": return Balance.ORACLE_HP
		&"briar_regent": return Balance.BRIAR_HP
	return -1

func _boss_bar_and_victory() -> void:
	main.flow.debug_force_summon()
	for i in 600:
		await _phys(1)
		if main.flow.state_name() == "BOSS_SUMMON": break
	await get_tree().process_frame
	var hud := _hud()
	var expected_max := _expected_boss_max(main.flow.boss)
	var first_boss_max := expected_max
	check("the summoned boss and its bar are both full from the first frame", expected_max > 0 and hud.boss_panel.visible
		and main.flow.boss.health.max_hp == expected_max and main.flow.boss.health.hp == expected_max
		and hud.boss_bar.max_value == expected_max and hud.boss_bar.value == expected_max, "%.0f / %.0f" % [hud.boss_bar.value, hud.boss_bar.max_value])
	for i in 900:
		await _phys(1)
		if main.flow.state_name() == "BOSS_FIGHT": break
	await _tap("pause")
	check("ESC pauses the boss fight too", _menu().is_open())
	await _tap("pause")
	var bh: Health = main.flow.boss.get_node("Health")
	await _tap("debug_damage_boss")
	await _phys(3)
	check("normal play: F4 does not hurt the boss", bh.hp == expected_max)
	bh.apply_damage(400, main.player)
	await get_tree().process_frame
	check("the bar follows its health", hud.boss_bar.value == bh.hp and bh.hp == expected_max - 400)
	while bh.is_alive():
		bh._invuln_left = 0.0
		bh.apply_damage(500, main.player)
		await _phys(10)
	check("…to zero", hud.boss_bar.value == 0 or not hud.boss_panel.visible)
	var ends := []
	var on_beat := func(b: String) -> void: ends.append(b)
	Events.victory_beat.connect(on_beat)
	await _phys(5)
	await _tap("pause")
	check("no pause over the victory", not _menu().is_open() and not Pause.holds(PauseMenu.REASON))
	for i in 1800:
		await _phys(1)
		if ends.has("end"): break
	Events.victory_beat.disconnect(on_beat)
	await get_tree().process_frame
	check("RUN's victory ends on its own line, with the restart", hud.banner_text() == "RITUAL COMPLETE\n\nR — restart",
		hud.banner_text().replace("\n", " "))
	check("…not the slice's", not hud.banner_text().contains("VERTICAL SLICE"))
	RunState.requested_mode = RunState.Mode.SLICE
	await _restart()
	check("SLICE's last line is the slice's", _hud().victory_end_line() == "VERTICAL SLICE COMPLETE\n\nR — restart")
	RunState.requested_mode = RunState.Mode.RUN
	# With no route choice, 11 and 2 naturally draw different bosses; do not override the roster.
	RunState.requested_seed = 2
	await _restart()
	main.flow.debug_force_summon()
	for i in 600:
		await _phys(1)
		if main.flow.state_name() == "BOSS_SUMMON": break
	await get_tree().process_frame
	expected_max = _expected_boss_max(main.flow.boss)
	check("after a restart the other summoned boss has its own full bar", expected_max > 0 and expected_max != first_boss_max
		and _hud().boss_panel.visible
		and _hud().boss_bar.max_value == expected_max and _hud().boss_bar.value == expected_max
		and main.flow.boss.health.hp == expected_max and main.flow.boss.health.max_hp == expected_max)
	RunState.requested_seed = 11
	await _restart()

func _defeat_no_pause() -> void:
	main.player.health._invuln_left = 0.0
	main.player.health.apply_damage(999, null)
	await _phys(30)
	await _tap("pause")
	check("no pause over the defeat", main.flow.state_name() == "DEFEAT" and not _menu().is_open() and not get_tree().paused)
	await _restart()
	check("R after the defeat: unpaused, playing", not get_tree().paused and main.flow.state_name() == "HUNT")

# --- small windows -------------------------------------------------------------------------------

func _small_windows() -> void:
	var win := get_window()
	var was := win.size
	for size in [Vector2i(800, 600), Vector2i(1024, 768), Vector2i(1280, 720)]:
		win.size = size
		await _phys(3)
		var vp: Vector2 = main.get_viewport().get_visible_rect().size
		var on_screen: float = main.get_viewport().get_final_transform().get_scale().x
		if win.size != size:
			check("window sizing available here (%s)" % size, false, "the display server kept %s" % win.size)
			continue
		var hud := _hud()
		var hp_px := float(hud.hp_label.get_theme_font_size("font_size")) * on_screen
		var lv_px := float(hud._level_label.get_theme_font_size("font_size")) * on_screen
		check("%dx%d: HP and level read at 13 px or more on screen" % [size.x, size.y], hp_px >= 13.0 and lv_px >= 13.0,
			"HP %.1f px, LV %.1f px" % [hp_px, lv_px])
		var hp_rect: Rect2 = hud.hp_label.get_global_rect()
		var lv_rect: Rect2 = hud._level_label.get_global_rect()
		check("%dx%d: HP and level do not overlap" % [size.x, size.y], not hp_rect.intersects(lv_rect), "%s / %s" % [hp_rect, lv_rect])
		var clock: Label = hud._clock
		var clock_rect := clock.get_global_rect()
		var px := float(clock.get_theme_font_size("font_size")) * on_screen
		check("%dx%d: the hunt clock is on screen, top right, readable" % [size.x, size.y],
			clock.visible and Rect2(Vector2.ZERO, vp).encloses(clock_rect) and clock_rect.end.x > vp.x - 60 and px >= 13.0
			and clock.text.begins_with("HUNT"), "%s in %s, %.1f px" % [clock_rect, vp, px])
	# The Blessing tablets, settled, at 800 x 600.
	win.size = Vector2i(800, 600)
	await _phys(3)
	for id in [CatRegistry.FAT, CatRegistry.BLACK, CatRegistry.GHOST]:
		main.pit._swallow(_cat(id, main.pit.global_position))
	for i in 120:
		await _phys(1)
		if main.blessing_screen.is_open(): break
	await _real(1.2)
	var vp_rect := Rect2(Vector2.ZERO, main.get_viewport().get_visible_rect().size)
	var inside: bool = main.blessing_screen._tablets.filter(func(b: Button) -> bool: return b.visible).all(
		func(b: Button) -> bool: return vp_rect.encloses(b.get_global_rect()))
	check("800x600: every Blessing tablet, risen, is wholly on screen", main.blessing_screen.is_open() and inside)
	main.blessing_screen.choose(1)
	for i in 300:
		await get_tree().process_frame
		if not get_tree().paused and not main.blessing_screen.is_open(): break
		if main.level_up.is_open(): main.level_up.choose(0)
	check("800x600: a tablet can still be chosen", RunState.blessings.order.size() == 1)
	win.size = was
	await _phys(3)
	await _restart()

# --- repeated use --------------------------------------------------------------------------------

func _cycles() -> void:
	var counts := []
	for c in 10:
		await _tap("pause")
		await _phys(3)
		await _tap("pause")
		await _phys(3)
		_menu().open()
		var old := main.get_instance_id()
		_menu().restart_run()
		await _wait_hunt(old)
		await _phys(5)
		counts.append(get_tree().get_node_count())
	check("ten pause / resume / restart cycles: one panel, no reasons left, nodes steady",
		get_tree().get_nodes_in_group("pause_menu").size() == 1 and Pause.reasons().is_empty() and counts.max() == counts.min(),
		str(counts))
	check("…and no movement key left pressed", not Input.is_action_pressed("move_right"))
