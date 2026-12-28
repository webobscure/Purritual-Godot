class_name UpgradeGuidanceJourneyTree
extends "res://tests/newcomer_journey.gd"
## Real F5, keyboard selections and a disposable profile. Inspect the offered
## cards under actual window sizes and font modes; no alternate deck in shipping.
var Guidance: Script
var card_type: Script
var screen_type: Script
const CENSER := &"pilgrim_censer"
const BELL := &"bell_of_the_vow"
const SICKLE := &"lunar_sickle"
var game: Node
var screen: Node
var access: Node
var reg: Script
var seed_id: int
var samples := 0
var worst := 0.0
var culprit := ""
var min_physical := INF

func _journey() -> void:
	if not expect(_isolated(), "disposable actual F5 guidance"): return
	root.size = Vector2i(850, 480)
	await ticks(3)
	game = await arrival(MAIN)
	if game == null: return
	run_state = root.get_node("RunState")
	seed_id = run_state.run_seed
	requested_language = "en" if seed_id == 42 else "ru"
	language = root.get_node("Language")
	access = root.get_node("Accessibility")
	reg = load("res://scripts/progression/upgrade_registry.gd")
	Guidance = load("res://scripts/progression/upgrade_guidance.gd")
	card_type = load("res://scripts/ui/ritual_card.gd")
	screen_type = load("res://scripts/ui/level_up_screen.gd")
	var guide := get_first_node_in_group("first_run_guide")
	if language.current != requested_language:
		if not await click(guide._language): return
	if not await click(guide._skip): return
	if not await hunt(game): return
	access.reduced = true # in-memory preference only
	access.changed.emit()
	screen = game.level_up
	game.waves.active = false
	game.spawner.set_enabled(false)
	game.player.auto_attack = false
	if not expect(_metadata(), "all eighteen direction IDs and every explicit pair are truthful, distinct, positive-owned, localized"): return
	var original_pool: Callable = run_state.upgrades.pool
	# Opt-in fixture pool only; actual XP modal and physical card buttons.
	if not await _open([&"strong_arms", &"thick_skin", &"ritual_strength"]): return
	if not expect(_all_match({}), "fresh actual offered cards have only directions; no unowned connection"): return
	if not await _choose(&"strong_arms"): return
	if not await _open([CENSER, BELL, &"thick_skin"]): return
	if not expect(_all_match({CENSER: &"strong_arms"}), "only actual owned Strong Arms gives Censer a carrying note"): return
	var before: Array = _ids()
	var owned: Dictionary = run_state.upgrades.owned()
	var rng: RandomNumberGenerator = run_state.rng(run_state.STREAM_UPGRADES)
	var state := rng.state
	for sz in [Vector2i(800, 600), Vector2i(850, 480), Vector2i(1280, 720)]:
		root.size = sz
		for large in [false, true]:
			access.large_text = large
			access.text_size_changed.emit()
			await ticks(5)
			if not expect(_current_fit(), "%s large=%s @%s fits actual card and every guidance line; worst %.3f, minimum %.1f px" % [requested_language, large, sz, worst, min_physical]): return
			await key(KEY_RIGHT)
			if not expect(screen.is_open() and screen.selected() >= 0 and _ids() == before and rng.state == state and run_state.upgrades.owned() == owned,
				"physical navigation/reflow preserves actual offers, RNG, owned ranks"): return
	# Language changes an already-open card's text, never its link or choice.
	language._apply("ru" if requested_language == "en" else "en")
	await ticks(4)
	if not expect(_all_match({CENSER: &"strong_arms"}) and _ids() == before and rng.state == state and run_state.upgrades.owned() == owned,
		"open choice updates localized direction and related text without redraw of offers"): return
	language._apply(requested_language)
	if not await _choose(CENSER): return
	if not await _open([&"strong_arms", &"swift_feet", &"quick_recovery"]): return
	if not expect(_all_match({&"strong_arms": CENSER, &"swift_feet": CENSER}), "reverse owned connection on real next-rank card; unrelated Quick Recovery has none"): return
	var c: Button = _card(&"strong_arms")
	if not expect(c != null and c._level.text == tr("LEVEL %d  →  %d") % [1, 2], "rank progression row remains exactly the owned/next rank"): return
	run_state.upgrades.pool = original_pool
	# Every known rank (including 046 after it merges) and every alternate
	# relation is exercised on real RitualCard controls; no fake text / estimates.
	if not await _all_layouts(): return
	# Actual restart while a mandatory card is open is allowed by the old UI.
	var old := game.get_instance_id()
	await key(KEY_R)
	for i in 180:
		if is_instance_valid(current_scene) and current_scene.get_instance_id() != old: break
		await ticks(1)
	game = await arrival(MAIN)
	if game == null or not await hunt(game): return
	screen = game.level_up
	game.waves.active = false
	game.spawner.set_enabled(false)
	if not await _open([CENSER, BELL, SICKLE]): return
	if not expect(run_state.upgrades.owned().is_empty() and _all_match({}), "real restart removes all prior owned links; no stale reused card state"): return
	# Lunar Sickle is short enough to use the full ornament budget. Verify the
	# extra air on the real offer, including the largest type at the small window.
	for dims in [Vector2i(800, 600), Vector2i(1280, 720)]:
		root.size = dims
		for large in [false, true]:
			access.large_text = large
			access.text_size_changed.emit()
			await ticks(6)
			var card: Button = _card(SICKLE)
			var icon: Control = card._icon_holder
			var center := icon.get_global_rect().get_center().y
			var outer_radius: float = card._icon_base_h * 0.6
			var icon_top_gap: float = center - outer_radius - card._top.get_global_rect().end.y
			var icon_bottom_gap: float = card._title.get_global_rect().position.y - center - outer_radius
			var divider_gap: float = card._text.get_global_rect().position.y - card._rank_strip.get_global_rect().end.y
			if not expect(_current_fit() and icon_top_gap >= 8.0 * card.k and icon_bottom_gap >= 8.0 * card.k and divider_gap >= 15.0 * card.k,
					"Lunar Sickle has breathing room around icon and divider at %s large=%s (%.1f/%.1f/%.1f)" % [dims, large, icon_top_gap, icon_bottom_gap, divider_gap]): return
	print("checks: %d    failures: 0\nRESULT: ALL PASS (%d)" % [checks, seed_id])
	quit(0)

