extends "res://tests/ritual_cast_integration_test.gd"
## D17: real MAIN, actual card choice and keyboard/mouse actions, real dash motion,
## ritual/AttackHitbox/Health/XP. Frozen AI is a fixture, not a second damage system.
const CAT := preload("res://scenes/entities/cat.tscn")
const G := UpgradeRegistry.GRAVE_SEAL
const O := UpgradeRegistry.OATHFANG
var deaths: Array = []

func _run() -> void:
	print("=== RUN ARMAMENTS (GRAVE SEAL / OATHFANG) ===")
	get_window().size = Vector2i(1280, 720)
	Events.enemy_died.connect(func(enemy: Node3D, xp: int) -> void: deaths.append([enemy.get_instance_id(), xp]))
	_offer_rules()
	await _cards_and_seal()
	await _seal_lifecycle()
	await _oath_combo()
	await _oath_rejection_and_lifecycle()
	await _boss_armaments()
	await _dispose()
	print("checks: %d    failures: %d\nRESULT: %s" % [checks, failures, "ALL PASS" if failures == 0 else "FAILURES PRESENT"])
	TestExit.quit(get_tree(), 0 if failures == 0 else 1)

func _sequence() -> Array:
	var seq := []
	for i in 12:
		var offered := RunState.upgrades.offers(3)
		seq.append(offered.map(func(d: UpgradeDefinition) -> StringName: return d.id))
		if not offered.is_empty(): RunState.upgrades.take(offered[i % offered.size()])
	return seq

func _offer_rules() -> void:
	var old_ids: Array[StringName] = [&"ritual_strength", &"frenzy", &"swift_feet", &"thick_skin", &"wide_swing", \
		&"quick_recovery", &"cat_whisperer", &"gentle_hands", &"strong_arms", &"soul_magnet", \
		&"orbiting_sigil", &"spirit_bolt", &"warding_pulse"]
	var old_pool: Array = UpgradeRegistry.all().filter(func(d: UpgradeDefinition) -> bool: return old_ids.has(d.id))
	check("18 registered cards; legacy 13 unchanged RUN flags, five 5-level uncommon arms", UpgradeRegistry.all().size() == 18 \
		and old_pool.size() == 13 and old_pool.all(func(d: UpgradeDefinition) -> bool: return not d.run_only) \
		and [G,O,UpgradeRegistry.LUNAR_SICKLE,UpgradeRegistry.PILGRIM_CENSER,UpgradeRegistry.BELL_OF_THE_VOW].all(func(id: StringName) -> bool:
			var d := UpgradeRegistry.get_upgrade(id)
			return d.run_only and d.max_level == 5 and d.weapon == id and d.category == UpgradeDefinition.Category.WEAPON \
				and d.rarity == UpgradeDefinition.Rarity.UNCOMMON and is_equal_approx(d.weight, 0.9)))
	RunState.begin_run(RunState.Mode.SLICE, 642)
	check("SLICE never offers or accepts the two new cards", RunState.upgrades.eligible().size() == 13 \
		and not RunState.upgrades.take(UpgradeRegistry.get_upgrade(G)) and not RunState.upgrades.take(UpgradeRegistry.get_upgrade(O)))
	var a := _sequence()
	RunState.begin_run(RunState.Mode.SLICE, 642)
	RunState.upgrades.pool = func() -> Array: return old_pool
	check("SLICE seeded sequence exactly matches the original ordered 13-card pool", a == _sequence())
	RunState.begin_run(RunState.Mode.RUN, 642)
	var b := _sequence()
	RunState.begin_run(RunState.Mode.RUN, 642)
	check("RUN same seed + choices give exact same new sequences", b == _sequence() and RunState.upgrades.level_of(G) <= 5 and RunState.upgrades.level_of(O) <= 5)
	RunState.begin_run(RunState.Mode.RUN, 643)
	check("different RUN seed changes offers", b != _sequence())
	RunState.begin_run(RunState.Mode.RUN, 98)
	# Preserve the original fifteen-card probability regression on exactly its
	# historical pool. New ordinary-deck distribution is measured in 050.
	RunState.upgrades.pool = func() -> Array:
		return UpgradeRegistry.all().filter(func(d: UpgradeDefinition) -> bool:
			return d.id not in [UpgradeRegistry.LUNAR_SICKLE, UpgradeRegistry.PILGRIM_CENSER, UpgradeRegistry.BELL_OF_THE_VOW])
	var new_any := 0
	var any_weapon := 0
	var old_any := 0
	var g_count := 0
	var o_count := 0
	var unique := true
	const SAMPLES := 3000
	for i in SAMPLES:
		var offer := RunState.upgrades.offers(3)
		var ids: Array = offer.map(func(d: UpgradeDefinition) -> StringName: return d.id)
		unique = unique and ids.size() == 3 and ids[0] != ids[1] and ids[1] != ids[2] and ids[0] != ids[2]
		var g := G in ids
		var o := O in ids
		var old := ids.any(func(id: StringName) -> bool: return id in [UpgradeRegistry.ORBITING_SIGIL, UpgradeRegistry.SPIRIT_BOLT, UpgradeRegistry.WARDING_PULSE])
		new_any += int(g or o)
		any_weapon += int(g or o or old)
		old_any += int(old)
		g_count += int(g)
		o_count += int(o)
	var share := float(new_any) / SAMPLES
	print("OFFER_SAMPLE n=%d any_new=%.4f each=%.4f/%.4f any_weapon=%.4f old_any=%.4f" % [SAMPLES,share,float(g_count)/SAMPLES,float(o_count)/SAMPLES,float(any_weapon)/SAMPLES,float(old_any)/SAMPLES])
	check("legacy 15-card weighted offers retain exact 23.3%, each near 12.15%", unique and absf(share - 0.2332) < 0.03 \
		and absf(float(g_count)/SAMPLES - 0.1215) < 0.025 and absf(float(o_count)/SAMPLES - 0.1215) < 0.025 \
		and absf(float(any_weapon)/SAMPLES - 0.6539) < 0.035 and absf(float(old_any)/SAMPLES - 0.5101) < 0.035)

