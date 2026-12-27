extends Node
## Real RUN controls, native text shaping, persisted configuration and stable gameplay IDs.
const MAIN := preload("res://scenes/world/ritual_clearing.tscn")
const WINDOWS := [Vector2i(800,600), Vector2i(1024,768), Vector2i(1280,720), Vector2i(1600,900), Vector2i(1920,1080)]
const LANGUAGE := preload("res://scripts/i18n/language.gd")
const PROFILE := preload("res://scripts/bestiary/profile.gd")
var checks := 0
var failures := 0

func check(msg: String, ok: bool) -> void:
	checks += 1
	if not ok: failures += 1
	print("[%s] %s" % ["PASS" if ok else "FAIL", msg])

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var probe := OS.get_environment("PURRITUAL_LOCALE_PROBE")
	if probe in ["write", "read"]:
		_cold_probe.call_deferred(probe)
	else:
		_test.call_deferred()

func _cold_probe(mode: String) -> void:
	# A standalone executable launch, NOT a mock. Never touch a real user's settings.
	var expected := OS.get_environment("PURRITUAL_ISOLATED_HOME")
	if expected.is_empty() or not OS.get_user_data_dir().begins_with(expected.path_join("data") + "/"):
		push_error("Cold probe requires an isolated disposable Linux user directory")
		get_tree().quit(1)
		return
	var ok := Language.current == "ru" if mode == "read" else Language.current == "en" and not FileAccess.file_exists(Language.CONFIG_PATH) and Language.choose("ru") == OK
	if mode == "read": ok = ok and tr("PAUSED") == "ПАУЗА"
	print("COLD %s: %s (%s)" % [mode, "PASS" if ok else "FAIL", Language.current])
	get_tree().quit(0 if ok else 1)

func _frames(n := 3) -> void:
	for i in n: await get_tree().process_frame

func _click(control: Control) -> void:
	var at := get_viewport().get_final_transform() * control.get_global_rect().get_center()
	var motion := InputEventMouseMotion.new()
	motion.position = at
	motion.global_position = at
	get_viewport().push_input(motion)
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = at
		event.global_position = at
		event.pressed = down
		get_viewport().push_input(event)

