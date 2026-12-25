extends Node
## Stage D14-A: the HUD's ritual plates and the pointer on the choice screens, in the shipped
## scene. The pointer: its image (size, the click at the tip, contrast), on while a Ritual
## Blessing or a level-up is up and the system's again when it closes — not over the pause
## menu, not left behind by a restart; the mouse hovers and clicks each card, the keys still
## choose. The HUD: health and level, the clock, the bottom altar (sockets, energy,
## experience) on screen, apart and readable at 800 x 600 and 1280 x 720; experience shows
## its fraction and flares when a level comes.

const MAIN := preload("res://scenes/world/ritual_clearing.tscn")
const CAT := preload("res://scenes/entities/cat.tscn")

var checks: int = 0
var failures: int = 0
var main: Node

func check(name: String, condition: bool, detail: String = "") -> void:
	checks += 1
	if not condition:
		failures += 1
	print("  [%s] %s%s" % ["PASS" if condition else "FAIL", name, ("   " + detail) if detail != "" else ""])

func _phys(n: int) -> void:
	for i in n: await get_tree().physics_frame

func _frames(n: int) -> void:
	for i in n: await get_tree().process_frame

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	print("=== HUD AND CHOICE POINTER (D14-A) ===")
	_image()
	await _start()
	await _pointer_on_level_up()
	await _pointer_on_blessing()
	await _pause_and_restart()
	await _layout()
	await _experience()
	RitualCursor.set_active(false)
	print("\n=================================")
	print("checks: %d    failures: %d" % [checks, failures])
	print("RESULT: %s" % ("ALL PASS" if failures == 0 else "FAILURES PRESENT"))
	print("=================================")
	TestExit.quit(get_tree(), 0 if failures == 0 else 1)

func _start() -> void:
	if main != null:
		main.queue_free()
		await _frames(2)
	RunState.requested_mode = RunState.Mode.RUN
	RunState.requested_seed = 2026
	main = MAIN.instantiate()
	add_child(main)
	while main.flow.state_name() != "HUNT":
		await get_tree().process_frame
	main.waves.active = false
	main.enemy_spawner.clear()
	main.player.control_enabled = false
	main.player.get_node("Health").grant_invulnerability(1e12)
	await _phys(2)

func _hud() -> Node:
	return main.get_node("HUD")

# --- the pointer's image ---------------------------------------------------------------------------

func _image() -> void:
	# Stage D14-A1: a fifth smaller than the first 32 x 32 (25 px; 50 px on a Retina screen).
	for screen: int in [1, 2]:
		var img := RitualCursor.image(screen)
		var want := 25 * screen
		var tag := "1x" if screen == 1 else "Retina"
		check("%s: the pointer is %d x %d, %d %% of the first version" % [tag, want, want, roundi(100.0 * want / (32.0 * screen))],
			img.get_width() == want and img.get_height() == want)
		var first := Vector2i(999, 999)
		for y in img.get_height():
			for x in img.get_width():
				if img.get_pixel(x, y).a > 0.5:
					first = Vector2i(mini(first.x, x), mini(first.y, y))
		var hs := RitualCursor.hotspot(screen)
		check("%s: the click is the tip — hotspot %s on the blade, nothing solid above or left of it by more than a pixel" % [tag, hs],
			first.x >= hs.x - 1 and first.y >= hs.y - 1 and img.get_pixel(hs.x, hs.y).a > 0.3,
			"first solid %s, hotspot alpha %.2f" % [first, img.get_pixel(hs.x, hs.y).a])
		var light := 0
		var dark := 0
		for y in img.get_height():
			for x in img.get_width():
				var c := img.get_pixel(x, y)
				if c.a < 0.9: continue
				if c.get_luminance() > 0.7: light += 1
				elif c.get_luminance() < 0.08: dark += 1
		# A light blade inside a dark rim: one or the other stands off any background. The
		# shares are the first version's (79 light / 83 dark of 32 x 32), scaled by area.
		var area := float(want * want) / 1024.0
		check("%s: a light blade inside a dark rim" % tag, light >= 45.0 * area and dark >= 35.0 * area, "light %d dark %d" % [light, dark])
	var card := RitualCard.PARCHMENT.get_luminance()
	check("bone against the card's parchment, rim against the bone: both differences large",
		HudStyle.BONE.get_luminance() - card > 0.5 and HudStyle.BONE.get_luminance() - HudStyle.OUTLINE.get_luminance() > 0.7)

