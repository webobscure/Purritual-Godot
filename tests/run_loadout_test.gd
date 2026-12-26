extends "res://tests/run_recap_test.gd"
## Real shipped clearing, actual card choice input and pause controls. XP is seeded to
## reach a card without farming; dedicated RNG and page layout are checked separately.

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_test_loadout.call_deferred()

func _test_loadout() -> void:
	print("=== CURRENT RUN EQUIPMENT ===")
	var old_language := Language.current
	Language._apply("en")
	Events.offering_made.connect(func(o: Dictionary) -> void: made.append(o.duplicate(true)))
	RunState.requested_seed = 19
	RunState.requested_mode = RunState.Mode.RUN
	main = MAIN.instantiate()
	main.process_mode = Node.PROCESS_MODE_PAUSABLE
	get_tree().root.add_child(main)
	get_tree().current_scene = main
	await _until_phase("HUNT")
	var menu: PauseMenu = main.get_node("PauseMenu")
	var page = menu._loadout
	await _tap(KEY_ESCAPE)
	await _click_recap(menu._equipment)
	check("actual weapon controllers, no invented starter ranks", page.visible and page._tabs[0].has_focus()
		and page._rank.text == "LEVEL 1" and page._names[0].text == "Ritual dagger"
		and page._values[0].text == "%d damage" % main.player.attack_area.damage and page._values[1].text == "%d damage" % Balance.RITUAL_CAST_DAMAGE
		and not page._names[2].is_visible_in_tree())
	await _click_recap(page._tabs[1])
	check("no unchosen upgrades", page._empty.is_visible_in_tree())
	await _click_recap(page._tabs[2])
	check("no unchosen blessings", page._empty.is_visible_in_tree() and page._empty.text == "No blessings chosen yet.")
	Pause.request(&"test_other_owner")
	await _tap(KEY_ESCAPE)
	check("closing the page keeps the existing menu and both pause owners", menu.is_open() and menu._equipment.has_focus()
		and Pause.holds(PauseMenu.REASON) and Pause.holds(&"test_other_owner"))
	await _tap(KEY_ESCAPE)
	check("resuming the menu cannot release another owner", not menu.is_open() and get_tree().paused and Pause.holds(&"test_other_owner"))
	Pause.release(&"test_other_owner")
	var dagger_before: int = main.player.attack_area.damage
	await _pick_card(UpgradeRegistry.RITUAL_STRENGTH)
	await _pick_card(UpgradeRegistry.SPIRIT_BOLT)
	await _pick_card(UpgradeRegistry.SPIRIT_BOLT)
	_offer(CatRegistry.GHOST)
	_offer(CatRegistry.FAT)
	_offer()
	HitStop.reset()
	for i in 12:
		if main.blessing_screen.is_open(): break
		await _ticks(1)
	check("real third pit receipt opens a blessing choice", main.blessing_screen.is_open())
	var tablet: BlessingDefinition = main.blessing_screen.offers[0]
	await _tap(KEY_1)
	if main.blessing_screen.is_open():
		await _tap(KEY_ENTER) # The normal input that skips an already-chosen tablet’s fall.
	check("tablet input taken", RunState.blessings.level_of(tablet.id) == 1 and not main.blessing_screen.is_open())
	await _tap(KEY_ESCAPE)
	var rng_state := RunState.rng(RunState.STREAM_UPGRADES).state
	var blessing_state := RunState.rng(RunState.STREAM_BLESSINGS).state
	await _click_recap(menu._equipment)
	check("previous choices change real damage, earned level and equipped bolt rank", page._rank.text == "LEVEL 4"
		and page._values[0].text == "%d damage" % main.player.attack_area.damage and main.player.attack_area.damage > dagger_before
		and page._names[2].text == "SPIRIT BOLT" and page._values[2].text == "Rank 2/5"
		and main.player.weapons.weapon(UpgradeRegistry.SPIRIT_BOLT).level == 2)
	await _click_recap(page._tabs[1])
	check("nonweapon upgrade in its own section and same real rank", page._names[0].text == "RITUAL STRENGTH" and page._values[0].text == "Rank 1/5")
	await _click_recap(page._tabs[2])
	check("actual chosen blessing and its own cap", page._names[0].text == tablet.title and page._values[0].text == "Rank 1/%d" % tablet.max_level)
	Language._apply("ru")
	check("visible dynamic strings switch at once", page._names[0].text == tr(tablet.title)
		and page._values[0].text == "Ранг 1/%d" % tablet.max_level and page._rank.text == tr("LEVEL %d") % 4)
	check("viewing tabs does not draw upgrade or blessing RNG", rng_state == RunState.rng(RunState.STREAM_UPGRADES).state
		and blessing_state == RunState.rng(RunState.STREAM_BLESSINGS).state)
	await _click_recap(page._back)
	check("visible back button restores originating control", menu._equipment.has_focus() and menu.is_open() and not page.visible)
	await _tap(KEY_ESCAPE)
	# Stress the largest loadout via real managers, once; no mock rows or placeholder names.
	for d: UpgradeDefinition in UpgradeRegistry.all():
		if RunState.upgrades.level_of(d.id) == 0: RunState.upgrades.take(d)
	for d: BlessingDefinition in BlessingRegistry.all():
		if RunState.blessings.level_of(d.id) == 0: RunState.blessings.take(d)
	await _tap(KEY_ESCAPE)
	for lang in ["en", "ru"]:
		Language._apply(lang)
		for sz in [Vector2i(800, 600), Vector2i(1280, 720)]:
			get_window().size = sz
			await _frames(3)
			var clip := get_viewport().get_visible_rect()
			check("%s %s: eight pause buttons visible" % [lang, sz], clip.encloses(menu._menu.get_global_rect()))
			await _click_recap(menu._equipment)
			for sec in 3:
				await _click_recap(page._tabs[sec])
				var seen: Array[String] = []
				var ok := true
				for p in 10:
					for j in 4:
						var label: Label = page._names[j]
						if not label.is_visible_in_tree(): continue
						seen.append(label.text)
						ok = ok and not label.get_global_rect().intersects(page._values[j].get_global_rect()) \
							and page.get_global_rect().encloses(label.get_global_rect()) and label.get_line_count() * label.get_line_height() <= label.size.y + 1
					if not page._next.visible or page._next.disabled: break
					await _click_recap(page._next)
				var expected := 2 if sec == 0 else 0
				if sec == 2: expected = RunState.blessings.owned().size()
				else:
					for d: UpgradeDefinition in UpgradeRegistry.all():
						if (d.weapon != &"") == (sec == 0): expected += 1
				check("%s %s: all %d owned rows reachable, nav and labels fit, section %d" % [lang, sz, expected, sec],
					ok and clip.encloses(page.get_global_rect()) and seen.size() == expected and not page._back.get_global_rect().intersects(page._next.get_global_rect()))
			await _click_recap(page._back)
	await _tap(KEY_R)
	for i in 120:
		if get_tree().current_scene != main and is_instance_valid(get_tree().current_scene): break
		await _frames(1)
	main = get_tree().current_scene
	await _until_phase("HUNT")
	menu = main.get_node("PauseMenu")
	await _tap(KEY_ESCAPE)
	await _click_recap(menu._equipment)
	check("R starts clean: level one, base arms, no stale selections", RunState.experience.level == 1 and RunState.blessings.owned().is_empty()
		and RunState.upgrades.owned().is_empty() and menu._loadout._rank.text == tr("LEVEL %d") % 1 and not menu._loadout._names[2].is_visible_in_tree())
	get_tree().current_scene = self
	await _end()
	Language._apply(old_language)
	print("checks: %d    failures: %d\nRESULT: %s" % [checks, failures, "ALL PASS" if failures == 0 else "FAILURES PRESENT"])
	TestExit.quit(get_tree(), 0 if failures == 0 else 1)

func _pick_card(id: StringName) -> void:
	var d := UpgradeRegistry.get_upgrade(id)
	RunState.upgrades.pool = func() -> Array: return [d]
	RunState.experience.add_xp(RunState.experience.to_next() - RunState.experience.xp)
	for i in 24:
		if main.level_up.is_open(): break
		await _ticks(1)
	var before := RunState.upgrades.level_of(id)
	await _tap(KEY_1)
	check("physical card input applied %s rank %d" % [id, before + 1], RunState.upgrades.level_of(id) == before + 1 and not main.level_up.is_open())