func _take(id: StringName, times: int = 1) -> void:
	for i in times: RunState.upgrades.take(UpgradeRegistry.get_upgrade(id))

func _quiet() -> void:
	main.modals.process_mode = Node.PROCESS_MODE_DISABLED
	main.level_up.process_mode = Node.PROCESS_MODE_DISABLED
	main.blessing_screen.process_mode = Node.PROCESS_MODE_DISABLED
	p.health.grant_invulnerability(1e12)

func _place_player(at: Vector3, dir: Vector3 = Vector3.RIGHT) -> void:
	p.global_position = at
	p.velocity = Vector3.ZERO
	p._knockback = Vector3.ZERO
	p.model_root.rotation = Vector3(0, atan2(-dir.x, -dir.z), 0)

func _ready_dash(seal: Node = null) -> void:
	for i in 360:
		if p._dash_left <= 0.0 and p._dash_cooldown <= 0.0 and (seal == null or seal.remaining <= 0.0): break
		await _ticks(1)

func _ready_dagger() -> void:
	for i in 180:
		if p._attack_cooldown <= 0.0 and not p.is_swinging(): break
		await _ticks(1)

func _cat_at(at: Vector3) -> Node3D:
	var c: Node3D = CAT.instantiate()
	c.definition = CatRegistry.get_species(CatRegistry.NORMAL)
	main.add_child(c)
	c.global_position = at
	c.state = c.State.TIRED
	c._tired_ms = 100000.0
	c.set_physics_process(false)
	return c

func _choose_card(id: StringName) -> void:
	RunState.experience.add_xp(RunState.experience.to_next())
	for i in 30:
		if main.level_up.is_open(): break
		await _ticks(1)
	var index := -1
	for i in main.level_up.offers.size():
		if main.level_up.offers[i].id == id: index = i; break
	check("actual level-up card offered " + String(id), main.level_up.is_open() and get_tree().paused and index >= 0)
	if index >= 0:
		await _tap_key([KEY_1, KEY_2, KEY_3][index])
	await _ticks(2)
	check("physical card choice takes exactly one level and resumes " + String(id), RunState.upgrades.level_of(id) == 1 \
		and is_instance_valid(p.weapons.weapon(id)) and not get_tree().paused)

