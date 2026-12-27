extends Node
## Ordinary RUN and explicit trial roster: real seeded selection, shipped flow, authored Sphynx model,
## exact disc/annulus timing, true Health, radius-aware existing combat and victory.
const ROSTER := preload("res://scripts/bosses/boss_roster.gd")
const ORACLE := preload("res://scripts/bosses/veiled_oracle.gd")
const TRIAL := preload("res://scenes/dev/boss_roster_trial.tscn")
const MAIN := preload("res://scenes/world/ritual_clearing.tscn")
const CAT := preload("res://scenes/entities/cat.tscn")
const BOLT := preload("res://scripts/weapons/spirit_bolt.gd")
const CONTACT := preload("res://scripts/presentation/impact_contact.gd")
const ARMAMENT_TARGETS := preload("res://scripts/weapons/armament_targets.gd")
const EPS := 0.0001

var checks := 0
var failures := 0
var main: Node
var player: CharacterBody3D
var boss: CharacterBody3D
var hud: Node
var _oracle_seed := -1
var _great_seed := -1
var _regent_seed := -1
var _bengal_seed := -1
var _lunar_seed := -1
var _neutral_oracle_seed := -1
var _fresh_count := 0

func check(label: String, yes: bool, detail := "") -> void:
	checks += 1
	if not yes: failures += 1
	print("  [%s] %s%s" % ["PASS" if yes else "FAIL", label, "   " + detail if not detail.is_empty() else ""])

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()

func _run() -> void:
	print("=== BOSS ROSTER / VEILED ORACLE ===")
	if "--route-trial" in OS.get_cmdline_user_args():
		await _packaged_route_entry()
		await _dispose()
		print("checks: %d    failures: %d" % [checks, failures])
		print("RESULT: %s" % ("ALL PASS" if failures == 0 else "FAILURES PRESENT"))
		TestExit.quit(get_tree(), 0 if failures == 0 else 1)
		return
	_seed_roster()
	await _ordinary_journal()
	_geometry()
	await _fresh()
	await _actual_combat_radii()
	await _oracle_armaments()
	_pulse_cycles()
	await _actual_evade()
	await _guard_pause_reset()
	await _fresh()
	await _victory()
	await _dispose()
	await _fresh()
	_player_defeat()
	await _dispose()
	print("checks: %d    failures: %d" % [checks, failures])
	print("RESULT: %s" % ("ALL PASS" if failures == 0 else "FAILURES PRESENT"))
	TestExit.quit(get_tree(), 0 if failures == 0 else 1)

## Optional launch smoke uses the same ordinary scene as a packaged game, not
## a dev scene or manual injection into LevelFlow's trial fields.
func _packaged_route_entry() -> void:
	RunState.requested_mode = RunState.Mode.RUN
	RunState.requested_seed = 642
	main = MAIN.instantiate()
	main.process_mode = Node.PROCESS_MODE_PAUSABLE
	get_tree().root.add_child(main)
	get_tree().current_scene = main
	for i in 200:
		if main.flow.state_name() == "HUNT": break
		await _ticks(1)
	player = main.player
	main.waves.active = false
	main.enemy_spawner.clear()
	main.modals.process_mode = Node.PROCESS_MODE_DISABLED
	main.blessing_screen.process_mode = Node.PROCESS_MODE_DISABLED
	main.level_up.process_mode = Node.PROCESS_MODE_DISABLED
	player.auto_attack = false
	var omens: Node3D = main.get_node_or_null("World/ForkedOmens")
	check("actual ordinary runtime scene enables comparison route geometry and omens by route CLI", main.scene_file_path == MAIN.resource_path \
		and not main.flow.boss_roster_trial and is_instance_valid(omens) and omens.options.size() == 2)
	if not is_instance_valid(omens): return
	var route: StringName = omens.options[1].id
	var zone: StringName = omens.options[1].zone
	player.global_position = omens.options[1].gate
	player.velocity = Vector3.ZERO
	for i in 120:
		if omens.selection == 1: break
		await _ticks(1)
	check("standing still in actual route gate commits real Whisper omen", omens.selection == 1 and route == &"whisper")
	var override_id := &""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--boss="): override_id = StringName(arg.get_slice("=", 1))
	var expected := ROSTER.select(true, route, zone, override_id)
	var journal := main.get_node("BestiaryRecorder")
	var path := "user://bestiary_test_trial_%d.json" % OS.get_process_id()
	check("experimental route launch cannot write even an explicitly offered isolated profile", journal.use_test_profile(path) \
		and not journal.prepare() and journal.profile.catalog.pages.size() == 20)
	main.pit.add_energy(main.pit.target_energy)
	for i in 600:
		if main.flow.state_name() == "BOSS_FIGHT": break
		await _ticks(1)
	boss = main.flow.boss
	check("actual summon retains selected closed omen and uses real run-seed roster", omens.route_state == omens.CLOSED \
		and main.flow._boss_route == route and main.flow._boss_zone == zone and main.flow.selected_boss_id() == expected \
		and is_instance_valid(boss) and boss.boss_id() == expected and main.flow.state_name() == "BOSS_FIGHT")
	if is_instance_valid(boss):
		var key := "boss/" + String(expected)
		boss.health.apply_damage(boss.health.hp, player)
		await _frames(3)
		check("forced trial resolves a real victory for %s but writes no stamps or save" % key,
			journal._boss_id() == key and main.flow.state_name() == "VICTORY" and not journal.prepare()
			and journal.profile.seen_count() == 0 and not FileAccess.file_exists(path) and not FileAccess.file_exists(path + ".bak"))

