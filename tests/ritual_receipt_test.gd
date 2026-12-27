extends "res://tests/spectral_leash_test.gd"
## D15-O: actual pit scoring is the only source of new altar feedback. A real E catch/throw,
## a token-validated spectral arrival, deterministic reward rolls, modal lifecycles, and
## UI geometry all use the shipped stage. The inherited helpers establish quiet fixtures;
## they never simulate a receipt by emitting its event.
const SIZES := [Vector2i(1920, 1080), Vector2i(1280, 720), Vector2i(1024, 768), Vector2i(800, 600)]
var hud: Node
var effects: Array = []
var sacrifices: Array = []
var captures := 0
var throws := 0
var stops: Array[float] = []
var shakes: Array[float] = []
var event_order: Array = []
var hp_updates: Array = []

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run_receipt.call_deferred()

func _run_receipt() -> void:
	print("=== RITUAL OFFERING RECEIPT (D15-O) ===")
	get_window().size = Vector2i(1280, 720)
	Events.offering_made.connect(func(o: Dictionary) -> void:
		made.append(o.duplicate(true))
		event_order.append("offering"))
	Events.sacrifice_effect.connect(func(labels: Array) -> void:
		effects.append(labels.duplicate())
		event_order.append("effect"))
	Events.ritual_energy_changed.connect(func(_n: int, _t: int) -> void: event_order.append("energy"))
	Events.cat_sacrificed.connect(func(c: Node3D, n: int) -> void:
		sacrifices.append([c.get_instance_id(), n])
		event_order.append("sacrifice"))
	Events.player_hp_changed.connect(func(h: int, maximum: int) -> void: hp_updates.append([h, maximum]))
	Events.cat_captured.connect(func(_c: Node3D) -> void: captures += 1)
	Events.cat_thrown.connect(func(_c: Node3D) -> void: throws += 1)
	Events.hit_stop.connect(func(ms: float) -> void: stops.append(ms))
	Events.camera_shake.connect(func(strength: float) -> void: shakes.append(strength))
	await _manual_receipt()
	await _miss_after_restart()
	await _spectral_receipt()
	await _reward_rolls()
	await _echo_receipt()
	await _resize_and_rapid()
	await _pause_death_reset()
	await _blessing_modal()
	await _slice_receipt()
	await _final_credit()
	await _end()
	print("checks: %d    failures: %d\nRESULT: %s" % [checks, failures, "ALL PASS" if failures == 0 else "FAILURES PRESENT"])
	TestExit.quit(get_tree(), 0 if failures == 0 else 1)

func _frames(n: int) -> void:
	for i in n: await get_tree().process_frame

func _fresh(mode: RunState.Mode = RunState.Mode.RUN) -> void:
	AudioManager.clock_override_ms = -1
	AudioManager.voice_ms_override = -1
	AudioManager.stop_all()
	Input.action_release("interact")
	await _start(mode)
	main.process_mode = Node.PROCESS_MODE_PAUSABLE
	main.player.auto_attack = false
	hud = main.get_node("HUD")
	effects.clear()
	sacrifices.clear()
	stops.clear()
	shakes.clear()
	event_order.clear()
	hp_updates.clear()
	captures = 0
	throws = 0
	await _frames(3)

func _e(pressed: bool) -> void:
	var key := InputEventKey.new()
	key.physical_keycode = KEY_E
	key.pressed = pressed
	Input.parse_input_event(key)

func _place_for_throw(toward: bool) -> void:
	var p: CharacterBody3D = main.player
	p.global_position = main.pit.global_position + Vector3(0, 0, 6.5)
	p.velocity = Vector3.ZERO
	p._knockback = Vector3.ZERO
	p.model_root.rotation = Vector3(0, 0.0 if toward else PI, 0)
	await _ticks(2)

func _catch_e(toward: bool) -> Node3D:
	await _place_for_throw(toward)
	var cat := _cat(CatRegistry.NORMAL, main.player.global_position + Vector3(0.7, 0, 0))
	await _ticks(2)
	_e(true)
	await _ticks(2)
	_e(false)
	for i in 120:
		if main.player.is_carrying(): break
		await _ticks(1)
	cat.set_physics_process(true)
	return cat

func _throw_e() -> void:
	_e(true)
	await _ticks(2)
	_e(false)

## Test-facing view accessors refer to actual HUD state; no alternate award computation.
func _receipt() -> Dictionary:
	return {"visible": not hud.offering_receipt_text().is_empty(), "text": hud.offering_receipt_text(),
		"credited": hud._receipt_credit, "before": hud._receipt_from, "after": hud._receipt_to,
		"target": hud._receipt_target, "left": hud._receipt_left, "final": hud._receipt_final,
		"fill": hud._receipt_fill.visible, "wipe": hud._receipt_wipe.visible,
		"alpha": hud._receipt_fill.color.a, "segment": hud.offering_receipt_segment()}

