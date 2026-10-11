extends Node3D
## A0: the run's seed and random streams, measured on what cats actually do; the pause and
## its interplay with HitStop; and R restarting a paused game.
##
## The last part reloads this very scene (R reloads the current scene), so the progress
## lives in static vars, which survive the reload.
##
## What is guaranteed: one seed gives one sequence of random decisions per stream, and a
## stream's numbers do not depend on how many any other stream or entity has drawn.
## What is not: frame-for-frame physics identity across machines or engine builds — the
## behaviour comparisons below run in one process on one machine, where Godot's physics
## steps the same inputs the same way.

const CAT := preload("res://scenes/entities/cat.tscn")
const PLAYER := preload("res://scenes/entities/player.tscn")
const SPAWNER := preload("res://scripts/level/cat_spawner.gd")
const MAIN := preload("res://scenes/world/ritual_clearing.tscn")

static var _phase: int = 0
static var _checks: int = 0
static var _failures: int = 0
static var _run_before: int = 0

var _world: Node3D

func check(name: String, condition: bool, detail: String = "") -> void:
	_checks += 1
	if not condition:
		_failures += 1
	print("  [%s] %s%s" % ["PASS" if condition else "FAIL", name, ("   " + detail) if detail != "" else ""])

func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame

func _ready() -> void:
	if _phase == 1:
		await _after_restart()
		return
	print("=== RUN FOUNDATION (A0) ===")
	RunState.requested_mode = RunState.Mode.RUN
	await _species_sequences()
	await _personalities()
	await _independent_cats()
	await _abilities()
	await _streams_apart()
	await _pause()
	await _hit_stop()
	await _restart_while_paused()

func _finish() -> void:
	print("\n=================================")
	print("checks: %d    failures: %d" % [_checks, _failures])
	print("RESULT: %s" % ("ALL PASS" if _failures == 0 else "FAILURES PRESENT"))
	print("=================================")
	TestExit.quit(get_tree(), 0 if _failures == 0 else 1)

func _fresh_world() -> void:
	if _world != null:
		_world.queue_free()
		await get_tree().process_frame
	_world = Node3D.new()
	add_child(_world)
	var floor_body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(200, 1, 200)
	shape.shape = box
	floor_body.add_child(shape)
	_world.add_child(floor_body)
	floor_body.position = Vector3(0, -0.5, 0)

# --- species ------------------------------------------------------------------------------

## The spawner's species, at fixed spots across every zone, from a run started on `seed`.
## `noise` draws from unrelated streams between picks (cats' own behaviour, waves) — which
## must not move the species sequence.
func _species(seed: int, n: int, noise: bool = false) -> Array:
	RunState.begin_run(RunState.Mode.RUN, seed)
	var spawner: Node3D = Node3D.new()
	spawner.set_script(SPAWNER)
	add_child(spawner)
	var spots := [Vector3(0, 0, -24), Vector3(-22, 0, -8), Vector3(-16, 0, 18), Vector3(18, 0, 16), Vector3(26, 0, 0)]
	var out := []
	for i in n:
		out.append(spawner.choose_species(spots[i % spots.size()]).id)
		if noise:
			var behaviour := RunState.make_rng(RunState.STREAM_CATS_BEHAVIOR, i)
			for k in 50:
				behaviour.randf()
			RunState.rng(RunState.STREAM_WAVES).randf()
			RunState.rng(RunState.STREAM_CATS_SPAWN_POINT).randf()
	spawner.free()
	return out

func _species_sequences() -> void:
	var a := _species(1234, 400)
	var b := _species(1234, 400)
	var c := _species(1234, 400, true)
	var d := _species(98765, 400)
	var differ := 0
	for i in a.size():
		if a[i] != d[i]:
			differ += 1
	var kinds := {}
	for x in a:
		kinds[x] = true
	check("one seed, the same spawns: the same 400 species in the same order", a == b, "%d kinds seen" % kinds.size())
	check("whatever cats and other streams draw in between", a == c)
	check("another seed, another sequence", differ > 60, "%d of 400 differ" % differ)
	var e := _species(1234, 60)
	RunState.rng(RunState.STREAM_CATS_SPAWN).randf()      # the run goes on...
	var f := _species(1234, 60)                           # ...and a new run on the same seed
	check("a new run on the same seed starts the sequence again", e == f)
	check("a stream carries on rather than restarting on every call",
		RunState.rng(RunState.STREAM_CATS_SPAWN) == RunState.rng(RunState.STREAM_CATS_SPAWN)
		and _first_draws(RunState.STREAM_CATS_SPAWN, 8).size() == 8)
	RunState.begin_run(RunState.Mode.RUN, -1)
	var s1 := RunState.run_seed
	RunState.begin_run(RunState.Mode.RUN, -1)
	check("with no seed asked for, every run draws a fresh one", s1 != RunState.run_seed, "%d, %d" % [s1, RunState.run_seed])