func _metadata() -> bool:
	if Guidance.DIRECTIONS.size() != 18: return false
	for id in Guidance.DIRECTIONS:
		var d: Resource = reg.get_upgrade(id)
		var style: StringName = Guidance.direction(id)
		if d == null or style not in [Guidance.MOVEMENT, Guidance.STRIKE, Guidance.RITUAL] \
				or not Guidance.link_for(id, {}).is_empty() or not Guidance.link_for(id, {id: 5}).is_empty():
			return false
		if requested_language == "ru" and tr(style) == String(style): return false
	for pair in Guidance.LINKS:
		var a: StringName = pair[0]
		var b: StringName = pair[1]
		if a == b or a not in Guidance.DIRECTIONS or b not in Guidance.DIRECTIONS or \
				not Guidance.link_for(a, {b: 0}).is_empty() or Guidance.link_for(a, {b: 1}) != {"id": b, "note": pair[2]} or \
				Guidance.link_for(b, {a: 1}) != {"id": a, "note": pair[2]}:
			return false
		if requested_language == "ru" and tr(pair[2]) == pair[2]: return false
	# No magic cooldown claim for new armaments that do not use that stat.
	return [CENSER, BELL, SICKLE].all(func(id):return Guidance.link_for(id, {&"quick_recovery": 1}).is_empty())

func _open(ids: Array) -> bool:
	var ds: Array = ids.map(func(id): return reg.get_upgrade(id))
	run_state.upgrades.pool = func() -> Array: return ds
	run_state.experience.add_xp(run_state.experience.to_next() - run_state.experience.xp)
	for i in 120:
		if screen.is_open(): break
		await ticks(1)
	await ticks(4)
	return expect(screen.is_open() and paused and screen.offers.size() == ids.size(), "real XP choice is open with actual three cards")

func _ids() -> Array:
	return screen.offers.map(func(d): return d.id)

func _card(id: StringName) -> Button:
	var i := _ids().find(id)
	return screen._cards[i] if i >= 0 else null

func _choose(id: StringName) -> bool:
	var i := _ids().find(id)
	var before: int = run_state.upgrades.level_of(id)
	if not expect(i >= 0, "chosen card has a real offer index"): return false
	await key([KEY_1, KEY_2, KEY_3][i])
	await ticks(5)
	return expect(not screen.is_open() and not paused and run_state.upgrades.level_of(id) == before + 1,
		"physical card choice takes exactly one rank and closes")

