extends Node3D
## The level-up choice on the shipped scene: it pauses through Pause, takes 1 / 2 / 3 and
## the mouse, ignores ESC, runs several choices back to back without unpausing, waits out
## the ritual's set-pieces and opens in the boss fight, is dropped by DEFEAT, survives a new
## run without a stuck pause, skips when nothing is left to offer, and its cards fit the
## screen at 1600x900 and 1920x1080.

const MAIN := preload("res://scenes/world/ritual_clearing.tscn")

var checks: int = 0
var failures: int = 0
var _main: Node

func check(name: String, condition: bool, detail: String = "") -> void:
	checks += 1
	if not condition:
		failures += 1
	print("  [%s] %s%s" % ["PASS" if condition else "FAIL", name, ("   " + detail) if detail != "" else ""])

func _wait(n: int = 3) -> void:
	for i in n:
		await get_tree().process_frame

func _ready() -> void:
	print("=== LEVEL UP ===")
	RunState.requested_mode = RunState.Mode.RUN
	await _keys_and_mouse()
	await _several()
	await _set_pieces()
	await _defeat_and_restart()
	await _nothing_left()
	await _fits()
	RunState.requested_seed = -1
	print("\n=================================")
	print("checks: %d    failures: %d" % [checks, failures])
	print("RESULT: %s" % ("ALL PASS" if failures == 0 else "FAILURES PRESENT"))
	print("=================================")
	TestExit.quit(get_tree(), 0 if failures == 0 else 1)

func _level(seed: int) -> void:
	if _main != null:
		_main.waves.active = false
		_main.enemy_spawner.clear()
		_main.queue_free()
		await _wait(2)
	RunState.requested_seed = seed
	_main = MAIN.instantiate()
	add_child(_main)
	while _main.flow.state_name() != "HUNT":
		await get_tree().process_frame
	_main.waves.active = false
	_main.spawner.set_enabled(false)
	_main.player.get_node("Health").grant_invulnerability(1e12)

func _key(code: Key) -> void:
	for pressed in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = code
		e.keycode = code
		e.pressed = pressed
		Input.parse_input_event(e)
		await get_tree().process_frame

func _screen() -> LevelUpScreen:
	return _main.level_up

func _keys_and_mouse() -> void:
	await _level(901)
	var p0: Vector3 = _main.player.global_position
	RunState.experience.add_xp(5)
	await _wait()
	var s := _screen()
	var shown := s.offers.map(func(d: UpgradeDefinition) -> StringName: return d.id)
	check("a level-up pauses the game (through Pause) and shows three cards", s.is_open() and get_tree().paused
		and Pause.holds(&"level_up") and shown.size() == 3, str(shown))
	Input.action_press("move_right")
	await _wait(10)
	check("paused: the player does not move", _main.player.global_position.distance_to(p0) < 0.001)
	Input.action_release("move_right")
	await _key(KEY_ESCAPE)
	await _wait()
	check("ESC does not skip the choice", s.is_open() and get_tree().paused)
	await _key(KEY_2)
	await _wait()
	check("2 takes the second card, and only it; the game goes on", not s.is_open() and not get_tree().paused
		and RunState.upgrades.level_of(shown[1]) == 1 and RunState.upgrades.level_of(shown[0]) == 0 and RunState.upgrades.level_of(shown[2]) == 0)
	RunState.experience.add_xp(RunState.experience.to_next() - RunState.experience.xp)
	await _wait()
	var shown2 := s.offers.map(func(d: UpgradeDefinition) -> StringName: return d.id)
	var card: Control = s._cards[0]
	# Mouse events arrive in window pixels; the cards are laid out on the stretched canvas.
	var centre: Vector2 = get_viewport().get_final_transform() * card.get_global_rect().get_center()
	for pressed in [true, false]:
		var m := InputEventMouseButton.new()
		m.button_index = MOUSE_BUTTON_LEFT
		m.pressed = pressed
		m.position = centre
		m.global_position = centre
		Input.parse_input_event(m)
		await get_tree().process_frame
	await _wait()
	check("a click on the first card takes it", not s.is_open() and RunState.upgrades.level_of(shown2[0]) >= 1, str(shown2))

