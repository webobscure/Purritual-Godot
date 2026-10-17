extends Node3D
## Stage C1's upgrades: the offers (three different, eligible ones; rarity weights;
## max level, prerequisites, exclusions; fewer than three when that is all there is; one
## seed one sequence), taking exactly one level once, each of the twelve on the real player,
## upgrades and the cats' sacrifice effects on one stat block, and nothing left over in a
## new run.

const PLAYER := preload("res://scenes/entities/player.tscn")

var checks: int = 0
var failures: int = 0
var _world: Node3D
var _player: CharacterBody3D

func check(name: String, condition: bool, detail: String = "") -> void:
	checks += 1
	if not condition:
		failures += 1
	print("  [%s] %s%s" % ["PASS" if condition else "FAIL", name, ("   " + detail) if detail != "" else ""])

func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame

func _ready() -> void:
	print("=== UPGRADES ===")
	RunState.requested_mode = RunState.Mode.RUN
	_registry()
	_offers()
	_rules()
	await _each_of_twelve()
	await _with_the_cats()
	_reset()
	print("\n=================================")
	print("checks: %d    failures: %d" % [checks, failures])
	print("RESULT: %s" % ("ALL PASS" if failures == 0 else "FAILURES PRESENT"))
	print("=================================")
	TestExit.quit(get_tree(), 0 if failures == 0 else 1)

func _registry() -> void:
	var all := UpgradeRegistry.all()
	var ids := {}
	var complete := true
	for d: UpgradeDefinition in all:
		ids[d.id] = true
		complete = complete and d.title != "" and d.description != "" and d.icon != &"" and d.max_level > 0 \
			and (not d.effects.is_empty() or d.weapon != &"")
	check("thirteen upgrades, each with a title, a text, an icon, a max level and an effect", all.size() == 13 and ids.size() == 13 and complete)

func _def(id: String, rarity: int, max_level: int = 3) -> UpgradeDefinition:
	var d := UpgradeDefinition.new()
	d.id = StringName(id)
	d.title = id
	d.description = id
	d.icon = &"blade"
	d.rarity = rarity
	d.max_level = max_level
	return d

func _offers() -> void:
	RunState.begin_run(RunState.Mode.RUN, 42)
	var seen_dupe := false
	var all_three := true
	var seq_a := []
	for k in 12:
		var o := RunState.upgrades.offers(3)
		all_three = all_three and o.size() == 3
		var ids := o.map(func(d: UpgradeDefinition) -> StringName: return d.id)
		seen_dupe = seen_dupe or ids.size() != {ids[0]: 1, ids[1]: 1, ids[2]: 1}.size()
		seq_a.append(ids)
		RunState.upgrades.take(o[0])
	check("every offer is three different upgrades", all_three and not seen_dupe)
	RunState.begin_run(RunState.Mode.RUN, 42)
	var seq_b := []
	for k in 12:
		var o := RunState.upgrades.offers(3)
		seq_b.append(o.map(func(d: UpgradeDefinition) -> StringName: return d.id))
		RunState.upgrades.take(o[0])
	RunState.begin_run(RunState.Mode.RUN, 43)
	var seq_c := []
	for k in 12:
		var o := RunState.upgrades.offers(3)
		seq_c.append(o.map(func(d: UpgradeDefinition) -> StringName: return d.id))
		RunState.upgrades.take(o[0])
	check("one seed and the same choices: the same offers, in the same order; another seed others", seq_a == seq_b and seq_a != seq_c,
		"first offer %s" % str(seq_a[0]))
	# Rarity: one upgrade of each tier, equal weights, 20 000 single-card offers.
	RunState.begin_run(RunState.Mode.RUN, 9)
	var pool := [_def("c", UpgradeDefinition.Rarity.COMMON), _def("u", UpgradeDefinition.Rarity.UNCOMMON),
		_def("r", UpgradeDefinition.Rarity.RARE), _def("e", UpgradeDefinition.Rarity.EPIC)]
	RunState.upgrades.pool = func() -> Array: return pool
	var counts := {&"c": 0, &"u": 0, &"r": 0, &"e": 0}
	for k in 20000:
		counts[RunState.upgrades.offers(1)[0].id] += 1
	var share := func(id: StringName) -> float: return 100.0 * counts[id] / 20000.0
	check("rarity: COMMON 60, UNCOMMON 28, RARE 10, EPIC 2 (of 100)",
		absf(share.call(&"c") - 60.0) < 1.5 and absf(share.call(&"u") - 28.0) < 1.5 and absf(share.call(&"r") - 10.0) < 1.0 and absf(share.call(&"e") - 2.0) < 0.5,
		"%.1f / %.1f / %.1f / %.1f" % [share.call(&"c"), share.call(&"u"), share.call(&"r"), share.call(&"e")])

