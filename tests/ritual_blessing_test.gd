extends Node3D
## Ritual Blessings (Stage D1), on the shipped scene: the RitualLedger's thresholds and
## queue, the BlessingManager's offers, the one offering path through the pit, and each
## of the eight blessings on its own and together.

const MAIN := preload("res://scenes/world/ritual_clearing.tscn")
const CAT := preload("res://scenes/entities/cat.tscn")

var checks: int = 0
var failures: int = 0
var _main: Node

func check(name: String, condition: bool, detail: String = "") -> void:
	checks += 1
	if not condition:
		failures += 1
	print("  [%s] %s%s" % ["PASS" if condition else "FAIL", name, ("   " + detail) if detail != "" else ""])

func _ready() -> void:
	print("=== RITUAL BLESSINGS ===")
	await _ledger()
	await _manager()
	await _slice()
	await _effects()
	print("\n=================================")
	print("checks: %d    failures: %d" % [checks, failures])
	print("RESULT: %s" % ("ALL PASS" if failures == 0 else "FAILURES PRESENT"))
	print("=================================")
	TestExit.quit(get_tree(), 0 if failures == 0 else 1)

func _ticks(n: int) -> void:
	for i in n:
		await get_tree().physics_frame

## The shipped scene in a quiet hunt: no waves, no cat spawns, no level-up or blessing
## screen of its own (they are blessing_modal_test's), the player safe and still.
func _start(mode: RunState.Mode = RunState.Mode.RUN, seed: int = 515) -> Node:
	RunState.requested_mode = mode
	RunState.requested_seed = seed
	await get_tree().physics_frame
	_main = MAIN.instantiate()
	add_child(_main)
	while _main.flow.state_name() != "HUNT":
		await get_tree().physics_frame
	_main.waves.active = false
	_main.spawner.set_enabled(false)
	_main.enemy_spawner.clear()
	for c in get_tree().get_nodes_in_group("cats"):
		c.queue_free()
	_main.level_up.process_mode = Node.PROCESS_MODE_DISABLED
	var screen := _main.get_node_or_null("BlessingScreen")
	if screen != null:
		screen.process_mode = Node.PROCESS_MODE_DISABLED
	var director := _main.get_node_or_null("ModalDirector")
	if director != null:
		director.process_mode = Node.PROCESS_MODE_DISABLED
	_main.player.control_enabled = false
	_main.player.health.grant_invulnerability(1e12)
	await _ticks(2)
	return _main

func _end() -> void:
	Pause.clear_all()
	HitStop.reset()
	if _main != null and is_instance_valid(_main):
		if _main.flow.boss != null and is_instance_valid(_main.flow.boss):
			_main.flow.boss.queue_free()
		_main.queue_free()
		while is_instance_valid(_main):
			await get_tree().physics_frame
	_main = null
	RunState.requested_mode = RunState.Mode.RUN
	RunState.requested_seed = -1
	await _ticks(2)

func _cat(id: StringName, at: Vector3) -> Node3D:
	var c: Node3D = CAT.instantiate()
	if id != &"":
		c.definition = CatRegistry.get_species(id)     # none: the mode's own Common Cat
	_main.add_child(c)
	c.global_position = at
	return c

## One offering of species `id`, through the pit's own path (as a throw that lands).
func _offer(id: StringName) -> Dictionary:
	var made := []
	var on_made := func(o: Dictionary) -> void: made.append(o)
	Events.offering_made.connect(on_made)
	var c := _cat(id, Vector3(30, 0, 30))
	await get_tree().physics_frame
	_main.pit._swallow(c)
	Events.offering_made.disconnect(on_made)
	return made[0] if not made.is_empty() else {}

# --- the ledger ---------------------------------------------------------------------------------