func _cards_and_seal() -> void:
	await _start()
	var at := Vector3(0, 0, 10)
	_place_player(at)
	await _ticks(2)
	await _tap_key(KEY_SHIFT)
	await _ticks(14)
	var before_distance := p.global_position.distance_to(at)
	var before_dash_cd: float = p._dash_cooldown
	check("baseline physical Shift dash covers actual movement", before_distance > 0.9 and p._dash_left == 0.0)
	await _ready_dash()
	_place_player(at)
	RunState.upgrades.pool = func() -> Array: return [UpgradeRegistry.get_upgrade(G), UpgradeRegistry.get_upgrade(O)]
	await _choose_card(G)
	await _choose_card(O)
	RunState.upgrades.pool = UpgradeRegistry.all
	_quiet()
	var seal: Node = p.weapons.weapon(G)
	var oath: Node = p.weapons.weapon(O)
	if seal == null or oath == null: return
	check("weapon upgrades leave all basic attack/player stats unchanged", RunState.stats.modifiers().is_empty() and p.attack_area.damage == 12 \
		and is_equal_approx(RunState.value(RunState.ATTACK_SPEED), 2.2) and is_equal_approx(RunState.value(RunState.DASH_COOLDOWN), 1000.0))
	check("three retained seal slots share one actual mesh; one retained oath mark", seal.slots.size() == 3 and seal.active_count() == 0 \
		and seal.slots.all(func(slot: Dictionary) -> bool: return slot.node.mesh == seal.slots[0].node.mesh) and oath.get_child_count() == 1)
	_place_player(at)
	await _ticks(2)
	await _tap_key(KEY_SHIFT)
	await _ticks(3)
	check("actual dash crosses threshold and plants once at departure, not projected end", seal.deployments == 1 and seal.active_count() == 1 \
		and p.global_position.distance_to(at) >= 0.9 and seal.slots[0].at.distance_to(at) < 0.02 and seal.slots[0].arm > 0.0)
	var timer: float = seal.remaining
	var arm: float = seal.slots[0].arm
	var pos := p.global_position
	Pause.request(&"armament_test")
	await _ticks(20)
	check("pause freezes real dash, seal recharge and arm time", p.global_position.is_equal_approx(pos) and seal.remaining == timer and seal.slots[0].arm == arm)
	Pause.release(&"armament_test")
	await _ticks(11)
	check("new route armament leaves original dash distance and cooldown identical", absf(p.global_position.distance_to(at) - before_distance) < 0.06 \
		and absf(p._dash_cooldown - before_dash_cd) < 22.0 and seal.deployments == 1)
	var outward: Enemy = _dummy(at + Vector3(0, 0, 1.27) - p.global_position)
	var inward: Enemy = _dummy(at + Vector3(0, 0, -1.22) - p.global_position)
	var inward_id := inward.get_instance_id()
	inward.health.hp = 10
	var xp := inward.definition.xp_value
	var cat := _cat_at(at)
	var hp: int = p.health.hp
	await _ticks(20)
	check("actual body-circle edge catches only the inside foe and spends one seal; no cat/player damage", seal.hits == 1 and seal.active_count() == 0 \
		and outward.health.hp == 100 and cat.is_available() and p.health.hp == hp)
	check("real accepted Grave Seal kill emits exactly one ordinary XP death", deaths.filter(func(row: Array) -> bool: return row[0] == inward_id and row[1] == xp).size() == 1 \
		and damage_log.any(func(row: Array) -> bool: return row[0] == inward_id and row[1] == 10 and row[2] == p))
	outward.queue_free()
	cat.queue_free()
	await _ticks(4)
	HitStop.reset()
	await _ready_dash(seal)
	_place_player(at, Vector3.RIGHT)
	var carry := _cat_at(at + Vector3(0.7, 0, 0))
	await _ticks(2)
	await _tap_key(KEY_E)
	for i in 80:
		if p.is_carrying(): break
		await _ticks(1)
	check("actual E catch still works with new arms", p.is_carrying() and p._carried_cat == carry)
	var old_deploy: int = seal.deployments
	await _tap_key(KEY_SHIFT)
	await _ticks(14)
	check("shorter real carried dash still creates one seal, cat remains in hands", p.is_carrying() and p._carried_cat == carry \
		and seal.deployments == old_deploy + 1 and p.global_position.distance_to(at) < before_distance - 0.5)
	await _tap_key(KEY_E)
	await _ticks(2)
	check("E throw still clears only the real carried cat", not p.is_carrying())