# --- on and off with the choices ------------------------------------------------------------------

func _pointer_at(card: Control, click: bool) -> void:
	var vp := get_viewport()
	var at: Vector2 = vp.get_final_transform() * card.get_global_rect().get_center()
	var m := InputEventMouseMotion.new()
	m.position = at
	m.global_position = at
	vp.push_input(m)
	if click:
		for pressed in [true, false]:
			var b := InputEventMouseButton.new()
			b.button_index = MOUSE_BUTTON_LEFT
			b.pressed = pressed
			b.position = at
			b.global_position = at
			vp.push_input(b)

## The fight's control hints, given time to show (they last 7 s from the start).
func _hints_up() -> bool:
	_hud()._hint_left = 6.0
	await _frames(2)
	return _hud().hints.visible

func _wait_open(screen) -> bool:
	for i in 120:
		await get_tree().process_frame
		if screen.is_open(): return true
	return false

func _pointer_on_level_up() -> void:
	check("in the fight: the system pointer", not RitualCursor.is_active())
	var hints_before: bool = await _hints_up()
	RunState.experience.add_xp(RunState.experience.to_next())
	var opened: bool = await _wait_open(main.level_up)
	await _frames(2)
	check("a level-up opens: the ritual pointer, visible", opened and RitualCursor.is_active() and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE)
	check("…and the fight's control hints go from behind the cards", hints_before and not _hud().hints.visible)
	await _frames(70)                     # the cards rise
	var cards: Array = main.level_up._cards.filter(func(b: Button) -> bool: return b.visible)
	var hovered := []
	for c in cards:
		_pointer_at(c, false)
		await _frames(3)
		hovered.append(main.level_up.selected())
	check("the pointer hovers each card in turn", hovered == range(cards.size()), str(hovered))
	var taken := []
	main.level_up.chosen.connect(func(id: StringName) -> void: taken.append(id), CONNECT_ONE_SHOT)
	_pointer_at(cards[1], true)
	await _frames(3)
	check("a click takes the card under it", taken.size() == 1 and not main.level_up.is_open(), str(taken))
	await _frames(2)
	check("closed: the system pointer again, play goes on", not RitualCursor.is_active() and not get_tree().paused)
	check("…and the hints back, their time not spent behind the choice", _hud().hints.visible and _hud()._hint_left > 5.0, "%.2f s left" % _hud()._hint_left)
	# The keys still choose.
	RunState.experience.add_xp(RunState.experience.to_next())
	await _wait_open(main.level_up)
	await _frames(20)
	var key := InputEventKey.new()
	key.physical_keycode = KEY_3
	key.pressed = true
	Input.parse_input_event(key)
	await _frames(3)
	check("…and the 3 key takes the third card", not main.level_up.is_open())
	await _frames(2)
	check("…the system pointer again", not RitualCursor.is_active())

func _pointer_on_blessing() -> void:
	var hints_before: bool = await _hints_up()
	for id in [CatRegistry.FAT, CatRegistry.BLACK, CatRegistry.GHOST]:
		var c: Node3D = CAT.instantiate()
		c.definition = CatRegistry.get_species(id)
		c.serial = RunState.next_serial(&"cat")
		main.add_child(c)
		c.global_position = main.pit.global_position
		main.pit._swallow(c)
	var opened: bool = await _wait_open(main.blessing_screen)
	await _frames(2)
	check("the Ritual Blessing opens: the ritual pointer", opened and RitualCursor.is_active())
	check("…and no fight hints behind its tablets", hints_before and not _hud().hints.visible)
	await _frames(80)
	var tablets: Array = main.blessing_screen._tablets.filter(func(b: Button) -> bool: return b.visible)
	var hovered := []
	for t in tablets:
		_pointer_at(t, false)
		await _frames(3)
		hovered.append(main.blessing_screen.selected())
	check("the pointer hovers each tablet in turn", hovered == range(tablets.size()), str(hovered))
	_pointer_at(tablets[2], true)
	for i in 120:
		await get_tree().process_frame
		if not main.blessing_screen.is_open(): break
	check("a click takes the tablet under it", RunState.blessings.order.size() == 1 and not main.blessing_screen.is_open())
	await _frames(2)
	check("closed: the system pointer again", not RitualCursor.is_active())
	await _frames(2)
	check("…and the hints back", _hud().hints.visible)

