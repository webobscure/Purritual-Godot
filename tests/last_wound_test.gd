extends Node
## Exercises the actual attack sites. No test manually sets the recap's provenance.
const TRIAL := preload("res://scenes/dev/boss_roster_trial.tscn")
const ENEMY := preload("res://scenes/entities/enemy.tscn")
var main: Node3D
var h: Health
var checks := 0
var failures := 0

func check(label: String, ok: bool) -> void:
	checks += 1
	if not ok: failures += 1
	print("  [%s] %s" % ["PASS" if ok else "FAIL", label])

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()

func _run() -> void:
	var locale := Language.current
	Language._apply("en")
	await _fresh()
	_melee_and_pool()
	await _fresh()
	await _boss(&"veiled_oracle")
	_oracle_victory()
	await _fresh()
	await _boss(&"briar_regent")
	_trample()
	await _fresh()
	await _boss(&"great_one")
	_paw()
	await _fresh()
	await _boss(&"great_one")
	main.flow.debug_damage_boss(100000)
	var clean = main.flow.terminal_snapshot()
	check("fresh victory can truthfully report no accepted hits", clean != null and clean.last_wound == &"" and clean.last_attacker == &"")
	await _fresh()
	h.apply_damage(h.hp)
	var unknown = main.flow.terminal_snapshot()
	check("unannotated, lethal damage is not attributed to the previous run", unknown != null and unknown.last_wound == &"unattributed" and unknown.last_attacker == &"")
	Language._apply(locale)
	await _dispose()
	print("checks: %d    failures: %d\nRESULT: %s" % [checks, failures, "ALL PASS" if failures == 0 else "FAILURES PRESENT"])
	TestExit.quit(get_tree(), 0 if failures == 0 else 1)

func _dispose() -> void:
	Pause.clear_all()
	HitStop.reset()
	if is_instance_valid(main):
		get_tree().current_scene = self
		main.queue_free()
		while is_instance_valid(main): await get_tree().process_frame

func _fresh() -> void:
	await _dispose()
	RunState.requested_mode = RunState.Mode.RUN
	RunState.requested_seed = 642
	main = TRIAL.instantiate()
	main.process_mode = Node.PROCESS_MODE_PAUSABLE
	get_tree().root.add_child(main)
	get_tree().current_scene = main
	for i in 200:
		if main.flow.state_name() == "HUNT": break
		await get_tree().physics_frame
	main.waves.active = false
	main.enemy_spawner.clear()
	main.spawner.set_enabled(false)
	main.modals.process_mode = Node.PROCESS_MODE_DISABLED
	main.blessing_screen.process_mode = Node.PROCESS_MODE_DISABLED
	main.level_up.process_mode = Node.PROCESS_MODE_DISABLED
	main.player.auto_attack = false
	main.player.set_physics_process(false)
	h = main.player.health
	check("new player binds with no wound or terminal snapshot", main.flow._last_wound == &"" and main.flow.terminal_snapshot() == null)
	h.invulnerable_ms = 0

func _enemy(id: StringName, away: Vector3) -> Enemy:
	var e := ENEMY.instantiate() as Enemy
	e.definition = EnemyRegistry.get_enemy(id)
	main.add_child(e)
	e.global_position = main.player.global_position + away
	e.set_physics_process(false)
	e._find_player()
	return e

func _matches(source: StringName, kind: StringName) -> bool:
	return main.flow._last_attacker == source and main.flow._last_wound == kind