func _seal_lifecycle() -> void:
	await _start()
	_quiet()
	_take(G,5)
	_take(UpgradeRegistry.QUICK_RECOVERY,3)
	var seal: Node = p.weapons.weapon(G)
	if seal == null: check("max seal installed",false); return
	check("five legal seal levels, no sixth", seal.level == 5 and not RunState.upgrades.take(UpgradeRegistry.get_upgrade(G)) \
		and seal.stats().damage == 16 and seal.stats().boss_damage == 12 and seal.stats().cap == 3)
	var at := Vector3(0, 0, 10)
	var wall := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new(); box.size = Vector3(0.12,2,6)
	col.shape = box; wall.add_child(col); main.add_child(wall)
	wall.global_position = at + Vector3(0.64,1,0)
	_place_player(at)
	await _ticks(2)
	await _tap_key(KEY_SHIFT)
	await _ticks(15)
	check("actual wall-stopped sub-threshold dash spends no seal recharge", p.global_position.distance_to(at) < 0.9 \
		and seal.deployments == 0 and seal.remaining == 0.0 and not seal.tracking)
	wall.queue_free()
	await _ticks(2)
	await _ready_dash(seal)
	_place_player(at)
	await _ticks(2)
	await _tap_key(KEY_SHIFT)
	p.global_position += Vector3(3.0,0,0) # external teleport, not actual dash motion
	await _ticks(15)
	check("an external teleport cannot forge a departure seal", seal.deployments == 0 and seal.remaining == 0.0)
	await _ready_dash(seal)
	var identities: Array = seal.slots.map(func(slot: Dictionary) -> int: return slot.node.get_instance_id())
	var cap_ok := true
	var max_active := 0
	for i in 5:
		_place_player(at)
		await _ticks(2)
		await _tap_key(KEY_SHIFT)
		await _ticks(14)
		max_active = maxi(max_active, seal.active_count())
		cap_ok = cap_ok and seal.active_count() <= 3
		if i < 4: await _ready_dash(seal)
	check("repeated genuine dashes reuse exact fixed pool and cap at three", cap_ok and max_active == 3 and seal.deployments == 5 \
		and identities == seal.slots.map(func(slot: Dictionary) -> int: return slot.node.get_instance_id()), "peak %d" % max_active)
	check("Quick Recovery scales only its own committed seal recharge", seal.remaining > 0.9 and seal.remaining < 1.26)
	var saved: float = seal.remaining
	p.control_enabled = false
	check("control loss synchronously clears all seals and tracking without refund", seal.active_count() == 0 and not seal.tracking and seal.remaining == saved)
	p.control_enabled = true
	await _ready_dash(seal)
	_place_player(at)
	await _tap_key(KEY_SHIFT)
	await _ticks(15)
	check("new legal dash can deploy again after control restores", seal.active_count() == 1)
	RunState.begin_run(RunState.Mode.RUN, 644)
	check("same-player run reset retires the old loadout and hides seals synchronously", p.weapons.weapon(G) == null and seal.active_count() == 0)
	await _ticks(2)
	_take(G)
	var fresh: Node = p.weapons.weapon(G)
	check("new run has a new level-one seal with empty pool and no old cooldown", is_instance_valid(fresh) and fresh.level == 1 and fresh.remaining == 0.0 and fresh.active_count() == 0)
	await _ready_dash(fresh)
	_place_player(at)
	await _ticks(2)
	await _tap_key(KEY_SHIFT)
	await _ticks(3)
	var immune := _dummy(at + Vector3(0,0,0.9) - p.global_position)
	immune.health.grant_invulnerability(5000)
	var death_count := deaths.size()
	await _ticks(32)
	check("an invulnerable foe really consumes seal but refuses HP/XP/accepted hit", fresh.deployments == 1 and fresh.active_count() == 0 \
		and immune.health.hp == 100 and fresh.hits == 0 and deaths.size() == death_count)
	immune.queue_free()
	await _ticks(2)
	await _ready_dash(fresh)
	_place_player(at)
	await _ticks(2)
	await _tap_key(KEY_SHIFT)
	await _ticks(3)
	var left := _dummy(at + Vector3(0,0,-0.75) - p.global_position)
	var right := _dummy(at + Vector3(0,0,0.75) - p.global_position)
	_take(G) # new level while the level-one seal is already placed/arming
	await _ticks(32)
	check("equal distance uses earlier stable serial and captures placed level damage", left.health.hp == 90 and right.health.hp == 100 \
		and fresh.hits == 1 and fresh.level == 2 and left.serial < right.serial)

