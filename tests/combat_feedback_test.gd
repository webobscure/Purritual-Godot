extends "res://tests/spectral_leash_test.gd"
## Stage D5-C — combat feedback: what a real hit, a refused hit, a death and the player's
## real damage show; that a crowd of hits stays within the effect and voice budgets; that
## deaths are shown once and leave nothing behind; and that the numbers underneath — damage,
## health, i-frames — are the combat code's, untouched.

func _ready() -> void:
	print("=== COMBAT FEEDBACK (D5-C) ===")
	await _hits()
	await _crowds()
	await _deaths()
	await _player()
	await _weapons()
	await _end()
	print("checks: %d    failures: %d\nRESULT: %s" % [checks, failures, "ALL PASS" if failures == 0 else "FAILURES PRESENT"])
	TestExit.quit(get_tree(), 0 if failures == 0 else 1)

func _fx() -> Node:
	return get_tree().get_first_node_in_group("effects")

func _cf() -> CombatFeedback:
	return _fx().get_node("CombatFeedback") as CombatFeedback

func _foe(at: Vector3) -> Enemy:
	var e: Enemy = main.enemy_spawner.spawn(EnemyRegistry.get_enemy(EnemyRegistry.SHADOW_CREATURE), at)
	e.state = Enemy.State.CHASE
	e._cooldown = 1e9
	e._find_player()
	e.set_physics_process(false)
	return e

func _swing_at(e: Enemy) -> void:
	var p: Node3D = main.player
	var to := e.global_position - p.global_position
	p._attack_cooldown = 0.0
	p._try_attack(atan2(-to.x, -to.z))
	for i in 20:
		await get_tree().physics_frame

func _hits() -> void:
	await _start()
	var p: Node3D = main.player
	p.auto_attack = false
	p.global_position = Vector3(0, 0, 10)
	await _ticks(2)
	check("the level's Effects carries one CombatFeedback", _cf() != null)
	var e := _foe(Vector3(0, 0, 8.7))
	await _ticks(25)
	var hp0: int = e.health.hp
	var sparks0 := _cf().paw_sparks
	AudioManager.stop_all()
	AudioManager.voice_ms_override = 5000     # hold voices so the short knock is still counted after the swing
	await _swing_at(e)
	AudioManager.voice_ms_override = -1
	check("a real paw hit: health drops by exactly the swing's damage", hp0 - e.health.hp == p.attack_area.damage,
		"%d -> %d, damage %d" % [hp0, e.health.hp, p.attack_area.damage])
	check("…and shows: paw sparks, the hit tone", _cf().paw_sparks == sparks0 + 1 and AudioManager.instances("enemy_hit") >= 1)
	# D13-C5: the Shadow Creature is drawn as the Feral; its view reacts with the approved Hit
	# where the old blob flinched.
	check("…and the enemy reacts in its view, not its body (the Feral's Hit)", e._view.pose.state == &"hit")
	# The fixture holds the enemy's own physics still, so its view is stepped here.
	for i in 12: e._view.update(e, 1.0 / 60.0)
	check("the flinch passes", is_zero_approx(e._view._flinch))
	# Refused: the same swing at an enemy whose Health refuses it.
	var hp1: int = e.health.hp
	e.health.grant_invulnerability(1e9)
	var sparks1 := _cf().paw_sparks
	var started1: int = _fx().started
	await _swing_at(e)
	check("a refused hit: no damage, no sparks, no flinch", e.health.hp == hp1 and _cf().paw_sparks == sparks1
		and _fx().started == started1 and is_zero_approx(e._view._flinch))