func _melee_and_pool() -> void:
	var e := _enemy(EnemyRegistry.SHADOW_CREATURE, Vector3.RIGHT * 0.6)
	var fast := _enemy(EnemyRegistry.FAST_SHADOW, Vector3.RIGHT * 0.5)
	var before := h.hp
	e._begin(&"melee", Vector3.LEFT)
	e._release()
	check("actual melee contact records the attacking kind and move", h.hp == before-1 and _matches(EnemyRegistry.SHADOW_CREATURE, &"melee"))
	h.grant_invulnerability(500)
	fast._begin(&"lunge", Vector3.LEFT)
	fast._release()
	fast._physics_process(1.0/60)
	check("blocked real lunge, zero damage and healing preserve the last accepted wound", fast.last_strike == "blocked" and not h.apply_damage(0) and _matches(EnemyRegistry.SHADOW_CREATURE, &"melee"))
	h.heal(1)
	check("heal is not a wound", h.hp == before and _matches(EnemyRegistry.SHADOW_CREATURE, &"melee"))
	h._physics_process(0.6)
	fast._begin(&"lunge", Vector3.LEFT)
	fast._release()
	fast._physics_process(1.0/60)
	check("a movement hit is a lunge, not a generic melee strike", h.hp == before-1 and _matches(EnemyRegistry.FAST_SHADOW, &"lunge"))
	var pool := EnemyProjectiles.of(get_tree())
	var p: Vector3 = main.player.global_position
	# A stale shot and a shot landing during an artificial paused callback still obey
	# Health's old rules; neither belongs in this run's record.
	pool.fire(p, Vector3.LEFT, 0, 1, 0.2, 1, null, &"", RunState.run_number-1)
	pool._physics_process(0.01)
	check("previous-run accepted projectile cannot replace a live wound", h.hp == before-2 and _matches(EnemyRegistry.FAST_SHADOW, &"lunge"))
	Pause.request(&"wound_test")
	h.apply_damage(1)
	Pause.release(&"wound_test")
	check("pause callbacks cannot replace the last gameplay wound", _matches(EnemyRegistry.FAST_SHADOW, &"lunge"))
	h.apply_damage(1)
	check("an unannotated real wound clears a previously known attacker", _matches(&"", &"unattributed"))
	h.heal(h.max_hp)
	# Expired shot at slot 0; a different, real skeleton shot enters slot 1, then
	# compacts into 0. Its source is already freed by the time the bolt reaches us.
	pool.fire(p+Vector3.RIGHT*3, Vector3.RIGHT, 0, 0.001, 0.2, 1, fast, EnemyRegistry.FAST_SHADOW, RunState.run_number)
	var skel := _enemy(EnemyRegistry.SKELETON_CULTIST, Vector3.RIGHT * 3)
	skel._begin(&"ranged", Vector3.LEFT)
	skel._release()
	check("real ranged release filled the second projectile slot", skel.shots == 1 and pool.count() == 2)
	skel.free()
	pool._physics_process(0.01)
	check("swap removal compacted the still-flying shot", pool.count() == 1)
	h.hp = 1
	var old_sources := []
	h.damaged.connect(func(_a: int, _left: int, src: Node) -> void: old_sources.append(src == pool))
	for i in 60:
		if main.flow.terminal_snapshot() != null: break
		pool._physics_process(1.0/60)
	var snap = main.flow.terminal_snapshot()
	check("lethal packed shot retains its actual, freed shooter and attack at DEFEAT",
		snap != null and snap.outcome == &"DEFEAT" and snap.last_attacker == EnemyRegistry.SKELETON_CULTIST and snap.last_wound == &"bolt")
	check("legacy source for knockback/HP feedback is unchanged after shooter death", old_sources == [true] and pool.count() == 0)
	if snap != null:
		var ui = main.get_node("RunRecap")
		ui._set_open(true)
		Language._apply("en")
		check("live English recap names both source and move", ui._values[5].text == "Skeleton Cultist\nMagic bolt")
		Language._apply("ru")
		check("same frozen result renders in Russian", ui._values[5].text == "Культист-скелет\nМагический заряд" and snap.last_wound == &"bolt")

func _boss(id: StringName) -> void:
	main.flow.boss_trial_override = id
	main.pit.add_energy(main.pit.target_energy)
	for i in 700:
		if main.flow.state_name() == "BOSS_FIGHT": break
		await get_tree().physics_frame
	check("trial spawned the real %s encounter" % id, main.flow.state_name() == "BOSS_FIGHT" and main.flow.selected_boss_id() == id)
	main.flow.boss.set_physics_process(false)
	main.flow.boss._target = main.player
	HitStop.reset()

func _oracle_victory() -> void:
	var b = main.flow.boss
	var hp := h.hp
	main.player.global_position = b.global_position + Vector3.RIGHT * 2.5
	b._begin_pulse()
	b._release()
	check("landed Oracle disc reports its actual committed pattern", h.hp == hp - Balance.ORACLE_DAMAGE and _matches(&"veiled_oracle", &"disc"))
	b._physics_process(Balance.ORACLE_ACTIVE_S + 0.01)
	b._physics_process(b._left + 0.01)
	main.player.global_position = b.global_position + Vector3.RIGHT * 5.2
	b._begin_pulse()
	b._release()
	check("landed annulus differs from the preceding disc", h.hp == hp - 2*Balance.ORACLE_DAMAGE and _matches(&"veiled_oracle", &"ring"))
	main.flow.debug_damage_boss(100000)
	var snap = main.flow.terminal_snapshot()
	check("victory remembers the last wound even when it was not lethal", snap != null and snap.outcome == &"VICTORY" and snap.last_wound == &"ring")
	check("even an accepted post-victory hit cannot rewrite the frozen result", h.apply_damage(1) and snap != null and snap.last_wound == &"ring" and _matches(&"veiled_oracle", &"ring"))

func _trample() -> void:
	var b = main.flow.boss
	b.global_position = Vector3.ZERO
	main.player.global_position = Vector3.RIGHT * 2.6
	h.hp = 1
	b._begin_charge()
	b._physics_process(b._left+0.001)
	for i in 80:
		if main.flow.terminal_snapshot() != null: break
		b._physics_process(1.0/60)
	var s = main.flow.terminal_snapshot()
	check("the Regent's swept charge is a lethal trample, not a paw swipe", s != null and s.last_attacker == &"briar_regent" and s.last_wound == &"trample")

func _paw() -> void:
	var b = main.flow.boss
	h.hp = 1
	b.hitbox.open()
	b.hitbox._try_hit(main.player)
	var s = main.flow.terminal_snapshot()
	check("the actual Great One hitbox attributes a lethal paw contact", s != null and s.last_attacker == &"great_one" and s.last_wound == &"paw")