func _oath_combo() -> void:
	await _start()
	_quiet()
	_take(O)
	var oath: Node = p.weapons.weapon(O)
	if oath == null: check("oath installed",false); return
	var first := _dummy(Vector3(-0.9,0,-3.0)); first.health.hp = 16
	var marked := _dummy(Vector3(0,0,-2.0))
	var wrong := _dummy(Vector3(1.0,0,-3.3))
	await _tap_mouse(MOUSE_BUTTON_RIGHT, p.global_position + Vector3.FORWARD * 4.0)
	await _ticks(24)
	check("actual RMB fan marks first surviving accepted target, not slain first serial", oath.marked_target() == marked \
		and oath.marks == 1 and oath.hits == 0 and marked.health.hp == 84 and wrong.health.hp == 84 and oath._marker.visible)
	wrong.global_position = p.global_position + Vector3(1.25,0,0)
	# The original approximate dagger box is ±1.57 m wide PLUS body radius.
	# Place the marked actor clearly outside this perpendicular swing.
	marked.global_position = p.global_position + Vector3(0,0,-3.4)
	await _ticks(2)
	await _tap_mouse(MOUSE_BUTTON_LEFT, wrong.global_position)
	await _ticks(20)
	check("LMB hits the wrong foe normally and cannot consume an oath", wrong.health.hp == 72 and oath.marked_target() == marked and oath.hits == 0, "wrong HP %d; marked HP %d; bonuses %d" % [wrong.health.hp, marked.health.hp, oath.hits])
	await _ready_dagger()
	marked.global_position = p.global_position + Vector3(0,0,-1.25)
	wrong.global_position = p.global_position + Vector3(4,0,0)
	await _ticks(2)
	await _tap_mouse(MOUSE_BUTTON_LEFT, marked.global_position)
	await _ticks(20)
	check("actual LMB on marked foe is one ordinary 12 hit plus one independent accepted 10", marked.health.hp == 62 \
		and _hits(marked,12) == 1 and _hits(marked,10) == 1 and oath.hits == 1 and oath.marked_target() == null and not oath._marker.visible)
	await _ready_dagger()
	await _tap_mouse(MOUSE_BUTTON_LEFT, marked.global_position)
	await _ticks(20)
	check("subsequent dagger has no repeated bonus without another ritual", marked.health.hp == 50 and oath.hits == 1)
	wrong.queue_free()
	await _ticks(2)
	await _cooldown()
	p.model_root.rotation.y = 0.0
	await _tap_key(KEY_C)
	await _ticks(24)
	check("physical C also marks a confirmed ritual target", oath.marked_target() == marked)
	var old: int = oath.hits
	p.auto_attack = true
	for i in 90:
		if oath.hits > old: break
		await _ticks(1)
	p.auto_attack = false
	check("RUN auto dagger consumes real marked target once", oath.hits == old + 1 and oath.marked_target() == null and _hits(marked,10) == 2)
	marked.queue_free()
	await _ticks(2)
	HitStop.reset()
	await _cooldown()
	var earlier := _dummy(Vector3(-0.75,0,-3.0))
	var later := _dummy(Vector3(0.75,0,-3.0))
	# Second accepted hit invalidates the previously accepted survivor.
	var invalidate_first := func(_a: int,_hp: int,_src: Node) -> void: earlier.set_active(false)
	later.health.damaged.connect(invalidate_first)
	p.model_root.rotation.y = 0.0
	await _tap_key(KEY_C)
	await _ticks(24)
	check("later synchronous callback invalidates first accepted survivor; next valid target gets oath", earlier.health.hp == 84 \
		and not earlier.active and later.health.hp == 84 and oath.marked_target() == later)
	later.health.damaged.disconnect(invalidate_first)