func _idle_receipt() -> bool:
	return hud._receipt_left <= 0.0 and hud.offering_receipt_text().is_empty() \
		and not hud._receipt_fill.visible and not hud._receipt_wipe.visible

func _shows(o: Dictionary) -> bool:
	if o.is_empty(): return false
	var view := _receipt()
	var delta := int(o["after"]) - int(o["before"])
	return bool(view.get("visible", false)) and int(view.get("credited", -1)) == delta \
		and view.get("text") == "OFFERING +%d" % delta \
		and int(view.get("before", -1)) == int(o["before"]) and int(view.get("after", -1)) == int(o["after"]) \
		and (delta == 0 or view.get("segment") == Vector2i(int(o["before"]), int(o["after"])))

func _credited(label: String, o: Dictionary, expected: int) -> void:
	check(label, not o.is_empty() and _shows(o) and int(o["after"]) - int(o["before"]) == expected
		and hud.energy_bar.value == float(o["after"]), "offering %s | HUD %s" % [o, _receipt()])

func _manual_receipt() -> void:
	await _fresh()
	check("fresh HUNT without tutorial shows the goal, real total, no extra modal or invented receipt",
		hud.energy_label.text == "SUMMON BOSS  0 / %d" % main.pit.target_energy and hud.hints.text.contains("FEED THE PIT TO SUMMON THE BOSS")
		and not get_tree().paused and _idle_receipt())
	main.pit.add_energy(1)
	check("debug/ordinary energy event updates bar and never invents receipt", made.is_empty() and _idle_receipt()
		and main.pit.energy == 1 and hud.energy_bar.value == 1.0)
	# Real catch plus real throw away from the pit: neither is an award on its own.
	var missed := await _catch_e(false)
	check("physical E catches and attaches the actual cat; no receipt or energy change", main.player.is_carrying()
		and hud.carry_label.text == "FACE THE PIT · LINE UP THE ARC"
		and missed.get_parent() == main.player.carry_anchor and captures == 1 and made.is_empty() and _idle_receipt())
	await _throw_e()
	check("physical E launches but never predicts a receipt", throws == 1 and not main.player.is_carrying()
		and made.is_empty() and _idle_receipt())
	check("airborne cat has neither a miss message nor a success receipt", missed.is_thrown()
		and hud.carry_label.text != "MISSED PIT · NO RITUAL ENERGY" and _idle_receipt())
	var nearby := _cat(CatRegistry.NORMAL, main.player.global_position + Vector3(0.65, 0, 0))
	for i in 100:
		if not missed.is_thrown(): break
		await _ticks(1)
	check("actual unscored landing frees the cat and explains the miss in the existing action cue",
		missed.can_be_caught() and main.player.catch_candidate() == nearby and hud.carry_label.visible and hud.carry_label.text == "MISSED PIT · NO RITUAL ENERGY")
	await _ticks(130)
	check("expiry restores the real catch prompt for the nearby cat", hud.carry_label.text == "E CATCH")
	nearby.queue_free()
	check("missed airborne throw really scores nothing", made.is_empty() and main.pit.energy == 1 and _idle_receipt())
	if is_instance_valid(missed): missed.queue_free()
	await _ticks(2)
	var cat := await _catch_e(true)
	var cat_id := cat.get_instance_id()
	var serial: int = cat.serial
	check("second physical E catch shows where to throw and why", captures == 2 and main.player.is_carrying()
		and hud.carry_label.text == "E  THROW INTO PIT · FEED RITUAL")
	var stats := RunState.stats.snapshot()
	var hp: int = main.player.health.hp
	var world_before := int(main.pit.presentation.started.get(&"offering", 0))
	AudioManager.stop_all()
	AudioManager.reset_stats()
	AudioManager.clock_override_ms = 10000
	AudioManager.voice_ms_override = 1000
	stops.clear()
	shakes.clear()
	event_order.clear()
	await _throw_e()
	check("actual valid throw shows no receipt at launch", made.is_empty() and main.pit.energy == 1 and _idle_receipt())
	for i in 120:
		if not made.is_empty(): break
		await _ticks(1)
	if made.is_empty():
		check("ballistic contact produces offering", false)
		return
	var o: Dictionary = made[-1]
	_credited("real ballistic pit contact shows exact +3 credit", o, 3)
	check("original receipt and gameplay event order", made.size() == 1 and o["id"] == serial and o["manual"]
		and o["source"] == &"manual_throw" and sacrifices == [[cat_id, 3]] and RunState.ledger.offerings == 1
		and event_order == ["energy", "sacrifice", "offering"] and o.get("reward_labels", []) == [])
	check("normal offering leaves player stats and HP unchanged", RunState.stats.snapshot() == stats and main.player.health.hp == hp)
	check("existing world ceremony, sound, shake and hit-stop occur once, no new cues", int(main.pit.presentation.started.get(&"offering", 0)) == world_before + 1
		and AudioManager.admitted == 3 and AudioManager.dropped == 0 and AudioManager._last_start.size() == 3
		and AudioManager.instances("cat_throw") == 1 and AudioManager.instances("cat_meow") == 1 and AudioManager.instances("ritual_accept") == 1
		and stops == [Balance.HIT_STOP_SMALL_MS] and shakes == [0.30], str(AudioManager._last_start.keys()))
	AudioManager.clock_override_ms = -1
	AudioManager.voice_ms_override = -1
	AudioManager.stop_all()
	var before := _receipt()
	var dup := _cat(CatRegistry.BLACK, main.pit.global_position)
	dup.serial = serial
	check("duplicate scored serial rejected before credit, effects or HUD receipt change", not main.pit._swallow(dup)
		and not dup.has_scored() and made.size() == 1 and main.pit.energy == 4 and effects.is_empty() and _receipt() == before)
	dup.queue_free()
	main.pit.set_accepting(false)
	var refused := _cat(CatRegistry.FAT, main.pit.global_position)
	check("closed pit refusal is not a receipt", not main.pit._swallow(refused) and not refused.has_scored()
		and made.size() == 1 and main.pit.energy == 4 and _receipt() == before)
	refused.queue_free()
	main.pit.set_accepting(true)

