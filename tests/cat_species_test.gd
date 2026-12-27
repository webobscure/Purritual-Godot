extends Node3D
## The five built species in RUN, each against what makes it itself — measured with the
## real cat, the real player and real physics — and then each through the whole game
## cycle on the shipped scene: spawned, caught, carried, thrown into the pit, counted.

const PLAYER := preload("res://scenes/entities/player.tscn")
const CAT := preload("res://scenes/entities/cat.tscn")
const PIT := preload("res://scripts/world/ritual_pit.gd")
const MAIN := preload("res://scenes/world/ritual_clearing.tscn")

var checks: int = 0
var failures: int = 0
var _world: Node3D
var _player: CharacterBody3D

func check(name: String, condition: bool, detail: String = "") -> void:
	checks += 1
	if not condition:
		failures += 1
	print("  [%s] %s%s" % ["PASS" if condition else "FAIL", name,
		("   " + detail) if detail != "" else ""])

func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame

## One seed for the whole test, so every random roll in it — a cat's temperament and speed
## variance, its blinks and phases, the shipped scene's spawns — replays the same each run.
## `-- --species-seed=N` runs it on another seed (to check nothing hangs on this one).
const SEED := 4040

func _seed() -> int:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--species-seed="):
			return int(arg.get_slice("=", 1))
	return SEED

func _ready() -> void:
	print("=== CAT SPECIES (RUN) ===")
	RunState.requested_mode = RunState.Mode.RUN
	RunState.requested_seed = _seed()
	RunState.begin_run()
	print("  seed %d" % RunState.run_seed)
	_world = Node3D.new()
	add_child(_world)
	var floor_body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(200, 1, 200)
	shape.shape = box
	floor_body.add_child(shape)
	_world.add_child(floor_body)
	floor_body.position = Vector3(0, -0.5, 0)
	_player = PLAYER.instantiate()
	_world.add_child(_player)
	_player.control_enabled = false
	await _frames(2)
	await _flight()
	await _catching_and_carrying()
	await _blink()
	await _phase()
	await _rewards()
	await _full_cycles()
	print("\n=================================")
	print("checks: %d    failures: %d" % [checks, failures])
	print("RESULT: %s" % ("ALL PASS" if failures == 0 else "FAILURES PRESENT"))
	print("=================================")
	RunState.requested_seed = -1
	TestExit.quit(get_tree(), 0 if failures == 0 else 1)

func _cat(id: StringName, at: Vector3, personality: StringName = &"") -> CharacterBody3D:
	var cat: CharacterBody3D = CAT.instantiate()
	cat.definition = CatRegistry.get_species(id)
	cat.personality_id = personality
	_world.add_child(cat)
	cat.global_position = at
	return cat

## Keeps the player 1.2 m behind the cat on its far side, as a chaser would.
func _chase(cat: Node3D) -> void:
	var away := cat.global_position - _player.global_position
	away.y = 0.0
	if away.length_squared() < 1e-4:
		away = Vector3.RIGHT
	_player.global_position = cat.global_position - away.normalized() * 1.2

# --- flight: speed and stamina -------------------------------------------------------------------

