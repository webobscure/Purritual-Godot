extends Node3D
## D15-I: test the actual PawSwipe states, hitbox and floor cue on the shipped boss.
## The fixture supplies a stationary target and can enter a real swipe at a chosen
## phase. All progress, damage, release, cancellation and timing are production.
const BOSS := preload("res://scenes/entities/great_one.tscn")
const DISTANCE := 5.0
const TICK_MS := 1000.0 / 60.0
const EPS := 0.0001

var checks := 0
var failures := 0
var world: Node3D
var boss: Node3D
var target: CharacterBody3D
var opposite: CharacterBody3D
var tell: MeshInstance3D
var swipe: Node

func check(label: String, ok: bool, detail := "") -> void:
	checks += 1
	if not ok: failures += 1
	print("  [%s] %s%s" % ["PASS" if ok else "FAIL", label, "   " + detail if detail else ""])

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()

func _run() -> void:
	print("=== BOSS PAW TELL ===")
	await _geometry_and_reuse()
	for phase in range(3):
		await _phase_cycle(phase, [Vector3.FORWARD, Vector3.BACK, Vector3.LEFT][phase])
	await _phase_cross_pause_and_stop()
	await _cancellation()
	await _clear()
	print("checks: %d    failures: %d\nRESULT: %s" % [checks, failures, "ALL PASS" if failures == 0 else "FAILURES PRESENT"])
	TestExit.quit(get_tree(), 0 if failures == 0 else 1)

func _ticks(n: int) -> void:
	for i in n: await get_tree().physics_frame

func _clear() -> void:
	Pause.clear_all()
	HitStop.reset()
	if is_instance_valid(world):
		world.queue_free()
		while is_instance_valid(world): await _ticks(1)
	await _ticks(1)

func _dummy(at: Vector3, player: bool = false) -> CharacterBody3D:
	var b := CharacterBody3D.new()
	b.collision_layer = 2
	b.collision_mask = 0
	var c := CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = 0.4
	shape.height = 1.7
	c.shape = shape
	c.position = Vector3(0, 0.85, 0)
	b.add_child(c)
	var h := Health.new()
	h.name = "Health"
	h.max_hp = 10
	b.add_child(h)
	if player: b.add_to_group("player")
	world.add_child(b)
	b.global_position = at
	return b

func _health(node: Node) -> Health:
	return node.get_node("Health") as Health

func _collision() -> CollisionShape3D:
	return boss.hitbox.get_node("CollisionShape3D") as CollisionShape3D

func _parent_ink() -> StandardMaterial3D:
	return boss.telegraph.material_override as StandardMaterial3D

func _ink(index: int, in_tell: MeshInstance3D = null) -> StandardMaterial3D:
	if in_tell == null: in_tell = tell
	return in_tell.mesh.surface_get_material(index) as StandardMaterial3D

func _alpha() -> Vector4:
	return Vector4(_ink(0).albedo_color.a, _ink(1).albedo_color.a, _ink(2).albedo_color.a, _ink(3).albedo_color.a)

func _retained() -> Array:
	var result := [tell.get_instance_id(), tell.mesh.get_instance_id(), boss.telegraph.mesh.get_instance_id(),
		boss.telegraph.material_override.get_instance_id(), _collision().shape.get_instance_id()]
	for i in 4: result.append(_ink(i).get_instance_id())
	return result

func _hidden() -> bool:
	return tell.mode == tell.Mode.HIDDEN and not tell.visible and not tell.is_visible_in_tree() and not boss.telegraph.visible

func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z).normalized()

func _fresh(direction: Vector3, phase: int = 0) -> void:
	await _clear()
	RunState.begin_run(RunState.Mode.RUN, 945)
	world = Node3D.new()
	world.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(world)
	target = _dummy(direction * DISTANCE, true)
	opposite = _dummy(-direction * DISTANCE, false)
	boss = BOSS.instantiate()
	world.add_child(boss)
	tell = boss.telegraph.get_node("PawTell") as MeshInstance3D
	swipe = boss.get_node("StateMachine/PawSwipe")
	await _ticks(2)
	if phase > 0:
		# Enter phase by real Health damage, not by manufacturing a look.
		var at := floori(boss.health.max_hp * float(Balance.PHASES[phase]["hp_fraction"]))
		boss.health.apply_damage(boss.health.hp - at, null)
		HitStop.reset()
		for i in 100:
			if boss.current_state_name() == "idle": break
			await _ticks(1)
	check("phase %d fixture has live boss, normal hitbox and hidden tell before attack" % [phase + 1],
		boss.phase_index == phase and boss.current_state_name() == "idle" and not boss.hitbox.is_open() and _hidden())

