extends "res://tests/spectral_leash_test.gd"
## Real-window captures, production HUD, charge through Pit/Ledger. No human playtest claim.
func _ready() -> void:
	var mode := "ready"
	var capture := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--mode="): mode = arg.get_slice("=", 1)
		if arg.begins_with("--capture="): capture = arg.get_slice("=", 1)
	Events.offering_made.connect(func(o: Dictionary) -> void: made.append(o))
	await _start()
	_unlock()
	main.player.auto_attack = false
	main.player.global_position = Vector3(0, 0, 3)
	_offer(CatRegistry.NORMAL)
	_offer(CatRegistry.BLACK, false)
	if mode != "history": _offer(CatRegistry.FAT)
	HitStop.reset()
	for i in 35: await get_tree().physics_frame
	if mode in ["active", "modal"]: main.harmony.try_activate()
	if mode == "modal":
		RunState.experience.add_xp(100)
		main.level_up.open()
	if mode == "boss":
		main.flow._enter(main.flow.State.BOSS_FIGHT)
		Events.boss_spawned.emit(null)
	for i in 10: await get_tree().process_frame
	if capture != "":
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(capture)
		var hud: Node = main.get_node("HUD")
		var info := {"mode": mode, "window": str(get_window().size), "harmony_visible": hud._harmony_hud.visible,
			"harmony": str(hud._harmony_hud.get_global_rect()), "energy": str(hud.energy_label.get_parent().get_parent().get_global_rect()),
			"blessings": str(hud._ritual_row.get_global_rect()), "hints": str(hud.hints.get_global_rect())}
		print("HARMONY_GUI " + JSON.stringify(info))
		Pause.clear_all()
		TestExit.quit(get_tree(), 0)