func _ledger() -> void:
	await _start()
	var L: RitualLedger = RunState.ledger
	check("RUN: four thresholds, 19 / 52 / 86 / 121 of 155", L.thresholds == [19, 52, 86, 121] and L.target == 155, str(L.thresholds))
	# Ghost 14 + Fat 6 = 20: the first threshold is crossed on the second offering, but the
	# first blessing waits for the third delivery.
	var sums := []
	var o1 := await _offer(CatRegistry.GHOST)
	var o2 := await _offer(CatRegistry.FAT)
	var after_two := L.granted
	var o3 := await _offer(CatRegistry.NORMAL)
	sums.append_array([o1["energy"], o2["energy"], o3["energy"]])
	check("19 crossed on the 2nd offering, owed; the blessing comes with the 3rd manual delivery",
		L.crossed == [19] and after_two == 0 and L.granted == 1 and L.ready == 1 and L.deliveries == 3,
		"energy %d, granted after two %d, after three %d" % [_main.pit.energy, after_two, L.granted])
	check("an offering's context: its id, species, effect, energy, before / after, manual",
		o2["species"] == CatRegistry.FAT and o2["effect"] == &"hearty_offering" and o2["after"] - o2["before"] == o2["energy"]
		and o2["manual"] == true and o1["id"] != o2["id"])
	# The same offering again: refused by the ledger, and the pit never takes a cat twice.
	var dup := L.record(o3)
	var energy_before: int = _main.pit.energy
	var twice := _cat(CatRegistry.NORMAL, Vector3(30, 0, 30))
	await get_tree().physics_frame
	_main.pit._swallow(twice)
	var after_once: int = _main.pit.energy
	_main.pit._swallow(twice)
	check("one offering counts once: a repeated record is refused, a cat is swallowed once",
		dup["duplicate"] and L.deliveries == 4 and after_once - energy_before == 3 and _main.pit.energy == after_once)
	sums.append(3)
	# Up to 52 with ordinary cats: one more blessing, no more than one per offering.
	var guard := 0
	while _main.pit.energy < 52 and guard < 30:
		var o := await _offer(CatRegistry.NORMAL)
		sums.append(o["energy"])
		guard += 1
	check("52 reached: the second blessing", L.crossed == [19, 52] and L.granted == 2, "energy %d" % _main.pit.energy)
	# A jump over two thresholds with one cat: 86 and 121 are both under 52 + Golden? No —
	# so set up the jump: bring energy to 80, then a Golden (24) crosses 86 only; the real
	# double jump is below, from a fresh run.
	await _end()
	await _start()
	L = RunState.ledger
	_main.pit.add_energy(45)          # (a debug-style gain: no offering, no delivery)
	for i in 2:
		await _offer(CatRegistry.NORMAL)   # 48, 51: deliveries 1, 2 — 19 crossed, owed, too early
	var g := await _offer(CatRegistry.GOLDEN)   # 51 + 24 = 75: 52 crossed too
	check("one Golden over two owed thresholds: one blessing now, the other waits",
		L.crossed == [19, 52] and L.granted == 1 and L.owed == 1 and g["after"] == 75, "after %d, owed %d" % [g["after"], L.owed])
	await _offer(CatRegistry.NORMAL)
	check("...and comes with the next offering, once", L.granted == 2 and L.owed == 0)
	await _offer(CatRegistry.NORMAL)
	check("then nothing until the next threshold", L.granted == 2)
	# The one that completes the ritual grants nothing, and clears what is owed.
	_main.pit.add_energy(155 - 3 - _main.pit.energy)
	var last := await _offer(CatRegistry.NORMAL)
	check("the offering that completes the ritual grants no blessing; nothing stays owed",
		last["after"] == 155 and L.granted == 2 and L.owed == 0 and L.ready == 0 and L.closed
		and L.crossed == [19, 52, 86, 121], str(L.journal.slice(-3)))
	await _end()
	# All four, one by one, with ordinary cats; and the energy is exactly the cats'.
	await _start()
	L = RunState.ledger
	var total := 0
	var made := 0
	while _main.pit.energy < 150:
		var o := await _offer(CatRegistry.NORMAL)
		total += o["energy"]
		made += 1
	check("all four thresholds, four blessings, by the 41st Common offering", L.granted == 4 and L.crossed.size() == 4,
		"%d offerings, granted %d" % [made, L.granted])
	check("no double energy: the pit holds exactly the offerings' sum", _main.pit.energy == total and total == made * 3,
		"%d vs %d" % [_main.pit.energy, total])
	await _end()

# --- the manager ---------------------------------------------------------------------------------

func _ids(a: Array) -> Array:
	return a.map(func(d: BlessingDefinition) -> StringName: return d.id)

func _manager() -> void:
	check("original eight blessings remain a stable pool", BlessingRegistry.original().size() == 8
		and _ids(BlessingRegistry.original()) == _ids(BlessingRegistry.original()), str(_ids(BlessingRegistry.original())))
	RunState.begin_run(RunState.Mode.RUN, 77)
	var first := _ids(RunState.blessings.offers(3))
	var xp_cards := RunState.upgrades.offers(3).map(func(d: UpgradeDefinition) -> StringName: return d.id)
	RunState.begin_run(RunState.Mode.RUN, 77)
	var again := _ids(RunState.blessings.offers(3))
	RunState.begin_run(RunState.Mode.RUN, 77)
	var xp_alone := RunState.upgrades.offers(3).map(func(d: UpgradeDefinition) -> StringName: return d.id)
	check("one seed, one offer: three different tablets, the same every time", first == again and first.size() == 3
		and first[0] != first[1] and first[1] != first[2] and first[0] != first[2], str(first))
	check("the blessings draw from their own stream: the XP cards are what they would have been", xp_cards == xp_alone,
		str(xp_cards))
	var m: BlessingManager = RunState.blessings
	var bell := BlessingRegistry.get_blessing(BlessingRegistry.WARDING_BELL)
	var levels := []
	for i in 3:
		levels.append(m.take(bell))
	check("taken twice to its max of 2; a third take changes nothing", levels == [true, true, false]
		and m.level_of(bell.id) == 2 and not _ids(m.offers(8)).has(bell.id))
	var echo := BlessingRegistry.get_blessing(BlessingRegistry.THE_PIT_REMEMBERS)
	check("a one-level blessing leaves the pool once taken", m.take(echo) and not m.take(echo) and m.level_of(echo.id) == 1)
	m.pool = func() -> Array: return []
	check("an empty pool offers nothing (and does not throw)", m.offers(3).is_empty())
	var cards_before := UpgradeRegistry.all()
	var legacy_cards := cards_before.filter(func(d: UpgradeDefinition) -> bool: return not d.run_only)
	var run_only_ids := cards_before.filter(func(d: UpgradeDefinition) -> bool: return d.run_only).map(func(d: UpgradeDefinition) -> StringName: return d.id)
	check("the XP upgrade pool retains thirteen SLICE cards (including WARDING PULSE) plus five RUN armaments", cards_before.size() == 18
		and legacy_cards.size() == 13 and run_only_ids == [UpgradeRegistry.BELL_OF_THE_VOW, UpgradeRegistry.GRAVE_SEAL,
			UpgradeRegistry.LUNAR_SICKLE, UpgradeRegistry.OATHFANG, UpgradeRegistry.PILGRIM_CENSER]
		and UpgradeRegistry.get_upgrade(UpgradeRegistry.WARDING_PULSE) != null
		and UpgradeRegistry.get_upgrade(&"cat_whisperer") != null and UpgradeRegistry.get_upgrade(&"gentle_hands") != null
		and UpgradeRegistry.get_upgrade(&"strong_arms") != null)
	RunState.begin_run(RunState.Mode.RUN, 77)
	check("a new run: no blessings, an empty ledger", RunState.blessings.owned().is_empty() and RunState.ledger.granted == 0
		and RunState.ledger.deliveries == 0)
	RunState.requested_seed = -1

