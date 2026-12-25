extends "res://tests/spectral_leash_test.gd"
## Stage D5-A — readability: the catch indicator, the TIRED cue, the catch's wind-up and
## outcome feedback, and the Spectral Decoy's retarget and expiry feedback.
##
## Everything here is presentation, so the checks are of two kinds: that what is shown
## agrees, frame by frame, with what the gameplay code itself decides (never a copy of its
## rules), and that the gameplay numbers it sits on did not move.

func _ready() -> void:
	print("=== READABILITY (D5-A) ===")
	Events.offering_made.connect(func(o: Dictionary) -> void: made.append(o))
	await _indicator()
	await _tired()
	await _catch_lifecycle()
	await _decoy()
	await _end()
	print("checks: %d    failures: %d\nRESULT: %s" % [checks, failures, "ALL PASS" if failures == 0 else "FAILURES PRESENT"])
	TestExit.quit(get_tree(), 0 if failures == 0 else 1)

func _feedback() -> CatchFeedback:
	return main.player.get_node("CatchFeedback") as CatchFeedback

## What the interact key would catch right now, by the catch's own code.
func _rule() -> Node3D:
	var p: Node3D = main.player
	if p.is_carrying() or not p.control_enabled or not p.health.is_alive(): return null
	var t: Node3D = p._nearest_catchable()
	return t if t != null and t.can_be_caught() else null

func _indicator() -> void:
	await _start()
	main.player.auto_attack = false
	var fb := _feedback()
	check("the player carries one CatchFeedback", fb != null)
	var home := Vector3(0, 0, 9)
	main.player.global_position = home
	var reach := RunState.value(RunState.CATCH_RANGE)
	var near := _cat(CatRegistry.NORMAL, home + Vector3(0, 0, -reach * 0.6))
	var nearer := _cat(CatRegistry.FAT, home + Vector3(reach * 0.3, 0, 0))
	var far := _cat(CatRegistry.BLACK, home + Vector3(0, 0, reach * 1.5))
	await _ticks(2)
	await get_tree().process_frame
	check("ring under the cat the catch would take: the nearest in reach",
		fb.indicator_target() == nearer and _rule() == nearer)
	nearer.global_position = home + Vector3(reach * 2.0, 0, 0)
	await get_tree().process_frame
	check("a cat leaving reach loses the ring to the next", fb.indicator_target() == near)
	near.global_position = home + Vector3(0, 0, -reach * 1.02)
	await get_tree().process_frame
	check("no cat in reach: no ring", fb.indicator_target() == null and _rule() == null)
	var ghost := _cat(CatRegistry.GHOST, home + Vector3(0, 0, -reach * 0.4))
	ghost.abilities[0]._set_ethereal(true)
	await get_tree().process_frame
	check("an ethereal Ghost in reach (cannot be caught) gets no ring", fb.indicator_target() == null and not ghost.can_be_caught())
	ghost.abilities[0]._set_ethereal(false)
	await get_tree().process_frame
	check("solid again: the ring returns", fb.indicator_target() == ghost)
	main.player.control_enabled = false
	await get_tree().process_frame
	check("no control (a cinematic): no ring", fb.indicator_target() == null)
	main.player.control_enabled = true
	# Frame by frame, with the cats running about: the ring never disagrees with the rule.
	for c in [near, nearer, far, ghost]:
		c.set_physics_process(true)
		c._tired_ms = 0.0
		c.state = c.State.IDLE
	var disagree := 0
	var shown := 0
	for i in 240:
		await get_tree().process_frame
		main.player.global_position = home + Vector3(sin(i * 0.05) * 2.0, 0, cos(i * 0.04) * 2.0)
		await get_tree().process_frame
		# Read both from the same moment: the feedback's own update, then the rule.
		fb._process(0.0)
		if fb.indicator_target() != _rule(): disagree += 1
		if fb.indicator_target() != null: shown += 1
	check("240 frames of running cats: the ring always matches the rule", disagree == 0,
		"disagreed %d, ring shown on %d frames" % [disagree, shown])

