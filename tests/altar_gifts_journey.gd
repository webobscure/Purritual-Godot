class_name AltarGiftsJourneyTree
extends "res://tests/newcomer_journey.gd"
## Real F5, existing actor, capture, ballistic landing and scoring. Focused
## receipt fixture: pause population/waves, choose genuine registry species
## at a clear location (native births covered by 051/052), place player to
## align the stock throw, and use existing rest API for predictable capture.
## The two ordinary filler receipts exercise the real guarded pit transaction.
## Never manufacture a successful offering by publishing its public event.
const ORANGE := &"orange_cat"
const MUSHROOM := &"mushroom_cat"
const NORMAL := &"normal_cat"
const SPEED := &"speed_surge"
const SPORE := &"spore_mend"
var main: Node
var pit: Node3D
var p: CharacterBody3D
var gift: Node3D
var registry: Script
var access: Node
var audio: Node
var actual: Array[Dictionary] = []
var caught: Array[int] = []
var thrown: Array[int] = []
var sacrificed: Array[int] = []
var effects: Array = []
var heals: Array = []
var replaying := false
var misses := 0

func _observe() -> void:
	events.offering_made.connect(func(o: Dictionary):
		if not replaying: actual.append(o.duplicate(true)))
	events.cat_captured.connect(func(c: Node3D): caught.append(c.get_instance_id()))
	events.cat_thrown.connect(func(c: Node3D): thrown.append(c.get_instance_id()))
	events.cat_sacrificed.connect(func(c: Node3D, _n: int): sacrificed.append(c.get_instance_id()))
	events.sacrifice_effect.connect(func(l: Array):
		if not replaying: effects.append(l.duplicate()))
	events.cat_throw_missed.connect(func(_r: int): misses += 1)

func _quiet() -> void:
	main.waves.active = false
	main.enemy_spawner.clear()
	main.spawner.set_enabled(false)
	for c: Node in get_nodes_in_group("cats"): c.queue_free()
	await ticks(3)

func _bind() -> void:
	pit = main.pit
	p = main.player
	gift = pit.presentation.get_node("AltarGiftResponse")
	p.health.healed.connect(func(n: int, hp: int): heals.append([n, hp]))

func _position_player(at: Vector3, yaw: float) -> void:
	p.global_position = at
	p.velocity = Vector3.ZERO
	p._knockback = Vector3.ZERO
	p.model_root.rotation = Vector3(0, yaw, 0)
	await ticks(5)

func _place_throw(toward: bool) -> void:
	await _position_player(pit.global_position + Vector3(0, 0, 6.5), 0.0 if toward else PI)

func _new_cat(species: StringName) -> Node3D:
	return main.spawner._spawn_at(p.global_position + Vector3(0.65, 0, 0), registry.get_species(species))

func _capture(c: Node3D) -> bool:
	# The actual rest entry + ordinary E wind-up and ownership transitions.
	if not c.begin_ability_rest(3.0): return false
	await ticks(2)
	if p.catch_candidate() != c: return false
	await key(KEY_E)
	for i in 120:
		if p.is_carrying(): break
		await ticks(1)
	return p.is_carrying() and p._carried_cat == c and c.get_parent() == p.carry_anchor

func _throw(c: Node3D) -> bool:
	var count := actual.size()
	await key(KEY_E)
	return is_instance_valid(c) and c.is_thrown() and not p.is_carrying() and actual.size() == count

func _await_receipt() -> bool:
	var before := actual.size()
	for i in 150:
		if actual.size() > before: return true
		await ticks(1)
	return false

func _offer(species: StringName) -> bool:
	await _place_throw(true)
	var c := _new_cat(species)
	if not await _capture(c): return false
	await _place_throw(true)
	if not await _throw(c): return false
	return await _await_receipt()

func _receipt_matches(r: Dictionary, kind: StringName) -> bool:
	var snap: Dictionary = gift.active_receipt()
	return gift.visible and snap.is_read_only() and snap.effect == kind and snap.run == r.run \
		and snap.id == r.id and snap.species == r.species and snap.source == r.source \
		and snap.sequence == run_state.ledger.offerings

func _inactive() -> bool:
	return not gift.visible and not gift.is_processing() and gift.active_receipt().is_empty()

