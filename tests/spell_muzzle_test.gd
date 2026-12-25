extends "res://tests/ritual_cast_integration_test.gd"
## Main-stage tests: the live GPU inputs, actual pooled mesh/flash and legacy hit tick.
const CAT := preload("res://scenes/entities/cat.tscn")

func _run() -> void:
	print("=== SPELL MUZZLES / ACTUAL PLAYER ===")
	await _start()
	await _manual()
	await _bolts()
	await _carry_and_death()
	await _dispose()
	print("checks: %d    failures: %d\nRESULT: %s" % [checks, failures, "ALL PASS" if failures == 0 else "FAILURES PRESENT"])
	TestExit.quit(get_tree(), 0 if failures == 0 else 1)

func _ink_origin() -> Vector3:
	var view: RitualCastView = p.ritual_cast.view
	var local: Vector3 = view.ink.get_shader_parameter("muzzle_local")
	return view.to_global(local)

func _manual() -> void:
	var staff = p._view.ritual_staff
	var view: RitualCastView = p.ritual_cast.view
	var start := p.global_position
	var foe := _dummy(Vector3.FORWARD * 4.1)
	await _tap_mouse(MOUSE_BUTTON_RIGHT, start + Vector3.FORWARD * 4.5)
	check("real RMB starts its seal at the held crystal", view.phase == view.Phase.WINDUP
		and _ink_origin().distance_to(staff.tip_position()) < 0.06 and view.global_position.distance_to(start) < 0.01)
	# Exercise distinct transforms; moving both the camera's actor and the pose must not move the damage cone.
	p.global_position += Vector3.RIGHT * 1.55
	p.model_root.rotation.y += PI * 0.5
	await _ticks(4)
	await get_tree().process_frame
	check("during windup the drawn origin follows the moving caster instead of hanging in world space",
		_ink_origin().distance_to(staff.tip_position()) < 0.10 and _ink_origin().distance_to(start) > 1.0,
		"muzzle-to-crown %.3f m; muzzle-to-start %.3f m" % [_ink_origin().distance_to(staff.tip_position()), _ink_origin().distance_to(start)])
	var release_tip := [Vector3.INF]
	p.ritual_cast.gesture_release.connect(func() -> void: release_tip[0] = staff.tip_position(), CONNECT_ONE_SHOT)
	for i in 30:
		if view.phase == view.Phase.RELEASED: break
		await _ticks(1)
	var released := _ink_origin()
	check("actual release snapshots source while outer fan and one 16-HP hit stay at locked footprint",
		view.phase == view.Phase.RELEASED and released.distance_to(release_tip[0]) < 0.07
		and view.global_position.distance_to(start) < 0.01 and _hits(foe, 16) == 1)
	p.global_position += Vector3.BACK * 1.5
	await _ticks(4)
	check("after release the ink does not rubber-band with the caster", _ink_origin().distance_to(released) < 0.0001)
	await _start()

func _fx_at(point: Vector3) -> bool:
	var fx := get_tree().get_first_node_in_group("effects")
	for slot in fx._emitters:
		var n: GPUParticles3D = slot["node"]
		if slot["serial"] == fx._serial and n.global_position.distance_to(point) < 0.001:
			return true
	return false

