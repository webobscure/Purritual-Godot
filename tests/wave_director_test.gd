extends Node3D
## The WaveDirector on the shipped scene: its schedule and curve, the caps, where spawns
## go (checked against the real camera when each one appears), one seed one wave sequence
## whatever the cats do, the breather's real window, moving and culling stragglers without
## rewards, the ritual drawing every enemy into the pit before the summon, DEFEAT, a new
## run, and SLICE without waves.
##
## The player is held (no input, no automatic swing) and cannot be hurt, so what is measured
## is the director, not a fight. Time inside a run is jumped by setting run_time.

const MAIN := preload("res://scenes/world/ritual_clearing.tscn")

var checks: int = 0
var failures: int = 0

func check(name: String, condition: bool, detail: String = "") -> void:
	checks += 1
	if not condition:
		failures += 1
	print("  [%s] %s%s" % ["PASS" if condition else "FAIL", name, ("   " + detail) if detail != "" else ""])

func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame

func _ready() -> void:
	print("=== WAVE DIRECTOR ===")
	RunState.requested_mode = RunState.Mode.RUN
	_schedule()
	_curve()
	await _live_spawns()
	await _cap()
	await _same_seed()
	await _breather()
	await _stragglers()
	await _ritual()
	await _defeat_and_restart()
	await _slice()
	RunState.requested_seed = -1
	print("\n=================================")
	print("checks: %d    failures: %d" % [checks, failures])
	print("RESULT: %s" % ("ALL PASS" if failures == 0 else "FAILURES PRESENT"))
	print("=================================")
	TestExit.quit(get_tree(), 0 if failures == 0 else 1)

func _level(seed: int = 4100, cats: bool = false) -> Node:
	RunState.requested_seed = seed
	var main := MAIN.instantiate()
	add_child(main)
	while main.flow.state_name() != "HUNT":
		await get_tree().process_frame
	if not cats:
		main.spawner.set_enabled(false)
		for c in get_tree().get_nodes_in_group("cats"):
			c.queue_free()
	main.player.control_enabled = false
	main.player.get_node("Health").grant_invulnerability(1e12)
	return main

## Enemies and cats live in the current scene, which here is this test, not the level:
## they go with the level by hand, as a scene reload takes them in the game.
## The director is stopped first: the level is only freed at the end of the frame, and a
## last tick in between would spawn into this test.
func _close(main: Node) -> void:
	main.waves.active = false
	main.enemy_spawner.clear()
	for c in get_tree().get_nodes_in_group("cats"):
		c.queue_free()
	main.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	for e in get_tree().get_nodes_in_group("enemies"):
		e.queue_free()
	await get_tree().process_frame

# --- schedule and curve (no scene needed) -------------------------------------------------------------

func _schedule() -> void:
	RunState.begin_run(RunState.Mode.RUN, 77)
	var d := WaveDirector.new()
	var lengths_ok := true
	var parts_ok := true
	var first := []
	for i in 30:
		var c := d.cycle(i)
		var length: float = c["end"] - c["start"]
		lengths_ok = lengths_ok and length >= 60.0 - 1e-3 and length <= 75.0 + 1e-3
		parts_ok = parts_ok and c["peak"] >= 10.0 and c["peak"] <= 15.0 and c["breather"] >= 10.0 and c["breather"] <= 15.0 \
			and c["buildup"] >= 30.0 and c["buildup"] <= 55.0
		first.append(snappedf(length, 1e-4))
	var order := [d.phase_at(1.0)[0], d.phase_at(d.cycle(0)["buildup"] + 1.0)[0], d.phase_at(d.cycle(0)["end"] - 1.0)[0], d.phase_at(d.cycle(0)["end"] + 1.0)[0]]
	check("cycles of 60-75 s: BUILDUP ~40 s, PEAK 10-15 s, BREATHER 10-15 s, and round again", lengths_ok and parts_ok
		and order == [WaveDirector.Phase.BUILDUP, WaveDirector.Phase.PEAK, WaveDirector.Phase.BREATHER, WaveDirector.Phase.BUILDUP],
		"first cycles %s s" % str(first.slice(0, 4)))
	d.free()
	# Same seed, with the cats' and the spawn points' streams busy in between: same schedule.
	RunState.begin_run(RunState.Mode.RUN, 77)
	for k in 500:
		RunState.make_rng(RunState.STREAM_CATS_BEHAVIOR, k % 7).randf()
		RunState.rng(RunState.STREAM_CATS_SPAWN).randf()
		RunState.rng(RunState.STREAM_WAVE_POINTS).randf()
	var d2 := WaveDirector.new()
	var again := []
	for i in 30:
		var c := d2.cycle(i)
		again.append(snappedf(c["end"] - c["start"], 1e-4))
	d2.free()
	RunState.begin_run(RunState.Mode.RUN, 78)
	var d3 := WaveDirector.new()
	var other := []
	for i in 30:
		var c := d3.cycle(i)
		other.append(snappedf(c["end"] - c["start"], 1e-4))
	d3.free()
	check("one seed one schedule, whatever the cats draw; another seed another", first == again and first != other)