func _rules() -> void:
	RunState.begin_run(RunState.Mode.RUN, 10)
	var a := _def("a", UpgradeDefinition.Rarity.COMMON, 2)
	var b := _def("b", UpgradeDefinition.Rarity.COMMON)
	b.prerequisites = [&"a"]
	var c := _def("c", UpgradeDefinition.Rarity.COMMON)
	c.exclusions = [&"a"]
	var pool := [a, b, c]
	var m: UpgradeManager = RunState.upgrades
	m.pool = func() -> Array: return pool
	var before := m.eligible().map(func(d: UpgradeDefinition) -> StringName: return d.id)
	m.take(a)
	var after := m.eligible().map(func(d: UpgradeDefinition) -> StringName: return d.id)
	check("prerequisites and exclusions: B needs A, C is shut out by A", before == [&"a", &"c"] and after == [&"a", &"b"], "%s -> %s" % [before, after])
	m.take(a)
	var maxed := not m.is_eligible(a) and not m.take(a) and m.level_of(&"a") == 2
	var o := m.offers(3)
	check("max level: A at 2 of 2 is no longer offered or taken", maxed and o.size() == 1 and o[0] == b, "offers %s" % str(o.map(func(d: UpgradeDefinition) -> StringName: return d.id)))
	m.take(b); m.take(b); m.take(b)
	check("with nothing left, no offer (nothing invented)", m.offers(3).is_empty())

# --- the twelve, on the real player ----------------------------------------------------------------

func _fresh() -> void:
	if _world != null:
		_world.queue_free()
		await get_tree().process_frame
	RunState.begin_run(RunState.Mode.RUN, 11)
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

func _take(id: StringName, times: int = 1) -> void:
	for k in times:
		RunState.upgrades.take(UpgradeRegistry.get_upgrade(id))