func _reference_pick(route: StringName, zone: StringName) -> StringName:
	# Intentional five-boss release: independently specified stable sorted
	# ids/affinities, one exact private seeded roll. No extra production RNG.
	var ids: Array[StringName] = [ROSTER.BENGAL, ROSTER.REGENT, ROSTER.GREAT_ONE, ROSTER.LUNAR, ROSTER.ORACLE]
	var weights: Array[int] = [2 if zone==&"forest" else 1, 2 if zone==&"forest" else 1,
		2 if route==&"hearth" or zone in [&"forest",&"swamp"] else 1,
		2 if zone==&"ruins" else 1,
		2 if route==&"whisper" or zone in [&"graveyard",&"ruins"] else 1]
	var sum:=0
	for weight in weights:sum+=weight
	var rng:=RunState.make_rng(ROSTER.STREAM)
	var roll:=rng.randi_range(0,sum-1)
	for i in ids.size():
		if roll<weights[i]:return ids[i]
		roll-=weights[i]
	return &""

func _seed_roster() -> void:
	var no_route := {ROSTER.GREAT_ONE: 0, ROSTER.ORACLE: 0, ROSTER.REGENT: 0, ROSTER.BENGAL: 0, ROSTER.LUNAR: 0}
	var hearth := no_route.duplicate()
	var whisper := no_route.duplicate()
	var swamp := no_route.duplicate()
	var stable := true
	var independent := true
	var exact_release := true
	for seed in range(1024):
		RunState.begin_run(RunState.Mode.RUN, seed)
		var other := RunState.rng(RunState.STREAM_CATS_SPAWN)
		var before := other.state
		var first := ROSTER.select(false)
		independent = independent and other.state == before
		other.randi()
		var after_other := other.state
		var blessings:=RunState.rng(RunState.STREAM_BLESSINGS)
		var bless_before:=blessings.state
		var cached:=RunState.rng(ROSTER.STREAM)
		var cached_before:=cached.state
		for context in [[&"",&""],[&"hearth",&"forest"],[&"hearth",&"swamp"],[&"whisper",&"graveyard"],[&"whisper",&"ruins"],[&"whisper",&"forest"],[&"",&"swamp"]]:
			exact_release=exact_release and ROSTER.select(false,context[0],context[1])==_reference_pick(context[0],context[1])
		independent=independent and other.state==after_other and blessings.state==bless_before and cached.state==cached_before
		stable = stable and ROSTER.select(false) == first and ROSTER.select(true) == first
		if first == ROSTER.ORACLE and _neutral_oracle_seed < 0:
			_neutral_oracle_seed = seed
		no_route[first] += 1
		swamp[ROSTER.select(false, &"hearth", &"swamp")] += 1
		hearth[ROSTER.select(false, &"hearth", &"forest")] += 1
		var chosen := ROSTER.select(false, &"whisper", &"ruins")
		whisper[chosen] += 1
		# Ordinary journal fixtures must choose the generated gate zone, not assume all Whisper gates are ruins.
		if not [_oracle_seed,_great_seed,_regent_seed,_bengal_seed,_lunar_seed].has(-1):continue
		var actual_option:=RitualRoutePlan.options(WorldLayout.new(seed,true,true))[1]
		chosen=ROSTER.select(false,actual_option.id,actual_option.zone)
		if chosen == &"veiled_oracle" and _oracle_seed < 0:
			_oracle_seed = seed
		elif chosen == &"great_one" and _great_seed < 0:
			_great_seed = seed
		elif chosen == ROSTER.REGENT and _regent_seed < 0:
			_regent_seed = seed
		elif chosen == ROSTER.BENGAL and _bengal_seed < 0:
			_bengal_seed = seed
		elif chosen == ROSTER.LUNAR and _lunar_seed < 0:
			_lunar_seed=seed
	check("same seed replays despite other draws; all five occur without route affinity",
		stable and no_route.values().all(func(n: int) -> bool: return n > 100), str(no_route))
	check("selector leaves cat, blessing and cached roster streams untouched", independent)
	check("five sorted ids, 7168 exact seeded draws with preserved old affinities and Lunar ruins-only, no extra RNG", exact_release \
		and ROSTER.eligible(false).map(func(entry:Dictionary):return entry.id)==[ROSTER.BENGAL,ROSTER.REGENT,ROSTER.GREAT_ONE,ROSTER.LUNAR,ROSTER.ORACLE] \
		and ROSTER.definition(ROSTER.GREAT_ONE).routes==[&"hearth"] and ROSTER.definition(ROSTER.GREAT_ONE).zones==[&"forest",&"swamp"] \
		and ROSTER.definition(ROSTER.ORACLE).routes==[&"whisper"] and ROSTER.definition(ROSTER.ORACLE).zones==[&"graveyard",&"ruins"])
	check("forest alone boosts Regent and Bengal relative to swamp on same Hearth route; all bosses stay possible",
		ROSTER.definition(ROSTER.REGENT).routes.is_empty() and ROSTER.definition(ROSTER.REGENT).zones == [&"forest"]
		and ROSTER.definition(ROSTER.BENGAL).routes.is_empty() and ROSTER.definition(ROSTER.BENGAL).zones==[&"forest"] \
		and hearth[ROSTER.REGENT] > swamp[ROSTER.REGENT] and hearth[ROSTER.BENGAL] > swamp[ROSTER.BENGAL] and swamp[ROSTER.GREAT_ONE] > no_route[ROSTER.GREAT_ONE]
		and whisper[ROSTER.ORACLE] > no_route[ROSTER.ORACLE] and hearth.values().min() > 0
		and swamp.values().min() > 0 and whisper.values().min() > 0, "%s / %s / %s" % [hearth, swamp, whisper])
	var overrides_ok := true
	for candidate in no_route.keys():
		overrides_ok = overrides_ok and ROSTER.select(true, &"", &"", candidate) == candidate \
			and ROSTER.select(false, &"", &"", candidate) == ROSTER.select(false)
	check("trial override pins each released boss, production override cannot leak", overrides_ok)
	for exemplar in [[0, ROSTER.LUNAR], [1, ROSTER.BENGAL], [2, ROSTER.GREAT_ONE], [4, ROSTER.REGENT], [17, ROSTER.ORACLE]]:
		RunState.begin_run(RunState.Mode.RUN, int(exemplar[0]))
		check("ordinary no-gate seed %d selects %s" % exemplar, ROSTER.select(false) == exemplar[1])
	check("unknown explicit trial boss falls back to Great One", ROSTER.select(true, &"", &"", &"unavailable") == &"great_one")
	RunState.begin_run(RunState.Mode.SLICE, 12)
	check("SLICE retains its one Great One even with a trial override", ROSTER.select(true, &"", &"", &"veiled_oracle") == &"great_one")
	var normal := MAIN.instantiate()
	var flow := normal.get_node("LevelFlow")
	flow.boss_trial_override = &"veiled_oracle"
	check("ordinary scene's LevelFlow still chooses original scene in SLICE", flow._choose_boss_scene() == load("res://scenes/entities/great_one.tscn"))
	normal.free()
	for case in [[_oracle_seed, ROSTER.ORACLE], [_great_seed, ROSTER.GREAT_ONE], [_regent_seed, ROSTER.REGENT], [_bengal_seed, ROSTER.BENGAL], [_lunar_seed, ROSTER.LUNAR]]:
		RunState.begin_run(RunState.Mode.RUN, int(case[0]))
		var trial := TRIAL.instantiate()
		var trial_flow := trial.get_node("LevelFlow")
		var option:=RitualRoutePlan.options(WorldLayout.new(int(case[0]),true,true))[1]
		trial_flow.set_boss_route_context(option.id, option.zone)
		var packed: PackedScene = trial_flow._choose_boss_scene()
		check("real trial scene factory selects %s from seed %d without override" % [case[1], case[0]],
			trial_flow.selected_boss_id() == case[1] and packed.resource_path == ROSTER.definition(case[1]).scene)
		trial.free()

