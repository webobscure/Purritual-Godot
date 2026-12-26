extends "res://tests/ritual_routes_trial_test.gd"
## Reuse the D16 physical-choice fixture. Never call _commit/_open_second_fork
## or set the route/ledger state; exercise MAIN (no trial override).
const Glyph := preload("res://scripts/presentation/wayfinding_glyphs.gd")
var second_spawn_count := 0

func _run() -> void:
	print("=== SECOND FORK (D23) ===")
	get_window().size = Vector2i(1280, 720)
	Events.offering_made.connect(func(o: Dictionary) -> void: offerings.append(o.duplicate(true)))
	Events.cat_spawned.connect(func(_cat: Node3D) -> void: second_spawn_count += 1)
	_plans()
	await _start(MAIN, RunState.Mode.RUN, 42)
	if is_instance_valid(routes):
		await _two_forks()
	await _start(MAIN, RunState.Mode.RUN, 83)
	if is_instance_valid(routes):
		await _final_offering()
	await _start(TRIAL, RunState.Mode.RUN, 42)
	if is_instance_valid(routes):
		await _classic_trial()
	await _start(MAIN, RunState.Mode.SLICE, 42)
	check("compact SLICE still has no route controller", not World.layout.route_variant and routes == null)
	await _dispose()
	print("checks: %d    failures: %d\nRESULT: %s" % [checks, failures, "ALL PASS" if failures == 0 else "FAILURES PRESENT"])
	TestExit.quit(get_tree(), 0 if failures == 0 else 1)

func _plans() -> void:
	var all_ok := true
	var contrast := true
	for seed_i in range(32):
		var l := WorldLayout.new(seed_i, true, true)
		var a := RitualRoutePlan.options(l)
		var b := RitualRoutePlan.second_options(l, a)
		var replay := RitualRoutePlan.second_options(WorldLayout.new(seed_i, true, true), a)
		all_ok = all_ok and a.size() == 2 and b.size() == 2 and b == replay
		var zones := {}
		for op in a+b:
			zones[op["zone"]] = true
			all_ok = all_ok and l.zone_at(op["anchor"]) == op["zone"] and not op["candidates"].is_empty()
		all_ok = all_ok and zones.size() == 4 and a[0]["species"] != b[0]["species"]
		contrast = contrast and b[0]["base_energy"] < b[1]["base_energy"] and b[0]["anchor"].length() < b[1]["anchor"].length()
		for op in b:
			var def := CatRegistry.get_species(op["species"])
			contrast = contrast and def.implemented and def.unlocked_by_default and not def.unique and def.ritual_energy == op["base_energy"]
	check("32 seeds replay four real district destinations; nearer second quarry differs", all_ok)
	check("every second pair advertises real contrasting cat rewards/distance", contrast)
	var legacy := WorldLayout.new(42, true)
	check("legacy trial does not produce a second fork plan", RitualRoutePlan.second_options(legacy, RitualRoutePlan.options(legacy)).is_empty())

func _choose_and_spawn(i: int) -> Node3D:
	var chance: Dictionary = routes.options[i]
	var gate: Vector3 = chance["gate"]
	_place(gate)
	spawner._timer = spawner.interval_ms
	for n in 65:
		await _ticks(1)
		if routes.selection == i: break
	check("chapter %d chooses only after a real standing hold" % routes.chapter,
		routes.selection == i and routes.route_state == RitualRoutes.RESERVED)
	if routes.selection != i: return null
	var count: int = spawner.alive_count()
	var spawned_before := second_spawn_count
	# Far marks require reaching the vicinity; still let the regular spawn tick
	# validate the normal player band/terrain/cap against the real candidate.
	var at: Vector3 = chance["anchor"]
	_place(at - at.normalized() * 20.0)
	spawner._timer = 0.0
	for n in 5: await _ticks(1)
	var cat: Node3D = routes.target_cat
	check("chapter %d regular tick created one real chosen cat inside cap" % routes.chapter,
		is_instance_valid(cat) and cat.definition.id == chance["species"] and cat.serial == routes.chosen_target_serial
		and World.zone_at(routes.target_spawn_at) == chance["zone"] and spawner.alive_count() == count+1
		and second_spawn_count == spawned_before+1 and spawner.alive_count() <= spawner.max_alive)
	return cat