func _crowds() -> void:
	await _start()
	var fx := _fx()
	main.player.auto_attack = false
	main.player.global_position = Vector3(0, 0, 30)
	await _ticks(2)
	var children: int = fx.get_child_count()
	var particles := get_tree().root.find_children("*", "GPUParticles3D", true, false).size()
	var started: int = fx.started
	var dropped: int = fx.dropped
	for i in 50:
		fx.spark(Vector3(i * 0.2, 0.5, 0), Color.WHITE, Vector3.RIGHT, 0.5, 0)
	check("fifty sparks in one frame: at most the frame budget start", fx.started - started <= fx.FRAME_BUDGET and fx.dropped - dropped >= 40,
		"started %d, dropped %d" % [fx.started - started, fx.dropped - dropped])
	fx.player_hit(Vector3.ZERO)
	check("…but the player being hurt still shows over the budget", fx.started - started == fx.FRAME_BUDGET + 1)
	for i in 30:
		for k in 20: fx.spark(Vector3(k, 0.5, 0), Color.WHITE, Vector3.RIGHT, 0.5, 0)
		await get_tree().process_frame
	check("six hundred sparks later: no emitter, node or particle system was added",
		fx.get_child_count() == children and get_tree().root.find_children("*", "GPUParticles3D", true, false).size() == particles)
	check("never more emitters busy than the pool", fx.active() <= fx.POOL)
	# Thirty enemies struck in the same frame: one sweep, a couple of knocks.
	var foes: Array[Enemy] = []
	for i in 30:
		foes.append(_foe(Vector3(cos(i) * 5.0, 0, 6.0 + sin(i) * 3.0)))
	await _ticks(25)
	AudioManager.stop_all()
	AudioManager.reset_stats()
	for e in foes:
		e.health.apply_damage(1, main.player)
	check("thirty enemies struck at once: at most two hit tones play", AudioManager.instances("enemy_hit") <= 2 and AudioManager.dropped >= 28,
		"playing %d, dropped %d" % [AudioManager.instances("enemy_hit"), AudioManager.dropped])
	check("…and every one of them took its damage", foes.all(func(e: Enemy) -> bool: return e.health.hp == e.health.max_hp - 1))
	# The boss's summon is never cut by the fight.
	AudioManager.stop_all()
	AudioManager.play("boss_summon")
	for i in 20:
		for e in foes:
			if e.health.is_alive(): e.health.apply_damage(1, main.player)
		await get_tree().process_frame
	check("combat sounds never cut CRITICAL audio", AudioManager.playing_events().has("boss_summon")
		and AudioManager.active_voices() <= AudioManager.MAX_VOICES)

func _deaths() -> void:
	await _start()
	main.player.auto_attack = false
	main.player.global_position = Vector3(0, 0, 30)
	await _ticks(2)
	var cf := _cf()
	var nodes := get_tree().get_node_count()
	var foes: Array[Enemy] = []
	for i in 10:
		foes.append(_foe(Vector3(cos(i * 0.6) * 4.0, 0, 8.0 + sin(i * 0.6) * 2.0)))
	await _ticks(25)
	var died := []
	var on_died := func(e: Node3D, _xp: int) -> void: died.append(e)
	Events.enemy_died.connect(on_died)
	var shown := cf.deaths_shown
	for e in foes:
		e.health.apply_damage(e.health.hp, main.player)
	check("ten deaths in one frame: each shown once", cf.deaths_shown == shown + 10 and died.size() == 10)
	check("…at most the ring pool on screen", cf.rings_showing() <= CombatFeedback.DEATH_RINGS)
	foes[0]._on_died()
	foes[0].health.apply_damage(5, main.player)
	check("a second death signal for the same enemy shows nothing", cf.deaths_shown == shown + 10 and died.size() == 10)
	Events.enemy_died.disconnect(on_died)
	check("gameplay removal is not held for the effect: they are gone from the hunt at once",
		foes.all(func(e: Enemy) -> bool: return e.is_dead() and not e.is_in_group("enemies")))
	# D13-C5: each Feral corpse plays its 2.2 s death and goes 0.3 s later (150 ticks); wait
	# for that, no longer than a second past it.
	var waited := 0
	while waited < 210 and get_tree().get_node_count() != nodes:
		await _ticks(1)
		waited += 1
	check("rings gone, enemies freed, no nodes left behind (damage numbers faded, corpses played out)",
		cf.rings_showing() == 0 and foes.all(func(e) -> bool: return not is_instance_valid(e))
		and get_tree().get_node_count() == nodes, "nodes %+d after %d ticks" % [get_tree().get_node_count() - nodes, waited])