func _test() -> void:
	var old := Language.current
	Language.config_path = "user://localization_test_%d.cfg" % OS.get_process_id()
	var guide_path := "user://localization_guide_%d.cfg" % OS.get_process_id()
	check("fresh RU system defaults to RU; other systems to EN", Language.preferred("ru-RU", Language.config_path) == "ru" and Language.preferred("de_DE", Language.config_path) == "en")
	var cfg := ConfigFile.new()
	cfg.set_value("interface", "language", "xx")
	cfg.save(Language.config_path)
	check("unknown stored locale falls back without blocking progress", Language.preferred("ru_RU", Language.config_path) == "ru")
	# V1 settings intentionally do not downgrade a locale from a newer edition.
	# Verify session-only selection preserves the exact unknown fixture, then
	# discard only this test-owned file to exercise supported durable choices.
	var unknown_bytes := FileAccess.get_file_as_bytes(Language.config_path)
	check("unknown locale remains untouched while English works for this session", Language.choose("en") == ERR_UNAVAILABLE and Language.current == "en" and FileAccess.get_file_as_bytes(Language.config_path) == unknown_bytes)
	check("supported locale saved normally in separate disposable settings fixture", DirAccess.remove_absolute(Language.config_path) == OK and Language.choose("en") == OK)
	get_window().size = Vector2i(1280,720)
	RunState.requested_mode = RunState.Mode.RUN
	RunState.requested_seed = 484
	var main := MAIN.instantiate()
	main.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(main)
	var guide: FirstRunGuide = main.get_node("FirstRunGuide")
	guide.config_path = guide_path
	var menu: PauseMenu = main.get_node("PauseMenu")
	var hud: Node = main.get_node("HUD")
	await _frames()
	guide.open_guide()
	await _frames()
	var run_id := RunState.run_number
	var player_id: int = main.player.get_instance_id()
	_click(guide._language)
	await _frames()
	check("first-run switch applies RU on this page and keeps its pause + focus", Language.current == "ru" and guide.is_open() and guide.page_index == 0 and Pause.holds(guide.REASON) and guide._language.has_focus())
	check("Russian title actually shaped by engine, not merely present in catalog", guide._title.tr(guide._title.text) == "Ритуал, а не спасение." and guide._title.get_total_character_count() == "Ритуал, а не спасение.".length())
	var fonts: Array[Font] = [guide._body.get_theme_font("font"), guide._title.get_theme_font("font"), RitualCard.serif(true)]
	var glyphs := true
	for f in fonts:
		for letter in "АЯБЁёяйщф":
			glyphs = glyphs and f.has_char(letter.unicode_at(0))
	check("body, grimoire serif and italic include Cyrillic", glyphs)
	for resolution in WINDOWS:
		get_window().size = resolution
		await _frames()
		var fits := true
		for i in guide.PAGES.size():
			guide.page_index = i
			guide._show_page()
			await _frames(2)
			var book := guide._book.get_global_rect()
			for c in [guide._body, guide._title, guide._note, guide._action, guide._caption, guide._skip, guide._language, guide._next]:
				fits = fits and book.grow(1).encloses(c.get_global_rect())
			fits = fits and guide._body.position.y + guide._body.size.y <= guide._key.position.y + 1 and guide._note.position.y + guide._note.size.y <= guide._rule.position.y + 1
			fits = fits and guide._body.get_visible_line_count() >= guide._body.get_line_count()
		check("all five Russian guide pages fit at %s" % resolution, fits)
	guide.finish()
	while main.flow.state_name() != "HUNT": await get_tree().physics_frame
	main.waves.active = false
	main.spawner.set_enabled(false)
	main.enemy_spawner.clear()
	get_window().size = Vector2i(800,600)
	menu.open()
	await _frames()
	_click(menu._settings)
	await _frames()
	check("Esc menu opens Russian settings and indicates the saved choice", menu._settings_page.visible and menu._russian.button_pressed and not menu._english.button_pressed)
	var bounds := get_viewport().get_visible_rect()
	check("small Russian settings page and both choices fit", bounds.encloses(menu._settings_page.get_global_rect()) and bounds.encloses(menu._russian.get_global_rect()) and bounds.encloses(menu._english.get_global_rect()))
	var now: float = main.waves.run_time
	var signs: Node = main.get_node("World/DistrictWaymarks")
	var routes: RitualRoutes = main.get_node("World/ForkedOmens")
	Events.boss_phase_changed.emit(0, "THE AWAKENED CAT")
	_click(menu._english)
	await _frames()
	check("live switch RU → EN while paused, same run / pilot / clock", Language.current == "en" and menu._english.button_pressed and menu._title.tr(menu._title.text) == "PAUSED" and Pause.holds(menu.REASON) and RunState.run_number == run_id and main.player.get_instance_id() == player_id and is_equal_approx(now, main.waves.run_time))
	check("cached world sign / route / boss phase switch back to English live", "LOOP:" in signs.labels[0].text and routes._target_mark.text == "OMEN" and hud.boss_name.tr(hud.boss_name.text) == "THE AWAKENED CAT")
	_click(menu._russian)
	await _frames()
	check("same in-world signs, actual omen descriptor and boss HUD now in Russian", "ТРОПЫ:" in signs.labels[0].text and routes._target_mark.text == "ЗНАМЕНИЕ" and "ВСТАНЬ НА ПЕЧАТЬ" in routes._offer_text(routes.options[0], true) and hud.boss_name.tr(hud.boss_name.text) != "THE AWAKENED CAT")
	check("return switch and immediately recomposed HUD, not stale EN", Language.current == "ru" and hud.hp_label.text.begins_with("ОЗ") and hud.energy_label.text.begins_with("ПРИЗЫВ БОССА") and hud.clock_text().begins_with("ОХОТА"))
	cfg = ConfigFile.new()
	check("on-disk choice saved independently of first-run seen flag", cfg.load(Language.config_path) == OK and cfg.get_value("interface", "language") == "ru" and guide.has_seen_guide())
	var cold := LANGUAGE.new()
	cold.config_path = Language.config_path
	cold.restore()
	check("fresh settings reader, no memory state, restores saved override", cold.current == "ru" and cold.preferred("en_GB", cold.config_path) == "ru")
	cold.free()
	var before := Language.current
	check("unsupported programmatic language leaves selection unchanged", Language.choose("jp") == ERR_INVALID_PARAMETER and before == Language.current)
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.physical_keycode = KEY_ESCAPE
	esc.pressed = true
	get_viewport().push_input(esc)
	await _frames()
	check("Esc from settings returns to menu without letting the game move", menu.is_open() and menu._menu.visible and not menu._settings_page.visible and menu._settings.has_focus() and get_tree().paused)
	var profile := PROFILE.new("user://unused_locale_test.json")
	profile.stamp("cat/normal_cat", 1)
	menu._book.open(profile, true)
	await _frames()
	check("bestiary displays Russian species, index and rarity; IDs untouched", menu._book.title.tr(menu._book.title.text) == "Обычный кот" and menu._book.tabs[0].text.begins_with("Фамильяры") and menu._book.tag.text.begins_with("Обычный") and profile.bits("cat/normal_cat") == 1)
	for id in profile.catalog.pages:
		profile.stamp(id, 1)
	for loc in ["en", "ru"]:
		Language.choose(loc)
		await _frames()
		var all_fit := true
		var named := true
		var total := 0
		for i in profile.catalog.shelves.size():
			menu._book._chapter_to(i)
			for j in profile.catalog.shelves[i].size():
				menu._book._folio_to(j)
				await _frames(2)
				total += 1
				var book: Rect2 = menu._book.panel.get_global_rect()
				for c in [menu._book.title, menu._book.tag, menu._book.stats, menu._book.legend, menu._book.caution, menu._book.hint, menu._book.chapter, menu._book.art]:
					all_fit = all_fit and book.grow(1).encloses(c.get_global_rect())
					if c is Label: all_fit = all_fit and c.get_visible_line_count() >= c.get_line_count()
				var title: Label = menu._book.title
				if loc == "ru": named = named and title.tr(title.text) != title.text
		check("all %d %s bestiary folios fit the compact book with localized names" % [total, loc], all_fit and named)
	menu._book.close()
	check("reward values and echo translate at presentation only", hud._reward_line("SPORE MEND  +3 HP").contains("+3 ОЗ") and hud._reward_line("THE PIT REMEMBERS: +LUCK").begins_with("ЯМА ПОМНИТ: "))
	menu.resume()
	await _frames()
	check("normal play resumes; no locale-owned pause", not get_tree().paused and main.player.get_instance_id() == player_id)
	await _test_hud(main, hud)
	await _test_cards(main)
	Language.choose(old)
	DirAccess.remove_absolute(Language.config_path)
	DirAccess.remove_absolute(guide_path)
	Language.config_path = Language.CONFIG_PATH
	RunState.requested_seed = -1
	print("checks: %d    failures: %d\nRESULT: %s" % [checks,failures,"ALL PASS" if failures == 0 else "FAILURES PRESENT"])
	TestExit.quit(get_tree(), 0 if failures == 0 else 1)

