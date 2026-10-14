extends "res://tests/spectral_leash_test.gd"
## Interactive real-window fixture. First choice is real; subsequent isolated Leash
## choices are fixture grants. F11 prepares three level-II previews, F12 makes two manual
## fixture offerings. These keys and the restricted pool never enter production.

func _ready() -> void:
	Events.offering_made.connect(func(o: Dictionary) -> void: made.append(o))
	await _start()
	main.player.global_position = Vector3(0, 0, 28)
	main.blessing_screen.process_mode = Node.PROCESS_MODE_ALWAYS
	main.modals.process_mode = Node.PROCESS_MODE_ALWAYS
	_offer(CatRegistry.GHOST)
	_offer(CatRegistry.FAT)
	_offer()
	for entry in [[CatRegistry.NORMAL, Vector3(0, 0, 8.5)], [CatRegistry.FAT, Vector3(-3.8, 0, 0)], [CatRegistry.GHOST, Vector3(3.8, 0, 0)]]:
		_cat(entry[0], main.player.global_position + entry[1])
	print("D3_GUI choose first old blessing with 1; next three previews are level I; F11 prepares level II; F12 manual refill")
	while not RunState.leash.unlocked or get_tree().paused: await get_tree().process_frame
	RunState.blessings.pool = func() -> Array: return BlessingRegistry.all().filter(func(d: BlessingDefinition) -> bool: return d.requires_leash)
	RunState.ledger.ready += 1 # controlled preview grant; energy and production pool unchanged
	Events.blessing_taken.connect(func(id: StringName, level: int) -> void: print("D3_GUI chosen=%s level=%d charges=%d/%d normal_range=%.1f normal_speed=%.1f" % [id, level, RunState.leash.charges, RunState.leash.config.maximum_charges, RunState.leash.config.target_range(CatRegistry.NORMAL), RunState.leash.config.flight_speed(CatRegistry.NORMAL)]))

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and not get_tree().paused:
		if event.physical_keycode == KEY_F11 and RunState.leash.unlocked:
			for d in BlessingRegistry.all():
				if d.requires_leash and RunState.blessings.level_of(d.id) == 0: RunState.blessings.take(d)
			RunState.ledger.ready += 1
		if event.physical_keycode == KEY_F12:
			_offer()
			_offer()