func _e_offer(cat: Node3D) -> bool:
	var serial: int = cat.serial
	var count := offerings.size()
	_place(main.pit.global_position + Vector3(0, 0, 6.5*cat.definition.throw_multiplier))
	player.model_root.rotation = Vector3.ZERO
	cat.global_position = player.global_position + Vector3(0.65,0,0)
	cat.state = cat.State.TIRED
	cat._tired_ms = 1e5
	cat.set_physics_process(false)
	await _ticks(2)
	_e(true); await _ticks(2); _e(false)
	for n in 120:
		if player.is_carrying(): break
		await _ticks(1)
	check("E catches exactly the marked quarry without scoring", player.is_carrying() and cat.get_parent() == player.carry_anchor and offerings.size() == count)
	if not player.is_carrying(): return false
	await _ticks(2)
	cat.set_physics_process(true)
	player.model_root.rotation = Vector3.ZERO
	_e(true); await _ticks(2); _e(false)
	for n in 140:
		if offerings.size() > count: break
		await _ticks(1)
	var delivered: bool = offerings.size() == count+1 and offerings[-1]["id"] == serial and offerings[-1]["source"] == &"manual_throw"
	check("E throw arrives ballistically; one real receipt for the original serial", delivered)
	return delivered

func _sign_extents(label: Label3D, lines: String, kind: String) -> void:
	var viewport := SubViewport.new()
	add_child(viewport)
	var cam := Camera3D.new()
	viewport.add_child(cam)
	cam.fov = main.camera_rig.fov
	var width := 0.0
	for line in lines.split("\n"):
		width = maxf(width, label.font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, label.font_size).x)
	var height := label.font.get_height(label.font_size) * (lines.count("\n") + 1)
	for size in [Vector2i(800,600), Vector2i(1280,720)]:
		viewport.size = size
		await _frames(1)
		# Same game camera transform as a cultist actually reading this sign.
		cam.global_transform = main.camera_rig.view_from(player.global_position)
		var center := label.global_position
		var axis_x := cam.global_basis.x.normalized() * (width + label.outline_size*2)*label.pixel_size*0.5
		var axis_y := cam.global_basis.y.normalized() * (height + label.outline_size*2)*label.pixel_size*0.5
		var left := cam.unproject_position(center-axis_x).x
		var right := cam.unproject_position(center+axis_x).x
		var top := cam.unproject_position(center+axis_y).y
		var bottom := cam.unproject_position(center-axis_y).y
		check("%s %s sign fits the player camera at %s" % [kind,Language.current,size],
			left>8.0 and right<size.x-8.0 and top>8.0 and bottom<size.y-8.0 and (bottom-top)/float(lines.count("\n")+1)>=12,
			"%.0f × %.0f px; x %.0f..%.0f y %.0f..%.0f" % [right-left,bottom-top,left,right,top,bottom])
	viewport.free()

