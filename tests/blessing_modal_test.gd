extends Node3D
## The Ritual Blessing screen and the ModalDirector (Stage D1), on the shipped scene: it
## opens for a granted blessing and pauses; one window at a time, the blessing first, and no
## tick of play between two windows; DEFEAT, a restart and the ritual's completion close it;
## an empty pool opens nothing; the HUD shows the runes and the thresholds; no pause is ever
## left behind. Taken at 60 and 30 drawn frames a second.

const MAIN := preload("res://scenes/world/ritual_clearing.tscn")
const CAT := preload("res://scenes/entities/cat.tscn")

var checks: int = 0
var failures: int = 0
var _main: Node

func check(name: String, condition: bool, detail: String = "") -> void:
	checks += 1
	if not condition:
		failures += 1
	print("  [%s] %s%s" % ["PASS" if condition else "FAIL", name, ("   " + detail) if detail != "" else ""])

func _ready() -> void:
	print("=== BLESSING SCREEN / MODALS ===")
	await _opens_and_chooses()
	await _with_level_up()
	await _level_up_then_blessing()
	await _interruptions()
	await _empty_pool()
	await _other_pause()
	await _slice()
	await _seed_and_fps()
	await _hud_states()
	await _leaks()
	print("\n=================================")
	print("checks: %d    failures: %d" % [checks, failures])
	print("RESULT: %s" % ("ALL PASS" if failures == 0 else "FAILURES PRESENT"))
	print("=================================")
	TestExit.quit(get_tree(), 0 if failures == 0 else 1)

func _ticks(n: int) -> void:
	for i in n:
		await get_tree().physics_frame