# --- SLICE ------------------------------------------------------------------------------------------

func _slice() -> void:
	await _start(RunState.Mode.SLICE)
	var L: RitualLedger = RunState.ledger
	for i in 2:
		var c := _cat(&"", Vector3(30, 0, 30))
		await get_tree().physics_frame
		_main.pit._swallow(c)
	check("SLICE: no thresholds, no blessing for its offerings (DR-3)", L.thresholds.is_empty() and L.granted == 0
		and L.deliveries == 2 and _main.pit.energy == 20, "energy %d" % _main.pit.energy)
	await _end()

# --- the eight blessings ----------------------------------------------------------------------------

func _effects() -> void:
	await _scent()
	await _snare()
	await _whisperer()
	await _heavy()
	await _remembers()
	await _consecrated()
	await _salt()
	await _bell()
	await _together()
	await _pause_and_restart()

func _bless(id: StringName, levels: int = 1) -> void:
	for i in levels:
		RunState.blessings.take(BlessingRegistry.get_blessing(id))

func _fx() -> BlessingEffects:
	return _main.blessing_effects

## A cat in the player's arms, as a catch leaves it.
func _carry(c: Node3D) -> void:
	c.capture()
	c.attach_to(_main.player.carry_anchor)
	_main.player._carried_cat = c

func _scent() -> void:
	await _start()
	var p: Vector3 = _main.player.global_position
	var a := _cat(CatRegistry.NORMAL, p + Vector3(5, 0, 0))
	var b := _cat(CatRegistry.NORMAL, p + Vector3(-9, 0, 0))
	var c := _cat(CatRegistry.NORMAL, p + Vector3(0, 0, -14))
	var far := _cat(CatRegistry.NORMAL, p + Vector3(33, 0, -8))
	var held := _cat(CatRegistry.NORMAL, p + Vector3(1, 0, 0))
	await _ticks(2)
	_carry(held)
	await _offer(CatRegistry.NORMAL)
	check("without the blessing an offering marks nothing", _fx().marks_of(&"scent") == 0)
	for x in [a, b, c, far]:
		x.set_physics_process(false)      # held still: this is about the marks
	_bless(BlessingRegistry.SCENT_OF_THE_OFFERED)
	await _offer(CatRegistry.NORMAL)
	await _ticks(1)
	check("SCENT I: the 2 nearest loose cats within 30 m are marked; not the one in the arms, not one 34 m out",
		_fx().marks_of(&"scent") == 2 and _fx().marked(a).has(&"scent") and _fx().marked(b).has(&"scent")
		and _fx().marked(far).is_empty() and _fx().marked(held).is_empty() and _fx().marked(c).is_empty())
	var mark: Node3D = a.get_node_or_null("BlessingMark_scent")
	var mat := (mark.get_child(0) as MeshInstance3D).material_override as StandardMaterial3D if mark != null else null
	check("the mark is drawn through everything, in its own spectral colour (not the Golden Cat's gold)",
		mat != null and mat.no_depth_test and mat.albedo_color.b > 0.9 and mat.albedo_color.r < 0.8)
	# A marked cat that is caught loses its mark at once; the other's runs out after 6 s.
	_main.player.global_position = a.global_position + Vector3(0.6, 0, 0)
	_carry(a)
	await _ticks(2)
	check("caught, its mark is gone", _fx().marked(a).is_empty() and _fx().marks_of(&"scent") == 1)
	await _ticks(int(6.0 * 60.0) + 2)
	check("the rest run out after 6 s of game time", _fx().marks_of(&"scent") == 0)
	_bless(BlessingRegistry.SCENT_OF_THE_OFFERED)
	_main.player._carried_cat = null
	await _offer(CatRegistry.NORMAL)
	await _ticks(int(8.5 * 60.0))
	var at_8: int = _fx().marks_of(&"scent")
	await _ticks(60)
	check("SCENT II: 3 cats, 9 s", at_8 == 3 and _fx().marks_of(&"scent") == 0, "%d marked at 8.5 s" % at_8)
	b.queue_free()
	await _offer(CatRegistry.NORMAL)
	await _ticks(2)
	far.queue_free()
	c.queue_free()
	await _ticks(2)
	check("a marked cat removed from the world takes its mark with it, and the table lets go", _fx().marks_of(&"scent") == 0
		and _fx()._marks.size() == 0)
	await _end()