## Use the true main scene, actual omen gate and pit transition; no trial flag,
## boss id injection or simulated archive calls. The original Great One is fought last.
func _ordinary_journal() -> void:
	const PROFILE := preload("res://scripts/bestiary/profile.gd")
	var path := "user://bestiary_test_pantheon_%d.json" % OS.get_process_id()
	var legacy := FileAccess.open(path, FileAccess.WRITE)
	legacy.store_string('{"version":1,"stamps":{"cat/fat_cat":7,"cat/future":1}}')
	legacy.close()
	var previous := DevMode.override
	DevMode.override = 0
	var defeated: Array[String] = []
	for sample in [[_regent_seed, ROSTER.REGENT], [_bengal_seed, ROSTER.BENGAL], [_lunar_seed, ROSTER.LUNAR], [_oracle_seed, ROSTER.ORACLE], [_great_seed, ROSTER.GREAT_ONE]]:
		await _dispose()
		RunState.requested_mode = RunState.Mode.RUN
		RunState.requested_seed = sample[0]
		main = MAIN.instantiate()
		main.process_mode = Node.PROCESS_MODE_PAUSABLE
		get_tree().root.add_child(main)
		get_tree().current_scene = main
		var journal: Node = main.get_node("BestiaryRecorder")
		check("production journal loads existing v1 save on seed %d" % sample[0],
			journal.use_test_profile(path) and journal.prepare() and journal.profile.bits("cat/fat_cat") == 7)
		for i in 200:
			if main.flow.state_name() == "HUNT": break
			await _ticks(1)
		player = main.player
		main.waves.active = false
		main.modals.process_mode = Node.PROCESS_MODE_DISABLED
		main.blessing_screen.process_mode = Node.PROCESS_MODE_DISABLED
		main.level_up.process_mode = Node.PROCESS_MODE_DISABLED
		player.auto_attack = false
		var omens := main.get_node("World/ForkedOmens")
		player.global_position = omens.options[1].gate
		for i in 120:
			if omens.selection == 1: break
			await _ticks(1)
		check("ordinary RUN physically selects Whisper before summon", omens.selection == 1 and World.layout.expanded_run)
		var key := "boss/" + String(sample[1])
		check("not-yet-fought boss is still sealed", journal.profile.bits(key) == 0)
		main.pit.add_energy(main.pit.target_energy)
		for i in 600:
			if main.flow.state_name() == "BOSS_FIGHT": break
			await _ticks(1)
		boss = main.flow.boss
		check("ordinary RUN seed %d summons real %s on its chosen route" % [sample[0], sample[1]],
			is_instance_valid(boss) and boss.boss_id() == sample[1] and main.flow._boss_route == &"whisper"
			and not main.flow.boss_roster_trial and boss.scene_file_path == ROSTER.definition(sample[1]).scene
			and main.flow.selected_boss_id() == sample[1] and main.flow.state_name() == "BOSS_FIGHT")
		if not is_instance_valid(boss): continue
		var id := boss.get_instance_id()
		var zone: StringName = main.flow._boss_zone
		main.flow.set_boss_route_context(&"hearth", &"forest")
		main.flow._begin_summon()
		check("committed summon stays frozen; exactly one boss and only its seen stamp", boss.get_instance_id() == id
			and main.flow._boss_zone == zone and main.flow._boss_route == &"whisper"
			and get_tree().get_nodes_in_group("boss").size() == 1 and journal.profile.bits(key) == 1)
		if sample[1] == ROSTER.REGENT:
			await _regent_folio(journal)
		boss.health.apply_damage(boss.health.hp, player)
		await _frames(3)
		defeated.append(key)
		var disk := PROFILE.new(path)
		disk.load_local()
		var fold: bool = sample[1] == &"great_one"
		check("real victory persists %s only; v1 Godfall still requires Great One" % key,
			main.flow.state_name() == "VICTORY" and disk.bits(key) == 9 and disk.bits("boss/veiled_oracle") == (9 if "boss/veiled_oracle" in defeated else 0)
			and disk.bits("boss/briar_regent") == (9 if "boss/briar_regent" in defeated else 0)
			and disk.bits("boss/bengal_huntress") == (9 if "boss/bengal_huntress" in defeated else 0)
			and disk.bits("boss/lunar_guardian") == (9 if "boss/lunar_guardian" in defeated else 0)
			and disk.bits("boss/great_one") == (9 if fold else 0) and disk.milestones().has("FIELD_GODFALL_V1") == fold
			and disk.bits("cat/fat_cat") == 7 and disk.bits("cat/future") == 1)
	await _dispose()
	DevMode.override = previous
	for suffix in ["", ".bak", ".tmp", ".next", ".corrupt"]:
		if FileAccess.file_exists(path + suffix): DirAccess.remove_absolute(path + suffix)