func _real(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout

func _start(mode: RunState.Mode = RunState.Mode.RUN, seed: int = 616) -> Node:
	RunState.requested_mode = mode
	RunState.requested_seed = seed
	await get_tree().physics_frame
	_main = MAIN.instantiate()
	add_child(_main)
	while _main.flow.state_name() != "HUNT":
		await get_tree().physics_frame
	_main.waves.active = false
	_main.spawner.set_enabled(false)
	_main.enemy_spawner.clear()
	for c in get_tree().get_nodes_in_group("cats"):
		c.queue_free()
	_main.player.control_enabled = false
	_main.player.health.grant_invulnerability(1e12)
	await _ticks(2)
	return _main

func _end() -> void:
	Pause.clear_all()
	HitStop.reset()
	if _main != null and is_instance_valid(_main):
		if _main.flow.boss != null and is_instance_valid(_main.flow.boss):
			_main.flow.boss.queue_free()
		_main.queue_free()
		while is_instance_valid(_main):
			await get_tree().physics_frame
	_main = null
	RunState.requested_mode = RunState.Mode.RUN
	RunState.requested_seed = -1
	Engine.max_fps = 0
	await _ticks(2)

func _screen() -> BlessingScreen:
	return _main.blessing_screen

## One ordinary offering through the pit.
func _offer() -> void:
	var c: Node3D = CAT.instantiate()
	c.definition = CatRegistry.get_species(CatRegistry.NORMAL)
	_main.add_child(c)
	c.global_position = Vector3(30, 0, 30)
	await get_tree().physics_frame
	_main.pit._swallow(c)

## Offerings until a blessing is granted (the 7th ordinary cat crosses 19).
func _grant() -> void:
	var before: int = RunState.ledger.granted
	var guard := 0
	while RunState.ledger.granted == before and guard < 60:
		await _offer()
		guard += 1

func _wait_open(screen: Node, limit: int = 30) -> int:
	var t := 0
	while not screen.is_open() and t < limit:
		await get_tree().physics_frame
		t += 1
	return t

func _wait_closed(screen: Node) -> void:
	var t := 0.0
	while screen.is_open() and t < 3.0:
		await _real(0.05)
		t += 0.05

# --- open, choose ----------------------------------------------------------------------------------

func _opens_and_chooses() -> void:
	await _start()
	var s := _screen()
	await _grant()
	var waited := await _wait_open(s)
	var shown := s.offers.map(func(d: BlessingDefinition) -> StringName: return d.id)
	check("a granted blessing opens the screen on the next tick, paused through Pause, three tablets",
		s.is_open() and waited <= 1 and get_tree().paused and Pause.holds(&"ritual_blessing") and shown.size() == 3
		and not Pause.holds(&"level_up"), "after %d ticks, %s" % [waited, str(shown)])
	var visible := s._tablets.filter(func(b: Button) -> bool: return b.visible).size()
	check("its own look: the title, three tablets in a fan, the middle one higher",
		s._title.text == "THE PIT IS PLEASED" and visible == 3
		and (s._tablets[1].get_meta("home") as Vector2).y < (s._tablets[0].get_meta("home") as Vector2).y)
	var hud0: Node = _main.get_node("HUD")
	check("the control hints do not show through behind the tablets", not hud0.hints.visible)
	# ESC does nothing.
	var esc := InputEventKey.new()
	esc.physical_keycode = KEY_ESCAPE
	esc.pressed = true
	Input.parse_input_event(esc)
	await _real(0.1)
	check("ESC does not skip the choice", s.is_open() and get_tree().paused)
	# Key 2 takes the second tablet.
	var taken := []
	var on_taken := func(id: StringName, _lv: int) -> void: taken.append(id)
	Events.blessing_taken.connect(on_taken)
	var key := InputEventKey.new()
	key.physical_keycode = KEY_2
	key.pressed = true
	Input.parse_input_event(key)
	await _real(0.05)
	s.choose(0)                                   # a second pick while the tablet falls: ignored
	s.choose(2)
	await _wait_closed(s)
	await _ticks(2)
	Events.blessing_taken.disconnect(on_taken)
	check("key 2 takes the second tablet, once; another pick while it falls is ignored",
		taken == [shown[1]] and RunState.blessings.level_of(shown[1]) == 1 and RunState.blessings.owned().size() == 1, str(taken))
	check("the tablet falls, the screen closes, the game goes on, no pause left; the hints back if not run out",
		not s.is_open() and not get_tree().paused and Pause.reasons().is_empty()
		and hud0.hints.visible == (hud0._hint_left > 0.0))
	var hud: Node = _main.get_node("HUD")
	check("the HUD's first rune is the blessing taken; four sockets; the next threshold marked on the bar",
		hud.ritual_runes() == [shown[1], &"", &"", &""] and hud.next_blessing_at() == 52, str(hud.next_blessing_at()))
	s.choose(0)
	check("a pick with the screen shut does nothing", RunState.blessings.owned().size() == 1)
	await _end()

# --- with the level-up ---------------------------------------------------------------------------------

func _with_level_up() -> void:
	await _start()
	var s := _screen()
	var lu: LevelUpScreen = _main.level_up
	# Six offerings, then the seventh and an XP level-up land on the same tick.
	for i in 6:
		await _offer()
	var c: Node3D = CAT.instantiate()
	c.definition = CatRegistry.get_species(CatRegistry.NORMAL)
	_main.add_child(c)
	c.global_position = Vector3(30, 0, 30)
	await get_tree().physics_frame
	_main.pit._swallow(c)
	RunState.experience.add_xp(RunState.experience.to_next())
	await _wait_open(s)
	check("a blessing and a level-up owed on one tick: the blessing opens first, alone",
		s.is_open() and not lu.is_open() and RunState.experience.pending == 1 and get_tree().paused)
	var unpaused := [0]
	var watch := func() -> void:
		if not get_tree().paused:
			unpaused[0] += 1
	get_tree().physics_frame.connect(watch)
	s.choose(0)
	await _wait_closed(s)
	var t := 0
	while not lu.is_open() and t < 30:
		await get_tree().physics_frame
		t += 1
	get_tree().physics_frame.disconnect(watch)
	check("then the level-up takes over with no tick of play in between (no unpaused tick, handed over)",
		lu.is_open() and unpaused[0] == 0 and _main.modals.handoffs >= 1 and Pause.holds(&"level_up")
		and not Pause.holds(&"ritual_blessing"), "unpaused ticks %d" % unpaused[0])
	check("no XP lost: the level-up is the one owed", RunState.experience.pending == 0 and lu.offers.size() > 0)
	lu.choose(0)
	await _ticks(2)
	check("answered, the game goes on with no pause left", not get_tree().paused and Pause.reasons().is_empty()
		and not lu.is_open() and not s.is_open())
	# A level-up alone still opens through the director.
	RunState.experience.add_xp(RunState.experience.to_next())
	await _wait_open(lu)
	check("a level-up alone opens as in C1", lu.is_open() and not s.is_open())
	lu.choose(0)
	await _ticks(2)
	await _end()

# --- interruptions -----------------------------------------------------------------------------------

func _interruptions() -> void:
	# DEFEAT while choosing.
	await _start()
	var s := _screen()
	await _grant()
	await _wait_open(s)
	RunState.experience.add_xp(RunState.experience.to_next())
	var p = _main.player
	p.health._invuln_left = 0.0
	p.health.hp = 1
	p.health.apply_damage(5, null)
	await _ticks(3)
	check("DEFEAT while choosing: the screen shuts, nothing owed, no level-up opens, no pause left",
		_main.flow.state_name() == "DEFEAT" and not s.is_open() and not _main.level_up.is_open() and RunState.ledger.ready == 0
		and RunState.experience.pending == 0 and not get_tree().paused and Pause.reasons().is_empty())
	await _end()
	# The ritual completed while choosing (a debug gain: the game is paused, nothing else can).
	await _start()
	s = _screen()
	await _grant()
	await _wait_open(s)
	_main.pit.add_energy(_main.pit.target_energy)
	await _ticks(3)
	check("the ritual completed while choosing: the screen shuts, owed blessings cancelled, no pause left",
		_main.flow.state_name() == "RITUAL_COMPLETE" and not s.is_open() and RunState.ledger.ready == 0
		and RunState.ledger.closed and not get_tree().paused)
	var t := 0
	while _main.flow.state_name() != "BOSS_SUMMON" and t < 300:
		await get_tree().physics_frame
		t += 1
	check("...and the summon starts on its beat", _main.flow.state_name() == "BOSS_SUMMON")
	await _end()
	# A restart while choosing (R reloads the scene; building it again is the same to the run).
	await _start()
	s = _screen()
	await _grant()
	await _wait_open(s)
	var run_before := RunState.run_number
	_main.queue_free()
	while is_instance_valid(_main):
		await get_tree().physics_frame
	await _start()
	check("a restart while choosing: a fresh run, unpaused, no screen, nothing owed or taken",
		RunState.run_number == run_before + 1 and not get_tree().paused and Pause.reasons().is_empty() and not _screen().is_open()
		and RunState.ledger.granted == 0 and RunState.blessings.owned().is_empty())
	# Again, twice, to be sure nothing builds up.
	for k in 2:
		await _grant()
		await _wait_open(_screen())
		_main.queue_free()
		while is_instance_valid(_main):
			await get_tree().physics_frame
		await _start()
	check("restarted twice more mid-choice: still clean", not get_tree().paused and Pause.reasons().is_empty()
		and RunState.ledger.granted == 0 and get_tree().get_nodes_in_group("blessing_screen").size() == 1)
	await _end()

# --- nothing left to offer -----------------------------------------------------------------------------

func _empty_pool() -> void:
	await _start()
	var s := _screen()
	# Exhaust the expanded pool after a real first choice/unlock, rather than trying to
	# take gated cards early and accidentally leaving them available for the next grant.
	await _grant()
	await _wait_open(s)
	s.choose(0)
	await _wait_closed(s)
	for d in BlessingRegistry.all():
		for i in d.max_level:
			RunState.blessings.take(d)
	var skipped := []
	var on_skip := func(why: String) -> void: skipped.append(why)
	Events.blessing_skipped.connect(on_skip)
	await _grant()
	await _ticks(3)
	Events.blessing_skipped.disconnect(on_skip)
	check("every blessing at its max: the grant opens nothing, pauses nothing, and is closed and announced",
		not s.is_open() and not get_tree().paused and RunState.ledger.ready == 0 and skipped.size() == 1, str(skipped))
	await _end()

# --- someone else's pause --------------------------------------------------------------------------------

func _other_pause() -> void:
	await _start()
	var s := _screen()
	Pause.request(&"test")
	await _grant()
	await _ticks(10)
	var waited: bool = not s.is_open() and RunState.ledger.ready == 1
	Pause.release(&"test")
	await _wait_open(s)
	check("another pause holds: the blessing waits, then opens", waited and s.is_open())
	s.choose(0)
	await _wait_closed(s)
	await _end()

# --- SLICE -------------------------------------------------------------------------------------------------

func _slice() -> void:
	await _start(RunState.Mode.SLICE)
	for i in 2:
		var c: Node3D = CAT.instantiate()
		_main.add_child(c)
		c.global_position = Vector3(10, 0, 10)
		await get_tree().physics_frame
		_main.pit._swallow(c)
	await _ticks(5)
	check("SLICE: no blessing screen, no runes on the HUD", not _screen().is_open() and RunState.ledger.granted == 0
		and not _main.get_node("HUD")._ritual_row.visible)
	await _end()

# --- one seed; 30 and 60 frames ------------------------------------------------------------------------

func _first_offer(fps: int) -> Array:
	await _start(RunState.Mode.RUN, 919)
	Engine.max_fps = fps
	await _grant()
	var t := await _wait_open(_screen())
	var ids := _screen().offers.map(func(d: BlessingDefinition) -> StringName: return d.id)
	_screen().choose(0)
	await _wait_closed(_screen())
	await _end()
	return [ids, t]

func _seed_and_fps() -> void:
	var a := await _first_offer(0)
	var b := await _first_offer(60)
	var c := await _first_offer(30)
	check("one seed, one offer of tablets, at any frame rate; it opens on the same tick (uncapped / 60 / 30)",
		a[0] == b[0] and b[0] == c[0] and a[1] == b[1] and b[1] == c[1], "%s %s %s" % [str(a), str(b), str(c)])

# --- nothing builds up --------------------------------------------------------------------------------------

func _leaks() -> void:
	await _start()
	var s := _screen()
	var cycle := func() -> void:
		await _grant()
		await _wait_open(s)
		s.choose(0)
		await _wait_closed(s)
		await _ticks(150)                 # the offerings' sparks are gone (1.6 s)
	await cycle.call()
	var nodes_before := Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
	var conn_before := Events.get_signal_connection_list("offering_made").size()
	for k in 3:
		await cycle.call()
	var nodes_after := Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
	check("four blessings taken: no pause left, nodes and signal connections where they were",
		not get_tree().paused and Pause.reasons().is_empty() and absi(int(nodes_after - nodes_before)) <= 4
		and Events.get_signal_connection_list("offering_made").size() == conn_before,
		"nodes %d -> %d" % [nodes_before, nodes_after])
	await _end()

# --- the HUD's ritual part, in its states ---------------------------------------------------

func _hud_states() -> void:
	await _start()
	var hud: Node = _main.get_node("HUD")
	var L: RitualLedger = RunState.ledger
	var row: Control = hud._ritual_row
	check("HUD, 0 blessings: four empty sockets, the first threshold (19) marked, hollow (3 deliveries first)",
		row.visible and hud.ritual_runes() == [&"", &"", &"", &""] and hud.next_blessing_at() == 19 and hud._next_waits)
	_main.pit.add_energy(24)
	for i in 3:
		await _offer()
	await _ticks(2)
	check("HUD, 33 / 155 after three deliveries: 19 lit, 52 marked (solid)", _main.pit.energy == 33 and hud.next_blessing_at() == 52
		and not hud._next_waits and hud._ticks[0].color.r > 0.95, "energy %d" % _main.pit.energy)
	RunState.blessings.take(BlessingRegistry.get_blessing(BlessingRegistry.SALT_CIRCLE))
	await _ticks(1)
	check("HUD, 1 blessing: its rune in the first socket", hud.ritual_runes() == [BlessingRegistry.SALT_CIRCLE, &"", &"", &""])
	for id in [BlessingRegistry.WARDING_BELL, BlessingRegistry.SCENT_OF_THE_OFFERED, BlessingRegistry.PURRING_SNARE]:
		RunState.blessings.take(BlessingRegistry.get_blessing(id))
	_main.pit.add_energy(120 - _main.pit.energy)
	await _offer()
	await _ticks(1)
	check("HUD, 4 blessings at 123 / 155: four runes, the last threshold (121) lit, nothing more to mark",
		hud.ritual_runes().count(&"") == 0 and _main.pit.energy == 123 and hud.next_blessing_at() == -1)
	await _end()
	await _start()
	hud = _main.get_node("HUD")
	for i in 3:
		await _offer()
	await _ticks(2)
	var marked_before: int = hud.next_blessing_at()
	_main.pit.add_energy(_main.pit.target_energy)
	await _ticks(3)
	check("HUD, the ritual complete: no next mark (with nothing granted in between to refresh it)",
		marked_before == 19 and _main.flow.state_name() == "RITUAL_COMPLETE" and hud.next_blessing_at() == -1 and not hud._next_mark.visible,
		"marked %d before" % marked_before)
	await _end()
	await _start(RunState.Mode.SLICE)
	hud = _main.get_node("HUD")
	check("HUD, SLICE: no sockets, no ticks, no mark", not hud._ritual_row.visible and hud.next_blessing_at() == -1
		and hud._ticks.all(func(t: ColorRect) -> bool: return not t.visible))
	await _end()

# --- the other order, and several owed at once -------------------------------------------------

## Answers whatever is open until nothing is; counts unpaused ticks between the windows.
func _drain(order: Array) -> int:
	var unpaused := [0]
	# A gap is a tick of play while a choice is still owed; once nothing is, play goes on.
	var watch := func() -> void:
		if not get_tree().paused and (RunState.ledger.ready > 0 or RunState.experience.pending > 0
				or _screen().is_open() or _main.level_up.is_open()):
			unpaused[0] += 1
	get_tree().physics_frame.connect(watch)
	var guard := 0.0
	while guard < 8.0:
		if _screen().is_open() and not _screen()._closing:
			order.append("blessing")
			_screen().choose(0)
		elif _main.level_up.is_open():
			order.append("level_up")
			_main.level_up.choose(0)
		elif not _screen().is_open() and not get_tree().paused:
			break
		await _real(0.05)
		guard += 0.05
	get_tree().physics_frame.disconnect(watch)
	return unpaused[0]

func _level_up_then_blessing() -> void:
	await _start()
	for i in 6:
		await _offer()
	RunState.experience.add_xp(RunState.experience.to_next())
	await _wait_open(_main.level_up)
	# The level-up is open (paused); a blessing is granted under it (only a test can: nothing
	# lands while paused).
	await _offer()
	var order := []
	var gaps := await _drain(order)
	check("level-up first, a blessing granted meanwhile: it opens straight after, no tick of play between",
		order == ["level_up", "blessing"] and gaps == 0 and Pause.reasons().is_empty() and RunState.ledger.ready == 0,
		"%s, %d unpaused ticks" % [str(order), gaps])
	# Several owed at once: a blessing and two level-ups on one tick (the 18th ordinary cat
	# reaches 54, past 52).
	for i in 10:
		await _offer()
	RunState.experience.add_xp(0)
	await get_tree().physics_frame
	var c: Node3D = CAT.instantiate()
	c.definition = CatRegistry.get_species(CatRegistry.NORMAL)
	_main.add_child(c)
	c.global_position = Vector3(30, 0, 30)
	await get_tree().physics_frame
	_main.pit._swallow(c)
	var xp := RunState.experience.to_next()
	RunState.experience.add_xp(xp + RunState.experience.xp_to_next(RunState.experience.level + 1))
	await _ticks(1)
	order.clear()
	var owed_levels: int = RunState.experience.pending
	gaps = await _drain(order)
	check("a blessing and two level-ups owed together: blessing, level-up, level-up — no gap, nothing lost",
		owed_levels == 2 and order == ["blessing", "level_up", "level_up"] and gaps == 0 and RunState.experience.pending == 0
		and Pause.reasons().is_empty(), "%s, %d unpaused ticks" % [str(order), gaps])
	await _end()
