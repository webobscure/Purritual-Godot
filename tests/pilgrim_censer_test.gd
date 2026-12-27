extends "res://tests/armaments_test.gd"
## Real stage + Health + physical world layer and actor bodies. No synthetic
## damage flow. Tests place isolated actors and remove their AI only.
const C := UpgradeRegistry.PILGRIM_CENSER

func _run() -> void:
	get_window().size = Vector2i(1280,720)
	var d := UpgradeRegistry.get_upgrade(C)
	RunState.begin_run(RunState.Mode.SLICE, 642)
	check("five ranks are registered in 18-card deck and unavailable in SLICE", d.run_only and d.max_level == 5 and UpgradeRegistry.all().has(d) and UpgradeRegistry.all().size() == 18 and not RunState.upgrades.take(d))
	await _start()
	RunState.upgrades.pool = func() -> Array: return [d]
	await _choose_card(C)
	RunState.upgrades.pool = UpgradeRegistry.all
	_quiet()
	var w: Node = p.weapons.weapon(C)
	if not is_instance_valid(w):
		check("Censer installed", false)
	else:
		check("first level installed, later ranks eligible, basic stats unchanged", RunState.upgrades.level_of(C)==1 and RunState.upgrades.is_eligible(d) and RunState.stats.modifiers().is_empty() and p.attack_area.damage == 12)
		await _travel_checks(w)
		await _contact_checks(w)
		await _boss_checks(w)
	await _dispose()
	print("checks: %d    failures: %d\nRESULT: %s" % [checks, failures, "ALL PASS" if failures == 0 else "FAILURES PRESENT"])
	TestExit.quit(get_tree(), 0 if failures == 0 else 1)

func _fresh(w: Node, at := Vector3(0,0,10)) -> void:
	_place_player(at)
	await _ticks(100)
	check("old marks expired before next isolated contact", w.active_count() == 0)

func _first(w: Node, action := "move_right") -> Dictionary:
	var n: int = w.deployments
	Input.action_press(action)
	for i in 45:
		await _ticks(1)
		if w.deployments > n: break
	Input.action_release(action)
	for mark in w.marks:
		if mark.active: return mark
	return {}