func _tired_cat(id: StringName, at: Vector3) -> Node3D:
	var c := _cat(id, at)
	await _ticks(1)
	c.state = c.State.TIRED
	c._tired_ms = 5000.0
	return c

func _snare() -> void:
	await _start()
	var pl = _main.player
	var tired := await _tired_cat(CatRegistry.NORMAL, pl.global_position + Vector3(1.0, 0, 0))
	pl._try_catch()
	var plain_windup: bool = pl._catch_windup > 0.0 and not pl.is_carrying()
	await _ticks(40)
	pl._carried_cat = null
	tired.queue_free()
	_bless(BlessingRegistry.PURRING_SNARE)
	tired = await _tired_cat(CatRegistry.NORMAL, pl.global_position + Vector3(1.0, 0, 0))
	pl._try_catch()
	check("PURRING SNARE I: a tired cat is taken at once, no wind-up (without it: a wind-up)",
		plain_windup and pl.is_carrying() and pl._carried_cat == tired and pl._catch_windup <= 0.0)
	pl._carried_cat = null
	tired.queue_free()
	var calm := _cat(CatRegistry.NORMAL, pl.global_position + Vector3(1.0, 0, 0))
	await _ticks(1)
	pl._try_catch()
	check("a cat that is not tired still needs the wind-up", pl._catch_windup > 0.0 and not pl.is_carrying())
	await _ticks(40)
	pl._carried_cat = null
	calm.queue_free()
	check("the tired spell is 1.9 s at level I, 2.8 s at II", is_equal_approx(BlessingRules.tired_ms(), 1900.0))
	_bless(BlessingRegistry.PURRING_SNARE)
	var runner := _cat(CatRegistry.NORMAL, pl.global_position + Vector3(4.0, 0, 0))
	await _ticks(1)
	runner.state = runner.State.FLEE
	runner._stamina_ms = 0.0
	await _ticks(2)
	check("...and a cat that runs out of breath is tired for 2.8 s", runner.is_tired() and runner._tired_ms > 2700.0
		and is_equal_approx(BlessingRules.tired_ms(), 2800.0), "%.0f ms" % runner._tired_ms)
	runner.queue_free()
	var ghost := await _tired_cat(CatRegistry.GHOST, pl.global_position + Vector3(1.0, 0, 0))
	var phase = _fx()._phase_of(ghost)
	phase._set_ethereal(true)
	var escaped := [0]
	Events.cat_escaped.connect(func(_c: Node3D) -> void: escaped[0] += 1)
	pl._try_catch()
	check("an ethereal Ghost, tired or not, still cannot be held", not pl.is_carrying() and escaped[0] == 1)
	await _end()

func _whisper_try(blessed: bool, cancel: String = "") -> Dictionary:
	await _start()
	if blessed:
		_bless(BlessingRegistry.GHOST_WHISPERER)
	var pl = _main.player
	var ghost := await _tired_cat(CatRegistry.GHOST, pl.global_position + Vector3(1.0, 0, 0))
	var phase = _fx()._phase_of(ghost)
	phase._set_ethereal(false)
	phase._left = 0.05                      # about to phase out
	await _ticks(1)
	var rings: int = _fx().whisper_rings()
	pl._try_catch()
	var solid_through := true
	var t := 0
	while pl._catch_windup > 0.0 and t < 120:
		if cancel == "away" and t == 5:
			ghost.global_position = pl.global_position + Vector3(6, 0, 0)
			pl._catch_target = null           # the grab is lost
			pl._catch_windup = 0.0
		if cancel == "die" and t == 5:
			pl.health._invuln_left = 0.0
			pl.health.hp = 1
			pl.health.apply_damage(5, null)
		await get_tree().physics_frame
		t += 1
		if phase.is_ethereal() and pl._catch_windup > 0.0:
			solid_through = false
	await _ticks(2)
	var out := {"caught": pl.is_carrying(), "solid_through": solid_through, "rings": rings,
		"ethereal_after": phase.is_ethereal(), "held_after": phase.is_held(), "state": _main.flow.state_name()}
	if cancel == "free":
		ghost.queue_free()
		await _ticks(2)
		out["rings_after_free"] = _fx().whisper_rings()
	await _end()
	return out

func _whisperer() -> void:
	var plain := await _whisper_try(false)
	var blessed := await _whisper_try(true)
	check("without it, a Ghost about to phase slips out of the grab", not plain["caught"])
	check("GHOST WHISPERER: begun while solid, it stays solid until the grab ends — and is caught",
		blessed["caught"] and blessed["solid_through"])
	check("its ring shows the time to its next phase", blessed["rings"] == 1 and plain["rings"] == 0)
	var away := await _whisper_try(true, "away")
	check("the grab lost: the hold ends, and it phases as it would have", not away["caught"] and away["ethereal_after"])
	var died := await _whisper_try(true, "die")
	check("the player down mid-grab: no catch, DEFEAT, the hold let go", not died["caught"] and died["state"] == "DEFEAT"
		and not died["held_after"], str(died))
	var gone := await _whisper_try(true, "free")
	check("a ghost removed from the world takes its ring with it", gone.get("rings_after_free", -1) == 0)

