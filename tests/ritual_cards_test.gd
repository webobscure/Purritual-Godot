extends Node
## Stage D11-UI: the grimoire cards of the level-up and the Ritual Blessing — what they say,
## how they move, how they are chosen, and that they fit every window from 800 x 600 to
## 1920 x 1080. Choices and their effects are the screens' existing logic and are covered
## elsewhere (level_up_test, blessing_modal_test); this suite checks the presentation and
## its input, on the shipped level, as the current scene so R reloads the real thing.

const MAIN := "res://scenes/world/ritual_clearing.tscn"
const SIZES := [Vector2i(1920, 1080), Vector2i(1280, 720), Vector2i(1024, 768), Vector2i(800, 600)]

var checks := 0
var failures := 0
var main: Node

func check(title: String, condition: bool, detail: String = "") -> void:
	checks += 1
	if not condition:
		failures += 1
	print("  [%s] %s%s" % ["PASS" if condition else "FAIL", title, ("   " + detail) if detail != "" else ""])

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	print("=== RITUAL CARDS (D11-UI) ===")
	RunState.requested_mode = RunState.Mode.RUN
	RunState.requested_seed = 21
	_boot.call_deferred()

func _boot() -> void:
	var root := get_tree().root
	get_parent().remove_child(self)
	root.add_child(self)
	var holder := Node.new()
	root.add_child(holder)
	get_tree().current_scene = holder
	get_tree().change_scene_to_file(MAIN)
	await _wait_hunt(0)
	await _every_text_fits()
	await _level_up_look_and_motion()
	await _level_up_input()
	await _blessing_look_and_input()
	await _layouts()
	await _restart_while_open()
	get_window().size = Vector2i(1152, 648)
	RunState.requested_seed = -1
	print("checks: %d    failures: %d\nRESULT: %s" % [checks, failures, "ALL PASS" if failures == 0 else "FAILURES PRESENT"])
	TestExit.quit(get_tree(), 0 if failures == 0 else 1)

# --- plumbing ---------------------------------------------------------------------------------

func _wait_hunt(old: int) -> void:
	while true:
		await get_tree().process_frame
		var s := get_tree().current_scene
		if s != null and s.get_instance_id() != old and s.get("flow") != null and s.is_node_ready() and s.flow.state_name() == "HUNT":
			main = s
			main.waves.active = false
			main.spawner.set_enabled(false)
			main.enemy_spawner.clear()
			main.player.health.grant_invulnerability(1e12)
			return

func _frames(n: int) -> void:
	for i in n: await get_tree().process_frame

