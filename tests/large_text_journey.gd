class_name LargeTextJourney
extends "res://tests/newcomer_journey.gd"
## F5, ordinary UI, isolated independent processes. Geometry is measured on the
## live Controls after container reflow; no screenshot or human-visibility claim.
var phase: String
var lang: String
var menu: Node
var hud: Node
var pref: Node
var screen: Rect2

func _initialize() -> void:
	call_deferred("_exercise")

func pad(button: JoyButton) -> void:
	for down in [true,false]:
		var event := InputEventJoypadButton.new()
		event.button_index = button
		event.device = 0
		event.pressed = down
		event.pressure = 1.0 if down else 0.0
		Input.parse_input_event(event)
		Input.flush_buffered_events()
		await ticks(2)

func font(c: Control) -> int:
	return c.get_theme_font_size("font_size")

func before(a: Control, b: Control) -> bool:
	return a.get_global_rect().end.y <= b.get_global_rect().position.y + 1.0

func reachable(c: Control) -> bool:
	return c.is_visible_in_tree() and screen.grow(1).encloses(c.get_global_rect())

func _exercise() -> void:
	var profile := OS.get_environment("PURRITUAL_LARGE_TEXT_USER").simplify_path()
	if not expect(DisplayServer.get_name() == "headless" and profile == OS.get_user_data_dir().simplify_path() and FileAccess.file_exists("user://.large-text-test"), "exact disposable profile"): return
	root.size = Vector2i(800, 600)
	stage_setup()
	var main := await arrival(MAIN)
	if main == null or not await hunt(main): return
	screen = root.get_visible_rect()
	menu = main.get_node("PauseMenu")
	hud = main.get_node("HUD")
	if not expect(pref.large_text == (phase == "reload"), "preference restored before settings open"): return
	var original := FileAccess.get_file_as_string(pref.FILE)
	await key(KEY_ESCAPE)
	if not await click(menu._settings): return
	if not await click(menu._russian if lang == "ru" else menu._english): return
	var toggle: CheckButton = menu.find_child("LargeText", true, false)
	if not expect(toggle.button_pressed == pref.large_text and toggle.tr(toggle.text) == ("Крупный текст" if lang == "ru" else "Large text"), "localized setting and stored state"): return
	if phase == "reload" and not await click(toggle): return
	await ticks(5)
	var base := [font(hud.hp_label), font(hud._cast_status), font(hud._dash_status), font(menu._settings), font(menu._controls)]
	if not await click(toggle): return
	await ticks(5)
	if not expect(pref.large_text and paused and menu.is_open(), "physical click applies in the existing pause"): return
	if phase == "future":
		if not expect(pref.text_save_error != OK and menu._text_note.is_visible_in_tree() and FileAccess.get_file_as_string(pref.FILE) == original, "future file untouched; temporary change explicitly indicated"): return
		_finish()
		return
	var current: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(pref.FILE))
	if not expect(pref.text_save_error == OK and not menu._text_note.visible and current.get("large_text") == true and current.get("keep_extra") == "v1", "unknown v1 fields preserved"): return
	var real := [font(hud.hp_label), font(hud._cast_status), font(hud._dash_status), font(menu._settings), font(menu._controls)]
	for i in real.size():
		if not expect(real[i] > 1.18 * base[i], "real HUD / menu font %d: %s to %s" % [i,base[i],real[i]]): return
	for dims in [Vector2i(1280,720), Vector2i(800,600)]:
		root.size = dims
		await ticks(5)
		screen = root.get_visible_rect()
		if not expect(reachable(menu._settings_page), "settings reflow fits physical %s, rect %s" % [dims,menu._settings_page.get_global_rect()]): return
		for action in menu._settings_page.find_children("*","BaseButton",true,false):
			if action.is_visible_in_tree() and not expect(reachable(action), "reachable settings action %s" % action.name): return
	if not await click(menu._controls): return
	var bind: Node = menu._bindings
	if not expect(reachable(bind._back) and reachable(bind._next), "key assignment actions visible"): return
	if not await click(bind._next): return
	# SPACE + SHIFT are the longest supported editable keyboard names. Exercise
	# that real combination alongside both mouse buttons in the Russian grimoire.
	if phase == "reload":
		if not await click(bind.find_child("BindKey_dash",true,false)): return
		await key(KEY_V)
		if not await click(bind.find_child("BindKey_ritual_cast",true,false)): return
		await key(KEY_SHIFT)
		if not expect(root.get_node("InputSetup").key_name(&"ritual_cast") == OS.get_keycode_string(KEY_SHIFT), "long keyboard label captured through the player settings"): return
	if not await click(bind._back): return
	await key(KEY_ESCAPE)
	if not expect(menu._menu.visible and reachable(menu._resume) and reachable(menu._restart), "pause buttons still reachable"): return
	var guide: Node = main.get_node("FirstRunGuide")
	for use_pad in [false,true]:
		if not await click(menu._guide): return
		if use_pad: await pad(JOY_BUTTON_RIGHT_SHOULDER)
		for i in guide.PAGES.size():
			await ticks(3)
			var body_fits: bool = before(guide._title,guide._body) and before(guide._body,guide._key)
			var prompt_fits: bool = not guide._action.get_global_rect().intersects(guide._key.get_global_rect()) and before(guide._action,guide._note) and before(guide._note,guide._rule)
			if not expect(guide.page_index == i and body_fits and prompt_fits and reachable(guide._next) and guide._body.get_visible_line_count() >= guide._body.get_line_count(), "guide page %d, pad %s: body %s key %s action %s note %s" % [i,use_pad,guide._body.get_global_rect(),guide._key.get_global_rect(),guide._action.get_global_rect(),guide._note.get_global_rect()]): return
			if use_pad: await pad(JOY_BUTTON_A)
			elif not await click(guide._next): return
	if not await click(menu._equipment): return
	for tab in menu._loadout._tabs:
		if not await click(tab): return
	if not await click(menu._loadout._back): return
	if not await click(menu._bestiary): return
	var book: Node = menu._book
	# Populate only disposable catalog discovery, then visit the real index buttons.
	for id in book.profile.catalog.pages: book.profile.stamp(id, 1)
	for tab in book.tabs:
		if not await click(tab): return
		for row in book.rows:
			if not row.visible: continue
			if not await click(row): return
			if not expect(row.get_global_rect().end.x < book.rule.get_global_rect().position.x, "folio index stays in its own column: %s" % row.text): return
			await ticks(3)
			for label in [book.title,book.tag,book.stats,book.legend,book.caution,book.hint,book.chapter]:
				if not expect(book.panel.get_global_rect().grow(1).encloses(label.get_global_rect()) and label.get_visible_line_count() >= label.get_line_count(), "complete folio text: %s / %s" % [book.title.text,label.text]): return
			if not expect(before(book.title,book.tag) and before(book.tag,book.legend) and before(book.legend,book.caution) and before(book.caution,book.stats), "distinct folio fields: %s" % book.title.text): return
		if not expect(reachable(book.rows[0]) and reachable(book.back) and before(book.legend,book.caution) and before(book.caution,book.stats), "bestiary text and exit: %s" % tab.text): return
	if not await click(book.back) or not await click(menu._resume): return
	await ticks(4)
	if not expect(not paused and main == current_scene and main.flow.state_name() == "HUNT", "same active hunt after leaving menu"): return
	for c in [hud.hp_label, hud._cast_name, hud._cast_status, hud._dash_name, hud._dash_status]:
		if not expect(reachable(c) and not c.text.is_empty(), "visible real health / ability readout: %s %s" % [c.name,c.text]): return
	for side in [hud._cast_plate, hud._vitals]:
		for centre in [hud._altar, hud.hints, hud._clock_plate]:
			if centre.is_visible_in_tree() and not expect(not side.get_global_rect().intersects(centre.get_global_rect()), "distinct HUD regions: %s / %s" % [side.name,centre.name]): return
	await key(KEY_SHIFT if phase == "reload" else KEY_C)
	await ticks(15)
	await key(KEY_V if phase == "reload" else KEY_SHIFT)
	if not expect(not hud._cast_available and not hud._dash_available and reachable(hud._cast_status) and reachable(hud._dash_status) and hud._cast_status.text != "READY" and hud._dash_status.text != "READY", "real cast and dash cooldowns are legible together: %s / %s" % [hud._cast_status.text,hud._dash_status.text]): return
	# Fixture only: owe a real upgrade and blessing. Both modal presenters, focus,
	# card layout/rotation, input confirmation and pause handoff are production.
	run_state.experience.add_xp(run_state.experience.to_next())
	run_state.ledger.ready += 1
	var blessing: Node = main.blessing_screen
	var level: Node = main.level_up
	for pair in [[blessing, blessing._tablets], [level, level._cards]]:
		await ticks(90)
		if not expect(pair[0].is_open() and paused, "normal selector opens"): return
		for card: Button in pair[1]:
			if not expect(reachable(card) and _card_fits(card), "offered card fits, text + shortcut visible: %s" % card._title.text): return
		await key(KEY_1)
		await ticks(50)
	if not expect(not paused and run_state.blessings.order.size() == 1, "one real blessing selected, upgrade handoff complete"): return
	await key(KEY_ESCAPE)
	if not await _catalog_cards(main): return
	if not await click(menu._practice): return
	if not await click(menu.find_child("PracticeStart", true, false)): return
	var yard := await arrival(YARD)
	if yard == null: return
	var training: Node = yard.get_node("TrainingHUD")
	if not expect(reachable(training.instruction) and font(training.instruction) >= 31, "training instructions stay enlarged after scene change"): return
	if not await click(training._menu) or not await click(training._pick): return
	if not expect(reachable(training._back) and font(training._back) >= 30, "new rehearsal row inherits large type and is reachable"): return
	if not await click(training._back) or not await click(training.find_child("PracticeExit",true,false)): return
	main = await arrival(MAIN)
	if not expect(main != null and not paused, "return from practice reaches normal main") or not await hunt(main): return
	# A real lethal wound produces the recap. The player opens it, restarts,
	# and changes the setting again after the old scene has been freed.
	main.player.health.apply_damage(main.player.health.hp, null)
	await ticks(6)
	await pad(JOY_BUTTON_START)
	var recap: Node = main.get_node("RunRecap")
	if not expect(reachable(recap._card) and reachable(recap._close) and reachable(recap._new_run) and font(recap._close) >= 31, "real terminal recap and its exit actions fit"): return
	# NEW RUN is a pad-only shortcut; moving a mouse intentionally hides it.
	for _step in 12:
		if recap._new_run.has_focus(): break
		await pad(JOY_BUTTON_DPAD_DOWN)
	if not expect(recap._new_run.has_focus(), "controller can focus the recap restart action"): return
	await pad(JOY_BUTTON_A)
	main = await arrival(MAIN)
	if not await hunt(main): return
	menu = main.get_node("PauseMenu")
	await key(KEY_ESCAPE)
	if not await click(menu._settings): return
	toggle = menu.find_child("LargeText",true,false)
	if not await click(toggle): return
	await ticks(5)
	if not expect(not pref.large_text and font(main.get_node("HUD").hp_label) == base[0], "regular layout restored exactly after prior recap freed"): return
	if not await click(toggle): return
	_finish()