func _heavy() -> void:
	await _start()
	var pl = _main.player
	var fat := _cat(CatRegistry.FAT, pl.global_position + Vector3(1, 0, 0))
	await _ticks(1)
	_carry(fat)
	var loose_plain: bool = pl.can_be_snatched()
	_bless(BlessingRegistry.HEAVY_DEVOTION)
	var knocked: bool = pl.knock_cat_loose(null)
	check("HEAVY DEVOTION: a Fat Cat in the arms cannot be knocked loose (it could without)",
		loose_plain and not pl.can_be_snatched() and not knocked and pl.is_carrying() and pl._carried_cat == fat)
	# A demon still bites: the carrier takes the hit, keeps the cat.
	pl.health._invuln_left = 0.0
	pl.health.max_hp = 100
	pl.health.hp = 100
	var demon: Node3D = _main.enemy_spawner.spawn(EnemyRegistry.get_enemy(EnemyRegistry.TINY_DEMON), pl.global_position + Vector3(2, 0, 0))
	var t := 0
	while pl.health.hp == 100 and t < 600:
		pl.global_position = Vector3(pl.global_position.x, 0, pl.global_position.z)
		await get_tree().physics_frame
		t += 1
	check("...and the carrier still takes every hit", pl.health.hp < 100 and pl.is_carrying(), "hp %d after %d ticks" % [pl.health.hp, t])
	_main.enemy_spawner.remove(demon)
	var other := _cat(CatRegistry.NORMAL, pl.global_position + Vector3(1, 0, 0))
	await _ticks(1)
	pl._carried_cat = null
	fat.queue_free()
	_carry(other)
	pl._snatch_grace_ms = 0.0
	check("another species in the arms is no anchor", pl.can_be_snatched())
	pl._carried_cat = null
	other.queue_free()
	# The blast: offering a Fat Cat throws back and stuns enemies within 6 m of the pit.
	pl.health.grant_invulnerability(1e12)
	var pit_at: Vector3 = _main.pit.global_position
	var shadow := EnemyRegistry.get_enemy(EnemyRegistry.SHADOW_CREATURE)
	var near: Node3D = _main.enemy_spawner.spawn(shadow, pit_at + Vector3(3, 0, 0))
	var edge: Node3D = _main.enemy_spawner.spawn(shadow, pit_at + Vector3(0, 0, -5.5))
	var outside: Node3D = _main.enemy_spawner.spawn(shadow, pit_at + Vector3(-9, 0, 0))
	await _ticks(2)
	var hp_near: int = near.health.hp
	var max_hp_before: float = RunState.value(RunState.MAX_HP)
	await _offer(CatRegistry.FAT)
	await _ticks(1)
	check("a Fat offering: enemies within 6 m stunned, the one 9 m out not; nobody hurt",
		near.is_stunned() and edge.is_stunned() and not outside.is_stunned() and near.health.hp == hp_near)
	check("the Fat Cat's own effect still happens once (+1 max HP), not twice",
		is_equal_approx(RunState.value(RunState.MAX_HP), max_hp_before + 1.0), "%.0f -> %.0f" % [max_hp_before, RunState.value(RunState.MAX_HP)])
	await _ticks(20)
	var pushed: float = Vector2(near.global_position.x - pit_at.x, near.global_position.z - pit_at.z).length()
	check("...and thrown back out of the 6 m", pushed > 5.5, "%.1f m from the pit" % pushed)
	await _ticks(30)
	check("the stun lasts 0.6 s of game time", not near.is_stunned())
	_bless(BlessingRegistry.HEAVY_DEVOTION)
	var far_one: Node3D = _main.enemy_spawner.spawn(shadow, pit_at + Vector3(7.5, 0, 0))
	await _ticks(2)
	await _offer(CatRegistry.FAT)
	await _ticks(50)
	var at_50: bool = far_one.is_stunned()
	await _ticks(15)
	check("HEAVY DEVOTION II: 8 m, 1.0 s", at_50 and not far_one.is_stunned())
	# Dying with the anchor in the arms: DEFEAT as ever, the cat on the ground.
	var last := _cat(CatRegistry.FAT, pl.global_position + Vector3(1, 0, 0))
	await _ticks(1)
	_carry(last)
	pl.health._invuln_left = 0.0
	pl.health.hp = 1
	pl.health.apply_damage(5, null)
	await _ticks(3)
	check("it never blocks DEFEAT: the player falls, the Fat Cat drops", _main.flow.state_name() == "DEFEAT"
		and not pl.is_carrying() and last.is_available())
	await _end()