func _regent_folio(journal: Node) -> void:
	var menu := main.get_node("PauseMenu")
	var esc := InputEventAction.new()
	esc.action = &"pause"
	esc.pressed = true
	get_viewport().push_input(esc)
	await _frames(2)
	menu._bestiary.pressed.emit()
	await _frames(2)
	var book: Control = menu._book
	var folio: int = journal.profile.catalog.shelves[2].find("boss/briar_regent")
	check("the real pause book contains the encountered Regent", menu.is_open() and book.visible and folio >= 0)
	if folio >= 0:
		book.tabs[2].pressed.emit()
		book.rows[folio].pressed.emit()
		var original := Language.current
		for locale in ["en", "ru"]:
			Language._apply(locale) # No writes to language settings.
			await _frames(2)
			var page_title: String = book.title.tr(book.title.text)
			var ru: bool = locale == "ru"
			check("%s: unique Regent engraving, tactical hint and lore" % locale,
				book.art.key == "briar_regent" and page_title == ("Терновый владыка" if ru else "The Briar Regent")
				and (book.caution.tr(book.caution.text) != book.caution.text) == ru
				and (book.legend.tr(book.legend.text) != book.legend.text) == ru)
		Language._apply(original)
	if book.visible: book.close()
	if menu.is_open(): menu.resume()
	# Cross real Health thresholds and verify the actual HUD, not just the PO catalog.
	var source_locale := Language.current
	var name_label: Label = main.get_node("HUD").boss_name
	var phases := [[1.0, "THE BRIAR REGENT", "ТЕРНОВЫЙ ВЛАДЫКА"],
		[0.60, "THORNBOUND", "В ТЕРНОВОМ ПЛЕНУ"], [0.25, "CROWN OF THORNS", "ТЕРНОВЫЙ ВЕНЕЦ"]]
	for phase in phases:
		var target := int(boss.health.max_hp * float(phase[0]))
		if boss.health.hp > target: boss.health.apply_damage(boss.health.hp - target, player)
		for loc in ["en", "ru"]:
			Language._apply(loc)
			await _frames(1)
			check("%s: actual Health and HUD report %s" % [loc, phase[1]],
				boss.phase_name() == phase[1] and name_label.tr(name_label.text) == (phase[2] if loc == "ru" else phase[1]))
	Language._apply(source_locale)