func _tired() -> void:
	await _start()
	var c := _cat(CatRegistry.FAT, Vector3(2, 0, 8))
	c.set_physics_process(true)
	await _ticks(3)
	var view: CatPresentation = c.presentation()
	check("TIRED shows the tired pool", c.is_tired() and view.shows_tired())
	check("…over the tired clip", (view.active_view() as CatModelView).current_pose() == CatPose.TIRED)
	var speed: float = c.flee_speed
	c.state = c.State.FLEE
	c._tired_ms = 0.0
	await _ticks(3)
	check("leaving TIRED hides it", not view.shows_tired())
	check("no movement number changed by the cue", is_equal_approx(c.flee_speed, speed))
	c.state = c.State.TIRED
	c._tired_ms = 100000.0
	await _ticks(3)
	check("tired again: shown again, one pool node", view.shows_tired() and view.find_children("TiredPool", "", true, false).size() == 1)

func _catch_lifecycle() -> void:
	await _start()
	main.player.auto_attack = false
	var fb := _feedback()
	var p: Node3D = main.player
	var home := Vector3(0, 0, 9)
	p.global_position = home
	var started := []
	var resolved := []
	p.catch_started.connect(func(t: Node3D, ms: float) -> void: started.append([t, ms]))
	p.catch_resolved.connect(func(t: Node3D, o: StringName) -> void: resolved.append([t, o]))

	# caught
	var c := _cat(CatRegistry.GOLDEN, home + Vector3(0, 0, -1.0))
	await get_tree().process_frame
	p._try_catch()
	await get_tree().process_frame
	check("wind-up starts on the target with the catch's own time",
		started.size() == 1 and started[0][0] == c and is_equal_approx(started[0][1], p.catch_windup_ms(c)) and fb.is_winding())
	check("no candidate ring during the wind-up", fb.indicator_target() == null)
	for i in 80:
		await get_tree().physics_frame
		if not resolved.is_empty(): break
	await get_tree().process_frame
	check("success: caught, shown, carried", resolved.size() == 1 and resolved[0][1] == &"caught" and fb.last_outcome == &"caught"
		and fb.is_flashing() and not fb.is_winding() and p.is_carrying())
	await _ticks(30)
	check("the success flash ends by itself", not fb.is_flashing())
	p._throw_cat()
	await _ticks(60)

	# out of range
	var r := _cat(CatRegistry.FAT, home + Vector3(0, 0, -1.0))
	p.global_position = home
	await get_tree().process_frame
	p._try_catch()
	r.global_position = home + Vector3(6, 0, 0)
	for i in 80:
		await get_tree().physics_frame
		if resolved.size() == 2: break
	check("out of range during the wind-up: reported as such", resolved.size() == 2 and resolved[1][1] == &"out_of_range" and not p.is_carrying())
	r.queue_free()

	# escaped
	var g := _cat(CatRegistry.GHOST, home + Vector3(0, 0, -1.0))
	await get_tree().process_frame
	p._try_catch()
	g.abilities[0]._set_ethereal(true)
	for i in 120:
		await get_tree().physics_frame
		if resolved.size() == 3: break
	check("a Ghost phasing during the wind-up: escaped", resolved.size() == 3 and resolved[2][1] == &"escaped")
	g.queue_free()

	# lost: the target is gone before the wind-up ends
	var l := _cat(CatRegistry.NORMAL, home + Vector3(0, 0, -1.0))
	await get_tree().process_frame
	p._try_catch()
	l.free()
	for i in 60:
		await get_tree().physics_frame
		if resolved.size() == 4: break
	check("the target vanishing: lost, no error", resolved.size() == 4 and resolved[3][1] == &"lost" and not fb.is_winding())

	# nothing in reach, mashed: shown each time, sounded once
	AudioManager.stop_all()
	var before := resolved.size()
	for i in 10:
		p._try_catch()
	check("pressing with nothing in reach: no_target each press", resolved.size() == before + 10 and resolved[-1][1] == &"no_target")
	check("…but the miss tone plays at most once", AudioManager.instances("catch_miss") <= 1)

	# the feedback holds no per-attempt nodes
	var nodes := get_tree().get_node_count()
	for i in 20:
		p._try_catch()
		await get_tree().process_frame
	check("twenty attempts add no nodes", get_tree().get_node_count() == nodes)

	# interrupted: the player dies mid wind-up
	var d := _cat(CatRegistry.GOLDEN, home + Vector3(0, 0, -1.0))
	await get_tree().process_frame
	p._try_catch()
	before = resolved.size()
	p.health.invulnerable_ms = 0.0
	p._on_died()
	check("dying mid wind-up: interrupted", resolved.size() == before + 1 and resolved[-1][1] == &"interrupted" and not fb.is_winding())
	d.queue_free()