func _flight() -> void:
	var results := {}
	for spec in [[CatRegistry.NORMAL, CatPersonality.COWARD], [CatRegistry.FAT, CatPersonality.LAZY],
			[CatRegistry.BLACK, CatPersonality.COWARD], [CatRegistry.GOLDEN, CatPersonality.COWARD]]:
		var cat := _cat(spec[0], Vector3.ZERO, spec[1])
		_player.global_position = Vector3(-1.2, 0, 0)
		var peak := 0.0
		var fled_at := -1.0
		var tired_at := -1.0
		var t := 0.0
		while t < 9.0 and tired_at < 0.0:
			_chase(cat)
			await get_tree().physics_frame
			t += 1.0 / 60.0
			if cat.state == cat.State.FLEE and fled_at < 0.0:
				fled_at = t
			if cat.state == cat.State.FLEE:
				peak = maxf(peak, Vector2(cat.velocity.x, cat.velocity.z).length())
			if cat.state == cat.State.TIRED:
				tired_at = t
		var stamina: float = (Balance.CAT_FLEE_STAMINA_MS + cat.definition.catch_difficulty * Balance.CAT_FLEE_STAMINA_PER_DIFFICULTY_MS) / 1000.0
		# Each cat's speed is its species' times its own variance (0.9-1.12, the 2D
		# CatFactory roll), and its temperament shapes the flight on top. The species are
		# compared on their base — the variance taken out, the same temperament (COWARD) for
		# all but the Fat Cat, which only knows LAZY — so the order no longer hangs on two
		# rolls: a Golden at 0.9 and a Black at 1.12 overlapped before (7.6 vs 8.1 m/s).
		var variance: float = cat.flee_speed / cat.definition.flee_speed()
		results[spec[0]] = [peak, tired_at - fled_at, stamina, peak / variance]
		cat.queue_free()
		await _frames(2)
	var line := []
	for id in results:
		line.append("%s %.1f m/s (base %.1f), tires after %.2f s (2D %.2f)" % [id, results[id][0], results[id][3], results[id][1], results[id][2]])
	var base := func(id: StringName) -> float: return results[id][3]
	check("flight speeds (base, variance taken out): Fat crawls, Common is slower than the player, Black and Golden outrun them, Golden fastest",
		base.call(CatRegistry.FAT) < 1.5 and base.call(CatRegistry.NORMAL) < Balance.player_speed()
		and base.call(CatRegistry.BLACK) > Balance.player_speed() + 0.2 and base.call(CatRegistry.GOLDEN) > base.call(CatRegistry.BLACK),
		"; ".join(line))
	var stamina_ok := true
	for id in [CatRegistry.NORMAL, CatRegistry.BLACK, CatRegistry.GOLDEN]:
		stamina_ok = stamina_ok and absf(results[id][1] - results[id][2]) < 0.15
	check("harder species sprint longer before they tire (3.2 s + difficulty x 2.6 s, 2D)", stamina_ok)

# --- catch wind-up, carrying, throwing --------------------------------------------------------------

func _catching_and_carrying() -> void:
	var windups := {}
	for id in [CatRegistry.NORMAL, CatRegistry.FAT, CatRegistry.BLACK, CatRegistry.GHOST, CatRegistry.MUSHROOM, CatRegistry.GOLDEN]:
		var cat := _cat(id, Vector3(0.9, 0, 0), CatPersonality.LAZY if id == CatRegistry.FAT else CatPersonality.COWARD)
		_player.global_position = Vector3.ZERO
		await _frames(1)
		_player._catch_windup = 0.0
		_player._try_catch()
		windups[id] = _player._catch_windup
		_player._catch_windup = 0.0
		_player._catch_target = null
		cat.queue_free()
		await _frames(1)
	var ok := true
	var line := []
	for id in windups:
		var want := Balance.CATCH_WINDUP_MS * (0.5 + CatRegistry.get_species(id).catch_difficulty * 2.2)
		ok = ok and absf(windups[id] - want) < 0.5
		line.append("%s %.0f ms" % [id, windups[id]])
	check("the catch wind-up grows with difficulty, by the 2D rule", ok and windups[CatRegistry.GOLDEN] > windups[CatRegistry.NORMAL] * 2.5,
		", ".join(line))

	var speeds := {}
	for id in [CatRegistry.NORMAL, CatRegistry.FAT]:
		var cat := _cat(id, Vector3(0.5, 0, 0))
		await _frames(1)
		cat.capture()
		cat.attach_to(_player.carry_anchor)
		_player._carried_cat = cat
		_player.control_enabled = true
		Input.action_press("move_right")
		await _frames(45)
		speeds[id] = Vector2(_player.velocity.x, _player.velocity.z).length()
		Input.action_release("move_right")
		_player.control_enabled = false
		await _frames(20)
		_player._carried_cat = null
		cat.queue_free()
		await _frames(1)
	check("a Fat Cat slows the carrier hard: 6 x 0.82 x 0.62 = 3.05 m/s against 4.92",
		absf(speeds[CatRegistry.FAT] - 3.05) < 0.05 and absf(speeds[CatRegistry.NORMAL] - 4.92) < 0.05,
		"fat %.2f, common %.2f m/s" % [speeds[CatRegistry.FAT], speeds[CatRegistry.NORMAL]])

	var flights := {}
	for id in [CatRegistry.NORMAL, CatRegistry.FAT]:
		var cat := _cat(id, Vector3(0, 0, 20))
		await _frames(1)
		cat.capture()
		cat.attach_to(_player.carry_anchor)
		var start := Transform3D(Basis(), Vector3(0, 1.1, 20))
		cat.throw_from(start, Vector3.RIGHT)
		while cat.state == cat.State.THROWN:
			await get_tree().physics_frame
		flights[id] = cat.global_position.x
		cat.queue_free()
		await _frames(1)
	check("and lands short when thrown (0.72 of a throw)", absf(flights[CatRegistry.FAT] / flights[CatRegistry.NORMAL] - 0.72) < 0.03,
		"%.2f m against %.2f m" % [flights[CatRegistry.FAT], flights[CatRegistry.NORMAL]])