func _remembers() -> void:
	await _start()
	var labels := []
	var on_fx := func(l: Array) -> void: labels.append_array(l)
	Events.sacrifice_effect.connect(on_fx)
	var L: RitualLedger = RunState.ledger
	var hp: Health = _main.player.health
	# Without it: five offerings, no echo.
	for id in [CatRegistry.NORMAL, CatRegistry.NORMAL, CatRegistry.NORMAL, CatRegistry.FAT, CatRegistry.NORMAL]:
		await _offer(id)
	check("without THE PIT REMEMBERS, no echo", L.echoes == 0)
	await _end()
	await _start()
	L = RunState.ledger
	hp = _main.player.health
	_bless(BlessingRegistry.THE_PIT_REMEMBERS)
	labels.clear()
	var energy := 0
	var max_hp_before: float = RunState.value(RunState.MAX_HP)
	for id in [CatRegistry.FAT, CatRegistry.NORMAL, CatRegistry.NORMAL, CatRegistry.BLACK, CatRegistry.NORMAL]:
		var o := await _offer(id)
		energy += o["energy"]
	var echoed := labels.filter(func(x) -> bool: return String(x).begins_with("THE PIT REMEMBERS")).size()
	check("the 5th offering repeats the 4th's effect (Black: luck again) — once",
		L.echoes == 1 and echoed == 1 and is_equal_approx(RunState.value(RunState.LUCK), 0.2), "luck %.2f, %s" % [RunState.value(RunState.LUCK), str(labels)])
	check("...and nothing else: no energy, no extra offering, no extra delivery, no healing",
		_main.pit.energy == energy and energy == 6 + 3 + 3 + 9 + 3 and L.deliveries == 5
		and is_equal_approx(RunState.value(RunState.MAX_HP), max_hp_before + 1.0))
	# 10th after a Fat (+1 max HP heals by as much: not repeated, DR-10) — skipped.
	for id in [CatRegistry.NORMAL, CatRegistry.NORMAL, CatRegistry.NORMAL, CatRegistry.FAT, CatRegistry.NORMAL]:
		await _offer(id)
	check("after a Fat Cat the echo is skipped (its own effect still happens, once)", L.echoes == 1 and L.deliveries == 10
		and is_equal_approx(RunState.value(RunState.MAX_HP), max_hp_before + 2.0))
	# 15th after a Ghost (wild magic: energy, healing, a roll) — skipped.
	for id in [CatRegistry.NORMAL, CatRegistry.NORMAL, CatRegistry.NORMAL, CatRegistry.GHOST, CatRegistry.NORMAL]:
		await _offer(id)
	check("after a Ghost (wild magic: energy, healing, a roll) the echo is skipped", L.echoes == 1 and L.deliveries == 15)
	for id in [CatRegistry.NORMAL, CatRegistry.NORMAL, CatRegistry.NORMAL, CatRegistry.NORMAL, CatRegistry.NORMAL]:
		await _offer(id)
	check("after an ordinary cat (no effect) there is nothing to repeat", L.echoes == 1 and L.deliveries == 20)
	check("the allowlist: fixed, energy-free, healing-free effects only",
		SacrificeEffects.ECHO_SAFE == [&"speed_surge", &"fortune_favours", &"void_step", &"sharpened_bones"]
		and not SacrificeEffects.ECHO_SAFE.has(&"hearty_offering") and not SacrificeEffects.ECHO_SAFE.has(&"wild_magic")
		and not SacrificeEffects.ECHO_SAFE.has(&"golden_blessing") and not SacrificeEffects.ECHO_SAFE.has(&"spore_mend")
		and not SacrificeEffects.ECHO_SAFE.has(&"gregory_knows"))
	Events.sacrifice_effect.disconnect(on_fx)
	await _end()

func _consecrated() -> void:
	await _start()
	var pit_at: Vector3 = _main.pit.global_position
	var shadow := EnemyRegistry.get_enemy(EnemyRegistry.SHADOW_CREATURE)
	var a: Node3D = _main.enemy_spawner.spawn(shadow, pit_at + Vector3(3.5, 0, 0))
	var b: Node3D = _main.enemy_spawner.spawn(shadow, pit_at + Vector3(0, 0, 5))
	var c: Node3D = _main.enemy_spawner.spawn(shadow, pit_at + Vector3(-9, 0, 0))
	await _ticks(2)
	await _offer(CatRegistry.NORMAL)
	check("without CONSECRATED GROUND an offering slows no one", not a.is_slowed())
	_bless(BlessingRegistry.CONSECRATED_GROUND)
	var hp_a: int = a.health.hp
	var max_a: float = a.definition.chase_speed()
	await _offer(CatRegistry.NORMAL)
	await _ticks(1)
	check("CONSECRATED I: enemies within 6 m slowed 40 %, the one 9 m out not, nobody hurt",
		a.is_slowed() and b.is_slowed() and not c.is_slowed() and is_equal_approx(a.speed_factor(), 0.6) and a.health.hp == hp_a)
	await _ticks(25)
	var da: float = Vector2(a.global_position.x - pit_at.x, a.global_position.z - pit_at.z).length()
	check("...and pushed out of the 6 m", da > 5.5, "%.1f m" % da)
	check("its own stats never change", is_equal_approx(a.definition.chase_speed(), max_a))
	await _ticks(int(4.0 * 60.0) - 20)
	check("the slow ends after 4 s of game time", not a.is_slowed() and is_equal_approx(a.speed_factor(), 1.0))
	_bless(BlessingRegistry.CONSECRATED_GROUND)
	a.global_position = pit_at + Vector3(2, 0, 0)
	await _ticks(1)
	await _offer(CatRegistry.NORMAL)
	await _ticks(int(5.5 * 60.0))
	var at_55: bool = a.is_slowed()
	await _ticks(40)
	check("CONSECRATED II: 6 s", at_55 and not a.is_slowed())
	# A paused game does not spend it.
	await _offer(CatRegistry.NORMAL)
	await _ticks(1)
	var left_before: float = a._slow_left
	Pause.request(&"test")
	await _ticks(90)
	var left_paused: float = a._slow_left
	Pause.release(&"test")
	check("a pause does not spend the slow", is_equal_approx(left_before, left_paused))
	# Killed while slowed: gone cleanly.
	a.health.apply_damage(9999, null)
	await _ticks(40)
	check("killed while slowed: gone, no error", not is_instance_valid(a) or a.is_dead())
	await _end()