func _decoy() -> void:
	await _start()
	_unlock()
	_offer(CatRegistry.NORMAL)
	_offer(CatRegistry.BLACK, false)
	_offer(CatRegistry.FAT)
	HitStop.reset()
	main.player.auto_attack = false
	var h: RitualHarmonyController = main.harmony
	var pit: Vector3 = main.pit.global_position
	main.player.global_position = pit + Vector3(0, 0, 3)
	var shadows: Array[Enemy] = []
	for at in [Vector3(4.6, 0, 1), Vector3(4.6, 0, -1), Vector3(-4.8, 0, 0)]:
		var e: Enemy = main.enemy_spawner.spawn(EnemyRegistry.get_enemy(EnemyRegistry.SHADOW_CREATURE), pit + at)
		e.state = Enemy.State.CHASE
		e.set_physics_process(false)
		e._find_player()
		shadows.append(e)
	await _ticks(2)
	check("the decoy rises", h.try_activate(Vector2.INF, Vector3.RIGHT))
	h._search_targets()
	for e in shadows: e._view.update(e, 1.0 / 60.0)
	var lured := shadows.filter(func(e: Enemy) -> bool: return e.decoy_target() != null)
	var unlured := shadows.filter(func(e: Enemy) -> bool: return e.decoy_target() == null)
	check("two enemies retarget (the rule's cap)", lured.size() == Balance.DECOY_MAX_TARGETS and unlured.size() == 1)
	check("exactly the retargeted enemies show the thread",
		lured.all(func(e: Enemy) -> bool: return e._view.is_lured_shown())
		and unlured.all(func(e: Enemy) -> bool: return not e._view.is_lured_shown()))
	check("…and the turn reaction", lured.all(func(e: Enemy) -> bool: return e._view._attention > 0.0)
		and unlured.all(func(e: Enemy) -> bool: return is_zero_approx(e._view._attention)))
	for i in 40:
		for e in shadows: e._view.update(e, 1.0 / 60.0)
	# D13-C5: the Shadow Creature is drawn as the Feral, which has no separate eye meshes to
	# flare; where a view has them, they must come back.
	check("the reaction passes and the eyes (where the view has them) come back", lured.all(_reaction_passed))
	check("the thread stays while lured", lured.all(func(e: Enemy) -> bool: return e._view.is_lured_shown()))
	var left_before := h.decoy.left
	h.decoy.tick(0.1)
	check("the decoy's clock is untouched by its look", is_equal_approx(h.decoy.left, left_before - 0.1))
	h.decoy.tick(h.decoy.left)
	for e in shadows: e._view.update(e, 1.0 / 60.0)
	check("expiry: no longer active, references released", not h.decoy.is_active() and h.targets.is_empty()
		and shadows.all(func(e: Enemy) -> bool: return e.decoy_target() == null))
	check("expiry: every thread gone at once", shadows.all(func(e: Enemy) -> bool: return not e._view.is_lured_shown()))
	check("expiry: it fades rather than vanishing", h.decoy.is_fading() and h.decoy.visible)
	await _ticks(30)
	check("…and is gone after the fade", not h.decoy.is_fading() and not h.decoy.visible)
	# Early end by a hit, then a restart while fading: nothing lingers, nothing leaks.
	_offer(CatRegistry.NORMAL)
	_offer(CatRegistry.GOLDEN, false)
	_offer(CatRegistry.FAT)
	HitStop.reset()
	check("raised again", h.try_activate(Vector2.INF, Vector3.RIGHT))
	h._search_targets()
	check("a hit ends it early, threads released", h.decoy.receive_hit(shadows[0]) and h.targets.is_empty())
	for e in shadows: e._view.update(e, 1.0 / 60.0)
	check("…no thread survives the hit", shadows.all(func(e: Enemy) -> bool: return not e._view.is_lured_shown()))
	var nodes_mid := h.decoy.is_fading()
	await _start()
	await _ticks(3)
	check("restart during the fade: clean new clearing, no stray decoy",
		nodes_mid and not main.harmony.decoy.is_active() and not main.harmony.decoy.visible)

## The decoy's turn reaction is over: no attention left, and eyes — the Feral view has none of
## its own (D13-C5) — back to their own material.
func _reaction_passed(e: Enemy) -> bool:
	return is_zero_approx(e._view._attention) and (e._view._eyes.is_empty() or e._view._eyes[0].material_override == e._view._eye_material)