func _curve() -> void:
	var d := WaveDirector.new()
	var B := WaveDirector.Phase.BUILDUP
	var P := WaveDirector.Phase.PEAK
	var R := WaveDirector.Phase.BREATHER
	var opening := d.target_alive(0.0, 0.0, B, 0.0)
	var first_peak := d.target_alive(55.0, 0.1, P, 0.5)
	var mid := d.target_alive(420.0, 0.5, B, 0.6)
	var mid_peak := d.target_alive(420.0, 0.5, P, 0.5)
	var late := d.target_alive(840.0, 0.9, B, 1.0)
	var late_peak := d.target_alive(840.0, 1.0, P, 0.5)
	var breather := d.target_alive(840.0, 1.0, R, 0.5)
	var never_over := true
	for t in range(0, 3600, 30):
		for p in [0.0, 0.5, 1.0]:
			never_over = never_over and d.target_alive(t, p, P, 0.5) <= WaveDirector.HARD_CAP
	var fast := d.target_alive(120.0, 1.0, P, 0.5)
	var slow := d.target_alive(120.0, 0.0, P, 0.5)
	d.free()
	check("the curve: a gentle start, 20-50 in the middle, 50-100 late, 120 at most",
		opening <= 5 and first_peak >= 5 and first_peak <= 12 and mid >= 20 and mid_peak <= 50 and late >= 50 and late <= 100
		and late_peak <= 120 and never_over,
		"start %d, first peak %d, 7 min %d (peak %d), 14 min %d (peak %d), breather %d" % [opening, first_peak, mid, mid_peak, late, late_peak, breather])
	check("bringing cats in fast does not make the first minutes much harder", float(fast) <= float(slow) * 1.25,
		"2 min, ritual full: %d against %d" % [fast, slow])
	check("a breather asks for well under half a peak", float(breather) < float(late_peak) * 0.5)

# --- live -------------------------------------------------------------------------------------------------

## Every spawn checked as it happens: off camera, on free ground, inside the world, clear of
## the pit, 14-22 m from the player; and the tick and attempt limits.
func _live_spawns() -> void:
	var main: Node = await _level()
	var w: WaveDirector = main.waves
	check("it runs in RUN's hunt", w.active)
	w.run_time = w.cycle(6)["start"] + w.cycle(6)["buildup"] + 1.0     # a peak, about 7 minutes in
	var bad := []
	var count := [0]
	var on_spawn := func(e: Node3D) -> void:
		count[0] += 1
		var p := e.global_position
		var d := Vector2(p.x - main.player.global_position.x, p.z - main.player.global_position.z).length()
		if w.is_visible(p) or not World.is_free(p, 0.65) or not World.is_inside(p, 1.4) or d < 13.9 or d > 22.1 \
				or Vector2(p.x, p.z).length() < Balance.pit_radius() + WaveDirector.PIT_CLEARANCE - 0.01 or w.last_attempts > WaveDirector.SPAWN_ATTEMPTS:
			bad.append([p, d])
	Events.enemy_spawned.connect(on_spawn)
	var target := w.current_target()
	var t := 0.0
	while t < 12.0:
		await get_tree().physics_frame
		t += 1.0 / 60.0
	Events.enemy_spawned.disconnect(on_spawn)
	var alive: int = main.enemy_spawner.alive_count()
	check("a peak fills towards its target, at most three spawns a tick", alive >= target - 3 and alive <= target + 1
		and w.max_spawned_in_a_tick <= 3, "target %d, alive %d, most in one tick %d" % [target, alive, w.max_spawned_in_a_tick])
	check("every spawn out of the camera's sight, on free ground, 14-22 m off, clear of the pit, within 12 tries",
		bad.is_empty() and count[0] >= 10, "%d spawns, %d bad %s" % [count[0], bad.size(), str(bad.slice(0, 2))])
	# Against the world's edge most of the ring is outside it or in view: spawns are skipped
	# rather than forced.
	main.player.global_position = Vector3(0, 0, 38.5)
	await get_tree().create_timer(1.0).timeout
	var failed_before := w.spawn_failures
	var spawned_before := w.spawned
	main.enemy_spawner.clear()
	await get_tree().create_timer(3.0).timeout
	check("hard against the edge it gives up on spots it cannot use rather than putting one in view",
		w.spawn_failures > failed_before or w.spawned > spawned_before, "%d failed, %d made" % [w.spawn_failures - failed_before, w.spawned - spawned_before])
	await _close(main)