func _geometry() -> void:
	var r := Balance.player_radius()
	var i := Balance.ORACLE_INNER_RADIUS
	var o := Balance.ORACLE_OUTER_RADIUS
	var c := Vector3.ZERO
	check("disc: center dangerous; exact contact at outer edge included; beyond rim safe",
		ORACLE.circle_overlaps_seal(c, r, c, 0, i) and ORACLE.circle_overlaps_seal(Vector3(i + r, 0, 0), r, c, 0, i) \
		and not ORACLE.circle_overlaps_seal(Vector3(i + r + 0.01, 0, 0), r, c, 0, i))
	check("annulus: center safe, inner rim touching dangerous, middle dangerous, exact outer edge dangerous",
		not ORACLE.circle_overlaps_seal(c, r, c, i, o) \
		and not ORACLE.circle_overlaps_seal(Vector3(i - r - 0.01, 0, 0), r, c, i, o) \
		and ORACLE.circle_overlaps_seal(Vector3(i - r + 0.01, 0, 0), r, c, i, o) \
		and ORACLE.circle_overlaps_seal(Vector3((i + o) * 0.5, 0, 0), r, c, i, o) \
		and ORACLE.circle_overlaps_seal(Vector3(o + r, 0, 0), r, c, i, o) \
		and not ORACLE.circle_overlaps_seal(Vector3(o + r + 0.01, 0, 0), r, c, i, o))
	var speed := Balance.player_speed()
	var dt := float(Balance.ORACLE_PHASES[2]["inner_windup"])
	var accel := Balance.PLAYER_ACCEL
	var from_rest := speed * dt - speed * speed / (2.0 * accel)
	check("fastest inner seal is escapable from center on baseline movement alone (before human reaction delay)",
		from_rest > i + r, "%.2fm > %.2fm" % [from_rest, i + r])
	var carry_speed := speed * Balance.CARRY_SPEED_MULTIPLIER * CatRegistry.get_species(CatRegistry.FAT).carry_speed_multiplier
	var carried := carry_speed * dt - carry_speed * carry_speed / (2.0 * accel)
	check("slow Fat-carried context can step out from ordinary approach distance without dash",
		Balance.ORACLE_PREFERRED + carried > i + r, "%.2fm > %.2fm" % [Balance.ORACLE_PREFERRED + carried, i + r])

func _ticks(n: int) -> void:
	for i in n: await get_tree().physics_frame

func _frames(n: int) -> void:
	for i in n: await get_tree().process_frame

func _dispose() -> void:
	Pause.clear_all()
	HitStop.reset()
	for action in ["move_right", "move_left", "move_up", "move_down", "dash", "attack", "ritual_cast", "interact"]:
		Input.action_release(action)
	if is_instance_valid(main):
		get_tree().current_scene = self
		main.queue_free()
		while is_instance_valid(main):
			await _ticks(1)
	await _frames(1)

func _fresh() -> void:
	await _dispose()
	RunState.requested_mode = RunState.Mode.RUN
	RunState.requested_seed = _neutral_oracle_seed if _fresh_count == 0 else 642
	main = TRIAL.instantiate()
	main.process_mode = Node.PROCESS_MODE_PAUSABLE
	get_tree().root.add_child(main)
	get_tree().current_scene = main
	for i in 200:
		if main.flow.state_name() == "HUNT": break
		await _ticks(1)
	player = main.player
	hud = main.get_node("HUD")
	main.waves.active = false
	main.spawner.set_enabled(false)
	main.enemy_spawner.clear()
	for cat in get_tree().get_nodes_in_group("cats"): cat.queue_free()
	main.modals.process_mode = Node.PROCESS_MODE_DISABLED
	main.blessing_screen.process_mode = Node.PROCESS_MODE_DISABLED
	main.level_up.process_mode = Node.PROCESS_MODE_DISABLED
	player.auto_attack = false
	if _fresh_count > 0:
		main.flow.boss_trial_override = &"veiled_oracle"
	_fresh_count += 1
	main.pit.add_energy(main.pit.target_energy)
	for i in 600:
		if main.flow.state_name() == "BOSS_FIGHT": break
		await _ticks(1)
	boss = main.flow.boss
	check("real trial ritual completes and spawns the actual registered Oracle at the full HP",
		main.flow.state_name() == "BOSS_FIGHT" and is_instance_valid(boss) and boss.boss_id() == &"veiled_oracle" \
		and main.flow.selected_boss_id() == boss.boss_id() and boss.health.hp == Balance.ORACLE_HP \
		and hud.boss_panel.visible and hud.boss_bar.value == Balance.ORACLE_HP \
		and hud.boss_bar.max_value == Balance.ORACLE_HP and hud.boss_name.text == boss.phase_name())
	boss.set_physics_process(false)
	player.set_physics_process(false)
	boss._target = player
	boss.global_position = Vector3.ZERO
	player.global_position = Vector3(3.35, 0, 0)
	player.velocity = Vector3.ZERO
	player._knockback = Vector3.ZERO
	HitStop.reset()
	await _ticks(3)

func _reset_health() -> void:
	player.health.hp = player.health.max_hp
	player.health._invuln_left = 0.0
	HitStop.reset()

func _start_and_release() -> void:
	boss._begin_pulse()
	boss._physics_process(boss._windup_total + 0.001)

func _finish_pulse() -> void:
	boss._physics_process(Balance.ORACLE_ACTIVE_S + 0.01)
	boss._physics_process(boss._recovery_total + 0.01)