func _miss_after_restart() -> void:
	await _fresh()
	var c := await _catch_e(false)
	await _throw_e()
	var old_run: int = RunState.run_number
	RunState.begin_run(RunState.Mode.RUN, 516)
	for i in 100:
		if not c.is_thrown(): break
		await _ticks(1)
	check("an old ballistic landing after a run reset cannot create current miss or offering feedback",
		c.can_be_caught() and RunState.run_number != old_run and hud._miss_left == 0.0
		and hud.carry_label.text != "MISSED PIT · NO RITUAL ENERGY" and _idle_receipt() and made.is_empty())

func _spectral_receipt() -> void:
	await _fresh()
	_unlock()
	var c := _cat(CatRegistry.BLACK, Vector3(0, 0, 20))
	var previous_count := made.size()
	var deliveries := RunState.ledger.deliveries
	check("real spectral binding commits a live token", await _launch(c))
	if main.leash.flights.is_empty(): return
	var token: Dictionary = main.leash.flights[0]["token"].duplicate()
	c.global_position = main.pit.global_position + Vector3.UP * 0.4
	var before := _receipt()
	var luck := RunState.value(RunState.LUCK)
	var energy: int = main.pit.energy
	check("binding/flight does not create an award", made.size() == previous_count)
	main.pit.set_accepting(false)
	check("validated spectral delivery to closed pit changes neither receipt nor score", not main.pit.accept_spectral_delivery(c, token)
		and not c.has_scored() and made.size() == previous_count and _receipt() == before)
	main.pit.set_accepting(true)
	check("real live flight token accepted at the public arrival boundary", main.pit.accept_spectral_delivery(c, token))
	if made.size() <= previous_count: return
	var o: Dictionary = made[-1]
	_credited("spectral arrival shows actual credited Black-cat energy", o, 9)
	check("spectral award keeps original source, effect, and no extra manual delivery", o["source"] == &"spectral_leash"
		and not o["manual"] and RunState.ledger.deliveries == deliveries and main.pit.energy == energy + 9
		and is_equal_approx(RunState.value(RunState.LUCK), luck + 0.1) and o["reward_labels"] == ["FORTUNE FAVOURS  +LUCK"])
	var latest := _receipt()
	check("repeated token cannot earn a second receipt or effect", not main.pit.accept_spectral_delivery(c, token)
		and made.size() == previous_count + 1 and _receipt() == latest and is_equal_approx(RunState.value(RunState.LUCK), luck + 0.1))
	main.leash.cancel_all()
	Input.action_release("spectral_leash")

## Select an exact existing effect roll by finding a seed on a separate RNG, then seed
## only the one real gameplay stream. The fixture never pre-applies the effect.
func _roll(hi: int, want: int) -> int:
	var oracle := RandomNumberGenerator.new()
	for seed_value in 1000:
		oracle.seed = seed_value
		if oracle.randi_range(0, hi) == want:
			RunState.rng(RunState.STREAM_SACRIFICE_EFFECTS).seed = seed_value
			return oracle.state
	check("fixture found requested effect roll", false)
	return -1