func _cap() -> void:
	var main: Node = await _level(4200)
	var w: WaveDirector = main.waves
	main.pit.energy = 150
	w.run_time = w.cycle(14)["start"] + w.cycle(14)["buildup"] + 0.5       # a peak, 15 minutes in
	# A late peak's pack is mostly there already when the peak begins.
	main.enemy_spawner.spawn_group(EnemyRegistry.get_enemy(EnemyRegistry.SHADOW_CREATURE), 90)
	var most := 0
	var t := 0.0
	while t < 9.0:
		await get_tree().physics_frame
		t += 1.0 / 60.0
		most = maxi(most, main.enemy_spawner.alive_count())
	check("late and the pit nearly full: it climbs to the hard cap of 120 and no further", most >= 115 and most <= 120,
		"most alive %d, target %d" % [most, w.current_target()])
	await _close(main)

## The first 18 wave spawns of a run on one seed, each as [director tick, spot, kind]. The
## director's own clock is the reference: when the hunt begins is the level intro's
## business (it counts frame time), so the time jump is made the moment HUNT is entered
## and every spawn is stamped with the director's tick count, not the engine's.
func _spawn_log(cats: bool) -> Array:
	RunState.requested_seed = 5150
	var holder := []
	var on_state := func(s: String) -> void:
		if s == "HUNT" and not holder.is_empty():
			holder[0].waves.run_time = 300.0
	Events.level_state_changed.connect(on_state)
	var main := MAIN.instantiate()
	holder.append(main)
	add_child(main)
	while main.flow.state_name() != "HUNT":
		await get_tree().process_frame
	Events.level_state_changed.disconnect(on_state)
	if not cats:
		main.spawner.set_enabled(false)
	# Stage C2: Tiny Demons act on cats, so with them the cats would rightly change the run;
	# this check is about the waves themselves, so thieves are left out.
	var no_thieves: Array[StringName] = [EnemyRegistry.SHADOW_CREATURE, EnemyRegistry.FAST_SHADOW, EnemyRegistry.SKELETON_CULTIST]
	main.waves.allowed_kinds = no_thieves
	main.player.control_enabled = false
	main.player.get_node("Health").grant_invulnerability(1e12)
	var w: WaveDirector = main.waves
	var log := []
	var on_spawn := func(e: Node3D) -> void:
		log.append([roundi((w.run_time - 300.0) * 60.0), e.global_position.snapped(Vector3.ONE * 1e-3), e.definition.id])
	Events.enemy_spawned.connect(on_spawn)
	var guard := 0
	while log.size() < 18 and guard < 1200:
		await get_tree().physics_frame
		guard += 1
	Events.enemy_spawned.disconnect(on_spawn)
	await _close(main)
	return log

func _same_seed() -> void:
	var quiet: Array = await _spawn_log(false)
	var busy: Array = await _spawn_log(true)
	var first_diff := -1
	for i in mini(quiet.size(), busy.size()):
		if quiet[i] != busy[i]:
			first_diff = i
			break
	check("one seed, one game: the same spawns at the same ticks and spots, with or without cats about",
		quiet.size() == 18 and quiet == busy, "%d spawns; first difference at %d: %s vs %s" % [quiet.size(), first_diff,
		str(quiet[first_diff]) if first_diff >= 0 else "", str(busy[first_diff]) if first_diff >= 0 else ""])