func _each_of_twelve() -> void:
	await _fresh()
	var U := UpgradeRegistry
	_take(U.RITUAL_STRENGTH)
	var dmg1: int = _player.attack_area.damage
	_take(U.RITUAL_STRENGTH)
	var mods := RunState.stats.modifiers().filter(func(m: Dictionary) -> bool: return m["source"] == &"upgrade:ritual_strength")
	check("RITUAL STRENGTH: +15 % a level, added up (not compounded), one modifier, on the swing's damage",
		dmg1 == 14 and is_equal_approx(RunState.value(RunState.ATTACK_DAMAGE), 12.0 * 1.30) and mods.size() == 1 and _player.attack_area.damage == 16,
		"12 -> %d -> %d" % [dmg1, _player.attack_area.damage])
	_take(U.FRENZY)
	check("FRENZY: attack speed 2.2 -> 2.464", is_equal_approx(RunState.value(RunState.ATTACK_SPEED), 2.2 * 1.12))
	_take(U.SWIFT_FEET)
	check("SWIFT FEET: 6 -> 6.48 m/s", is_equal_approx(_player.move_speed(), 6.48))
	var h: Health = _player.health
	_take(U.THICK_SKIN)
	check("THICK SKIN: 10 -> 12 max HP, and the two HP with it", h.max_hp == 12 and h.hp == 12)
	_take(U.WIDE_SWING)
	var box := (_player.attack_area.get_node("CollisionShape3D") as CollisionShape3D).shape as BoxShape3D
	check("WIDE SWING: reach 1.92 -> 2.15 m, and the swing's box with it", is_equal_approx(RunState.value(RunState.ATTACK_RANGE), 1.92 * 1.12)
		and is_equal_approx(box.size.z, 1.92 * 1.12))
	_take(U.QUICK_RECOVERY)
	check("QUICK RECOVERY: dash 1000 -> 900 ms, weapon cooldowns x0.9", is_equal_approx(RunState.value(RunState.DASH_COOLDOWN), 900.0)
		and is_equal_approx(RunState.value(RunState.WEAPON_COOLDOWN), 0.9))
	_take(U.CAT_WHISPERER)
	check("CAT WHISPERER: catch reach 1.84 -> 2.12 m", is_equal_approx(RunState.value(RunState.CATCH_RANGE), 1.84 * 1.15))
	_take(U.GENTLE_HANDS, 2)
	var time_share := 1.0 / RunState.value(RunState.CATCH_SPEED)
	check("GENTLE HANDS: grab time x0.85 a level (x0.7225 at two)", is_equal_approx(time_share, 0.85 * 0.85), "%.4f" % time_share)
	var fat := preload("res://scenes/entities/cat.tscn").instantiate()
	fat.definition = CatRegistry.get_species(CatRegistry.FAT)
	_world.add_child(fat)
	await _frames(1)
	fat.capture()
	fat.attach_to(_player.carry_anchor)
	_player._carried_cat = fat
	var plain: float = _player._carry_factor()
	_take(U.STRONG_ARMS)
	var relieved: float = _player._carry_factor()
	check("STRONG ARMS: a fifth of the carrying slow-down gone — a Fat Cat's 0.508 becomes 0.607",
		is_equal_approx(snappedf(plain, 0.001), 0.508) and is_equal_approx(snappedf(relieved, 0.001), 0.607), "%.3f -> %.3f" % [plain, relieved])
	_player._carried_cat = null
	fat.queue_free()
	_take(U.SOUL_MAGNET)
	check("SOUL MAGNET: the pull on experience 3 -> 4.05 m", is_equal_approx(RunState.value(RunState.XP_MAGNET), 4.05))
	_take(U.ORBITING_SIGIL)
	_take(U.SPIRIT_BOLT, 2)
	await _frames(1)
	var sig: Node = _player.weapons.weapon(U.ORBITING_SIGIL)
	var bolt: Node = _player.weapons.weapon(U.SPIRIT_BOLT)
	check("ORBITING SIGIL and SPIRIT BOLT: the weapons appear, at their levels", sig != null and sig.level == 1 and bolt != null and bolt.level == 2)

func _with_the_cats() -> void:
	await _fresh()
	var h: Health = _player.health
	SacrificeEffects.apply(&"hearty_offering", _player)          # a Fat Cat: +1 max HP (base)
	_take(UpgradeRegistry.THICK_SKIN)
	var a := [h.hp, h.max_hp]
	h.apply_damage(3)
	await get_tree().create_timer(0.8).timeout
	_take(UpgradeRegistry.THICK_SKIN)
	var b := [h.hp, h.max_hp]
	SacrificeEffects.apply(&"hearty_offering", _player)
	var c := [h.hp, h.max_hp]
	check("a Fat Cat's +1 and THICK SKIN's +2 add up; each adds its HP and heals nothing more",
		a == [13, 13] and b == [12, 15] and c == [13, 16], "%s -> hurt -> %s -> %s" % [a, b, c])
	SacrificeEffects.apply(&"speed_surge", _player)               # timed +25 % speed
	_take(UpgradeRegistry.SWIFT_FEET)
	var timed := RunState.stats.modifiers().filter(func(m: Dictionary) -> bool: return m["remaining_ms"] > 0.0).size()
	check("a cat's timed haste and SWIFT FEET together: 6 x 1.25 x 1.08, and the haste keeps its timer",
		is_equal_approx(_player.move_speed(), 6.0 * 1.25 * 1.08) and timed == 1, "%.3f m/s" % _player.move_speed())

func _reset() -> void:
	RunState.begin_run(RunState.Mode.RUN, 12)
	var d := UpgradeRegistry.get_upgrade(UpgradeRegistry.RITUAL_STRENGTH)
	check("a new run: nothing owned, every stat at its default, and the definitions never written",
		RunState.upgrades.owned().is_empty() and is_equal_approx(RunState.value(RunState.ATTACK_DAMAGE), 12.0)
		and RunState.stats.modifiers().is_empty() and d.effects[0]["per_level"] == 0.15 and not ("level" in d))