func _test_cards(main: Node) -> void:
	var holder := Control.new()
	main.add_child(holder)
	var count := 0
	var worst := 0.0
	var suspect := ""
	var missing := ""
	for kind in [RitualCard.Kind.UPGRADE, RitualCard.Kind.BLESSING]:
		var card := RitualCard.new(kind, 0)
		holder.add_child(card)
		for k in [0.6, 1.0, 1.5]:
			card.set_layout_scale(k)
			var entries: Array = UpgradeRegistry.all() if kind == RitualCard.Kind.UPGRADE else BlessingRegistry.all()
			for d in entries:
				for owned in d.max_level:
					if kind == RitualCard.Kind.UPGRADE:
						card.set_upgrade(d, owned, LevelUpScreen.RARITY_COLOURS[d.rarity], LevelUpScreen.RARITY_NAMES[d.rarity])
					else:
						card.set_blessing(d, owned, tr("NEW"))
					await _frames(2)
					count += 1
					var box: Control = card.get_node("Box")
					var ratio := box.get_combined_minimum_size().y / (card.size.y - box.offset_top + box.offset_bottom)
					if ratio > worst:
						worst = ratio
						suspect = "%s #%d ×%s" % [d.id, owned+1, k]
					if card._title.tr(card._title.text) == card._title.text or card._text.tr(card._text.text) == card._text.text:
						missing = String(d.id)
		card.queue_free()
	holder.queue_free()
	check("all %d RU card/rank/scale combinations fit, worst %s (%.2f)" % [count, suspect, worst], worst <= 1.001)
	check("no English fallback on a card title or effect: " + missing, missing == "")