func _thief_run(salt_levels: int, cat_dist: float, claim_first: bool = false) -> Dictionary:
	await _start()
	var pl = _main.player
	var p: Vector3 = Vector3(-14, 0, -14)
	pl.global_position = p
	var cat := _cat(CatRegistry.NORMAL, p + Vector3(cat_dist, 0, 0))
	await _ticks(1)
	cat.set_physics_process(false)        # it stays where it is put
	var demon: Node3D = _main.enemy_spawner.spawn(EnemyRegistry.get_enemy(EnemyRegistry.TINY_DEMON), cat.global_position + Vector3(2.5, 0, 1.5))
	if claim_first:
		var t0 := 0
		while not demon.is_grabbing() and t0 < 300:
			await get_tree().physics_frame
			t0 += 1
	if salt_levels > 0:
		_bless(BlessingRegistry.SALT_CIRCLE, salt_levels)
	var t := 0
	while not cat.is_stolen() and t < 300:
		pl.global_position = p
		await get_tree().physics_frame
		t += 1
	var out := {"stolen": cat.is_stolen(), "claim": CatThreats.of(get_tree()).claimant_of(cat) != null,
		"goal_cat": demon.goal_cat() == cat if is_instance_valid(demon) else false}
	await _end()
	return out

func _salt() -> void:
	var plain := await _thief_run(0, 6.0)
	var blessed := await _thief_run(1, 6.0)
	var outside := await _thief_run(1, 10.0)
	var second := await _thief_run(2, 9.5)
	var past_second := await _thief_run(2, 11.0)
	var mid_grab := await _thief_run(1, 6.0, true)
	check("without it a demon takes a cat 6 m from the player", plain["stolen"])
	check("SALT CIRCLE I: within 8 m it cannot — no theft, no claim left on it", not blessed["stolen"] and not blessed["claim"])
	check("outside the circle (10 m) the demon still steals", outside["stolen"])
	check("SALT CIRCLE II: 10 m covers a cat 9.5 m out; one 11 m out is still taken", not second["stolen"] and past_second["stolen"]
		and is_equal_approx(BlessingRules.SALT_RADIUS_M[2], 10.0))
	check("a grab already wound up when the circle comes: refused at the grab itself, the claim let go",
		not mid_grab["stolen"] and not mid_grab["claim"])

func _bell_run(levels: int, kill: bool = false) -> Dictionary:
	await _start()
	if levels > 0:
		_bless(BlessingRegistry.WARDING_BELL, levels)
	var pl = _main.player
	var p: Vector3 = Vector3(-14, 0, -14)
	pl.global_position = p
	var cat := _cat(CatRegistry.NORMAL, p + Vector3(9, 0, 0))
	await _ticks(1)
	cat.set_physics_process(false)
	var demon: Node3D = _main.enemy_spawner.spawn(EnemyRegistry.get_enemy(EnemyRegistry.TINY_DEMON), cat.global_position + Vector3(2, 0, 1))
	var t := 0
	while not cat.is_stolen() and t < 400:
		pl.global_position = p
		await get_tree().physics_frame
		t += 1
	cat.set_physics_process(true)
	var marks_on := _fx().marked(cat).size() + _fx().marked(demon).size()
	var bell_mark: Node3D = cat.get_node_or_null("BlessingMark_bell")
	var see_through := bell_mark != null and ((bell_mark.get_child(0) as MeshInstance3D).material_override as StandardMaterial3D).no_depth_test
	var speeds := []
	var held := 0
	var factor: float = demon.speed_factor()
	while cat.is_stolen() and held < 1200:
		pl.global_position = p
		await get_tree().physics_frame
		held += 1
		if held > 20 and held < 200:
			speeds.append(Vector2(demon.velocity.x, demon.velocity.z).length())
		if kill and held == 60:
			demon.health.apply_damage(9999, null)
	await _ticks(3)
	var avg := 0.0
	for v in speeds:
		avg += v
	avg /= maxf(1.0, speeds.size())
	var out := {"stolen_at": t, "marks": marks_on, "see_through": see_through, "held_s": held / 60.0, "speed": avg, "factor": factor,
		"marks_after": _fx().marked(cat).size() + (_fx().marked(demon).size() if is_instance_valid(demon) else 0),
		"factor_after": demon.speed_factor() if is_instance_valid(demon) else 1.0, "free": cat.is_available() or cat.is_tired(),
		"table": _fx()._marks.size()}
	await _end()
	return out