func _project_marks(kind: StringName) -> bool:
	var cam := root.get_camera_3d()
	var sizes := []
	var areas := []
	var rect := root.get_final_transform() * root.get_visible_rect()
	var visible_vertices := true
	var bounds_valid := true
	var has_accent := true
	var all_color: Color = gift.COPPER if kind == SPEED else gift.MINT
	for m: MeshInstance3D in gift._marks:
		var surf := m.mesh.surface_get_arrays(0)
		var pts: PackedVector3Array = surf[Mesh.ARRAY_VERTEX]
		var colors: PackedColorArray = surf[Mesh.ARRAY_COLOR]
		var lo := Vector2.INF
		var hi := -Vector2.INF
		var positions := PackedVector2Array()
		for q: Vector3 in pts:
			var at := m.global_transform * q
			var screen := root.get_final_transform() * cam.unproject_position(at)
			positions.append(screen)
			lo = lo.min(screen)
			hi = hi.max(screen)
			visible_vertices = visible_vertices and cam.is_position_in_frustum(at) and rect.has_point(screen)
			var radial := Vector2(at.x - pit.global_position.x, at.z - pit.global_position.z).length()
			bounds_valid = bounds_valid and radial > pit.pit_radius + 0.70 and radial < pit.pit_radius + 2.45 and at.y >= 0.20 and at.y <= 0.42
		var area := 0.0
		# Actual triangle footprint, not an arbitrary AABB of an invisible
		# placeholder. Every glyph has positive colored and keyline triangles.
		for i in range(0, positions.size(), 3):
			area += absf((positions[i+1]-positions[i]).cross(positions[i+2]-positions[i])) * 0.5
		sizes.append(hi-lo)
		areas.append(area)
		var good_color := colors.has(all_color) or colors.has(Color(all_color.r, all_color.g, all_color.b, 1))
		has_accent = has_accent and good_color and m.is_visible_in_tree() and m.mesh is ArrayMesh \
			and not m.material_override.no_depth_test and not m.material_override.emission_enabled \
			and m.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	print("GIFT GEOMETRY ", kind, " sizes=", sizes, " triangle_area=", areas, " clear_rim=", bounds_valid, " all_viewport=", visible_vertices)
	return visible_vertices and bounds_valid and has_accent and areas.all(func(a): return a > 30.0) \
		and sizes.all(func(sz): return sz.x > 8.0 and sz.y > 5.0)

func _state() -> Array:
	var marks := []
	for m: MeshInstance3D in gift._marks: marks.append(m.transform)
	return [gift._age, marks, gift._mat.albedo_color, gift.active_receipt(), gift.started]

func _quick_normal() -> bool:
	# Real accepted transaction; this unthrown normal cat is a declared
	# fixture, not a bypass used by production. Isolates same-frame echo and
	# replacement so an older wreath cannot be assigned to the next receipt.
	var c: Node3D = main.spawner._spawn_at(pit.global_position, registry.get_species(NORMAL))
	return pit._swallow(c)