func _test_hud(main: Node, hud: Node) -> void:
	# Presentation-only setup for all seven contextual panels simultaneously.
	main.player.set_physics_process(false)
	main.harmony.state.unlock()
	main.harmony.set_physics_process(false)
	main.harmony.refusal = "Offer 3 species, including 2 by hand"
	main.leash.state.unlocked = true
	main.leash.set_physics_process(false)
	main.leash.refusal = "Golden must be carried"
	main.leash.state.cooldown = 0.6
	var leash: SpectralLeashHud = hud.get_node("SpectralLeashHUD")
	# Commit one real offering, then keep the receipt's timer still during resize.
	var cat: Node3D = preload("res://scenes/entities/cat.tscn").instantiate()
	cat.definition = CatRegistry.get_species(CatRegistry.NORMAL)
	cat.serial = RunState.next_serial(&"cat")
	main.add_child(cat)
	cat.global_position = main.pit.global_position
	check("real committed offering has a Russian numeric receipt", main.pit._swallow(cat) and hud.offering_receipt_text().begins_with("ДАР +"))
	Events.player_carry_changed.emit(true)
	Events.offering_aim_changed.emit(&"adjust")
	Events.dash_changed.emit(0.35, 0.9, false, true)
	Events.ritual_cast_changed.emit(0.7, 2.4, false)
	for resolution in WINDOWS:
		get_window().size = resolution
		await _frames(5)
		var view := get_viewport().get_visible_rect()
		var panels: Array[Control] = [hud._vitals, hud._clock_plate, hud._altar, hud._cast_plate, hud._carry_plate, leash, hud._harmony_hud]
		var fit := true
		for a in panels:
			var rect := a.get_global_rect()
			var inside: bool = a.visible and view.grow(1).encloses(rect)
			if not inside: print("HUD outside or hidden: ", resolution, " ", a.name, " ", rect)
			fit = fit and inside
			for b in panels:
				if a != b and rect.intersects(b.get_global_rect()):
					print("HUD overlap: ", resolution, " ", a.name, " ", rect, " / ", b.name, " ", b.get_global_rect())
					fit = false
		var badge: Label = hud._receipt_label
		var base: Label = hud.energy_label
		var receipt_fits: bool = badge.visible and base.global_position.x + hud._label_width(base,base.text) < badge.global_position.x + 1
		if not receipt_fits: print("HUD receipt bounds: ", resolution, " ", base.text, " ", base.get_global_rect(), " ", badge.get_global_rect(), " visible ", badge.visible)
		fit = fit and receipt_fits
		var carry: Label = hud.carry_label
		fit = fit and carry.tr(carry.text).begins_with("ПОВЕРНИСЬ") and carry.size.x >= hud._label_width(carry, carry.tr(carry.text))-1
		check("%s RU: vitals/altar/receipt/carry/dash/cast/Q/F all fit" % resolution, fit)
	check("Q refusal and F readiness advice use localized prose", leash.label.text.begins_with("ЗАЖМИ Q") and leash.detail_label.tr(leash.detail_label.text).begins_with("Золотого") and hud._harmony_hud._detail.begins_with("Поднеси"))
	Events.player_carry_changed.emit(false)
	Events.catch_feedback_changed.emit(&"ready")
	check("E catch prompt localized; physical E also works under a non-Latin layout", hud.carry_label.tr(hud.carry_label.text).begins_with("E  ПОЙМАТЬ") and _physical_e())

func _physical_e() -> bool:
	var key := InputEventKey.new()
	key.physical_keycode = KEY_E
	key.unicode = "у".unicode_at(0)
	key.pressed = true
	return key.is_action_pressed("interact")