func _wall_fixture(at: Vector3, dimensions: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var shape := BoxShape3D.new()
	shape.size = dimensions
	var col := CollisionShape3D.new()
	col.shape = shape
	body.add_child(col)
	main.add_child(body)
	body.global_position = at + Vector3.UP * dimensions.y * 0.5
	return body

func _foe(id: StringName, at: Vector3) -> Enemy:
	var e: Enemy = ENEMY.instantiate()
	e.definition = EnemyRegistry.get_enemy(id)
	main.add_child(e)
	e.global_position = at
	e.state = Enemy.State.CHASE
	e.set_active(true)
	e.set_physics_process(false)
	e.health.max_hp = 100
	e.health.hp = 100
	return e

func _travel_checks(w: Node) -> void:
	check("five glyphs reuse one mesh and no overlap bodies", w.marks.size() == 5 and w.marks.all(func(m: Dictionary) -> bool: return m.node.mesh == w.marks[0].node.mesh) and w.find_children("*", "Area3D", true, false).is_empty())
	await _fresh(w)
	var n: int = w.deployments
	Input.action_press("move_right")
	await _ticks(8)
	Input.action_release("move_right")
	await _ticks(20)
	check("sub-metre walk then standing cannot bank partial charge", w.deployments == n and w.walked == 0.0)
	p.global_position = Vector3(6,0,10)
	await _ticks(8)
	check("ordinary teleport does not paint connecting segments", w.deployments == n)
	p.apply_knockback(p.global_position + Vector3.LEFT, 9.0)
	await _ticks(50)
	check("real involuntary knockback never lays marks", w.deployments == n)
	await _fresh(w)
	var origin := p.global_position
	var wall := _wall_fixture(origin + Vector3.RIGHT * 0.66, Vector3(0.25,2.4,5.0))
	await _ticks(3)
	Input.action_press("move_right")
	await _ticks(110)
	Input.action_release("move_right")
	check("sustained physical wall pushing cannot manufacture distance", p.global_position.distance_to(origin) < 0.7 and w.deployments == n)
	wall.queue_free()
	await _ticks(6)
	await _fresh(w)
	var mark := await _first(w)
	check("one metre of real stock movement produces a world-fixed ember", not mark.is_empty() and absf(Vector3(0,0,10).distance_to(mark.get("at", Vector3.INF)) - 1.0) < .02)
	if not mark.is_empty():
		var ttl: float = mark.life
		Pause.request(&"censer_test")
		await _ticks(30)
		check("pause does not spend the mark's game-time life", mark.life == ttl and mark.node.visible)
		Pause.release(&"censer_test")

func _contact_checks(w: Node) -> void:
	await _fresh(w)
	var mark := await _first(w)
	if mark.is_empty(): return
	var origin: Vector3 = mark.at
	var wall := _wall_fixture(origin + Vector3.BACK * 0.35, Vector3(3.0,2.4,.15))
	await _ticks(3) # physics server observes wall before hostile contact can run
	var e := _foe(&"shadow_creature", origin + Vector3.BACK * 0.82)
	var cat := _cat_at(origin)
	var n: int = w.hits
	await _ticks(6)
	check("physical-only wall blocks contact despite overlapping reach", e.health.hp == 100 and mark.active and w.hits == n, "hp=%d active=%s clear=%s origin=%s target=%s" % [e.health.hp, mark.active, w._clear_line(origin,e.global_position), origin, e.global_position])
	wall.queue_free()
	e.health.grant_invulnerability(350.0)
	await _ticks(5)
	check("rejected Health hit does not consume ember", e.health.hp == 100 and mark.active, "hp=%d active=%s" % [e.health.hp,mark.active])
	for i in 45:
		await _ticks(1)
		if e.health.hp != 100: break
	check("same real target accepts 7 only after i-frames end; cat remains available", e.health.hp == 93 and w.hits == n+1 and not mark.active and cat.is_available())
	e.queue_free()
	cat.queue_free()
	await _fresh(w)
	mark = await _first(w)
	if mark.is_empty(): return
	var front := _foe(&"ruins_sentinel", mark.at + Vector3.BACK * 0.75)
	front.get_node("ModelRoot").rotation.y = 0.0
	await _ticks(4)
	check("real Ruins Sentinel front guard reads ember origin, reducing 7 to 3", front.health.hp == 97 and not mark.active)
	front.queue_free()
	await _fresh(w)
	mark = await _first(w)
	if mark.is_empty(): return
	var back := _foe(&"ruins_sentinel", mark.at + Vector3.BACK * 0.75)
	back.get_node("ModelRoot").rotation.y = PI
	await _ticks(4)
	check("real Ruins Sentinel rear accepts all 7 from ember origin", back.health.hp == 93 and not mark.active)
	back.queue_free()

func _boss_checks(w: Node) -> void:
	await _fresh(w)
	var mark := await _first(w)
	if mark.is_empty(): return
	main.flow.debug_force_summon() # real cinematic transition, fixture skips collecting
	await _ticks(2)
	check("ritual cinematic clears all marks, pending distance and hit windows", w.active_count() == 0 and w.walked == 0.0 and w._target_wait.is_empty())
	for i in 950:
		if main.flow.state_name() == "BOSS_FIGHT": break
		await _ticks(1)
	var boss: Node3D = main.flow.boss
	check("real boss fight reached", is_instance_valid(boss) and main.flow.state_name() == "BOSS_FIGHT")
	if not is_instance_valid(boss): return
	boss.set_physics_process(false)
	var b_radius := Balance.boss_radius_for(boss)
	_place_player(boss.global_position + Vector3.BACK * (b_radius + .48))
	await _ticks(3)
	var hp: int = boss.health.hp
	var n: int = w.hits
	await _first(w)
	await _ticks(5)
	check("walking past real boss body accepts exactly 4 damage", boss.health.hp == hp - 4 and w.hits == n+1)
	boss.set_fight_active(false)
	await _ticks(100)
	_place_player(boss.global_position + Vector3.BACK * (b_radius + .48))
	await _ticks(3)
	var inactive_hp: int = boss.health.hp
	await _first(w)
	await _ticks(5)
	check("inactive boss cannot consume or accept ember", boss.health.hp == inactive_hp and w.active_count() == 1)
	p.health._invuln_left = 0.0
	p.health.apply_damage(1000)
	check("death retires all actual glyphs immediately", w.active_count() == 0 and w.walked == 0.0)