func _player() -> void:
	await _start()
	var p: Node3D = main.player
	await _ticks(2)
	var cf := _cf()
	p.health._invuln_left = 0.0
	p.health.max_hp = 100
	p.health.hp = 100
	var e := _foe(p.global_position + Vector3(1.5, 0, 0))
	await _ticks(25)
	var shown := cf.player_hits_shown
	check("a real hit on the player", p.health.apply_damage(2, e))
	check("…its own i-frames, unchanged", p.health.is_invulnerable() and is_equal_approx(p.health._invuln_left, p.health.invulnerable_ms))
	await get_tree().process_frame
	check("…shows: the red edge, the sparks", cf.player_hits_shown == shown + 1 and cf.edge_strength() > 0.0)
	check("a hit during the i-frames is refused and shows nothing",
		not p.health.apply_damage(2, e) and cf.player_hits_shown == shown + 1)
	await _ticks(40)
	check("the edge fades on its own, nothing lingers", is_zero_approx(cf.edge_strength()))
	p.health._invuln_left = 0.0
	p.health.grant_invulnerability(500.0)
	check("a dash's invulnerability refuses the hit: no feedback",
		not p.health.apply_damage(2, e) and cf.player_hits_shown == shown + 1)

func _weapons() -> void:
	await _start()
	var p: Node3D = main.player
	p.auto_attack = false
	p.global_position = Vector3(0, 0, 10)
	RunState.upgrades.take(UpgradeRegistry.get_upgrade(UpgradeRegistry.SPIRIT_BOLT))
	await _ticks(2)
	var bolt = p.weapons.get_node_or_null("SpiritBolt")
	check("the Spirit Bolt is armed", bolt != null)
	var casts: int = _fx().casts
	var sparks: int = _fx().sparks
	var e := _foe(Vector3(0, 0, 5))
	await _ticks(25)
	var hp0: int = e.health.hp
	for i in 180:
		await get_tree().physics_frame
		if bolt.hits > 0: break
	check("a bolt lands: its damage is the weapon's own", bolt.hits > 0 and hp0 - e.health.hp == int(bolt.stats()["damage"]) * bolt.hits)
	check("…a cast flash per volley that left, a strike per bolt that landed",
		_fx().casts > casts and _fx().sparks - sparks >= bolt.hits, "casts %+d, sparks %+d, hits %d" % [_fx().casts - casts, _fx().sparks - sparks, bolt.hits])
	var bolts: Array = bolt.find_children("*", "MeshInstance3D", false, false).filter(func(n: Node) -> bool: return n.name != "Tail")
	check("every bolt mesh carries its tail", not bolts.is_empty()
		and bolts.all(func(n: Node) -> bool: return n.get_node_or_null("Tail") != null))
	# The Orbiting Sigil: its cuts deal its own damage, each shows a spark, nothing else moves.
	await _start()
	p = main.player
	p.auto_attack = false
	p.global_position = Vector3(0, 0, 10)
	RunState.upgrades.take(UpgradeRegistry.get_upgrade(UpgradeRegistry.ORBITING_SIGIL))
	await _ticks(2)
	var sigil = p.weapons.get_node_or_null("OrbitingSigil")
	var r: float = sigil.stats()["radius"]
	var foe := _foe(Vector3(r, 0, 10))
	await _ticks(25)
	var hp1: int = foe.health.hp
	var hits0: int = sigil.hits
	sparks = _fx().sparks
	for i in 240:
		await get_tree().physics_frame
		if sigil.hits >= hits0 + 2: break   # a lap is 2.4 s: one or two passes
	var cuts: int = sigil.hits - hits0
	check("the Sigil cuts: its own damage per cut", cuts >= 1 and hp1 - foe.health.hp == int(sigil.stats()["damage"]) * cuts,
		"cuts %d, damage %d" % [cuts, hp1 - foe.health.hp])
	check("…a spark per cut", _fx().sparks - sparks == cuts)
	foe.free()
	for i in 130:
		await get_tree().physics_frame
	check("…and it still forgets enemies that are gone", sigil._last_hit.is_empty())