# --- Black Cat: blink ------------------------------------------------------------------------------

func _blink() -> void:
	var cat := _cat(CatRegistry.BLACK, Vector3(0, 0, 0), CatPersonality.COWARD)
	_player.global_position = Vector3(-1.2, 0, 0)
	var blinks := []
	var tired_blinks := 0
	var on_blink := func(c: Node3D, from: Vector3, to: Vector3) -> void:
		if c == cat:
			blinks.append([Time.get_ticks_msec(), from.distance_to(to), World.is_free(to, 0.45) and World.is_inside(to), c.is_tired()])
	Events.cat_blinked.connect(on_blink)
	var t := 0.0
	while t < 12.0:
		_chase(cat)
		await get_tree().physics_frame
		t += 1.0 / 60.0
	Events.cat_blinked.disconnect(on_blink)
	var gaps_ok := true
	var all_ok := true
	for i in blinks.size():
		all_ok = all_ok and absf(blinks[i][1] - 3.8) < 0.05 and blinks[i][2]
		if blinks[i][3]:
			tired_blinks += 1
		if i > 0:
			gaps_ok = gaps_ok and (blinks[i][0] - blinks[i - 1][0]) >= 2550
	check("a chased Black Cat blinks 3.8 m at a time onto free ground, no more than every 2.6 s",
		blinks.size() >= 2 and all_ok and gaps_ok, "%d blinks in 12 s" % blinks.size())
	check("but never while it is winded — that is when to catch it", tired_blinks == 0)
	cat.queue_free()
	await _frames(2)

# --- Ghost Cat: phase --------------------------------------------------------------------------------

func _phase() -> void:
	var cat := _cat(CatRegistry.GHOST, Vector3(0, 0, 0), CatPersonality.COWARD)
	_player.global_position = Vector3(-1.2, 0, 0)
	var phase: CatAbility = cat.abilities[0]
	var saw_ethereal := false
	var saw_solid_again := false
	var mismatch := 0
	var faintest := 1.0
	var ethereal_for := 0.0
	var t := 0.0
	while t < 9.0:
		_chase(cat)
		await get_tree().physics_frame
		t += 1.0 / 60.0
		ethereal_for = ethereal_for + 1.0 / 60.0 if phase.is_ethereal() else 0.0
		if ethereal_for > 0.4:
			faintest = minf(faintest, cat.presentation().solidity())
		if phase.is_ethereal():
			saw_ethereal = true
			if cat.can_be_caught() or cat.get_collision_mask_value(1):
				mismatch += 1
		elif saw_ethereal:
			saw_solid_again = true
			if not cat.can_be_caught() and cat.is_available():
				mismatch += 1
	check("an alarmed Ghost Cat drifts ethereal and solid again; ethereal, it cannot be held and the world does not stop it",
		saw_ethereal and saw_solid_again and mismatch == 0, "%d frames out of step" % mismatch)
	check("and shows it: under half a second into a phase it is all but gone", faintest < 0.05, "solidity %.2f" % faintest)
	cat.queue_free()
	await _frames(2)

	# Through a real obstacle only while ethereal.
	for ethereal in [true, false]:
		var post := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = 0.5
		cyl.height = 3.0
		cs.shape = cyl
		post.add_child(cs)
		_world.add_child(post)
		post.global_position = Vector3(2.0, 1.5, 0)
		World.add_obstacle(Vector3(2.0, 0, 0), 0.5)
		var g := _cat(CatRegistry.GHOST, Vector3(0, 0, 0), CatPersonality.COWARD)
		await _frames(1)
		var ab: CatAbility = g.abilities[0]
		var closest := INF
		var t2 := 0.0
		while t2 < 2.0:
			_player.global_position = g.global_position - Vector3(1.2, 0, 0)
			if ethereal and not ab.is_ethereal():
				ab._set_ethereal(true)
			if not ethereal and ab.is_ethereal():
				ab._set_ethereal(false)
			await get_tree().physics_frame
			t2 += 1.0 / 60.0
			closest = minf(closest, Vector2(g.global_position.x - 2.0, g.global_position.z).length())
		if ethereal:
			check("ethereal, it goes straight through a tree", closest < 0.3 and g.global_position.x > 2.6,
				"closest %.2f m to its centre, now at x %.1f" % [closest, g.global_position.x])
		else:
			check("solid, it goes round", closest >= 0.5 + Balance.cat_radius() - 0.06,
				"closest %.2f m" % closest)
		g.queue_free()
		post.queue_free()
		World.use_layout(WorldLayout.new())
		await _frames(2)

	# The catch has to finish while it is solid.
	var ghost := _cat(CatRegistry.GHOST, Vector3(0.9, 0, 0), CatPersonality.COWARD)
	await _frames(1)
	var gp: CatAbility = ghost.abilities[0]
	var escaped := []
	var on_escape := func(c: Node3D) -> void: escaped.append(c)
	Events.cat_escaped.connect(on_escape)
	_player.global_position = Vector3.ZERO
	ghost.set_physics_process(false)          # hold it still: this is about the timing
	gp._set_ethereal(true)
	_player._try_catch()
	await get_tree().create_timer(0.5).timeout
	var while_ethereal: bool = _player.is_carrying()
	gp._set_ethereal(false)
	_player._try_catch()
	await get_tree().create_timer(0.5).timeout
	Events.cat_escaped.disconnect(on_escape)
	check("a catch that finishes on an ethereal ghost slips; one that finishes on a solid ghost holds",
		not while_ethereal and escaped.size() == 1 and _player.is_carrying())
	_player.clear_carried(ghost)
	ghost.queue_free()
	await _frames(2)