func _bolts() -> void:
	var target := _dummy(Vector3.FORWARD * 5.5)
	var far := _dummy(Vector3.RIGHT * 7.0)
	var fx := get_tree().get_first_node_in_group("effects")
	RunState.upgrades.take(UpgradeRegistry.get_upgrade(UpgradeRegistry.SPIRIT_BOLT))
	var bolt := p.weapons.weapon(UpgradeRegistry.SPIRIT_BOLT) as Node
	var start_casts: int = fx.casts
	for i in 120:
		if bolt.in_flight() > 0: break
		await _ticks(1)
	check("equipped level-one upgrade really launches a single automatic volley", bolt.in_flight() == 1 and bolt.fired == 1 and fx.casts == start_casts + 1)
	if bolt.in_flight() != 1: return
	var b: Dictionary = bolt._bolts[0]
	var mesh: MeshInstance3D = b["node"]
	var muzzle := mesh.global_position
	var staff = p._view.ritual_staff
	var old_origin := p.global_position + Vector3.UP * 1.3
	check("visible bolt starts exactly with its one pooled flash at the held crown, not hood axis",
		muzzle.distance_to(staff.tip_position()) < 0.045 and _fx_at(muzzle) and muzzle.distance_to(old_origin) > 0.25
		and not mesh.get_node("Tail").visible and b["target"] == target and (b["pos"] as Vector3).distance_to(old_origin) < 0.002)
	var aim := (target.global_position + Vector3.UP * 0.6 - old_origin).normalized()
	var expected_ticks := ceili((5.5 - target.definition.body_radius() - bolt.HIT_SLACK) /
		(Vector2(aim.x, aim.z).length() * bolt.SPEED / Engine.physics_ticks_per_second))
	var ticks := 0
	var joined := false
	while bolt.in_flight() and ticks < 80:
		await _ticks(1)
		ticks += 1
		if ticks >= 10 and bolt.in_flight() == 1:
			var body: Dictionary = bolt._bolts[0]
			joined = joined or mesh.global_position.distance_to(body["pos"]) < 0.001 and mesh.get_node("Tail").visible
	check("one mesh+tail rejoins existing flight and contacts on exact old simulated tick", joined
		and ticks == expected_ticks and _hits(target, 10) == 1 and far.health.hp == 100 and not mesh.visible,
		"hit tick %d, old tick %d" % [ticks, expected_ticks])
	# At close range the visual must join even earlier, before collision. Level 3 really has two targets.
	for i in 2: RunState.upgrades.take(UpgradeRegistry.get_upgrade(UpgradeRegistry.SPIRIT_BOLT))
	target.global_position = p.global_position + Vector3.FORWARD * 1.4
	bolt._timer = 0.0
	for i in 4:
		if bolt.in_flight() == 2: break
		await _ticks(1)
	check("level-three two-shot volley uses the same crown for distinct actual targets", bolt.in_flight() == 2
		and bolt._bolts[0]["target"] == target and bolt._bolts[1]["target"] == far
		and bolt._bolts[0]["node"].global_position.distance_to(bolt._bolts[1]["node"].global_position) < 0.001
		and float(bolt._bolts[0]["join_s"]) < bolt.LAUNCH_BLEND_S)
	for i in 60:
		if not bolt.in_flight(): break
		await _ticks(1)
	check("both real upgrade hits land once for 14, with no second phantom projectile",
		_hits(target, 14) == 1 and _hits(far, 14) == 1 and bolt.hits == 3)
	await _start()

func _carry_and_death() -> void:
	main.modals.process_mode = Node.PROCESS_MODE_DISABLED
	main.level_up.process_mode = Node.PROCESS_MODE_DISABLED
	main.blessing_screen.process_mode = Node.PROCESS_MODE_DISABLED
	var cat: Node3D = CAT.instantiate()
	cat.definition = CatRegistry.get_species(CatRegistry.NORMAL)
	main.add_child(cat)
	cat.global_position = p.global_position + Vector3.RIGHT * 0.70
	cat.state = cat.State.TIRED
	cat._tired_ms = 100000.0
	cat.set_physics_process(false)
	await _ticks(2)
	await _tap_key(KEY_E)
	for i in 90:
		if p.is_carrying(): break
		await _ticks(1)
	await _ticks(8)
	var staff = p._view.ritual_staff
	await _tap_key(KEY_C)
	var source := _ink_origin()
	var cuff: Vector3 = p.model_root.to_local(source)
	check("physical E carry + C charge inscribes a sign beside the sleeve, away from the hidden staff/cat/hood",
		p._carried_cat == cat and not staff.visible and p.ritual_cast.pending and cuff.x >= 0.475 and cuff.y <= 1.05
		and source.distance_to(p.spell_muzzle_position()) < 0.06)
	var foe := _dummy(Vector3.FORWARD * 8.0)
	RunState.upgrades.take(UpgradeRegistry.get_upgrade(UpgradeRegistry.SPIRIT_BOLT))
	var bolt := p.weapons.weapon(UpgradeRegistry.SPIRIT_BOLT) as Node
	bolt._timer = 0.0
	for i in 4:
		if bolt.in_flight() > 0: break
		await _ticks(1)
	check("automatic bolt also uses cuff while carrying, never resurrects the staff",
		bolt.in_flight() == 1 and not staff.visible and bolt._bolts[0]["node"].global_position.distance_to(p.spell_muzzle_position()) < 0.07
		and foe.health.hp == 100)
	p.health.apply_damage(p.health.max_hp + 1)
	await _ticks(3)
	check("death clears charge and pooled shot without a late hit", not p.ritual_cast.view.visible and not p.ritual_cast.pending
		and bolt.in_flight() == 0 and foe.health.hp == 100)
	await _start()
	await _tap_key(KEY_C)
	RunState.begin_run(RunState.Mode.RUN, 643)
	check("new run cancels old windup; no visible stale release", not p.ritual_cast.pending
		and not p.ritual_cast.view.active and p.ritual_cast.is_available())