func _several() -> void:
	await _level(902)
	RunState.experience.add_xp(27)            # level 1 -> 4: three choices
	await _wait()
	var s := _screen()
	var still_paused := true
	var taken := []
	for k in 3:
		if not s.is_open():
			break
		taken.append(s.offers[0].id)
		await _key(KEY_1)
		await _wait()
		if k < 2:
			still_paused = still_paused and get_tree().paused and s.is_open()
	var total := 0
	for id in RunState.upgrades.owned():
		total += RunState.upgrades.level_of(id)
	check("three level-ups at once: three choices in a row, paused between them, three upgrades taken",
		taken.size() == 3 and still_paused and total == 3 and not s.is_open() and not get_tree().paused and RunState.experience.pending == 0,
		str(taken))

func _set_pieces() -> void:
	await _level(903)
	var s := _screen()
	# The ritual completes in the same frame as the level-up.
	RunState.experience.add_xp(5)
	_main.pit.add_energy(_main.pit.target_energy)
	var opened_early := false
	while _main.flow.state_name() != "BOSS_FIGHT":
		await get_tree().process_frame
		opened_early = opened_early or s.is_open()
	await get_tree().create_timer(0.4).timeout
	var waited: bool = not s.is_open() and RunState.experience.pending == 1
	await get_tree().create_timer(1.2).timeout
	check("a level-up as the ritual completes waits out the set-pieces, and opens a moment into the boss fight",
		not opened_early and waited and s.is_open() and get_tree().paused)
	await _key(KEY_3)
	await _wait()
	check("and the fight goes on after the choice", not s.is_open() and not get_tree().paused and _main.flow.state_name() == "BOSS_FIGHT")

func _defeat_and_restart() -> void:
	await _level(904)
	var s := _screen()
	_main.pit.add_energy(_main.pit.target_energy)
	await get_tree().process_frame
	RunState.experience.add_xp(14)            # two level-ups, during the hold
	var ph: Health = _main.player.get_node("Health")
	ph._invuln_left = 0.0
	ph.hp = 1
	ph.apply_damage(1)
	await get_tree().create_timer(3.0).timeout
	check("the run lost with choices queued: they are dropped, nothing opens, nothing stays paused",
		_main.flow.state_name() == "DEFEAT" and not s.is_open() and RunState.experience.pending == 0 and not get_tree().paused)
	# A screen open when a new run begins.
	await _level(905)
	RunState.experience.add_xp(5)
	await _wait()
	var was_open: bool = _screen().is_open() and get_tree().paused
	await _level(906)
	check("a new run with a choice open: no pause left over, nothing queued", was_open and not get_tree().paused
		and Pause.reasons().is_empty() and RunState.experience.pending == 0 and not _screen().is_open())

func _nothing_left() -> void:
	await _level(907)
	for d: UpgradeDefinition in UpgradeRegistry.all():
		for k in d.max_level:
			RunState.upgrades.take(d)
	RunState.experience.add_xp(5)
	await _wait(5)
	check("everything at max: a level-up passes with no screen and no pause", not _screen().is_open() and not get_tree().paused
		and RunState.experience.pending == 0)

func _fits() -> void:
	await _level(908)
	RunState.experience.add_xp(5)
	await _wait()
	var ok := true
	var detail := []
	for size in [Vector2i(1600, 900), Vector2i(1920, 1080)]:
		get_window().size = size
		await _wait(3)
		var view := get_viewport().get_visible_rect()
		var all_in := true
		for c in _screen()._cards:
			all_in = all_in and view.encloses(c.get_global_rect())
		ok = ok and all_in
		detail.append("%dx%d: %s" % [size.x, size.y, "in" if all_in else "OUT"])
	check("the cards fit the screen at 1600x900 and 1920x1080", ok, ", ".join(detail))
	await _key(KEY_1)
	_main.queue_free()
	_main = null
	await _wait(2)