func _bell() -> void:
	var plain := await _bell_run(0)
	var one := await _bell_run(1)
	var two := await _bell_run(2)
	var killed := await _bell_run(1, true)
	print("    bell: plain %s | I %s | II %s | killed %s" % [str(plain), str(one), str(two), str(killed)])
	check("WARDING BELL I: the stolen cat and its thief are marked, drawn through everything (not without it)",
		one["marks"] == 2 and one["see_through"] and plain["marks"] == 0)
	check("...the thief runs 30 % slower with the cat", is_equal_approx(one["factor"], 0.7) and one["speed"] < plain["speed"] * 0.78,
		"%.2f vs %.2f m/s" % [one["speed"], plain["speed"]])
	check("let go, the marks are gone and its pace is its own again", one["marks_after"] == 0 and is_equal_approx(one["factor_after"], 1.0)
		and one["table"] == 0 and one["free"])
	# (Without the bell the thief, faster, runs out past 30 m and lets go on distance.)
	check("WARDING BELL II: it drops the cat after 6 s, not 12 (level I holds the full 12)",
		two["held_s"] < 6.5 and two["held_s"] > 5.5 and one["held_s"] > 11.5, "%.1f s vs %.1f s" % [two["held_s"], one["held_s"]])
	check("the thief killed with the cat: the cat is free, every mark gone", killed["marks_after"] == 0 and killed["free"] and killed["table"] == 0)

## Several at once: each does its own part, nothing twice, no energy.
func _together() -> void:
	await _start()
	for id in [BlessingRegistry.SCENT_OF_THE_OFFERED, BlessingRegistry.CONSECRATED_GROUND, BlessingRegistry.HEAVY_DEVOTION,
			BlessingRegistry.THE_PIT_REMEMBERS, BlessingRegistry.SALT_CIRCLE, BlessingRegistry.WARDING_BELL,
			BlessingRegistry.PURRING_SNARE, BlessingRegistry.GHOST_WHISPERER]:
		_bless(id)
	var pit_at: Vector3 = _main.pit.global_position
	var e: Node3D = _main.enemy_spawner.spawn(EnemyRegistry.get_enemy(EnemyRegistry.SHADOW_CREATURE), pit_at + Vector3(3, 0, 0))
	var c := _cat(CatRegistry.NORMAL, _main.player.global_position + Vector3(6, 0, 0))
	await _ticks(2)
	var total := 0
	for id in [CatRegistry.NORMAL, CatRegistry.NORMAL, CatRegistry.NORMAL, CatRegistry.BLACK, CatRegistry.FAT]:
		var o := await _offer(id)
		total += o["energy"]
	await _ticks(1)
	check("all eight at once: a Fat offering stuns and slows (strongest slow wins), the scent marks, the echo fires once",
		e.is_stunned() and is_equal_approx(e.speed_factor(), 0.6) and _fx().marks_of(&"scent") >= 1 and RunState.ledger.echoes == 1)
	check("...and the energy is still exactly the cats'", _main.pit.energy == total and total == 3 + 3 + 3 + 9 + 6)
	await _end()

## Every timed effect stops with the pause; a new run starts with none of them.
func _pause_and_restart() -> void:
	await _start()
	for d in BlessingRegistry.original():
		for i in d.max_level:
			RunState.blessings.take(d)
	var pl = _main.player
	var cat := _cat(CatRegistry.NORMAL, pl.global_position + Vector3(4, 0, 0))
	await _ticks(1)
	cat.set_physics_process(false)
	var e: Node3D = _main.enemy_spawner.spawn(EnemyRegistry.get_enemy(EnemyRegistry.SHADOW_CREATURE), _main.pit.global_position + Vector3(3, 0, 0))
	await _ticks(2)
	await _offer(CatRegistry.FAT)
	await _ticks(2)
	var tired := _cat(CatRegistry.NORMAL, pl.global_position + Vector3(-6, 0, 0))
	await _ticks(1)
	tired.state = tired.State.TIRED
	tired._tired_ms = 2000.0
	var before := [_fx()._marks.values().map(func(m: Dictionary) -> float: return m["left"]), e._stun_left, e._slow_left, tired._tired_ms]
	Pause.request(&"test")
	await _ticks(120)
	var during := [_fx()._marks.values().map(func(m: Dictionary) -> float: return m["left"]), e._stun_left, e._slow_left, tired._tired_ms]
	Pause.release(&"test")
	check("paused for 2 s: the scent marks, the stun, the slow and a cat's tiredness all stand still",
		before == during and e._stun_left > 0.0 and e._slow_left > 0.0 and not (before[0] as Array).is_empty(), str(before))
	var energy_before: int = _main.pit.energy
	await _ticks(10)
	check("...and nothing in them moves the ritual's energy", _main.pit.energy == energy_before)
	# A new run: none of it.
	await _end()
	await _start()
	var levels := BlessingRegistry.all().map(func(d: BlessingDefinition) -> int: return BlessingRules.level(d.id))
	check("a restart with all eight at their max: every level 0, no marks, no salt circle, no rings",
		levels.all(func(l: int) -> bool: return l == 0) and _fx()._marks.is_empty() and _fx()._salt == null
		and _fx().whisper_rings() == 0 and is_equal_approx(BlessingRules.tired_ms(), Balance.CAT_TIRED_MS), str(levels))
	await _end()