func _all_match(expected: Dictionary) -> bool:
	for i in screen.offers.size():
		var d: Resource = screen.offers[i]
		var card: Button = screen._cards[i]
		var other: StringName = expected.get(d.id, &"")
		if card.build_direction() != Guidance.direction(d.id) or card._direction.text != tr(Guidance.direction(d.id)) \
				or not card._direction.visible or card.related_upgrade_id() != other or card._flavor.visible != (other != &""):
			return false
		if other != &"":
			var note: Dictionary = Guidance.link_for(d.id, run_state.upgrades.owned())
			if not card._flavor.text.contains(tr(reg.get_upgrade(other).title)) or not card._flavor.text.contains(tr(note.note)):
				return false
			if language.current == "ru" and not card._flavor.text.begins_with("Уже есть:"): return false
	return true

func _check_card(card: Button, label: String, on_screen: bool) -> bool:
	var box: Control = card.get_node("Box")
	var ratio := box.get_combined_minimum_size().y / (card.size.y - box.offset_top + box.offset_bottom)
	var width_ratio := box.get_combined_minimum_size().x / (card.size.x - box.offset_left + box.offset_right)
	var max_ratio := maxf(ratio,width_ratio)
	if max_ratio>worst:worst=max_ratio;culprit=label
	var ok := max_ratio<=1.001
	# Wrapped effect lines need visible leading at the actual card scale. The
	# longest rank/owned notes must still fit, without clipping off a final line.
	var body: Label = card.description_label()
	ok = ok and body.get_theme_constant("line_spacing") >= maxi(2, roundi(body.get_theme_font_size("font_size") * 0.2))
	ok = ok and body.get_visible_line_count() >= body.get_line_count()
	var bounds := card.get_global_rect().grow(1)
	if on_screen:
		ok = ok and root.get_visible_rect().encloses(bounds)
	for lab: Label in [card._title,card._text,card._level,card._direction,card._flavor,card._key]:
		if not lab.visible: continue
		var r := lab.get_global_rect()
		ok = ok and bounds.encloses(r) and lab.get_minimum_size().y <= lab.size.y+1.0 and lab.get_minimum_size().x <= lab.size.x+1.0
		if on_screen and lab in [card._direction,card._flavor]:
			var px:float=lab.get_theme_font_size("font_size")*root.get_final_transform().get_scale().x
			min_physical=minf(min_physical,px)
			ok=ok and px>=10.0
	if not ok:
		print("GUIDANCE_GEOMETRY_BAD ",label," ratio ",ratio," width ",width_ratio," card ",card.size," col ",box.size," min ",box.get_combined_minimum_size())
	return ok

func _current_fit() -> bool:
	var visible: Array = screen._cards.filter(func(c):return c.visible)
	for i in visible.size():
		var card: Button=visible[i]
		if not _check_card(card,card.title_text(),true):return false
		for j in range(i+1,visible.size()):
			if card.get_global_rect().intersects(visible[j].get_global_rect()):return false
		for label: Control in [screen._heading,screen._sub,screen._hint]:
			if card.get_global_rect().intersects(label.get_global_rect()):return false
	return true

func _all_layouts() -> bool:
	var holder := Control.new()
	game.add_child(holder)
	var card: Button = card_type.new(card_type.Kind.UPGRADE,0)
	holder.add_child(card)
	var all_owned := {}
	for id in Guidance.DIRECTIONS:all_owned[id]=1
	for large in [false,true]:
		access.large_text=large
		access.text_size_changed.emit()
		for k in [0.6,1.0,1.5]:
			card.set_layout_scale(k)
			for id in Guidance.DIRECTIONS:
				var d:Resource=reg.get_upgrade(id)
				for rank in range(d.max_level):
					card.set_upgrade(d,rank,screen_type.RARITY_COLOURS[d.rarity],screen_type.RARITY_NAMES[d.rarity],all_owned)
					await process_frame
					await process_frame
					samples+=1
					if not _check_card(card,"%s rank%d k%.1f large=%s"%[id,rank+1,k,large],false):
						return expect(false,"all owned link/rank layouts fit: "+culprit)
			for pair in Guidance.LINKS:
				for i in [0,1]:
					var d:Resource=reg.get_upgrade(pair[i])
					var ownership:Dictionary={pair[1-i]:1}
					card.set_upgrade(d,0,screen_type.RARITY_COLOURS[d.rarity],screen_type.RARITY_NAMES[d.rarity],ownership)
					await process_frame
					await process_frame
					samples+=1
					if not _check_card(card,"%s via %s large=%s k%.1f"%[pair[i],pair[1-i],large,k],false):
						return expect(false,"all alternate link layouts fit: "+culprit)
	card.queue_free()
	holder.queue_free()
	return expect(worst<=1.001,"all %d owned links/ranks/alternates fit in %s, worst %.3f (%s)"%[samples,requested_language,worst,culprit])