func _actual_combat_radii() -> void:
	var radius := Balance.ORACLE_RADIUS
	var reach := RunState.value(RunState.ATTACK_RANGE)
	player.global_position = Vector3(radius + reach + 0.1, 0, 0)
	check("auto dagger does not target a phantom Great One-radius body", player.auto_target() == null)
	player.global_position = Vector3(radius + reach - 0.1, 0, 0)
	check("auto dagger actual Oracle radius is reachable", player.auto_target() == boss)
	player.global_position = Vector3(radius + Balance.RITUAL_CAST_REACH_M + 0.15, 0, 0)
	player.ritual_cast.reset()
	var hp: int = boss.health.hp
	var aimed := (boss.global_position - player.global_position).normalized()
	var accepted: bool = player.try_ritual_cast(aimed)
	player.ritual_cast.tick(Balance.RITUAL_CAST_WINDUP_S + 0.02)
	check("actual ritual cast at old radius but outside Oracle truly whiffs", accepted and boss.health.hp == hp and player.ritual_cast.last_hit_count == 0)
	player.global_position = Vector3(radius + Balance.RITUAL_CAST_REACH_M - 0.15, 0, 0)
	player.ritual_cast.reset()
	accepted = player.try_ritual_cast(aimed)
	player.ritual_cast.tick(Balance.RITUAL_CAST_WINDUP_S + 0.02)
	check("actual ritual cast reaches new body and deals unchanged 16 damage", accepted and boss.health.hp == hp - 16 and player.ritual_cast.last_hit_count == 1)
	player.ritual_cast.reset()
	var bolt := BOLT.new()
	main.add_child(bolt)
	check("spirit bolt uses the real Oracle radius rather than old collider", bolt._struck(Vector3(radius + bolt.HIT_SLACK - 0.02, 0, 0), boss) == boss \
		and bolt._struck(Vector3(radius + bolt.HIT_SLACK + 0.02, 0, 0), boss) == null)
	bolt.queue_free()
	var contact: Transform3D = CONTACT.snapshot(boss, Vector3(5, 0, 0), Vector3.LEFT)
	check("confirmed contact location is on Oracle rim, not Great One's old outside radius",
		absf(contact.origin.x - (radius + CONTACT.SURFACE_LIFT)) < EPS)
	# Actual physics dagger open window, not only target-selector math.
	player.global_position = Vector3(radius + reach - 0.25, 0, 0)
	player._attack_cooldown = 0.0
	player._attack_active = 0.0
	player._attack_windup = 0.0
	player.attack_area.close()
	hp = boss.health.hp
	player._try_attack(PI * 0.5)
	player._tick_timers(0.08)
	HitStop.reset()
	await _ticks(8)
	check("actual dagger Area3D hits the new cylinder in range", boss.health.hp == hp - int(RunState.value(RunState.ATTACK_DAMAGE)))
	player.attack_area.close()
	player._attack_active = 0.0
	player._attack_windup = 0.0
	player._attack_cooldown = 0.0
	player.global_position = Vector3(radius + reach + 0.2, 0, 0)
	hp = boss.health.hp
	player._try_attack(PI * 0.5)
	player._tick_timers(0.08)
	HitStop.reset()
	await _ticks(8)
	check("actual dagger Area3D cannot hit empty gap outside smaller collider", boss.health.hp == hp)
	player.attack_area.close()
	player._attack_active = 0.0
	player._attack_windup = 0.0
	player._attack_cooldown = 0.0
	HitStop.reset()

func _oracle_armaments() -> void:
	check("actual new armaments recognize the living Oracle and its own cylinder",
		ARMAMENT_TARGETS.valid_boss(boss) and is_equal_approx(ARMAMENT_TARGETS.radius(boss), Balance.ORACLE_RADIUS))
	RunState.upgrades.take(UpgradeRegistry.get_upgrade(UpgradeRegistry.OATHFANG))
	RunState.upgrades.take(UpgradeRegistry.get_upgrade(UpgradeRegistry.GRAVE_SEAL))
	var oath: Node = player.weapons.weapon(UpgradeRegistry.OATHFANG)
	var seal: Node = player.weapons.weapon(UpgradeRegistry.GRAVE_SEAL)
	check("actual trial accepts both D17 weapons", is_instance_valid(oath) and is_instance_valid(seal))
	if not is_instance_valid(oath) or not is_instance_valid(seal): return
	var radius := Balance.ORACLE_RADIUS
	var hp: int = boss.health.hp
	player.global_position = Vector3(radius + 4.3, 0, 0)
	player.ritual_cast.reset()
	var accepted: bool = player.try_ritual_cast(Vector3.LEFT)
	player.ritual_cast.tick(Balance.RITUAL_CAST_WINDUP_S + 0.02)
	check("confirmed ritual on Oracle creates real Oathfang mark and 16 damage", accepted and boss.health.hp == hp - 16 \
		and oath.marked_target() == boss and oath.marks == 1)
	check("Oathfang glyph uses Oracle authored height, not Great One default", oath._marker.visible \
		and is_equal_approx(oath._marker.global_position.y, boss.global_position.y + boss.boss_marker_height()))
	player.global_position = Vector3(radius + 1.0, 0, 0)
	player._attack_cooldown = 0.0
	player._attack_active = 0.0
	player._attack_windup = 0.0
	player.attack_area.close()
	HitStop.reset()
	player._try_attack(PI * 0.5)
	player._tick_timers(0.08)
	await _ticks(10)
	check("actual following dagger spends one mark for exact 16 + 12 + 10", boss.health.hp == hp - 38 \
		and oath.marked_target() == null and oath.hits == 1 and not oath._marker.visible)
	player.attack_area.close()
	player._attack_active = 0.0
	player._attack_windup = 0.0
	player._attack_cooldown = 0.0
	HitStop.reset()
	hp = boss.health.hp
	var seal_radius: float = seal.stats().radius
	seal._place_seal(Vector3(radius + seal_radius + 0.15, 0, 0))
	seal._physics_process(Balance.GRAVE_SEAL_ARM_S + 0.02)
	check("actual Grave Seal outside Oracle but within legacy Great One radius stays armed", boss.health.hp == hp \
		and seal.active_count() == 1 and seal.hits == 0)
	boss.global_position = Vector3.RIGHT * 0.30
	seal._physics_process(0.02)
	check("entering true Oracle body perimeter consumes the seal once for 8", boss.health.hp == hp - 8 \
		and seal.active_count() == 0 and seal.hits == 1)
	seal._physics_process(0.02)
	check("later seal ticks cannot consume the same boss twice", boss.health.hp == hp - 8 and seal.hits == 1)
	boss.global_position = Vector3.ZERO
	player.ritual_cast.reset()
	HitStop.reset()