func _first_draws(tag: StringName, n: int) -> Dictionary:
	var seen := {}
	for i in n:
		seen[RunState.rng(tag).randi()] = true
	return seen

# --- temperaments --------------------------------------------------------------------------

func _cat_traits(seed: int, n: int) -> Array:
	await _fresh_world()
	RunState.begin_run(RunState.Mode.RUN, seed)
	var out := []
	var species := [CatRegistry.NORMAL, CatRegistry.FAT, CatRegistry.BLACK, CatRegistry.GHOST, CatRegistry.GOLDEN]
	for i in n:
		var cat: CharacterBody3D = CAT.instantiate()
		cat.definition = CatRegistry.get_species(species[i % species.size()])
		_world.add_child(cat)
		cat.global_position = Vector3(i * 2.0 - n, 0, 30)
		out.append([cat.serial, cat.personality_id, snappedf(cat.flee_speed, 1e-6), snappedf(cat.wander_speed, 1e-6), cat.detection_radius])
	return out

func _personalities() -> void:
	var a: Array = await _cat_traits(77, 30)
	var b: Array = await _cat_traits(77, 30)
	var c: Array = await _cat_traits(78, 30)
	check("one seed: every cat gets the same temperament and speeds", a == b, str(a.slice(0, 3)))
	check("another seed: they come out otherwise", a != c)

# --- one cat's luck is not another's -------------------------------------------------------

## Cat B, alone at one end of the world, for four seconds; cat A at the other end either
## lives (and draws hundreds of random numbers) or is held still. B's path must not care.
func _cat_b_path(a_lives: bool) -> Array:
	await _fresh_world()
	RunState.begin_run(RunState.Mode.RUN, 4242)
	var a: CharacterBody3D = CAT.instantiate()
	a.definition = CatRegistry.get_species(CatRegistry.NORMAL)
	a.personality_id = CatPersonality.CHAOTIC
	_world.add_child(a)
	a.global_position = Vector3(-25, 0, 0)
	var b: CharacterBody3D = CAT.instantiate()
	b.definition = CatRegistry.get_species(CatRegistry.NORMAL)
	b.personality_id = CatPersonality.CURIOUS
	_world.add_child(b)
	b.global_position = Vector3(25, 0, 0)
	if not a_lives:
		a.set_physics_process(false)
	else:
		for k in 500:
			a._rng.randf()
	var path := []
	for f in 240:
		await get_tree().physics_frame
		if f % 20 == 0:
			path.append(b.global_position.snapped(Vector3.ONE * 1e-4))
	return path

func _independent_cats() -> void:
	var lone: Array = await _cat_b_path(false)
	var busy: Array = await _cat_b_path(true)
	var moved: bool = lone[0].distance_to(lone[-1]) > 0.3
	check("one cat's random numbers do not depend on how many another has drawn",
		lone == busy and moved, "B wandered %.1f m either way" % lone[0].distance_to(lone[-1]))

# --- Blink and Phase -------------------------------------------------------------------------

## A Black and a Ghost chased the same way, six seconds each: when each blinked (and to
## where) and when each changed phase.
func _ability_log(seed: int) -> Array:
	await _fresh_world()
	RunState.begin_run(RunState.Mode.RUN, seed)
	var player: CharacterBody3D = PLAYER.instantiate()
	_world.add_child(player)
	player.control_enabled = false
	var black: CharacterBody3D = CAT.instantiate()
	black.definition = CatRegistry.get_species(CatRegistry.BLACK)
	black.personality_id = CatPersonality.COWARD
	_world.add_child(black)
	black.global_position = Vector3(-6, 0, 0)
	var ghost: CharacterBody3D = CAT.instantiate()
	ghost.definition = CatRegistry.get_species(CatRegistry.GHOST)
	ghost.personality_id = CatPersonality.COWARD
	_world.add_child(ghost)
	ghost.global_position = Vector3(6, 0, 0)
	var log := []
	var start := Engine.get_physics_frames()
	var on_blink := func(c: Node3D, _f: Vector3, to: Vector3) -> void:
		log.append(["blink", Engine.get_physics_frames() - start, to.snapped(Vector3.ONE * 1e-3)])
	var on_phase := func(c: Node3D, on: bool) -> void:
		log.append(["phase", Engine.get_physics_frames() - start, on])
	Events.cat_blinked.connect(on_blink)
	Events.cat_phased.connect(on_phase)
	for f in 960:
		# Six seconds on the Black, then six on the Ghost, from just behind, as a chaser.
		var target: Node3D = black if f < 480 else ghost
		var away := target.global_position - player.global_position
		away.y = 0.0
		if away.length_squared() < 1e-4:
			away = Vector3.RIGHT
		player.global_position = target.global_position - away.normalized() * 1.3
		await get_tree().physics_frame
	Events.cat_blinked.disconnect(on_blink)
	Events.cat_phased.disconnect(on_phase)
	return log