func _begin(natural: bool = false) -> void:
	if natural:
		for i in 260:
			if boss.current_state_name() == "paw_swipe": break
			await _ticks(1)
	else:
		boss._enter("paw_swipe")
	check("entered production PawSwipe windup", boss.current_state_name() == "paw_swipe"
		and swipe._phase == swipe.Phase.WINDUP and tell.mode == tell.Mode.WINDUP
		and tell.visible and tell.is_visible_in_tree() and not boss.hitbox.is_open()
		and is_zero_approx(tell.charge) and is_zero_approx(tell.flare))

func _until_open() -> void:
	for i in 300:
		if boss.hitbox.is_open(): break
		await _ticks(1)
	check("the actual hitbox opens while tell indicates ACTIVE", boss.hitbox.is_open()
		and swipe._phase == swipe.Phase.RELEASE and tell.mode == tell.Mode.ACTIVE
		and tell.visible and tell.is_visible_in_tree())

func _until_idle() -> void:
	for i in 100:
		if boss.current_state_name() == "idle": break
		await _ticks(1)

func _geometry_and_reuse() -> void:
	await _fresh(Vector3.FORWARD)
	var collision := _collision()
	var hit_shape := collision.shape as BoxShape3D
	var width := Balance.paw_reach() * sin(Balance.PAW_SWIPE_SPREAD_RAD * 0.5) * 2.0
	var depth := Balance.paw_reach() - Balance.boss_body_radius()
	var expected_size := Vector3(width, 3.0, depth)
	check("original collision dimensions, centre, layers, mask and contact damage unchanged",
		hit_shape != null and hit_shape.size.is_equal_approx(expected_size)
		and collision.position.is_equal_approx(Vector3(0, 1.5, -(Balance.boss_body_radius() + depth * 0.5)))
		and boss.hitbox.collision_layer == 32 and boss.hitbox.collision_mask == 2
		and boss.hitbox.damage == Balance.BOSS_CONTACT_DAMAGE and boss.collision_layer == 8 and boss.collision_mask == 1)
	var parent_box := boss.telegraph.mesh as BoxMesh
	check("old translucent box and its private emissive material remain, tell is a single direct visual child",
		parent_box != null and parent_box.size.is_equal_approx(Vector3(width, 0.04, depth))
		and _parent_ink() != null and _parent_ink().emission_enabled
		and tell.get_parent() == boss.telegraph and tell.position.y > parent_box.size.y * 0.5
		and boss.telegraph.find_children("PawTell", "", true, false).size() == 1
		and tell.find_children("*", "CollisionObject3D", true, false).is_empty())
	check("one four-surface ArrayMesh draws the outline and three chevrons", tell.mesh is ArrayMesh
		and tell.mesh.get_surface_count() == 4)
	var bounds_ok := true
	var exact := false
	var arrow_tips := true
	var centers: Array[float] = []
	var mats: Dictionary = {}
	for i in 4:
		var pts: PackedVector3Array = tell.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]
		var lo := Vector3(INF, INF, INF)
		var hi := Vector3(-INF, -INF, -INF)
		for point in pts:
			lo = lo.min(point)
			hi = hi.max(point)
			bounds_ok = bounds_ok and point.is_finite() and absf(point.x) <= width * 0.5 + EPS
			bounds_ok = bounds_ok and absf(point.z) <= depth * 0.5 + EPS and is_zero_approx(point.y)
		bounds_ok = bounds_ok and pts.size() >= 6 and pts.size() % 3 == 0
		if i == 0:
			exact = absf(lo.x + width * 0.5) < EPS and absf(hi.x - width * 0.5) < EPS
			exact = exact and absf(lo.z + depth * 0.5) < EPS and absf(hi.z - depth * 0.5) < EPS
		else:
			var tip_x := INF
			var arm_x := 0.0
			for point in pts:
				if absf(point.z - lo.z) < EPS: tip_x = minf(tip_x, absf(point.x))
				if point.z > (lo.z + hi.z) * 0.5: arm_x = maxf(arm_x, absf(point.x))
			arrow_tips = arrow_tips and tip_x < EPS and arm_x > 0.2
			centers.append((lo.z + hi.z) * 0.5)
		var ink := _ink(i)
		mats[ink.get_instance_id()] = true
		check("surface %d uses its own transparent, depth-tested flat ink" % i,
			ink.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA and ink.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED
			and not ink.no_depth_test and ink != _parent_ink())
	check("all triangles lie inside the XZ damage footprint; perimeter reaches its exact edges", bounds_ok and exact)
	check("near/middle/far chevron tips all lead forward along -Z", arrow_tips
		and centers.size() == 3 and centers[0] > centers[1] and centers[1] > centers[2]
		and centers[0] > 0.0 and centers[2] < 0.0, str(centers))
	check("tell owns four independent material resources and casts no extra shadow", mats.size() == 4
		and tell.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	var second := BOSS.instantiate()
	world.add_child(second)
	second.global_position = Vector3(30, 0, 0)
	second.set_fight_active(false)
	var other: MeshInstance3D = second.telegraph.get_node("PawTell")
	var other_ink := _ink(0, other)
	var other_color := other_ink.albedo_color
	var independent: bool = other.mesh != tell.mesh and second.telegraph.material_override != boss.telegraph.material_override
	for i in 4: independent = independent and not mats.has(_ink(i, other).get_instance_id())
	check("second boss has independent mesh/materials, no shared phase or warning state", independent)
	var ids := _retained()
	await _begin()
	await _ticks(14)
	check("first boss progress changes only its own ink", other.mode == other.Mode.HIDDEN
		and is_zero_approx(other.charge) and other_ink.albedo_color.is_equal_approx(other_color))
	# Existing state exit closes the warning and a second real state entry reuses it.
	boss._enter("idle")
	check("early state exit closes warning", _hidden() and not boss.hitbox.is_open())
	await _begin()
	check("new swipe resets charge with identical mesh/material/collision resources", _retained() == ids
		and boss.telegraph.find_children("PawTell", "", true, false).size() == 1 and is_zero_approx(tell.charge))
	boss._enter("idle")
	second.queue_free()
	await _ticks(1)

func _phase_cycle(phase: int, direction: Vector3) -> void:
	await _fresh(direction, phase)
	# Exercise the natural AI attack entry as well as controlled entries.
	await _begin(phase == 0)
	var total := float(Balance.PHASES[phase]["telegraph_ms"])
	check("P%d: captured full %.0fms phase windup and actual phase aura" % [phase + 1, total],
		is_equal_approx(swipe._windup_total_ms, total) and absf(swipe._left_ms - total) <= TICK_MS + EPS
		and tell.aura.is_equal_approx(Balance.PHASES[phase]["aura"])
		and _parent_ink().emission.is_equal_approx(Balance.PHASES[phase]["aura"]))
	var yaw: float = boss.attack_yaw
	var old_at: Vector3 = tell.global_position
	var stand := _dummy(target.global_position, false)
	var start_alpha := _alpha()
	var last := -EPS
	var last_alpha := start_alpha
	var all_ok := true
	var mid_ok := false
	var final_ok := false
	var steps := 0
	for i in 160:
		if boss.hitbox.is_open(): break
		var expect := 1.0 - clampf(swipe._left_ms / total, 0.0, 1.0)
		var f := 1.0 - clampf(swipe._left_ms / Balance.BOSS_TELEGRAPH_FLARE_MS, 0.0, 1.0)
		var a := _alpha()
		all_ok = all_ok and tell.mode == tell.Mode.WINDUP and tell.is_visible_in_tree() and not boss.hitbox.is_open()
		all_ok = all_ok and absf(tell.charge - expect) < EPS and absf(tell.flare - f) < EPS and tell.charge >= last - EPS
		all_ok = all_ok and a.y + EPS >= a.z and a.z + EPS >= a.w and a.x >= 0.8
		all_ok = all_ok and _parent_ink().albedo_color.a <= 0.4 and a.x > _parent_ink().albedo_color.a + 0.4
		for k in 4: all_ok = all_ok and a[k] >= last_alpha[k] - EPS
		all_ok = all_ok and absf(_parent_ink().emission_energy_multiplier - (1.2 + f * 4.5)) < EPS
		all_ok = all_ok and absf(angle_difference(boss.attack_yaw, yaw)) < EPS
		all_ok = all_ok and old_at.distance_to(tell.global_position) < EPS
		all_ok = all_ok and _flat(-tell.global_transform.basis.z).dot(direction) > 0.999
		all_ok = all_ok and _flat(_collision().global_position - boss.global_position).dot(direction) > 0.999
		if expect > 0.46 and expect < 0.56: mid_ok = mid_ok or (a.y > a.z + 0.1 and a.z > a.w + 0.1)
		if expect > 0.85: final_ok = final_ok or a.w > start_alpha.w + 0.2
		if i == 5: target.global_position = direction.rotated(Vector3.UP, PI * 0.5) * DISTANCE
		last = tell.charge
		last_alpha = a
		steps += 1
		await _ticks(1)
	check("P%d: monotonic charge and flare stay tied to actual timer; locked tell and box do not track moved target" % (phase + 1),
		all_ok and mid_ok and final_ok)
	check("P%d: real windup still lasts %.0fms (± one physics tick)" % [phase + 1, total],
		boss.hitbox.is_open() and absi(steps - ceili(total / TICK_MS - 0.001)) <= 1, "%d ticks" % steps)
	await _active_and_recovery("P%d" % (phase + 1), false)
	check("P%d: one original 1 HP strike hits the old in-footprint stand-in, not moved target/opposite side" % (phase + 1),
		_health(stand).hp == 9 and _health(target).hp == 10 and _health(opposite).hp == 10)

func _active_and_recovery(label: String, pause_active: bool) -> void:
	var a := _alpha()
	check("%s: actual window starts with all chevrons/outline fully active and 160ms hitbox timer" % label,
		boss.hitbox.is_open() and swipe._phase == swipe.Phase.RELEASE and tell.mode == tell.Mode.ACTIVE
		and tell.is_visible_in_tree() and is_equal_approx(tell.charge, 1.0) and is_equal_approx(tell.flare, 1.0)
		and a.is_equal_approx(Vector4.ONE) and is_equal_approx(swipe._hitbox_ms, Balance.PAW_HITBOX_ACTIVE_MS))
	if pause_active:
		var ms: float = swipe._hitbox_ms
		Pause.request(&"boss_tell_test")
		await _ticks(18)
		check("active pause leaves real window and cue exactly frozen", boss.hitbox.is_open()
			and is_equal_approx(ms, swipe._hitbox_ms) and tell.mode == tell.Mode.ACTIVE and _alpha().is_equal_approx(a))
		Pause.release(&"boss_tell_test")
	var count := 0
	var live_ok := true
	for i in 30:
		if not boss.hitbox.is_open(): break
		live_ok = live_ok and tell.mode == tell.Mode.ACTIVE and tell.is_visible_in_tree()
		count += 1
		await _ticks(1)
	check("%s: actual active cue lasts exactly the real 160ms damage window" % label, live_ok
		and not boss.hitbox.is_open() and absi(count - ceili(Balance.PAW_HITBOX_ACTIVE_MS / TICK_MS - 0.001)) <= 1,
		"%d ticks" % count)
	check("%s: cue and floor fill hide on the first closed tick, before recovery" % label,
		_hidden() and swipe._phase == swipe.Phase.RELEASE)
	var hidden_through := true
	var recovery_seen := false
	for i in 70:
		hidden_through = hidden_through and _hidden() and not boss.hitbox.is_open()
		if boss.current_state_name() == "idle": break
		recovery_seen = recovery_seen or swipe._phase == swipe.Phase.RECOVERY
		await _ticks(1)
	check("%s: no danger cues for rest of release or recovery; idle afterwards" % label,
		hidden_through and recovery_seen and boss.current_state_name() == "idle")

func _cross_into(phase: int, original: float) -> void:
	var left: float = swipe._left_ms
	var progress: float = tell.charge
	var flare: float = tell.flare
	var alphas := _alpha()
	var color := _ink(0).albedo_color
	var at := floori(boss.health.max_hp * float(Balance.PHASES[phase]["hp_fraction"]))
	boss.health.apply_damage(boss.health.hp - at, null)
	check("HP phase crossing %d: aura updates without restarting the current windup or a chevron" % (phase + 1),
		boss.phase_index == phase and boss.current_state_name() == "paw_swipe" and tell.mode == tell.Mode.WINDUP
		and not boss.hitbox.is_open() and is_equal_approx(swipe._left_ms, left) and is_equal_approx(swipe._windup_total_ms, original)
		and is_equal_approx(tell.charge, progress) and is_equal_approx(tell.flare, flare)
		and _alpha().is_equal_approx(alphas) and not _ink(0).albedo_color.is_equal_approx(color)
		and tell.aura.is_equal_approx(Balance.PHASES[phase]["aura"])
		and _parent_ink().emission.is_equal_approx(Balance.PHASES[phase]["aura"]))

func _phase_cross_pause_and_stop() -> void:
	await _fresh(Vector3.RIGHT, 0)
	await _begin()
	await _ticks(12)
	var total: float = swipe._windup_total_ms
	var yaw: float = boss.attack_yaw
	_cross_into(1, total)
	HitStop.reset()
	var left: float = swipe._left_ms
	var charge: float = tell.charge
	var flare: float = tell.flare
	var alphas := _alpha()
	Pause.request(&"boss_tell_test")
	await _ticks(24)
	check("windup pause freezes actual clock, charge, flare and all ink", is_equal_approx(swipe._left_ms, left)
		and is_equal_approx(tell.charge, charge) and is_equal_approx(tell.flare, flare)
		and _alpha().is_equal_approx(alphas) and tell.mode == tell.Mode.WINDUP and not boss.hitbox.is_open())
	Pause.release(&"boss_tell_test")
	HitStop.request(500.0)
	await get_tree().process_frame
	left = swipe._left_ms
	await _ticks(6)
	var spent := left - float(swipe._left_ms)
	check("hit-stop scales both actual clock and cue together (not wall time)", Engine.time_scale < 1.0
		and spent > 0.0 and spent < 6.0 * TICK_MS * 0.4
		and absf(tell.charge - (1.0 - swipe._left_ms / total)) < EPS and not boss.hitbox.is_open(), "%.2f game ms in six ticks" % spent)
	HitStop.reset()
	for i in 80:
		if swipe._left_ms < 150.0: break
		await _ticks(1)
	check("commit is still in original 950ms windup even after crossing to faster P2", boss.phase_index == 1
		and swipe._phase == swipe.Phase.WINDUP and not boss.hitbox.is_open() and tell.flare > 0.0
		and absf(tell.charge - (1.0 - swipe._left_ms / total)) < EPS)
	_cross_into(2, total)
	HitStop.reset()
	var locked_ok := true
	for i in 30:
		if boss.hitbox.is_open(): break
		locked_ok = locked_ok and is_equal_approx(swipe._windup_total_ms, 950.0)
		locked_ok = locked_ok and absf(tell.charge - (1.0 - swipe._left_ms / 950.0)) < EPS
		locked_ok = locked_ok and absf(angle_difference(boss.attack_yaw, yaw)) < EPS
		await _ticks(1)
	check("P3 crossing retains original P1 countdown and locked yaw until release", locked_ok and boss.hitbox.is_open())
	await _active_and_recovery("crossed phase swipe", true)

func _cancellation() -> void:
	await _fresh(Vector3.FORWARD)
	await _begin()
	boss.set_fight_active(false)
	boss.show_telegraph(true)  # late presentation request must not revive a stopped fight
	await _ticks(60)
	check("fight inactive mid-windup hides cue AND keeps hitbox closed, no stale timer", _hidden()
		and not boss.hitbox.is_open() and _health(target).hp == 10)
	boss.set_fight_active(true)
	await _ticks(2)
	check("reactivating starts idle without a ghost tell", _hidden() and boss.current_state_name() == "idle")
	await _begin()
	await _until_open()
	boss.set_fight_active(false)
	await _ticks(45)
	check("fight inactive during live window hides and closes immediately without re-show", _hidden() and not boss.hitbox.is_open())
	await _fresh(Vector3.BACK)
	await _begin()
	boss.health.apply_damage(boss.health.hp, null)
	await _ticks(10)
	boss.set_fight_active(true)
	boss.show_telegraph(true)  # a defeated boss may not show a stale warning
	boss._enter("paw_swipe")
	await _ticks(80)
	check("lethal boss hit during windup leaves terminal defeat, cannot reopen warning or damage",
		boss.current_state_name() == "defeat" and _hidden() and not boss.hitbox.is_open() and _health(target).hp == 10)
	await _fresh(Vector3.LEFT)
	await _begin()
	await _until_open()
	boss.health.apply_damage(boss.health.hp, null)
	await _ticks(12)
	check("lethal boss hit during ACTIVE closes and hides, defeat remains terminal", boss.current_state_name() == "defeat"
		and not boss.hitbox.is_open() and _hidden())
	# The real damage-volume signal kills a player body and cancels the fight from
	# within Health.died, as LevelFlow does on defeat. A stale release must not re-show.
	await _fresh(Vector3.RIGHT)
	_health(target).hp = 1
	_health(target).died.connect(func() -> void: boss.set_fight_active(false))
	await _begin()
	for i in 120:
		if not _health(target).is_alive(): break
		await _ticks(1)
	check("real paw kills player and synchronously stops fight without restoring a canceled tell", not _health(target).is_alive()
		and not boss._fight_active and not boss.hitbox.is_open() and _hidden())
	await _ticks(45)
	check("no re-show or damage after player defeat", _hidden() and not boss.hitbox.is_open())