# --- energy and sacrifice effects --------------------------------------------------------------------

func _rewards() -> void:
	var pit: Node3D = Node3D.new()
	pit.set_script(PIT)
	_world.add_child(pit)
	await _frames(1)
	var energies := {}
	var labels := []
	var on_effect := func(l: Array) -> void: labels.append_array(l)
	Events.sacrifice_effect.connect(on_effect)
	var hp: Health = _player.get_node("Health")
	for id in [CatRegistry.NORMAL, CatRegistry.FAT, CatRegistry.BLACK, CatRegistry.GHOST, CatRegistry.MUSHROOM, CatRegistry.GOLDEN]:
		var before: int = pit.energy
		var cat := _cat(id, Vector3(0, 0, 30))
		await _frames(1)
		pit._swallow(cat)
		energies[id] = pit.energy - before
		if id == CatRegistry.FAT:
			check("a Fat Cat's offering: +1 max HP, healed", hp.max_hp == 11 and hp.hp == 11, "%d / %d" % [hp.hp, hp.max_hp])
		if id == CatRegistry.BLACK:
			check("a Black Cat's: luck", RunState.value(RunState.LUCK) >= 0.1 - 1e-6, "%.2f" % RunState.value(RunState.LUCK))
	Events.sacrifice_effect.disconnect(on_effect)
	check("each species is worth its 2D energy (Ghost and Golden may add a little through their roll)",
		energies[CatRegistry.NORMAL] == 3 and energies[CatRegistry.FAT] == 6 and energies[CatRegistry.BLACK] == 9
		and energies[CatRegistry.GHOST] in [14, 17] and energies[CatRegistry.MUSHROOM] == 5 and energies[CatRegistry.GOLDEN] in [24, 30],
		str(energies))
	check("and the HUD hears what each special one did", labels.size() >= 4, str(labels))
	RunState.begin_run()
	await _frames(1)
	check("a new run wipes every sacrifice effect", is_equal_approx(RunState.value(RunState.LUCK), 0.0)
		and hp.max_hp == 10 and is_equal_approx(RunState.value(RunState.RITUAL_ENERGY_GAIN), 1.0)
		and RunState.stats.modifiers().is_empty())
	pit.queue_free()
	await _frames(1)

# --- the whole cycle, per species, on the shipped scene -------------------------------------------------