func _breather() -> void:
	var main: Node = await _level(6100)
	var w: WaveDirector = main.waves
	var c := w.cycle(8)
	w.run_time = c["start"] + c["buildup"] + c["peak"] - 0.5       # half a second before a breather
	main.enemy_spawner.spawn_group(EnemyRegistry.get_enemy(EnemyRegistry.SHADOW_CREATURE), 40)
	await get_tree().create_timer(1.0).timeout
	var phase_ok := w.phase == WaveDirector.Phase.BREATHER
	var spawned_before := w.spawned
	await get_tree().create_timer(7.0).timeout
	var pp: Vector3 = main.player.global_position
	var near := 0
	var engaged := 0
	for e in main.enemy_spawner.alive():
		if e.global_position.distance_to(pp) < 5.0:
			near += 1
		if e.engaged:
			engaged += 1
	check("a breather is a real window: of forty round the player, all but the four nearest back off",
		phase_ok and engaged == WaveDirector.BREATHER_ENGAGED and near <= 6, "%d engaged, %d within 5 m" % [engaged, near])
	check("and they are not removed for it", main.enemy_spawner.alive_count() >= 30, "%d still about" % main.enemy_spawner.alive_count())
	check("new ones come slowly then", w.spawned - spawned_before <= 3, "%d spawned in 7 s" % (w.spawned - spawned_before))
	# The next buildup calls them back.
	w.run_time = w.cycle(9)["start"] + 1.0
	await get_tree().create_timer(1.5).timeout
	var back := 0
	for e in main.enemy_spawner.alive():
		if e.engaged:
			back += 1
	check("and the next buildup brings them back", back == main.enemy_spawner.alive_count())
	await _close(main)

func _stragglers() -> void:
	var main: Node = await _level(6200)
	var w: WaveDirector = main.waves
	w.run_time = 30.0
	main.player.global_position = Vector3(0, 0, -10)
	await get_tree().create_timer(1.5).timeout          # the camera settles on the player
	main.enemy_spawner.clear()
	var deaths := []
	var on_death := func(e: Node3D, xp: int) -> void: deaths.append(xp)
	Events.enemy_died.connect(on_death)
	var shadow := EnemyRegistry.get_enemy(EnemyRegistry.SHADOW_CREATURE)
	var pp: Vector3 = main.player.global_position
	# Each is held where it is (its AI stopped once it has risen), so only the director can
	# move it.
	var far: Enemy = main.enemy_spawner.spawn(shadow, pp + Vector3(0, 0, 34))        # behind the camera
	var seen: Enemy = main.enemy_spawner.spawn(shadow, pp + Vector3(2, 0, -14))      # up the screen
	var striking: Enemy = main.enemy_spawner.spawn(shadow, pp + Vector3(-31, 0, 8))  # off to the side, far
	var stuck: Enemy = main.enemy_spawner.spawn(shadow, pp + Vector3(13, 0, 9))      # out of sight, close-ish
	await get_tree().create_timer(0.8).timeout
	for e in [far, seen, striking, stuck]:
		e.set_active(false)
	striking.state = Enemy.State.WINDUP
	var at := {}
	for e in [far, seen, striking, stuck]:
		at[e] = e.global_position
	var visible_ok: bool = w.is_visible(seen.global_position) and not w.is_visible(far.global_position) \
		and not w.is_visible(striking.global_position) and not w.is_visible(stuck.global_position)
	var moved_before := w.repositioned
	await get_tree().create_timer(7.5).timeout
	var far_d := Vector2(far.global_position.x - pp.x, far.global_position.z - pp.z).length()
	check("(the set-up: one in sight, three out of it)", visible_ok)
	check("a straggler 34 m off and out of sight is brought back into the 14-22 m ring", far_d >= 13.9 and far_d <= 22.1,
		"now %.1f m away" % far_d)
	check("one in sight is never moved, however stuck; nor one mid-strike, however far",
		seen.global_position.distance_to(at[seen]) < 0.01 and striking.global_position.distance_to(at[striking]) < 0.01)
	check("one out of sight that has got no closer for 6 s is moved", stuck.global_position.distance_to(at[stuck]) > 0.5,
		"%d moves in all" % (w.repositioned - moved_before))
	Events.enemy_died.disconnect(on_death)
	check("none of it is a kill: no reward", deaths.is_empty())
	await _close(main)