func _oath_rejection_and_lifecycle() -> void:
	await _start()
	_quiet()
	_take(O,5)
	var oath: Node = p.weapons.weapon(O)
	if oath == null: check("max oath installed",false); return
	check("Oathfang max 5, bonus 20 and 3-second window; no sixth pick", oath.level == 5 and oath.stats().bonus == 20 \
		and oath.stats().window == 3.0 and not RunState.upgrades.take(UpgradeRegistry.get_upgrade(O)))
	var target := _dummy(Vector3(0,0,-1.25))
	target.health.grant_invulnerability(9000)
	await _tap_mouse(MOUSE_BUTTON_RIGHT, target.global_position)
	await _ticks(24)
	check("invulnerable ritual target receives no damage and no mark", target.health.hp == 100 and oath.marks == 0 and oath.marked_target() == null)
	target.health._invuln_left = 0.0
	await _cooldown()
	await _tap_key(KEY_C)
	await _ticks(24)
	if oath.marked_target() != target:
		check("eligible target marked after immunity expires",false); return
	var before: float = oath.mark_remaining
	Pause.request(&"oath_test")
	await _ticks(45)
	check("pause freezes genuine mark lifetime and keeps target", oath.mark_remaining == before and oath.marked_target() == target)
	Pause.release(&"oath_test")
	target.health.grant_invulnerability(9000)
	await _tap_mouse(MOUSE_BUTTON_LEFT, target.global_position)
	await _ticks(20)
	check("refused dagger cannot detonate mark or produce extra damage", target.health.hp == 84 and oath.hits == 0 and oath.marked_target() == target)
	target.health._invuln_left = 0.0
	await _ready_dagger()
	# Simulate a victim immune to the bonus immediately after accepting the real dagger.
	# The original damage callback grants i-frames before the extra Health call.
	var reject_bonus := func(a: int,_left: int,_src: Node) -> void:
		if a == 12: target.health.grant_invulnerability(1000)
	target.health.damaged.connect(reject_bonus)
	await _tap_mouse(MOUSE_BUTTON_LEFT, target.global_position)
	await _ticks(20)
	target.health.damaged.disconnect(reject_bonus)
	check("bonus refusal respects live Health invulnerability and spends no fake hit", target.health.hp == 72 and oath.hits == 0 and oath.marked_target() == null)
	target.health._invuln_left = 0.0
	await _cooldown()
	target.health.hp = 28
	var serial := target.get_instance_id()
	await _tap_key(KEY_C)
	await _ticks(24)
	check("surviving 12 HP victim is marked", target.health.hp == 12 and oath.marked_target() == target)
	await _tap_mouse(MOUSE_BUTTON_LEFT,target.global_position)
	await _ticks(20)
	check("original lethal dagger clears mark; no bonus, one XP event", oath.hits == 0 and oath.marked_target() == null \
		and deaths.filter(func(row: Array) -> bool: return row[0] == serial).size() == 1)
	HitStop.reset()
	await _cooldown()
	var fresh := _dummy(Vector3(0,0,-3.0))
	await _tap_key(KEY_C)
	await _ticks(24)
	check("fresh eligible victim becomes marked", oath.marked_target() == fresh)
	fresh.queue_free()
	await _ticks(3)
	check("freed marked actor immediately clears marker without invalid access", oath.marked_target() == null and not oath._marker.visible)
	await _cooldown()
	var expires := _dummy(Vector3(0,0,-3.0))
	await _tap_key(KEY_C)
	await _ticks(24)
	check("next real ritual refreshes a single mark", oath.marked_target() == expires)
	await _ticks(205)
	check("unconsumed oath expires without damage", oath.marked_target() == null and expires.health.hp == 84 and oath.hits == 0)
	await _cooldown()
	await _tap_key(KEY_C)
	await _ticks(24)
	p.control_enabled = false
	check("control loss clears oath immediately", oath.marked_target() == null and not oath._marker.visible)
	p.control_enabled = true