func _journey() -> void:
	if not expect(_isolated(), "disposable ordinary F5"): return
	root.size = Vector2i(850, 480)
	await ticks(3)
	main = await arrival(MAIN)
	if main == null: return
	run_state = root.get_node("RunState")
	events = root.get_node("Events")
	language = root.get_node("Language")
	access = root.get_node("Accessibility")
	audio = root.get_node("AudioManager")
	registry = load("res://scripts/cat/cat_registry.gd")
	requested_language = "en" if run_state.run_seed == 42 else "ru"
	_observe()
	_bind()
	var guide := get_first_node_in_group("first_run_guide")
	if language.current != requested_language and not await click(guide._language): return
	if not await click(guide._skip) or not await hunt(main): return
	await _quiet()
	var marks: Array = gift._marks.map(func(m): return m.get_instance_id())
	var node_count := gift.get_child_count()
	var energy: int = pit.energy
	var speed: float = run_state.value(run_state.MOVE_SPEED)
	var hp: int = p.health.hp
	var gift_rng: RandomNumberGenerator = run_state.rng(run_state.STREAM_SACRIFICE_EFFECTS)
	var rng_state := gift_rng.state
	if not expect(_inactive() and gift.started == 0 and node_count == 3 and gift.find_children("*", "Light3D").is_empty(), "one allocated three-mark wreath, dormant at start"): return
	await _place_throw(false)
	var orange := _new_cat(ORANGE)
	var serial: int = orange.serial
	var object_id := orange.get_instance_id()
	if not expect(await _capture(orange) and _inactive() and actual.is_empty(), "actual E captures Orange with no invented response"): return
	await _place_throw(false)
	if not expect(await _throw(orange) and _inactive() and actual.is_empty(), "actual E launches toward the miss, no prediction"): return
	for i in 150:
		if not orange.is_thrown(): break
		await ticks(1)
	if not expect(orange.is_available() and not orange.has_scored() and orange.serial == serial and misses == 1 and _inactive() and pit.energy == energy and run_state.value(run_state.MOVE_SPEED) == speed and actual.is_empty(), "real missed landing changes neither response, energy nor speed"): return
	# Reposition the driver beside the original missed actor, not a new
	# receipt or a replacement cat. The same actor really catches and flies.
	await _position_player(orange.global_position + Vector3(.65,0,0), 0.0)
	if not expect(await _capture(orange) and orange.get_instance_id() == object_id and caught == [object_id, object_id], "recapture the identical previously missed Orange via E"): return
	await _place_throw(true)
	if not expect(await _throw(orange) and _inactive() and await _await_receipt(), "same cat's actual E trajectory reaches pit"): return
	var first := actual[-1]
	if not expect(_receipt_matches(first,SPEED) and first.id == serial and first.source == &"manual_throw" and gift.started == 1 and thrown == [object_id,object_id] and sacrificed == [object_id] and pit.energy == energy+5 and is_equal_approx(run_state.value(run_state.MOVE_SPEED),speed*1.25) and gift_rng.state == rng_state, "one accepted Orange receipt, original exact five and +25% Speed Surge"): return
	await ticks(10)
	if not expect(_project_marks(SPEED), "actual 850×480 depth-tested copper chevrons occupy three visible rim sectors"): return
	var initial := _state()
	replaying = true
	events.offering_made.emit(first.duplicate(true))
	events.sacrifice_effect.emit(first.reward_labels.duplicate())
	replaying = false
	pit.presentation.accept_gift_receipt(first.run,first.id,first.species,first.effect,first.source,run_state.ledger.offerings)
	var duplicate := _new_cat(ORANGE)
	duplicate.serial = serial
	if not expect(not pit._swallow(duplicate) and not duplicate.has_scored() and _state() == initial and actual.size()==1 and run_state.ledger.offerings==1 and gift.started == 1 and pit.energy == energy+5, "duplicate recorded ID, public receipt/effect replay and out-of-transaction callback do not restart glyph"): return
	duplicate.queue_free()
	await key(KEY_ESCAPE)
	var frozen := _state()
	await ticks(36)
	if not expect(paused and _state()==frozen, "ordinary Escape freezes active wreath and transform"): return
	access.choose_reduced(true)
	var fixed := _state()
	if not expect(gift.visible and fixed[2].a < initial[2].a and _project_marks(SPEED), "reduced effects preserve shape at gentler fixed placement without new flash"): return
	await key(KEY_ESCAPE); await ticks(12)
	var moving_clock := _state()
	if not expect(not paused and moving_clock[0] > fixed[0] and moving_clock[1] == fixed[1] and gift.started == 1, "reduced mode static geometry while game-time lifetime resumes"): return
	for i in 110:
		if _inactive(): break
		await ticks(1)
	if not expect(_inactive() and gift.started==1, "glyph expires once and releases the processing slot"): return
	# Muting never disables this visual. EN deliberately wounds with accepted
	# Health damage; RU starts full to prove a truthful +0 gift is still shown.
	audio.choose_volume(&"master",0)
	if requested_language == "en" and not expect(p.health.apply_damage(5), "real health wound fixture"): return
	hp = p.health.hp
	var max_hp: int = p.health.max_hp
	var before_energy: int = pit.energy
	var amount := mini(max_hp-hp,maxi(1,roundi(max_hp*.30)))
	var before_heals := heals.size()
	if not expect(await _offer(MUSHROOM), "ordinary E capture and throw Mushroom into actual pit"): return
	var mushroom := actual[-1]
	var expected_text := "ИСЦЕЛЕНИЕ СПОРАМИ  +%d ОЗ"%amount if requested_language=="ru" else "SPORE MEND  +%d HP"%amount
	if not expect(_receipt_matches(mushroom,SPORE) and gift.started==2 and mushroom.source==&"manual_throw" and mushroom.energy==5 and pit.energy==before_energy+5 and p.health.hp==hp+amount and heals.size()==before_heals+(1 if amount>0 else 0) and mushroom.reward_labels==["SPORE MEND  +%d HP"%amount] and main.get_node("HUD").toast_text()==expected_text and audio.volume(&"master")==0 and gift_rng.state==rng_state, "accepted Spore Mend at muted master: precise +%d HP, gift cue even at full health"%amount): return
	await ticks(8)
	if not expect(_project_marks(SPORE) and gift._marks[0].mesh != gift._speed_mesh and gift._marks[0].mesh == gift._spore_mesh and gift._marks.map(func(m): return m.get_instance_id()) == marks, "mint cap/stem/spores are distinct geometry, same three bounded objects in reduced mode"): return
	access.choose_reduced(false)
	await ticks(8)
	if not expect(_project_marks(SPORE) and gift._marks[0].scale.x > .8, "normal fungus bloom stays inside the same actual rim while unfolding"): return
	if not expect(_quick_normal() and _inactive() and gift.started==2 and actual.size()==3 and pit.energy==before_energy+8, "next ordinary receipt immediately replaces old fungus engraving instead of misattributing it"): return
	# Install the actual Pit Remembers blessing as a fixture; the fifth
	# accepted donation must repeat only the fourth actual stat effect.
	var blessings: Script = load("res://scripts/ritual/blessing_registry.gd")
	if not expect(run_state.blessings.take(blessings.get_blessing(blessings.THE_PIT_REMEMBERS)), "actual Pit Remembers blessing fixture"): return
	if not expect(await _offer(ORANGE) and _receipt_matches(actual[-1], SPEED) and gift.started==3 and actual.size()==4, "fourth real E offering shows only its own speed gift"): return
	var prior_energy: int = pit.energy
	var prior_gifts: int = gift.started
	if not expect(_quick_normal() and actual.size()==5 and run_state.ledger.echoes==1 and actual[-1].reward_labels==["THE PIT REMEMBERS: SPEED SURGE  +25% SPEED"] and _inactive() and gift.started==prior_gifts and pit.energy==prior_energy+3 and is_equal_approx(run_state.value(run_state.MOVE_SPEED),speed*1.25), "fifth accepted Normal repeats true speed stat, not any second copper response or energy"): return
	replaying = true
	events.offering_made.emit(actual[-1].duplicate(true))
	events.offering_made.emit(first.duplicate(true))
	replaying = false
	if not expect(_inactive() and gift.started==prior_gifts and gift.get_child_count()==node_count and gift._marks.map(func(m): return m.get_instance_id())==marks, "old and echoed receipt replay cannot revive glyph; no new nodes"): return
	for i in 120:
		if main.blessing_screen.is_open(): break
		await ticks(1)
	if not expect(main.blessing_screen.is_open(), "original threshold still opens normal blessing choice"): return
	main.blessing_screen.choose(0)
	for i in 240:
		if not paused: break
		await ticks(1)
	if not expect(not paused and await _offer(MUSHROOM) and _receipt_matches(actual[-1],SPORE), "new accepted gift after ordinary blessing modal"): return
	var last := actual[-1]
	var old_gift_id := gift.get_instance_id()
	var total: int = pit.energy
	p.health.apply_damage(p.health.hp)
	await ticks(2)
	if not expect(main.flow.state_name()=="DEFEAT" and not p.health.is_alive() and _inactive() and pit.energy==total, "real terminal death immediately clears active response, no new energy or resurrection"): return
	await key(KEY_R)
	await ticks(100)
	main = await arrival(MAIN)
	if main == null: return
	_bind()
	if not expect(not is_instance_id_valid(old_gift_id) and _inactive() and gift.started==0 and run_state.ledger.offerings==0 and pit.energy==0, "ordinary R reload frees old view, ledger and response"): return
	if not await hunt(main): return
	await _quiet()
	replaying = true
	events.offering_made.emit(last.duplicate(true))
	replaying = false
	if not expect(_inactive() and gift.started==0, "old-run accepted receipt cannot appear in new run"): return
	# Near completion through existing debug-energy boundary, then final
	# physical E donation. The actual clipped receipt retains species/source.
	pit.add_energy(pit.target_energy-2)
	if not expect(_inactive() and await _offer(MUSHROOM), "debug energy invents no glyph; real final Mushroom is accepted"): return
	var final := actual[-1]
	if not expect(_receipt_matches(final,SPORE) and gift.started==1 and final.after-final.before==2 and final.energy==5 and main.flow.state_name()=="RITUAL_COMPLETE" and run_state.ledger.closed, "clipped completing gift retains short species cue during original ritual-complete beat"): return
	for i in 180:
		if main.flow.state_name()=="BOSS_SUMMON": break
		await ticks(1)
	if not expect(main.flow.state_name()=="BOSS_SUMMON" and _inactive() and gift.started==1, "summon takes priority and no new gift response leaks into cinematic"): return
	print("checks: %d    failures: 0\nRESULT: ALL PASS (%d)"%[checks,run_state.run_seed])
	quit(0)