func _pulse_cycles() -> void:
	_reset_health()
	boss._next_annulus = false
	player.global_position = Vector3(4.55,0,0)
	boss._begin_pulse()
	var tell: Node3D = boss._tell
	var retained := [tell._nodes[0].mesh.get_instance_id(), tell._nodes[1].mesh.get_instance_id()]
	var duration: float = boss._windup_total
	check("first warning is actual locked disc footprint, not an outer ring",
		tell.mode == tell.Mode.WINDUP and tell.inner_radius == 0.0 and tell.outer_radius == Balance.ORACLE_INNER_RADIUS \
		and absf(tell.global_position.y - tell.LIFT) < EPS and boss.last_pulse_kind == &"inner",
		"%s %.3f..%.3f y %.4f kind %s" % [tell.mode, tell.inner_radius, tell.outer_radius, tell.global_position.y, boss.last_pulse_kind])
	boss._physics_process(duration - 0.02)
	check("no damage or hit attempt before exact windup release", player.health.hp == player.health.max_hp and boss.pulse_attempts == 0)
	boss._physics_process(0.03)
	check("actual release creates live disc but outside target is genuinely safe", tell.mode == tell.Mode.ACTIVE \
		and boss.pulse_releases == 1 and player.health.hp == player.health.max_hp)
	player.global_position = Vector3(4.49,0,0)
	boss._physics_process(0.04)
	var hp: int = player.health.hp
	check("entering the active disc hits exactly once", hp == player.health.max_hp - 1 and boss.pulse_accepted_hits == 1)
	player.health._invuln_left = 0.0
	player.global_position = Vector3(5.0,0,0)
	boss._physics_process(0.02)
	player.global_position = Vector3(3.0,0,0)
	boss._physics_process(0.02)
	check("leaving and re-entering same open disc cannot double-hit even with i-frames removed",
		player.health.hp == hp and boss.pulse_attempts == 1)
	_finish_pulse()
	check("active interval ends with hidden seal, recovery cannot hurt", not tell.visible and boss.current_state_name() == "idle")
	_reset_health()
	player.global_position = Vector3.ZERO
	_start_and_release()
	check("second committed attack is an actual annulus; standing inside center is safe",
		tell.mode == tell.Mode.ACTIVE and tell.inner_radius == Balance.ORACLE_INNER_RADIUS \
		and tell.outer_radius == Balance.ORACLE_OUTER_RADIUS and boss.last_pulse_kind == &"outer" \
		and player.health.hp == player.health.max_hp)
	player.global_position = Vector3(7.01,0,0)
	boss._physics_process(0.03)
	check("outside the real outer rim is safe", player.health.hp == player.health.max_hp)
	player.global_position = Vector3(6.99,0,0)
	boss._physics_process(0.03)
	check("outer rim overlap hurts once in actual active ring", player.health.hp == player.health.max_hp - 1 and boss.pulse_accepted_hits == 2)
	_finish_pulse()
	check("both ring meshes are retained; no allocation per attempt",
		retained == [tell._nodes[0].mesh.get_instance_id(), tell._nodes[1].mesh.get_instance_id()])
	_reset_health()
	player.health.grant_invulnerability(999.0)
	player.global_position = Vector3.ZERO
	_start_and_release()
	check("actual Health i-frame refuses the disc; attempt still only once", player.health.hp == player.health.max_hp \
		and boss.pulse_attempts == 3 and boss.pulse_accepted_hits == 2)
	player.health._invuln_left = 0.0
	boss._physics_process(0.04)
	check("same window cannot retry a refused hit", player.health.hp == player.health.max_hp and boss.pulse_attempts == 3)
	_finish_pulse()
	# Cross 65% during an already committed outer seal: exact old duration retained.
	boss._begin_pulse()
	duration = boss._windup_total
	var inner: float = tell.inner_radius
	var outer: float = tell.outer_radius
	boss.health.apply_damage(boss.health.hp - int(Balance.ORACLE_HP * 0.65))
	check("phase crosses at actual 65%; committed footprint and original winding clock stay unchanged",
		boss.phase_index == 1 and boss._windup_total == duration and boss._left == duration \
		and tell.inner_radius == inner and tell.outer_radius == outer)
	HitStop.reset()
	player.global_position = Vector3.ZERO
	boss._physics_process(duration + 0.01)
	_finish_pulse()
	check("new phase updates HUD and remains attackable", hud.boss_name.text == boss.phase_name() and boss.health.is_alive())