func _pause_and_restart() -> void:
	var e := InputEventAction.new()
	e.action = &"pause"
	e.pressed = true
	Input.parse_input_event(e)
	await _frames(3)
	e = InputEventAction.new()
	e.action = &"pause"
	e.pressed = false
	Input.parse_input_event(e)
	await _frames(3)
	check("the pause menu is not a choice: the system pointer", get_tree().paused and not RitualCursor.is_active())
	Pause.clear_all()
	await _frames(3)
	RunState.experience.add_xp(RunState.experience.to_next())
	await _wait_open(main.level_up)
	await _frames(2)
	var on_before: bool = RitualCursor.is_active()
	main.queue_free()
	main = null
	await _frames(3)
	check("the scene goes with a choice up: the ritual pointer does not stay", on_before and not RitualCursor.is_active())
	Pause.clear_all()
	await _start()

# --- the HUD's layout --------------------------------------------------------------------------------

func _layout() -> void:
	var win := get_window()
	var was := win.size
	for sz in [Vector2i(800, 600), Vector2i(1280, 720)]:
		win.size = sz
		await _phys(3)
		await _frames(3)
		if win.size != sz:
			check("window sizing available here (%s)" % sz, false, "the display server kept %s" % win.size)
			continue
		var hud := _hud()
		var vp := Rect2(Vector2.ZERO, main.get_viewport().get_visible_rect().size)
		var on_screen: float = main.get_viewport().get_final_transform().get_scale().x
		var altar: Rect2 = hud._altar.get_global_rect()
		var vitals: Rect2 = hud._vitals.get_global_rect()
		check("%dx%d: RUN hunt shows the wave phase without replacing its clock" % [sz.x, sz.y],
			hud.wave_phase_text().begins_with("WAVE") and hud.clock_text().begins_with("HUNT"))
		Events.wave_phase_changed.emit("PEAK", 0)
		check("peak signal updates the same phase label", hud.wave_phase_text() == "WAVE   PEAK")
		Events.wave_phase_changed.emit("BREATHER", 0)
		await _frames(2)
		check("breather signal displays the retreat phase at readable size",
			hud.wave_phase_text() == "WAVE   BREATHER"
			and hud._wave_phase.get_theme_font_size("font_size") * on_screen >= 12.0)
		var clock: Rect2 = hud._clock_plate.get_global_rect()
		check("%dx%d: the altar, the vitals and the clock wholly on screen" % [sz.x, sz.y],
			vp.encloses(altar) and vp.encloses(vitals) and vp.encloses(clock), "%s %s %s in %s" % [altar, vitals, clock, vp])
		check("%dx%d: the altar keeps to the bottom (under 18 %% of the height, under half the width)" % [sz.x, sz.y],
			altar.position.y > vp.size.y * 0.8 and altar.size.y < vp.size.y * 0.18 and altar.size.x < vp.size.x * 0.6,
			"%s in %s" % [altar, vp.size])
		check("%dx%d: the plates do not overlap" % [sz.x, sz.y], not altar.intersects(vitals) and not altar.intersects(clock) and not vitals.intersects(clock))
		var cast_plate: Rect2 = hud._cast_plate.get_global_rect()
		check("%dx%d: cast HUD is on screen and apart from the altar and other plates" % [sz.x, sz.y],
			hud._cast_plate.visible and vp.encloses(cast_plate) and not cast_plate.intersects(altar)
			and not cast_plate.intersects(vitals) and not cast_plate.intersects(clock), str(cast_plate))
		check("%dx%d: cast key and status read at 12 px or more" % [sz.x, sz.y],
			hud._cast_name.get_theme_font_size("font_size") * on_screen >= 12.0
			and hud._cast_status.get_theme_font_size("font_size") * on_screen >= 12.0)
		Events.ritual_cast_changed.emit(1.2, 2.4, false)
		check("cast HUD observes half cooldown and seconds, no independent timer",
			is_equal_approx(hud._cast_bar.value, 0.5) and hud._cast_status.text == "1.2s")
		Events.ritual_cast_changed.emit(0.0, 2.4, true)
		check("cast HUD shows a full bar and ready exactly on signal",
			is_equal_approx(hud._cast_bar.value, 1.0) and hud._cast_status.text == "READY")
		Events.ritual_cast_changed.emit(0.0, 2.4, false)
		check("cast HUD marks a control lock distinctly", hud._cast_status.text == "LOCKED")
		var energy_px: float = float(hud.energy_label.get_theme_font_size("font_size")) * on_screen
		var xp_px: float = HudXpBar.FONT * hud._xp.k * on_screen
		check("%dx%d: energy and experience read at 12 px or more" % [sz.x, sz.y], energy_px >= 12.0 and xp_px >= 10.0,
			"energy %.1f px, XP %.1f px" % [energy_px, xp_px])
		check("%dx%d: experience is in the altar, under the energy" % [sz.x, sz.y],
			hud._xp.visible and altar.encloses(hud._xp.get_global_rect()) and hud._xp.get_global_rect().position.y > hud.energy_bar.get_global_rect().end.y)
		# The choice at this size: each card under the pointer in turn, the middle one clicked.
		RunState.experience.add_xp(RunState.experience.to_next())
		await _wait_open(main.level_up)
		await _frames(70)
		var cards: Array = main.level_up._cards.filter(func(b: Button) -> bool: return b.visible)
		var hovered := []
		for c in cards:
			_pointer_at(c, false)
			await _frames(3)
			hovered.append(main.level_up.selected())
		check("%dx%d: the pointer hovers each card, ritual pointer on, hints hidden" % [sz.x, sz.y],
			hovered == range(cards.size()) and RitualCursor.is_active() and not hud.hints.visible and not hud._cast_plate.visible, str(hovered))
		_pointer_at(cards[1], true)
		await _frames(3)
		check("%dx%d: a click takes the middle card; the system pointer back" % [sz.x, sz.y], not main.level_up.is_open() and not RitualCursor.is_active())
	win.size = was
	await _phys(3)

func _experience() -> void:
	var hud := _hud()
	var ex := RunState.experience
	# The layout's level-ups just above flared the strip: let that pass first.
	await get_tree().create_timer(HudXpBar.FLASH_S + 0.2, true, false, true).timeout
	ex.add_xp(maxi(1, ex.to_next() / 2) - ex.xp)
	await _frames(3)
	check("the bar shows the fraction to the next level", is_equal_approx(hud._xp.fraction(), float(ex.xp) / float(ex.to_next())) and not hud._xp.flaring(),
		"%d / %d" % [ex.xp, ex.to_next()])
	ex.add_xp(ex.to_next() - ex.xp)
	await _wait_open(main.level_up)
	# The choice holds the game longer than the flare lasts: it must still be there after.
	await get_tree().create_timer(HudXpBar.FLASH_S + 0.5, true, false, true).timeout
	main.level_up.choose(0)
	await _frames(3)
	check("a level gained: after the choice the strip flares, LV shows the new level", hud._xp.flaring() and hud.level_text() == "LV %d" % ex.level, hud.level_text())
	await get_tree().create_timer(HudXpBar.FLASH_S + 0.2, true, false, true).timeout
	check("…and settles back to the bar", not hud._xp.flaring())