func _boss_armaments() -> void:
	await _start()
	_quiet()
	_take(G); _take(O)
	var seal: Node = p.weapons.weapon(G)
	var oath: Node = p.weapons.weapon(O)
	if seal == null or oath == null: check("boss loadout installed",false); return
	var hunt := _dummy(Vector3(0,0,-3.0))
	p.model_root.rotation.y = 0.0
	await _tap_key(KEY_C)
	await _ticks(24)
	p.model_root.rotation.y = -PI * 0.5
	await _tap_key(KEY_SHIFT)
	await _ticks(8)
	check("hunt has real pending armament objects before transition", oath.marked_target() == hunt and seal.active_count() == 1)
	main.flow.debug_force_summon()
	await _ticks(2)
	check("ritual completion clears seal and target mark through cinematic", seal.active_count() == 0 and oath.marked_target() == null)
	for i in 950:
		if main.flow.state_name() == "BOSS_FIGHT": break
		await _ticks(1)
	var boss: Node3D = main.flow.boss
	check("actual boss fight begins", is_instance_valid(boss) and main.flow.state_name() == "BOSS_FIGHT")
	if not is_instance_valid(boss): return
	boss.set_physics_process(false)
	var radius := (boss.get_node("Collision").shape as CylinderShape3D).radius
	_place_player(boss.global_position + Vector3.BACK*(radius+4.3),Vector3.FORWARD)
	await _ticks(2)
	await _cooldown()
	var hp: int = boss.health.hp
	await _tap_key(KEY_C)
	await _ticks(24)
	check("boss body (center beyond five metres) ritual mark uses real accepted hit", boss.health.hp == hp-16 and oath.marked_target() == boss)
	_place_player(boss.global_position + Vector3.BACK*(radius+1.0),Vector3.FORWARD)
	await _ticks(2)
	await _tap_mouse(MOUSE_BUTTON_LEFT,boss.global_position)
	await _ticks(24)
	check("boss combo consumes once: base 16 + 12 + 10, no stat change", boss.health.hp == hp-38 and oath.hits == 1 and oath.marked_target() == null)
	await _ready_dash(seal)
	_place_player(boss.global_position + Vector3.BACK*(radius+0.6),Vector3.BACK)
	await _ticks(2)
	var hp2: int = boss.health.hp
	await _tap_key(KEY_SHIFT)
	await _ticks(36)
	check("departure seal catches actual boss body circle for capped 8 damage", boss.health.hp == hp2-8 and seal.hits == 1 and seal.active_count() == 0)
	boss.set_fight_active(false)
	await _ready_dash(seal)
	_place_player(boss.global_position + Vector3.BACK*(radius+0.6),Vector3.BACK)
	await _ticks(2)
	var inactive_hp: int = boss.health.hp
	await _tap_key(KEY_SHIFT)
	await _ticks(36)
	check("inactive boss cannot consume or take damage from a seal", boss.health.hp == inactive_hp and seal.hits == 1 and seal.active_count() == 1)
	p.health._invuln_left = 0.0
	p.health.apply_damage(p.health.hp)
	await _ticks(3)
	check("player death immediately clears new armaments", main.flow.state_name() == "DEFEAT" and seal.active_count() == 0 and oath.marked_target() == null)