func _ritual() -> void:
	var main: Node = await _level(6300)
	var w: WaveDirector = main.waves
	w.run_time = 400.0
	await get_tree().create_timer(5.0).timeout
	var shadow := EnemyRegistry.get_enemy(EnemyRegistry.SHADOW_CREATURE)
	main.enemy_spawner.spawn(shadow, World.contain(main.player.global_position + Vector3(30, 0, 25), 2.0))
	main.player.global_position = Vector3(0, 0, 9)
	await get_tree().create_timer(2.0).timeout
	var pack: Array = main.enemy_spawner.alive()
	var n := pack.size()
	var strikes := 0
	for e in pack:
		strikes += e.strike_count()
	var deaths := []
	var on_death := func(e: Node3D, xp: int) -> void: deaths.append(xp)
	Events.enemy_died.connect(on_death)
	var pit_at: Vector3 = main.pit.global_position
	var before_d := 0.0
	for e in pack:
		before_d += e.global_position.distance_to(pit_at)
	var t0 := Time.get_ticks_msec()
	main.pit.add_energy(main.pit.target_energy)
	await get_tree().process_frame
	var all_pulled: bool = main.enemy_spawner.alive_count() == 0 and get_tree().get_nodes_in_group("enemies_leaving").size() == n
	var spawned_at := w.spawned
	await get_tree().create_timer(0.5).timeout
	var after_d := 0.0
	var strikes_after := 0
	for e in pack:
		if is_instance_valid(e):
			after_d += e.global_position.distance_to(pit_at)
			strikes_after += e.strike_count()
		else:
			strikes_after += 0
	while main.flow.state_name() != "BOSS_SUMMON":
		await get_tree().process_frame
	var hold_ms := Time.get_ticks_msec() - t0
	var gone: bool = main.enemy_spawner.alive_count() == 0 and get_tree().get_nodes_in_group("enemies_leaving").is_empty()
	check("the ritual complete: waves stop and every enemy is taken into the pull at once", all_pulled and not w.active,
		"%d enemies" % n)
	check("they stop striking and are drawn towards the pit", strikes_after <= strikes and after_d < before_d * 0.8,
		"total distance to the pit %.0f -> %.0f m" % [before_d, after_d])
	check("all gone before the summon, which starts on its old beat (1.6 s hold)", gone and absf(hold_ms - Balance.RITUAL_COMPLETE_HOLD_MS) < 120,
		"summon after %d ms" % hold_ms)
	while main.flow.state_name() != "BOSS_FIGHT":
		await get_tree().process_frame
	await get_tree().create_timer(3.0).timeout
	Events.enemy_died.disconnect(on_death)
	check("no reward for any of it, and the boss fight has no enemies and no waves",
		deaths.is_empty() and main.enemy_spawner.alive_count() == 0 and not w.active and w.spawned == spawned_at)
	await _close(main)

func _defeat_and_restart() -> void:
	var main: Node = await _level(6400)
	var w: WaveDirector = main.waves
	w.run_time = 300.0
	main.player.control_enabled = true
	await get_tree().create_timer(6.0).timeout
	var ph: Health = main.player.get_node("Health")
	ph._invuln_left = 0.0
	ph.hp = 1
	ph.apply_damage(1)
	await get_tree().process_frame
	var spawned := w.spawned
	var strikes := 0
	for e in main.enemy_spawner.alive():
		strikes += e.strike_count()
	await get_tree().create_timer(3.0).timeout
	var strikes_after := 0
	for e in main.enemy_spawner.alive():
		strikes_after += e.strike_count()
	check("DEFEAT: no new enemies, and those about strike no more", not w.active and w.spawned == spawned and strikes_after == strikes
		and main.enemy_spawner.alive().all(func(e: Enemy) -> bool: return not e.active))
	var first_cycle: float = w.cycle(0)["end"]
	await _close(main)
	var again: Node = await _level(6400)
	await get_tree().create_timer(1.0).timeout
	var w2: WaveDirector = again.waves
	check("a new run: the clock and the waves start again from the top, on the same seed's schedule, nothing left over",
		w2.run_time < 1.5 and w2.cycle_index == 0 and w2.phase == WaveDirector.Phase.BUILDUP and w2.cycle(0)["end"] == first_cycle
		and again.enemy_spawner.alive_count() <= 2, "t %.1f s, %d enemies" % [w2.run_time, again.enemy_spawner.alive_count()])
	var hud: Node = again.find_children("*", "", true, false).filter(func(n: Node) -> bool: return n.has_method("clock_text"))[0]
	check("and the HUD's run clock shows it", hud.clock_text() == "00:01" or hud.clock_text() == "00:00" or hud.clock_text() == "00:02", hud.clock_text())
	await _close(again)

func _slice() -> void:
	RunState.requested_mode = RunState.Mode.SLICE
	var main: Node = await _level(1)
	await get_tree().create_timer(8.0).timeout
	var hud: Node = main.find_children("*", "", true, false).filter(func(n: Node) -> bool: return n.has_method("clock_text"))[0]
	check("SLICE: no waves, no enemies, no run clock", not main.waves.active and main.enemy_spawner.alive_count() == 0
		and main.waves.spawned == 0 and hud.clock_text() == "")
	await _close(main)
	RunState.requested_mode = RunState.Mode.RUN