func _reward_rolls() -> void:
	await _fresh()
	RunState.stats.add_modifier(RunState.RITUAL_ENERGY_GAIN, StatBlock.MULT, 0.21, &"qa_receipt")
	var next_rng_state := _roll(5, 4)
	var ghost_base := CatRegistry.get_species(CatRegistry.GHOST).ritual_energy
	var expected := roundi(float(ghost_base + 3) * 1.21)
	var o := _offer(CatRegistry.GHOST)
	_credited("wild +3 bonus rides the 21% multiplier, then original rounding", o, expected)
	check("raw rolled award and actual label use same transaction", int(o["energy"]) == expected
		and o["reward_labels"] == ["WILD MAGIC  ENERGY BONUS"] and effects[-1] == o["reward_labels"]
		and hud.toast_text() == "WILD MAGIC  ENERGY BONUS"
		and RunState.rng(RunState.STREAM_SACRIFICE_EFFECTS).state == next_rng_state)
	next_rng_state = _roll(4, 2)
	var gain_before := RunState.value(RunState.RITUAL_ENERGY_GAIN)
	o = _offer(CatRegistry.GOLDEN)
	var gain_after := RunState.value(RunState.RITUAL_ENERGY_GAIN)
	expected = roundi(float(CatRegistry.get_species(CatRegistry.GOLDEN).ritual_energy) * gain_after)
	_credited("Golden greed multiplier affects its own offering before original rounding", o, expected)
	check("Golden effect still grants exact persistent stat and its real labels", is_equal_approx(gain_after, gain_before * 1.25)
		and int(o["energy"]) == expected and o["reward_labels"] == ["GOLDEN BOON", "+25% RITUAL ENERGY"]
		and hud.toast_text() == "GOLDEN BOON  ·  +25% RITUAL ENERGY"
		and RunState.rng(RunState.STREAM_SACRIFICE_EFFECTS).state == next_rng_state)
	# Use actual damage so the HP HUD really starts at a lower value. Full, clipped and
	# partial heals must report the accepted HP delta, not the requested two points.
	for missing in [0, 1, 2, 3]:
		await _fresh()
		if missing > 0:
			main.player.health._invuln_left = 0.0
			main.player.health.apply_damage(missing)
			HitStop.reset()
		var hp_before: int = main.player.health.hp
		var hp_max: int = main.player.health.max_hp
		check("real damage fixture: %d missing HP is already reflected in HUD" % missing,
			hp_before == hp_max - missing and hud.hp_label.text == "HP  %d / %d" % [hp_before,hp_max])
		hp_updates.clear()
		_roll(5, 1)
		o = _offer(CatRegistry.GHOST)
		var healed: int = main.player.health.hp - hp_before
		var label := "WILD MAGIC  +%d HP" % healed
		var expected_updates := [[hp_before + healed, hp_max]] if healed > 0 else []
		check("Ghost heal with %d HP missing reports exactly the HP actually restored" % missing,
			healed == mini(2, missing) and o["reward_labels"] == [label] and effects[-1] == [label]
			and hud.toast_text() == label and hp_updates == expected_updates
			and hud.hp_label.text == "HP  %d / %d" % [hp_before + healed,hp_max])
	for missing in [0,1,5]:
		await _fresh()
		var mh:Health=main.player.health
		# Quiet inherited fixture protected HP; disable that fixture only to
		# apply a real wound, not to manufacture the player's resulting HP.
		mh._invuln_left=0.0
		if missing>0:mh.apply_damage(missing)
		HitStop.reset()
		var mushroom_before:int=mh.hp
		var mushroom_max:int=mh.max_hp
		var reported:Array=[]
		mh.healed.connect(func(n:int,remaining:int):reported.append([n,remaining]))
		hp_updates.clear()
		var stat_before:=RunState.stats.snapshot()
		o=_offer(CatRegistry.MUSHROOM)
		var healed:int=mini(missing,maxi(1,roundi(mushroom_max*SacrificeEffects.SPORE_MEND_SHARE)))
		var label:="SPORE MEND  +%d HP"%healed
		var updates:=[ [mushroom_before+healed,mushroom_max] ] if healed>0 else []
		var heal_events:=[ [healed,mushroom_before+healed] ] if healed>0 else []
		check("Spore Mend with %d missing HP reports actual capped heal (zero emits no heal), one ordinary offer"%missing,
			mh.hp==mushroom_before+healed and mh.max_hp==mushroom_max and o["reward_labels"]==[label]
			and hud.toast_text()==label and effects[-1]==[label] and hp_updates==updates and reported==heal_events
			and hud.hp_label.text=="HP  %d / %d"%[mh.hp,mushroom_max] and o.energy==5 and RunState.stats.snapshot()==stat_before)
		await _ticks(40)
		check("no passive or repeated heal after Mushroom offering",mh.hp==mushroom_before+healed and reported==heal_events)
	await _fresh()
	RunState.blessings.take(BlessingRegistry.get_blessing(BlessingRegistry.THE_PIT_REMEMBERS))
	for i in 3:_offer()
	_offer(CatRegistry.MUSHROOM)
	var mh:Health=main.player.health
	mh._invuln_left=0.
	mh.apply_damage(2);HitStop.reset()
	var echo_hp:=mh.hp
	var echoes:=RunState.ledger.echoes
	o=_offer()
	check("the fifth delivery cannot echo a previous Mushroom heal",mh.hp==echo_hp and RunState.ledger.echoes==echoes and o.reward_labels.is_empty())
	await _fresh()
	var doomed:Health=main.player.health
	doomed._invuln_left=0.
	var late_cat:=_cat(CatRegistry.MUSHROOM,main.pit.global_position)
	doomed.apply_damage(doomed.hp);HitStop.reset()
	await _ticks(2)
	var first_energy:int=main.pit.energy
	check("a lethal real wound closes offering; an unaccepted Mushroom can never resurrect",not doomed.is_alive() and not main.pit._swallow(late_cat) and doomed.hp==0 and main.pit.energy==first_energy and made.is_empty())