func _two_forks() -> void:
	check("ordinary launch is fresh with no chosen boss bias", World.layout.expanded_run and routes.chapter == 1 and routes.last_chosen_omen().is_empty())
	var first := routes.options.duplicate(true)
	var gates := routes._gates.map(func(g: Dictionary) -> int: return g["root"].get_instance_id())
	var cat := await _choose_and_spawn(0)
	if not is_instance_valid(cat): return
	var first_context := {"id":first[0]["id"], "zone":first[0]["zone"]}
	check("a real first commitment is boss context", routes.last_chosen_omen() == first_context)
	# Feed the route observer alone; an invalid fixture is not a real ledger receipt.
	routes._on_offering({"id":cat.serial, "run":RunState.run_number, "after":155})
	check("unscored spoof cannot fulfil target or open chapter II", routes.route_state == RitualRoutes.TRACKING and routes.chapter == 1)
	if not await _e_offer(cat): return
	check("first marked offering below 19 stays fulfilled with a bilingual unlock clue", routes.route_state == RitualRoutes.FULFILLED and routes.chapter == 1)
	_place(first[0]["gate"])
	await _ticks(2)
	var sign: Label3D = routes._gates[0]["label"]
	check("world seal reads actual first altar threshold in EN", "NEXT FORK: 19 ALTAR ENERGY" in sign.text)
	await _sign_extents(sign, sign.text, "fulfilled")
	Language._apply("ru")
	check("the same seal immediately localises the threshold in RU", "ПРИ 19 ЭНЕРГИИ" in sign.text)
	await _sign_extents(sign, sign.text, "fulfilled")
	Language._apply("en")
	var next := RitualRoutePlan.second_options(World.layout, first)
	# If the next pair appears underneath this player (e.g. spectral delivery),
	# it cannot count as a deliberate choice until the player steps off again.
	_place(next[1]["gate"])
	var extra: Node3D = spawner._spawn_at(Vector3(15,0,0), CatRegistry.get_species(CatRegistry.GOLDEN))
	var before := second_spawn_count
	var before_energy: int = main.pit.energy
	var before_ledger := RunState.ledger.offerings
	# Exercise the real scoring transaction for the unmarked threshold offering.
	check("a real unmarked threshold cat is swallowed", main.pit._swallow(extra))
	check("second pair opens only now; no automatic spawn, extra ledger entry or bonus energy for opening", routes.chapter == 2 and routes.route_state == RitualRoutes.AVAILABLE
		and routes.selection == -1 and routes.chosen_target_serial == -1 and routes.target_cat == null
		and second_spawn_count == before and main.pit.energy == before_energy + int(offerings[-1]["energy"])
		and RunState.ledger.offerings == before_ledger+1 and not spawner.has_reserved_omen(2))
	check("pooled same gate nodes point to both previously unoffered districts", routes.options == next and gates == routes._gates.map(func(g: Dictionary) -> int: return g["root"].get_instance_id())
		and (routes._gates[0]["root"] as Node3D).global_position.is_equal_approx(next[0]["gate"])
		and (routes._gates[1]["root"] as Node3D).global_position.is_equal_approx(next[1]["gate"]))
	check("new fork clears the earlier relief, reinstates both original engravings and hides the old quarry badge",
		routes._gates[0].glyph.mesh == routes._gates[0].original_glyph and routes._gates[1].glyph.mesh == routes._gates[1].original_glyph
		and routes._gates[0].glyph.material_override == routes._gates[0].material and not routes._target_mark.is_visible_in_tree())
	check("ignoring newly opened gates keeps the original boss affinity", routes.last_chosen_omen() == first_context)
	if routes.chapter != 2: return
	await _ticks(50)
	check("a seal newly revealed below stationary feet does not auto-commit", routes.selection == -1 and is_zero_approx(routes.hold_left))
	var second_sign: Label3D = routes._gates[1]["label"]
	check("new offer is identified separately from first in EN", "SECOND FORK" in second_sign.text)
	await _sign_extents(second_sign, second_sign.text, "second")
	Language._apply("ru")
	check("new live world sign is fully Russian including dynamic species and reward", "РАЗВИЛКА II" in second_sign.text
		and tr(routes.DISTRICT_SIGNS.SHORT[next[1]["zone"]]) in second_sign.text
		and "СОЙДИ С ПЕЧАТИ И ВЕРНИСЬ" in second_sign.text and not ("ENERGY" in second_sign.text))
	await _sign_extents(second_sign, second_sign.text, "second")
	Language._apply("en")
	_place(Vector3.ZERO); await _ticks(3)
	var b := await _choose_and_spawn(1)
	if not is_instance_valid(b): return
	check("a deliberate later commitment supersedes boss context and uses ticket 2", routes.last_chosen_omen() == {"id":next[1]["id"], "zone":next[1]["zone"]}
		and routes._ticket() == 2)
	check("chapter two puts the same seal only on the newly chosen opposite gate and its actual cat", routes._gates[0].glyph.mesh == routes._gates[0].original_glyph
		and routes._gates[1].glyph.mesh == Glyph.mesh_for(Glyph.SEAL, false)
		and (routes._target_mark.get_node("OmenSeal") as MeshInstance3D).mesh == Glyph.mesh_for(Glyph.SEAL, true))
	if not await _e_offer(b): return
	check("two different genuine quarry deliveries but no third farmable fork", routes.chapter == 2 and routes.route_state == RitualRoutes.FULFILLED
		and RunState.ledger.offerings == 3 and routes.target_cat == null and not spawner.has_reserved_omen(3))

func _final_offering() -> void:
	var a := await _choose_and_spawn(0)
	if not is_instance_valid(a): return
	var unmarked: Node3D = spawner._spawn_at(Vector3(15,0,0),CatRegistry.get_species(CatRegistry.GOLDEN))
	main.pit._swallow(unmarked)
	check("threshold reached before marked delivery leaves original quest intact", routes.chapter == 1 and routes.target_cat == a and routes.route_state == RitualRoutes.TRACKING)
	main.pit.add_energy(main.pit.target_energy-main.pit.energy-1)
	if not await _e_offer(a): return
	check("final ritual receipt never opens more gates and keeps the selected boss context", routes.chapter == 1 and routes.route_state == RitualRoutes.CLOSED
		and not routes.visible and routes.last_chosen_omen()["id"] == RitualRoutePlan.HEARTH)

func _classic_trial() -> void:
	var a := await _choose_and_spawn(0)
	if not is_instance_valid(a): return
	var extra: Node3D = spawner._spawn_at(Vector3(15,0,0),CatRegistry.get_species(CatRegistry.GOLDEN))
	main.pit._swallow(extra)
	if not await _e_offer(a): return
	check("classic 41m comparison keeps only one pair despite a real above-threshold marked delivery",
		not World.layout.expanded_run and routes.chapter == 1 and routes.route_state == RitualRoutes.FULFILLED)