func stage_setup() -> void:
	phase = OS.get_environment("PURRITUAL_LARGE_TEXT_STAGE")
	lang = OS.get_environment("PURRITUAL_LARGE_TEXT_LANG")
	run_state = root.get_node("RunState")
	pref = root.get_node("Accessibility")

func _card_fits(card: Button) -> bool:
	var box: Control = card.get_node("Box")
	return box.get_combined_minimum_size().y <= card.size.y - box.offset_top + box.offset_bottom + 1

func _catalog_cards(main: Node) -> bool:
	var holder := Control.new()
	main.add_child(holder)
	# Exercise every description/rank, including the worst wraps, not just seed 42.
	var worst := 0.0
	var culprit := ""
	var count := 0
	var card_type: Script = load("res://scripts/ui/ritual_card.gd")
	var upgrades: Script = load("res://scripts/progression/upgrade_registry.gd")
	var blessings: Script = load("res://scripts/ritual/blessing_registry.gd")
	var level_script: Script = load("res://scripts/ui/level_up_screen.gd")
	for kind in [card_type.Kind.UPGRADE, card_type.Kind.BLESSING]:
		var card: Button = card_type.new(kind, 0)
		holder.add_child(card)
		for scale_factor in [0.6, 1.0, 1.5]:
			card.set_layout_scale(scale_factor)
			var entries: Array = upgrades.all() if kind == card_type.Kind.UPGRADE else blessings.all()
			for d in entries:
				for owned in d.max_level:
					if kind == card_type.Kind.UPGRADE:
						card.set_upgrade(d, owned, level_script.RARITY_COLOURS[d.rarity], level_script.RARITY_NAMES[d.rarity])
					else: card.set_blessing(d, owned, tr("NEW") if owned == 0 else tr("LEVEL %d  →  %d") % [owned,owned+1])
					await ticks(2)
					count += 1
					var box: Control = card.get_node("Box")
					var ratio := box.get_combined_minimum_size().y / (card.size.y - box.offset_top + box.offset_bottom)
					if ratio > worst:
						worst = ratio
						culprit = "%s #%d ×%s" % [d.id,owned+1,scale_factor]
		card.queue_free()
	holder.queue_free()
	return expect(worst <= 1.001, "all %d live card/rank/scale geometries fit: %s %.3f" % [count,culprit,worst])

func _finish() -> void:
	print("checks: %d    failures: 0\nRESULT: ALL PASS (%s, %s)" % [checks,phase,lang])
	quit(0)