func _echo_receipt() -> void:
	await _fresh()
	RunState.blessings.take(BlessingRegistry.get_blessing(BlessingRegistry.THE_PIT_REMEMBERS))
	for i in 3: _offer()
	_offer(CatRegistry.BLACK)
	var luck := RunState.value(RunState.LUCK)
	var hp := RunState.value(RunState.MAX_HP)
	var count := made.size()
	effects.clear()
	event_order.clear()
	var o := _offer(CatRegistry.FAT)
	_credited("the fifth offering credits only Fat-cat energy, never the echo", o, 6)
	var main_label := "HEARTY OFFERING  +1 MAX HP"
	var echo_label := "THE PIT REMEMBERS: FORTUNE FAVOURS  +LUCK"
	check("main and real echo are retained together, no second offering", made.size() == count + 1
		and RunState.ledger.echoes == 1 and o["reward_labels"] == [main_label, echo_label]
		and effects == [[main_label], [echo_label]] and event_order == ["effect", "energy", "effect", "sacrifice", "offering"]
		and is_equal_approx(RunState.value(RunState.LUCK), luck + 0.1) and is_equal_approx(RunState.value(RunState.MAX_HP), hp + 1))
	check("the existing sacrifice toast presents both true labels", hud.toast_text() == main_label + "\n" + echo_label)
	var before_replay := _receipt()
	var original_text: String = hud.toast_text()
	var tween_id: int = hud._toast_tween.get_instance_id()
	Events.offering_made.emit(o)
	check("replaying the same recorded public event cannot restart the receipt or replace combined effects",
		_receipt() == before_replay and hud.toast_text() == original_text and hud._toast_tween.get_instance_id() == tween_id
		and RunState.ledger.offerings == count + 1)
	# The old announcement slot can coexist with the real two-line receipt, including the
	# now unlocked Spectral Leash panel. This fixture shows an announcement, not a score.
	hud.show_announcement("A GOLDEN CAT HAS APPEARED.", 2.6)
	var was := get_window().size
	for sz in SIZES:
		get_window().size = sz
		await _ticks(2)
		await _frames(3)
		var toast: Label = hud._toast
		var announce: Label = hud._announce
		var vp := get_viewport().get_visible_rect()
		var onscreen: float = get_viewport().get_final_transform().get_scale().x
		var leash: Control = hud.get_node_or_null("SpectralLeashHUD")
		var leash_clear := leash != null and leash.visible and not leash.get_global_rect().intersects(toast.get_global_rect())
		check("%s: combined actual reward text is centred, readable, on-screen and separate from announcement/leash" % sz,
			vp.encloses(toast.get_global_rect()) and absf(toast.get_global_rect().get_center().x - vp.get_center().x) < 2.0
			and toast.get_theme_font_size("font_size") * onscreen >= 12.0 and toast.get_line_count() >= 2
			and toast.get_line_count() <= 3 and not announce.get_global_rect().intersects(toast.get_global_rect()) and leash_clear
			and hud.toast_text() == original_text,
			"toast %s, announce %s, leash %s, lines %d" % [toast.get_global_rect(), announce.get_global_rect(),
				leash.get_global_rect() if leash != null else Rect2(), toast.get_line_count()])
	get_window().size = was