func _full_cycles() -> void:
	_world.queue_free()
	await _frames(2)
	RunState.requested_mode = RunState.Mode.RUN
	var main := MAIN.instantiate()
	add_child(main)
	while main.flow.state_name() != "HUNT":
		await get_tree().process_frame
	main.spawner.set_enabled(false)
	# Stage D1: four offerings cross the first Ritual Blessing threshold, and the choice
	# would pause the game; this test is about the species, so no window opens here (the
	# blessings are ritual_blessing_test's and blessing_modal_test's).
	main.modals.process_mode = Node.PROCESS_MODE_DISABLED
	for c in get_tree().get_nodes_in_group("cats"):
		c.queue_free()
	var player: CharacterBody3D = main.player
	player.control_enabled = false
	var pit: Node3D = main.pit
	check("RUN asks for the 2D ritual: 155", pit.target_energy == 155 and RunState.ritual_target() == 155)
	var announced := []
	var on_announce := func(c: Node3D, text: String) -> void: announced.append(text)
	Events.cat_announced.connect(on_announce)
	for id in [CatRegistry.NORMAL, CatRegistry.FAT, CatRegistry.BLACK, CatRegistry.GHOST, CatRegistry.MUSHROOM, CatRegistry.GOLDEN]:
		var before: int = pit.energy
		player.global_position = Vector3(0, 0, 18)
		var cat: CharacterBody3D = main.spawner.spawn_one(CatRegistry.get_species(id))
		var caught := false
		var t := 0.0
		# Hunt it the way that species asks for: close in, wait for the moment it can be
		# held (winded for the fast ones, solid for the ghost), then grab.
		while t < 25.0 and not caught:
			var to := cat.global_position - player.global_position
			to.y = 0.0
			var ready: bool = cat.can_be_caught() and (cat.flee_speed < 5.5 or cat.is_tired())
			if ready and to.length() < 1.2 and player._catch_windup <= 0.0:
				player._try_catch()
			elif to.length() > 1.0:
				player.global_position += to.normalized() * minf(to.length() - 0.9, 6.0 / 60.0 * 1.6)
			await get_tree().physics_frame
			t += 1.0 / 60.0
			caught = player.is_carrying()
		if caught:
			player.global_position = Vector3(0, 0, 2.6)
			player.model_root.rotation.y = 0.0     # facing -Z, toward the pit
			await _frames(2)
			player._throw_cat()
			var t3 := 0.0
			while t3 < 3.0 and is_instance_valid(cat) and not cat.has_scored():
				await get_tree().physics_frame
				t3 += 1.0 / 60.0
		var gained: int = pit.energy - before
		check("%s: spawned, caught (in %.1f s), carried, thrown in, counted" % [id, t], caught and gained >= CatRegistry.get_species(id).ritual_energy,
			"+%d energy" % gained)
	Events.cat_announced.disconnect(on_announce)
	check("the Golden Cat announced itself", announced.has("A GOLDEN CAT HAS APPEARED.") and announced.size() == 1, str(announced))
	# The beacon outlives the cat it pointed at (it went into the pit, freed): it must let
	# go of it quietly. run_all_tests.sh counts this test's errors, so a bad frame shows.
	await _frames(30)
	var beacon: CatBeacon = main.find_children("*", "CatBeacon", true, false)[0]
	check("once the Golden Cat is gone the beacon points at nothing and fades", beacon.target() == null and beacon.strength() < 0.5,
		"strength %.2f" % beacon.strength())
	# And one freed while still loose (a restart, a despawn) is let go of too.
	player.global_position = Vector3(0, 0, 18)
	var loose: Node3D = main.spawner.spawn_one(CatRegistry.get_species(CatRegistry.GOLDEN))
	await _frames(20)
	var hud: Node = main.find_children("*", "", true, false).filter(func(n: Node) -> bool: return n.has_method("announcement_text"))[0]
	check("its arrival is announced in its own line, clear of the centre banner",
		hud.announcement_text() == "A GOLDEN CAT HAS APPEARED." and hud.banner_text() == "", "'%s' / '%s'" % [hud.announcement_text(), hud.banner_text()])
	var pointed := beacon.target() == loose
	loose.free()
	await _frames(20)
	check("a loose one that vanishes is dropped without a single error", pointed and beacon.target() == null)
	main.queue_free()
	await _frames(2)