func _abilities() -> void:
	var a: Array = await _ability_log(31337)
	var b: Array = await _ability_log(31337)
	var c: Array = await _ability_log(4)
	var blinks := a.filter(func(e: Array) -> bool: return e[0] == "blink").size()
	var phases := a.filter(func(e: Array) -> bool: return e[0] == "phase").size()
	check("one seed, one chase: the same blinks to the same spots and the same phase changes",
		a == b and blinks >= 2 and phases >= 2, "%d blinks, %d phase changes" % [blinks, phases])
	check("another seed changes them", a != c)

# --- streams apart ---------------------------------------------------------------------------

func _waves_after(cat_activity: bool) -> Array:
	await _fresh_world()
	RunState.begin_run(RunState.Mode.RUN, 555)
	if cat_activity:
		for i in 12:
			var cat: CharacterBody3D = CAT.instantiate()
			_world.add_child(cat)
			cat.global_position = Vector3(i * 3.0 - 18.0, 0, -20)
		await _frames(120)
		SacrificeEffects.apply(&"wild_magic", null)
		SacrificeEffects.apply(&"golden_blessing", null)
	var out := []
	for i in 16:
		out.append(RunState.rng(RunState.STREAM_WAVES).randi())
		out.append(RunState.rng(RunState.STREAM_UPGRADES).randi())
		out.append(RunState.rng(RunState.STREAM_ENEMIES).randi())
	return out

func _streams_apart() -> void:
	var quiet: Array = await _waves_after(false)
	var busy: Array = await _waves_after(true)
	check("waves, upgrades and enemies draw the same numbers however busy the cats have been", quiet == busy)

# --- pause --------------------------------------------------------------------------------------

func _pause() -> void:
	await _fresh_world()
	RunState.begin_run(RunState.Mode.RUN, 1)
	var player: CharacterBody3D = PLAYER.instantiate()
	_world.add_child(player)
	player.global_position = Vector3.ZERO
	var cat: CharacterBody3D = CAT.instantiate()
	cat.personality_id = CatPersonality.CHAOTIC
	_world.add_child(cat)
	cat.global_position = Vector3(3, 0, 0)
	await _frames(5)
	Input.action_press("move_right")
	await _frames(10)
	Pause.request(&"test_a")
	var p0 := player.global_position
	var c0 := cat.global_position
	for i in 30:
		await get_tree().process_frame
	check("paused: the player and the cats stand still with the stick held",
		get_tree().paused and player.global_position == p0 and cat.global_position == c0)
	Pause.request(&"test_a")
	Pause.request(&"test_b")
	Pause.release(&"test_a")
	check("letting go of one reason keeps the other's pause", get_tree().paused and Pause.reasons() == [&"test_b"])
	Pause.release(&"test_b")
	check("asking twice for one reason, letting go once, and the last reason gone: running again",
		not get_tree().paused and not Pause.is_paused())
	await _frames(10)
	check("and the player moves on", player.global_position.x > p0.x + 0.3)
	Input.action_release("move_right")

func _hit_stop() -> void:
	Events.hit_stop.emit(Balance.HIT_STOP_BIG_MS)
	var slowed := is_equal_approx(Engine.time_scale, 0.08)
	Pause.request(&"test")
	await get_tree().create_timer(0.3, true, false, true).timeout
	Pause.release(&"test")
	await get_tree().process_frame
	check("a hit-stop that began before a pause has run out when it ends", slowed and is_equal_approx(Engine.time_scale, 1.0))
	Events.hit_stop.emit(10000.0)
	Pause.request(&"test")
	RunState.begin_run(RunState.Mode.RUN, 1)
	check("a new run starts unpaused and at full speed, whatever the last one was doing",
		not get_tree().paused and is_equal_approx(Engine.time_scale, 1.0))

# --- R while paused -----------------------------------------------------------------------------

func _restart_while_paused() -> void:
	if _world != null:
		_world.queue_free()
	var main := MAIN.instantiate()
	add_child(main)
	while main.flow.state_name() != "HUNT":
		await get_tree().process_frame
	_run_before = RunState.run_number
	Pause.request(&"test")
	Events.hit_stop.emit(10000.0)
	_phase = 1
	Input.action_press("restart")
	# The overlay runs while paused; it restarts on the next frame.
	for i in 20:
		await get_tree().process_frame
	_phase = 0
	check("R restarted the paused game", false, "the scene was not reloaded")
	_finish()

func _after_restart() -> void:
	Input.action_release("restart")
	_phase = 0
	check("R restarts a paused game: the scene reloads...", true)
	check("...unpaused and at full speed", not get_tree().paused and not Pause.is_paused() and is_equal_approx(Engine.time_scale, 1.0),
		"paused %s, time scale %.2f" % [get_tree().paused, Engine.time_scale])
	var main := MAIN.instantiate()
	add_child(main)
	while main.flow.state_name() != "HUNT":
		await get_tree().process_frame
	check("...into a new run", RunState.run_number > _run_before, "run %d after %d" % [RunState.run_number, _run_before])
	main.queue_free()
	await get_tree().process_frame
	_finish()