func _resize_and_rapid() -> void:
	await _fresh()
	var old_size := get_window().size
	for sz in SIZES:
		get_window().size = sz
		await _ticks(3)
		await _frames(3)
		var altar_before: Rect2 = hud._altar.get_global_rect()
		var bar_before: Rect2 = hud.energy_bar.get_global_rect()
		var o := _offer(CatRegistry.NORMAL)
		await _frames(3)
		_credited("%s maintains current receipt while resizing" % sz, o, 3)
		_check_geometry(sz, o)
		check("%s: receipt creates no layout jump" % sz, hud._altar.get_global_rect().is_equal_approx(altar_before)
			and hud.energy_bar.get_global_rect().is_equal_approx(bar_before))
	get_window().size = old_size
	await _frames(3)
	await _rapid_receipts()

func _check_geometry(sz: Vector2i, o: Dictionary) -> void:
	var vp := get_viewport().get_visible_rect()
	var scale: float = get_viewport().get_final_transform().get_scale().x
	var bar: ProgressBar = hud.energy_bar
	var fill: ColorRect = hud._receipt_fill
	var wipe: ColorRect = hud._receipt_wipe
	var tag: Label = hud._receipt_label
	var altar: Rect2 = hud._altar.get_global_rect()
	var cast: Rect2 = hud._cast_plate.get_global_rect()
	var l := bar.size.x * float(o["before"]) / float(main.pit.target_energy)
	var r := bar.size.x * float(o["after"]) / float(main.pit.target_energy)
	var fill_rect := fill.get_rect()
	# The actual gold segment's horizontal boundaries follow credit fractions, with
	# at most a few virtual pixels trimmed for the ornate bar's border/corners.
	check("%s: gold segment is the actual newly credited portion, not a second or full bar" % sz,
		fill.visible and fill_rect.size.x > 0.0 and fill_rect.position.x >= 0.0 and fill_rect.end.x <= bar.size.x + 0.01
		and absf(fill_rect.position.x - l) <= 4.0 and absf(fill_rect.end.x - r) <= 4.0
		and fill_rect.position.y >= 0.0 and fill_rect.end.y <= bar.size.y + 0.01
		and (not wipe.visible or Rect2(Vector2.ZERO,bar.size).encloses(wipe.get_rect())), str(fill_rect))
	var ticks_ok := true
	for i in RunState.ledger.thresholds.size():
		var tick: ColorRect = hud._ticks[i]
		var tx := bar.size.x * float(RunState.ledger.thresholds[i]) / float(main.pit.target_energy)
		ticks_ok = ticks_ok and tick.visible and absf(tick.position.x + tick.size.x * 0.5 - tx) < 0.05 \
			and fill.get_index() < tick.get_index() and wipe.get_index() < tick.get_index()
	check("%s: blessing ticks and next diamond remain above the credit segment, original thresholds" % sz,
		ticks_ok and RunState.ledger.thresholds == [19,52,86,121] and fill.get_index() < hud._next_mark.get_index()
		and wipe.get_index() < hud._next_mark.get_index())
	check("%s: +credit and energy read within the original altar; no overlap with ability plate" % sz,
		tag.visible and vp.encloses(altar) and altar.encloses(tag.get_global_rect()) and not altar.intersects(cast)
		and tag.get_theme_font_size("font_size") * scale >= 12.0 and hud.energy_label.get_theme_font_size("font_size") * scale >= 12.0
		and hud.energy_label.text.contains("%d / %d" % [int(o["after"]),main.pit.target_energy]),
		"tag %s, altar %s, font %.1f" % [tag.get_global_rect(),altar,tag.get_theme_font_size("font_size")*scale])
	var header: Label = hud.energy_label
	var header_w := header.get_theme_font("font").get_string_size(header.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
		header.get_theme_font_size("font_size")).x + 2.0 * header.get_theme_constant("outline_size")
	check("%s: energy caption and right-side credit have separate text space" % sz,
		header_w <= tag.position.x + 1.0, "caption width %.1f, credit starts %.1f" % [header_w,tag.position.x])
	check("%s: retained presentation controls do not intercept mouse input" % sz,
		tag.mouse_filter == Control.MOUSE_FILTER_IGNORE and fill.mouse_filter == Control.MOUSE_FILTER_IGNORE
		and wipe.mouse_filter == Control.MOUSE_FILTER_IGNORE and tag.get_parent() == hud.energy_label
		and fill.get_parent() == bar and wipe.get_parent() == bar)