func _evade_with_real_input() -> void:
	boss._next_annulus = false
	_reset_health()
	player.velocity = Vector3.ZERO
	player._knockback = Vector3.ZERO
	boss._begin_pulse()
	var releases: int = boss.pulse_releases
	player.set_physics_process(true)
	boss.set_physics_process(true)
	# Actual movement toward positive world X, camera-relative as in the game.
	var move: Vector3 = Vector3.RIGHT.rotated(Vector3.UP, -player._camera_yaw)
	for a in ["move_right", "move_left", "move_up", "move_down"]:
		Input.action_release(a)
	if move.x > 0.001: Input.action_press("move_right", move.x)
	elif move.x < -0.001: Input.action_press("move_left", -move.x)
	if move.z > 0.001: Input.action_press("move_down", move.z)
	elif move.z < -0.001: Input.action_press("move_up", -move.z)
	for i in 150:
		if boss.pulse_releases > releases: break
		await _ticks(1)
	var distance := Vector2(player.global_position.x - boss.global_position.x,
		player.global_position.z - boss.global_position.z).length()
	check("phase 3 actual %s movement leaves the disc before release, without a dash" % ("Fat-carried" if player.is_carrying() else "base"),
		boss.pulse_releases == releases + 1 and distance > Balance.ORACLE_INNER_RADIUS + Balance.player_radius()
		and player.health.hp == player.health.max_hp, "distance %.2fm, HP %d/%d" % [distance, player.health.hp, player.health.max_hp])
	player.set_physics_process(false)
	boss.set_physics_process(false)
	for a in ["move_right", "move_left", "move_up", "move_down"]:
		Input.action_release(a)
	_finish_pulse()

func _actual_evade() -> void:
	# Enter phase 3 with actual Health damage, not a fictional phase counter.
	boss.health.apply_damage(boss.health.hp - int(Balance.ORACLE_HP * 0.30))
	HitStop.reset()
	check("actual low health reaches phase 3 for fastest movement check", boss.phase_index == 2)
	boss.global_position = Vector3.ZERO
	player.global_position = Vector3.ZERO
	await _evade_with_real_input()
	player.global_position = Vector3.RIGHT * Balance.ORACLE_PREFERRED
	var cat: Node3D = CAT.instantiate()
	cat.definition = CatRegistry.get_species(CatRegistry.FAT)
	cat.serial = RunState.next_serial(&"cat")
	main.add_child(cat)
	cat.global_position = player.global_position + Vector3.BACK * 0.7
	cat.state = cat.State.TIRED
	cat._tired_ms = 100000.0
	cat.set_physics_process(false)
	player._try_catch()
	player._tick_timers(player.catch_windup_ms(cat) / 1000.0 + 0.02)
	check("real catch preserves heavy carried context for the evasion fixture",
		player.is_carrying() and cat.get_parent() == player.carry_anchor)
	await _evade_with_real_input()
	player._drop_carried()
	cat.queue_free()

func _guard_pause_reset() -> void:
	_reset_health()
	boss._begin_pulse()
	var left: float = boss._left
	boss.set_physics_process(true)
	Pause.request(&"boss_roster_test")
	await _ticks(45)
	await _frames(3)
	check("a real tree pause freezes the committed Oracle timer and no damage occurs", boss._left == left and boss._tell.mode == boss._tell.Mode.WINDUP \
		and player.health.hp == player.health.max_hp)
	Pause.release(&"boss_roster_test")
	boss.set_physics_process(false)
	RunState.begin_run(RunState.Mode.RUN, 123)
	check("same-player run reset invalidates existing Oracle commitment", not boss._fight_active and not boss._tell.visible)
	boss._physics_process(100.0)
	check("old Oracle cannot release damage in a new run", player.health.hp == player.health.max_hp)

func _victory() -> void:
	player.global_position = Vector3(0,0,7)
	boss._begin_pulse()
	check("actual Oracle warning is live before lethal boss damage", boss._tell.visible)
	boss.health.apply_damage(boss.health.hp)
	check("boss defeat is terminal, no pending pulse, same level victory and zero HP",
		main.flow.state_name() == "VICTORY" and boss.current_state_name() == "defeat" and not boss._tell.visible \
		and boss.health.hp == 0 and not boss._fight_active)
	var hit_count: int = boss.pulse_accepted_hits
	boss._physics_process(99.0)
	check("a dead boss cannot release any additional state/attack", boss.pulse_accepted_hits == hit_count)
	HitStop.reset()
	for x in 500:
		if is_instance_valid(main._kitten) and main.player.control_enabled: break
		await _ticks(1)
	check("existing victory actually reveals kitten and returns player control", is_instance_valid(main._kitten) and main.player.control_enabled)
	var body: Array[Vector4] = boss._model.body_points()
	check("procedural fallen model supplies bounded actual world-space body spheres for victory placement", not body.is_empty() \
		and body.all(func(v: Vector4) -> bool: return v.is_finite() and v.w > 0.0))

func _player_defeat() -> void:
	_reset_health()
	player.global_position = Vector3.ZERO
	player.health.hp = 1
	_start_and_release()
	check("real player lethal pulse resolves level DEFEAT and synchronously clears dangerous seal",
		player.health.hp == 0 and main.flow.state_name() == "DEFEAT" and not boss._fight_active \
		and not boss._tell.visible and boss.pulse_accepted_hits == 1)
	var count: int = boss.pulse_releases
	boss._physics_process(10.0)
	check("defeat callback never lets the committed pulse resurrect", boss.pulse_releases == count and not boss._tell.visible)