func _real(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout

func _key(code: Key, down: bool = true, up: bool = true) -> void:
	for pressed in ([true] if down else []) + ([false] if up else []):
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = pressed
		Input.parse_input_event(e)
		await get_tree().process_frame

func _mouse_to(c: Control) -> void:
	var p: Vector2 = get_viewport().get_final_transform() * c.get_global_rect().get_center()
	var m := InputEventMouseMotion.new()
	m.position = p
	m.global_position = p
	Input.parse_input_event(m)
	await _frames(3)

func _click(c: Control) -> void:
	var p: Vector2 = get_viewport().get_final_transform() * c.get_global_rect().get_center()
	for pressed in [true, false]:
		var m := InputEventMouseButton.new()
		m.button_index = MOUSE_BUTTON_LEFT
		m.pressed = pressed
		m.position = p
		m.global_position = p
		Input.parse_input_event(m)
		await get_tree().process_frame

func _mouse_away() -> void:
	var m := InputEventMouseMotion.new()
	m.position = Vector2(2, 2)
	m.global_position = Vector2(2, 2)
	Input.parse_input_event(m)
	await _frames(3)

func _settled(c: RitualCard) -> bool:
	return c.appear >= 1.0 and is_equal_approx(c.modulate.a, 1.0) and c.position.is_equal_approx(c.home)

func _level_up() -> LevelUpScreen:
	return main.level_up

func _open_level_up() -> void:
	RunState.experience.add_xp(RunState.experience.to_next() - RunState.experience.xp)
	for i in 120:
		await get_tree().physics_frame
		if _level_up().is_open(): return

## Offerings until the ledger grants a blessing (as a player earns one), then the screen.
func _open_blessing() -> void:
	var before: int = RunState.ledger.granted
	for guard in 80:
		if RunState.ledger.granted != before:
			break
		var c: Node3D = preload("res://scenes/entities/cat.tscn").instantiate()
		c.definition = CatRegistry.get_species(CatRegistry.NORMAL)
		c.serial = RunState.next_serial(&"cat")
		main.add_child(c)
		c.global_position = main.pit.global_position
		main.pit._swallow(c)
		await get_tree().physics_frame
		if main.level_up.is_open(): main.level_up.choose(0)
	for i in 180:
		await get_tree().physics_frame
		if main.level_up.is_open(): main.level_up.choose(0)
		if main.blessing_screen.is_open(): return

func _answer_all() -> void:
	for i in 300:
		await get_tree().process_frame
		if main.level_up.is_open(): main.level_up.choose(0)
		elif main.blessing_screen.is_open() and not main.blessing_screen._closing: main.blessing_screen.choose(0)
		elif not get_tree().paused: return

# --- every card's text fits its card ---------------------------------------------------------

## Every upgrade at every level it can be offered at, and every blessing likewise, written on
## a card: the column of text needs no more room than the card has.
func _every_text_fits() -> void:
	var bench := Control.new()
	bench.position = Vector2(-4000, -4000)
	main.add_child(bench)
	var worst := ["", 0.0]
	var all_fit := true
	for kind in [RitualCard.Kind.UPGRADE, RitualCard.Kind.BLESSING]:
		var card := RitualCard.new(kind, 2)
		bench.add_child(card)
		for scale_k in [0.6, 1.0, 1.125, 1.2, 1.406, 1.5]:
			card.set_layout_scale(scale_k)
			var items: Array = UpgradeRegistry.all() if kind == RitualCard.Kind.UPGRADE else BlessingRegistry.all()
			for d in items:
				for owned in range(d.max_level):
					if kind == RitualCard.Kind.UPGRADE:
						card.set_upgrade(d, owned, LevelUpScreen.RARITY_COLOURS[d.rarity], LevelUpScreen.RARITY_NAMES[d.rarity])
					else:
						card.set_blessing(d, owned, "NEW  ·  I of IV")
					await get_tree().process_frame
					var box: Control = card.get_node("Box")
					var room := card.size.y - box.offset_top + box.offset_bottom
					var need := box.get_combined_minimum_size().y
					if need / room > float(worst[1]):
						worst = ["%s lv %d at x%.1f" % [d.id, owned, scale_k], need / room]
					all_fit = all_fit and need <= room
	bench.queue_free()
	check("every upgrade and blessing text, at every level, fits its card (x0.6 to x1.5)", all_fit,
		"fullest: %s at %.0f %% of the room" % [worst[0], float(worst[1]) * 100.0])

# --- level-up --------------------------------------------------------------------------------

func _level_up_look_and_motion() -> void:
	await _open_level_up()
	var s := _level_up()
	check("level-up: CHOOSE YOUR POWER, the ritual grows stronger, the level",
		s.is_open() and s._heading.text == "CHOOSE YOUR POWER" and s._sub.text == "The ritual grows stronger."
		and s._level_badge.text.begins_with("LEVEL "))
	var cards: Array = s._cards.filter(func(c: Button) -> bool: return c.visible)
	var same := true
	for i in cards.size():
		var card: RitualCard = cards[i]
		var d: UpgradeDefinition = s.offers[i]
		same = same and card.title_text() == d.title and card.description_label().text == d.describe(RunState.upgrades.level_of(d.id)) \
			and (card.get_node("Box/Key") as Label).text == str(i + 1) and card.kind == RitualCard.Kind.UPGRADE
	check("three grimoire cards: each its offer's title, effect and key", cards.size() == 3 and same)
	await _real(0.12)
	check("they come up one after another (the first well ahead of the last)",
		(cards[0] as RitualCard).appear > (cards[2] as RitualCard).appear + 0.05,
		"%.2f / %.2f" % [(cards[0] as RitualCard).appear, (cards[2] as RitualCard).appear])
	await _real(0.7)
	check("…and settle in place, fully shown, in under 0.7 s",
		cards.all(_settled))
	# Hover.
	await _mouse_to(cards[1])
	await _real(0.25)
	var c1: RitualCard = cards[1]
	check("under the mouse a card is selected, lifts and brightens", s.selected() == 1 and c1.is_highlighted()
		and c1.position.y < c1.home.y - 1.0 and not (cards[0] as RitualCard).is_highlighted())
	await _mouse_away()
	await _real(0.25)
	check("the mouse leaves: nothing selected, the card settles", s.selected() == -1 and not c1.is_highlighted())
	# Gameplay is held while choosing.
	var p0: Vector3 = main.player.global_position
	Input.action_press("move_right")
	await _key(KEY_E)
	await _real(0.3)
	Input.action_release("move_right")
	check("while choosing the game stands: paused, the player does not move or swing",
		get_tree().paused and main.player.global_position.is_equal_approx(p0) and not main.player.is_swinging())
	# A click takes the card, and the game goes on at once under the afterglow.
	var d0: UpgradeDefinition = s.offers[0]
	var lv0 := RunState.upgrades.level_of(d0.id)
	await _click(cards[0])
	check("a click takes the card: applied, the screen gone, the game unpaused",
		RunState.upgrades.level_of(d0.id) == lv0 + 1 and not s.is_open() and not get_tree().paused)
	check("…while the chosen card's afterglow is still on screen", s.afterglow_visible())
	await _real(0.6)
	check("the afterglow is gone within 0.6 s", not s.afterglow_visible())

func _level_up_input() -> void:
	var s := _level_up()
	# Keyboard: arrows, then ENTER.
	await _open_level_up()
	await _real(0.4)
	await _key(KEY_RIGHT)
	check("RIGHT with nothing selected: the first card", s.selected() == 0)
	await _key(KEY_RIGHT)
	await _key(KEY_RIGHT)
	await _key(KEY_RIGHT)
	check("RIGHT moves on and wraps round", s.selected() == 0)
	await _key(KEY_LEFT)
	check("LEFT wraps back to the last", s.selected() == 2)
	var d2: UpgradeDefinition = s.offers[2]
	var lv2 := RunState.upgrades.level_of(d2.id)
	await _key(KEY_ENTER)
	await _frames(2)
	check("ENTER takes the selected card", RunState.upgrades.level_of(d2.id) == lv2 + 1 and not s.is_open())
	# SPACE is the attack: mashed as the screen opens, it takes nothing and selects nothing.
	await _open_level_up()
	for i in 4:
		await _key(KEY_SPACE)
		await _real(0.15)
	check("SPACE (the attack) mashed as the screen opens takes nothing, selects nothing", s.is_open() and s.selected() == -1)
	await _mouse_to(s._cards[0])
	await _key(KEY_SPACE)
	await _real(0.1)
	check("…not even with a card under the mouse", s.is_open())
	await _mouse_away()
	# ENTER: the first selects the middle card, a second in the first 0.25 s does not take it.
	await _answer_all()
	await _open_level_up()
	await _key(KEY_ENTER)
	check("ENTER as the screen opens only selects the middle card", s.is_open() and s.selected() == 1)
	await _key(KEY_ENTER)
	check("…and a second ENTER inside the first 0.25 s does not take it", s.is_open())
	await _real(0.3)
	var d1: UpgradeDefinition = s.offers[1]
	var lv1 := RunState.upgrades.level_of(d1.id)
	await _key(KEY_ENTER)
	await _frames(2)
	check("after that, ENTER takes it", RunState.upgrades.level_of(d1.id) == lv1 + 1 and not s.is_open())
	# A key held from the fight sends no fresh press: nothing is taken.
	await _key(KEY_ENTER, true, false)
	await _open_level_up()
	await _real(0.5)
	var echo := InputEventKey.new()
	echo.keycode = KEY_ENTER
	echo.physical_keycode = KEY_ENTER
	echo.pressed = true
	echo.echo = true
	Input.parse_input_event(echo)
	await _frames(3)
	check("ENTER held from before the screen opened takes nothing", s.is_open() and s.selected() == -1)
	await _key(KEY_ENTER, false, true)
	# Number keys still work, and ESC still does nothing.
	await _key(KEY_ESCAPE)
	check("ESC does not skip the choice, nor open the pause panel", s.is_open() and not main.get_node("PauseMenu").is_open())
	var d3: UpgradeDefinition = s.offers[2]
	var lv3 := RunState.upgrades.level_of(d3.id)
	await _key(KEY_3)
	await _frames(2)
	check("3 takes the third card", RunState.upgrades.level_of(d3.id) == lv3 + 1 and not s.is_open())
	await _answer_all()

# --- blessing --------------------------------------------------------------------------------

func _blessing_look_and_input() -> void:
	await _open_blessing()
	var s: BlessingScreen = main.blessing_screen
	check("blessing: THE RITUAL ANSWERS, a blessing from beyond, and the pit's aside",
		s.is_open() and s._title.text == "THE RITUAL ANSWERS" and s._subtitle.text == "Choose a blessing from beyond."
		and s._flavor_line.text in BlessingScreen.SUBTITLES)
	var tabs: Array = s._tablets.filter(func(b: Button) -> bool: return b.visible)
	var same := true
	for i in tabs.size():
		var card: RitualCard = tabs[i]
		var d: BlessingDefinition = s.offers[i]
		same = same and card.kind == RitualCard.Kind.BLESSING and card.title_text() == d.title \
			and card.description_label().text == d.text_for(RunState.blessings.level_of(d.id))
	check("three arched tablets, each its blessing's name and text, unchanged", tabs.size() == 3 and same)
	check("they rise from the pit", (tabs[0] as RitualCard).drop > 1.0 or (tabs[2] as RitualCard).drop > 1.0)
	await _real(1.0)
	check("…and stand in their fan, the middle one higher",
		tabs.all(func(c: RitualCard) -> bool: return absf(c.drop) < 0.5 and c.appear >= 1.0)
		and (tabs[1] as RitualCard).home.y < (tabs[0] as RitualCard).home.y)
	await _mouse_to(tabs[2])
	await _real(0.25)
	check("under the mouse a tablet is selected and stands upright", s.selected() == 2 and (tabs[2] as RitualCard).is_highlighted()
		and absf((tabs[2] as RitualCard).rotation) < 0.01)
	await _mouse_away()
	await _key(KEY_LEFT)
	await _key(KEY_LEFT)
	check("arrows select tablets too", s.selected() == 1)
	var d: BlessingDefinition = s.offers[1]
	await _key(KEY_ENTER)
	await _frames(2)
	check("ENTER takes it: the tablet flares and falls, the game still held", RunState.blessings.level_of(d.id) == 1
		and s._closing and s.is_open() and get_tree().paused and (tabs[1] as RitualCard).flare > 0.0)
	await _key(KEY_K)
	await _frames(2)
	check("any key during the fall finishes it at once", not s.is_open() and not s._closing)
	await _answer_all()
	check("…and the game goes on", not get_tree().paused)
	# A click during the fall is spent there: with a second blessing waiting, the screen
	# comes straight back, and the same click must not take one of its tablets.
	await _open_blessing()
	await _real(0.8)
	var taken_before := RunState.blessings.order.size()
	var granted_ready: int = RunState.ledger.ready
	RunState.ledger.ready = granted_ready + 1     # a second grant queued behind this one
	var tab: RitualCard = s._tablets[1]
	await _key(KEY_2)
	await _frames(1)
	await _click(tab)
	await _frames(3)
	check("a click during the fall: the fall ends, the next blessing opens, and that click takes nothing from it",
		RunState.blessings.order.size() == taken_before + 1 and s.is_open() and not s._closing,
		"taken %d -> %d, open %s" % [taken_before, RunState.blessings.order.size(), s.is_open()])
	await _real(0.6)
	s.choose(0)
	await _real(0.1)
	await _click(s._tablets[0])
	await _frames(4)
	check("a click that ends the last fall does not swing the player as the game resumes",
		not get_tree().paused and not main.player.is_swinging())
	await _answer_all()

# --- every window ------------------------------------------------------------------------------

func _fits(cards: Array, head: Array, label: String) -> void:
	var vp := Rect2(Vector2.ZERO, main.get_viewport().get_visible_rect().size)
	var on_screen: float = main.get_viewport().get_final_transform().get_scale().x
	var inside := true
	var apart := true
	var text_px := INF
	var title_px := INF
	for i in cards.size():
		var a: RitualCard = cards[i]
		var r := Rect2(a.home, a.size)
		# The card at its most: tilted as it rests, lifted and scaled as it is under the hand.
		var hover := 1.075
		var grown := r.grow_individual(a.size.x * (hover - 1.0) * 0.5, a.size.y * (hover - 1.0) * 0.5 + 12.0 * a.k,
			a.size.x * (hover - 1.0) * 0.5, a.size.y * (hover - 1.0) * 0.5)
		var tilt := absf(deg_to_rad(a.tilt_deg)) + deg_to_rad(0.6)
		var spill := a.size.y * 0.5 * sin(tilt) + a.size.x * 0.5 * (1.0 - cos(tilt))
		inside = inside and vp.encloses(grown.grow(spill))
		for j in range(i + 1, cards.size()):
			var b: RitualCard = cards[j]
			apart = apart and not r.intersects(Rect2(b.home, b.size))
		for h in head:
			apart = apart and not r.intersects((h as Control).get_global_rect())
		text_px = minf(text_px, a.description_label().get_theme_font_size("font_size") * on_screen)
		title_px = minf(title_px, a.title_label().get_theme_font_size("font_size") * on_screen)
	var hint: Control = head[-1]
	inside = inside and vp.encloses(hint.get_global_rect())
	check("%s: all cards wholly on screen (tilted, lifted, scaled), apart from each other and the titles; the hint on screen" % label, inside and apart)
	check("%s: card text %.1f px, card titles %.1f px on screen (at least 12 and 14)" % [label, text_px, title_px],
		text_px >= 12.0 and title_px >= 14.0, "k %.3f, window x%.3f, view %s" % [(cards[0] as RitualCard).k, on_screen, vp.size])

func _layouts() -> void:
	for size in SIZES:
		# A fresh run for each window: offerings fill the pit, and a full pit ends the hunt.
		var old := main.get_instance_id()
		RunState.restart_run()
		await _wait_hunt(old)
		get_window().size = size
		await _frames(4)
		if get_window().size != size:
			check("window %s available here" % size, false, "kept %s" % get_window().size)
			continue
		await _open_level_up()
		await _real(0.7)
		var s := _level_up()
		var cards: Array = s._cards.filter(func(c: Button) -> bool: return c.visible)
		check("%dx%d: the level-up opened" % [size.x, size.y], s.is_open())
		await _fits(cards, [s._heading, s._sub, s._hint], "%dx%d level-up" % [size.x, size.y])
		await _answer_all()
		await _open_blessing()
		await _real(1.0)
		var b: BlessingScreen = main.blessing_screen
		var tabs: Array = b._tablets.filter(func(t: Button) -> bool: return t.visible)
		check("%dx%d: the blessing opened" % [size.x, size.y], b.is_open())
		await _fits(tabs, [b._title, b._subtitle, b._flavor_line, b._hint], "%dx%d blessing" % [size.x, size.y])
		await _answer_all()

# --- restart ----------------------------------------------------------------------------------

func _restart_while_open() -> void:
	await _open_level_up()
	await _real(0.4)
	_level_up().choose(0)                      # its afterglow is now on screen
	await _open_level_up()
	var old := main.get_instance_id()
	await _key(KEY_R)
	await _wait_hunt(old)
	await _frames(5)
	check("R with the cards open: a fresh run, unpaused, no card or afterglow left",
		not get_tree().paused and not main.level_up.is_open() and not main.level_up.afterglow_visible()
		and not main.blessing_screen.is_open())