func _rapid_receipts() -> void:
	var nodes := [hud._receipt_label.get_instance_id(), hud._receipt_fill.get_instance_id(), hud._receipt_wipe.get_instance_id()]
	var child_count: int = hud.energy_bar.get_child_count()
	var last := {}
	var ok := true
	var count := made.size()
	for i in 12:
		last = _offer(CatRegistry.NORMAL)
		ok = ok and _shows(last) and hud._receipt_credit == 3
	check("twelve rapid actual receipts replace, never accumulate or sum the previous credit", ok and made.size() == count + 12
		and RunState.ledger.offerings == count + 12 and _shows(last))
	check("rapid awards retain exactly the same three controls and child count",
		nodes == [hud._receipt_label.get_instance_id(), hud._receipt_fill.get_instance_id(), hud._receipt_wipe.get_instance_id()]
		and hud.energy_bar.get_child_count() == child_count)
	var previous_alpha: float = hud._receipt_fill.color.a
	HitStop.reset()
	for i in 100:
		if hud._receipt_left <= 0.30: break
		await _ticks(1)
	check("credit highlight is a finite fading overlay, never changes accumulated actual energy",
		_hud_receipt_age_valid() and hud._receipt_fill.color.a < previous_alpha and hud.energy_bar.value == float(last["after"]))
	main.pit.add_energy(1)
	check("debug gain while active clears old receipt, not a new score", _idle_receipt() and made.size() == count + 12
		and hud.energy_bar.value == float(int(last["after"]) + 1))
	Events.offering_made.emit(last)
	check("stale replay after debug energy cannot resurrect the old receipt", _idle_receipt())
	# An accepted zero-credit fixture still consumes and counts normally; no fake gold bar.
	RunState.stats.set_base(RunState.RITUAL_ENERGY_GAIN,0.0)
	var zero := _offer(CatRegistry.NORMAL)
	_credited("accepted zero-credit offering says +0, not base +3", zero, 0)
	check("zero-credit receipt has no filled segment", not hud._receipt_fill.visible and not hud._receipt_wipe.visible)

func _hud_receipt_age_valid() -> bool:
	return hud._receipt_left > 0.0 and hud._receipt_left < hud.RECEIPT_S

func _pause_death_reset() -> void:
	await _fresh()
	var o := _offer(CatRegistry.FAT)
	check("the Fat-cat effect toast and credited award really exist before pause", _shows(o)
		and hud.toast_text() == "HEARTY OFFERING  +1 MAX HP")
	var first := _receipt()
	Pause.request(&"receipt_test")
	await _ticks(30)
	await _frames(3)
	check("tree pause freezes the same visible credit while clearing the reward toast", _shows(o)
		and _receipt() == first and hud.toast_text().is_empty())
	Pause.release(&"receipt_test")
	# Exercise an actual level-up choice rather than a synthetic modal signal.
	main.modals.process_mode = Node.PROCESS_MODE_ALWAYS
	main.level_up.process_mode = Node.PROCESS_MODE_ALWAYS
	main.blessing_screen.process_mode = Node.PROCESS_MODE_ALWAYS
	RunState.experience.add_xp(RunState.experience.to_next())
	for i in 120:
		if main.level_up.is_open(): break
		await _ticks(1)
	check("actual XP modal opens while receipt time is retained but its visuals hide", main.level_up.is_open()
		and get_tree().paused and hud._receipt_left > 0.0 and hud.offering_receipt_text().is_empty()
		and not hud._receipt_fill.visible and not hud._receipt_wipe.visible)
	first = _receipt()
	await _ticks(30)
	check("modal holds hidden receipt and fade clock", _receipt() == first)
	if main.level_up.is_open(): main.level_up.choose(0)
	await _frames(3)
	check("closing the choice restores the same unexpired credit, not the cleared toast", _shows(o)
		and made.size() == 1 and hud.toast_text().is_empty())
	for i in 240:
		if _idle_receipt(): break
		await _ticks(1)
	check("after answer, the resumed receipt expires on game time and caption returns to canonical total",
		not get_tree().paused and _idle_receipt() and hud.energy_label.text == "SUMMON BOSS  %d / %d" % [main.pit.energy,main.pit.target_energy])
	o = _offer(CatRegistry.FAT)
	check("fresh receipt and effect toast shown before actual death", _shows(o) and not hud.toast_text().is_empty())
	main.player.health._invuln_left = 0.0
	main.player.health.apply_damage(main.player.health.hp)
	check("actual death/DEFEAT immediately clears receipt and reward toast", main.flow.state_name() == "DEFEAT"
		and _idle_receipt() and hud.toast_text().is_empty())
	await _fresh()
	o = _offer(CatRegistry.BLACK)
	check("new run can show the first receipt again", _shows(o) and not hud.toast_text().is_empty())
	RunState.begin_run(RunState.Mode.RUN, 516)
	check("explicit same-player run reset clears old receipt and toast", _idle_receipt() and hud.toast_text().is_empty())
	Events.offering_made.emit(o)
	check("old run's receipt cannot leak into the new run", _idle_receipt() and hud.toast_text().is_empty())

func _blessing_modal() -> void:
	await _fresh()
	_offer(CatRegistry.GHOST)
	_offer(CatRegistry.FAT)
	main.modals.process_mode = Node.PROCESS_MODE_ALWAYS
	main.level_up.process_mode = Node.PROCESS_MODE_ALWAYS
	main.blessing_screen.process_mode = Node.PROCESS_MODE_ALWAYS
	var o := _offer(CatRegistry.NORMAL)
	for i in 120:
		if main.blessing_screen.is_open(): break
		await _ticks(1)
	check("third actual delivery reaches blessing modal, holding the accepted credit invisibly",
		main.blessing_screen.is_open() and get_tree().paused and hud._receipt_left > 0.0
		and hud.offering_receipt_text().is_empty() and not hud._receipt_fill.visible)
	var left: float = hud._receipt_left
	await _ticks(20)
	check("real blessing modal does not spend the receipt lifetime", is_equal_approx(hud._receipt_left,left))
	if main.blessing_screen.is_open(): main.blessing_screen.choose(0)
	# Unlike XP, the actual tablet performs its .12s flare + .38s fall while
	# the tree is still paused. Wait for the real screen finish/handoff,
	# not an arbitrary number of rendered frames on a headless executor.
	check("chosen tablet enters its real closing animation without spending receipt time",
		main.blessing_screen.is_open() and main.blessing_screen._closing and get_tree().paused
		and is_equal_approx(hud._receipt_left,left))
	for i in 180:
		if not main.blessing_screen.is_open() and not main.modals.any_open(): break
		await _ticks(1)
	await _frames(3)
	check("answering blessing restores the same credited delivery", _shows(o) and made.size() == 3
		and not get_tree().paused and not main.modals.any_open() and RunState.blessings.order.size() == 1,
		"open %s closing %s paused %s choices %d receipt %s" % [main.blessing_screen.is_open(),
		main.blessing_screen._closing,get_tree().paused,RunState.blessings.order.size(),_receipt()])

func _slice_receipt() -> void:
	await _fresh(RunState.Mode.SLICE)
	var o := _offer(CatRegistry.NORMAL)
	_credited("SLICE has the same truthful delta readout without creating blessing thresholds", o, 3)
	check("SLICE still has no blessing ticks or XP progression", RunState.ledger.thresholds.is_empty()
		and not hud._ritual_row.visible and not hud._xp.visible and not hud._next_mark.visible
		and hud._ticks.all(func(t: ColorRect) -> bool: return not t.visible))

func _final_credit() -> void:
	await _fresh()
	get_window().size = Vector2i(800, 600)
	await _ticks(3)
	await _frames(3)
	main.pit.add_energy(main.pit.target_energy - 2)
	check("debug gain to near cap is not receipt", _idle_receipt() and made.is_empty())
	var o := _offer(CatRegistry.FAT)
	_credited("final overshoot shows credited +2, not raw +6", o, 2)
	check("completion remains atomic after original scoring and ledger, no extra blessing", int(o["energy"]) == 6
		and main.pit.energy == main.pit.target_energy and main.flow.state_name() == "RITUAL_COMPLETE"
		and RunState.ledger.closed and RunState.ledger.ready == 0 and made.size() == 1)
	await _ticks(20)
	await _frames(3)
	check("final accepted receipt gets a real visible beat during RITUAL_COMPLETE", _shows(o) and hud._receipt_final
		and main.flow.state_name() == "RITUAL_COMPLETE" and hud.toast_text().is_empty())
	_check_geometry(get_window().size, o)
	for i in 600:
		if main.flow.state_name() == "BOSS_SUMMON": break
		await _ticks(1)
	check("BOSS_SUMMON clears receipt and does not invent another", main.flow.state_name() == "BOSS_SUMMON" and _idle_receipt() and made.size() == 1)

	await _fresh()
	main.pit.add_energy(main.pit.target_energy)
	check("debug completion has no final receipt even though ritual completes", made.is_empty()
		and main.flow.state_name() == "RITUAL_COMPLETE" and _idle_receipt())
