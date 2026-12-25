extends Node3D
## D15-J: warnings follow existing Enemy state and locked aim, never decide damage.
## Real enemies, real player/Health, projectiles, cats, claims and SpectralDecoy.
## A quiet fixture arranges positions and prerequisites, then the actual CHASE,
## WINDUP, release/recovery/cancellation ticks supply all measured behaviour.
const PLAYER := preload("res://scenes/entities/player.tscn")
const ENEMY := preload("res://scenes/entities/enemy.tscn")
const CAT := preload("res://scenes/entities/cat.tscn")
const TICK_MS := 1000.0 / 60.0
const EPS := 0.002

var checks := 0
var failures := 0
var world: Node3D
var player: CharacterBody3D
var melee_ink: StandardMaterial3D

func check(label: String, ok: bool, detail := "") -> void:
	checks += 1
	if not ok: failures += 1
	print("  [%s] %s%s" % ["PASS" if ok else "FAIL", label, "   " + detail if detail else ""])

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()

func _run() -> void:
	print("=== ENEMY ATTACK TELLS ===")
	await _melee()
	await _sharing()
	await _decoy()
	await _snatch_and_grab()
	await _lunge()
	await _ranged()
	await _cancel()
	await _clear()
	print("checks: %d    failures: %d\nRESULT: %s" % [checks, failures, "ALL PASS" if failures == 0 else "FAILURES PRESENT"])
	TestExit.quit(get_tree(), 0 if failures == 0 else 1)

func _ticks(n: int) -> void:
	for i in n: await get_tree().physics_frame

func _clear() -> void:
	Pause.clear_all()
	HitStop.reset()
	for e in get_tree().get_nodes_in_group("enemies"):
		e.release_cat()
	if is_instance_valid(world):
		world.queue_free()
		while is_instance_valid(world): await _ticks(1)
	for group in ["cats", "cat_threats", "enemy_projectiles"]:
		for n in get_tree().get_nodes_in_group(group): n.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame

func _fresh() -> void:
	await _clear()
	World.use_layout(WorldLayout.new())
	RunState.begin_run(RunState.Mode.RUN, 957)
	world = Node3D.new()
	world.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(world)
	var floor_body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(200, 1, 200)
	shape.shape = box
	floor_body.add_child(shape)
	world.add_child(floor_body)
	floor_body.position = Vector3(0, -0.5, 0)
	player = PLAYER.instantiate()
	world.add_child(player)
	player.control_enabled = false
	player.auto_attack = false
	player.health.invulnerable_ms = 0.0
	player.health._invuln_left = 0.0
	_place(Vector3(0, 0, -0.8))
	await _ticks(2)

func _place(at: Vector3) -> void:
	player.global_position = at
	player.velocity = Vector3.ZERO
	player._knockback = Vector3.ZERO

func _enemy(id: StringName, at: Vector3 = Vector3.ZERO) -> Enemy:
	var e: Enemy = ENEMY.instantiate()
	e.definition = EnemyRegistry.get_enemy(id)
	world.add_child(e)
	e.global_position = at
	e.state = Enemy.State.CHASE
	e._cooldown = 0.0
	# Fixture chooses the goal. The actual attack decision/clock remain untouched.
	e._decide_left = 1e5
	return e

func _ring(e: Enemy) -> MeshInstance3D:
	return e._view.get("_ring") as MeshInstance3D

func _line(e: Enemy) -> MeshInstance3D:
	return e._view.get("_line") as MeshInstance3D

func _shown(v: MeshInstance3D) -> bool:
	return is_instance_valid(v) and v.visible and v.is_visible_in_tree()

func _hidden(e: Enemy) -> bool:
	return not _shown(_ring(e)) and not _shown(_line(e))

func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)

func _tell_material(t: MeshInstance3D) -> StandardMaterial3D:
	return t.material_override as StandardMaterial3D

func _player_reach(e: Enemy) -> float:
	return e.definition.attack_range() * e.definition.strike_reach_share + Balance.player_radius()

func _decoy_reach(e: Enemy) -> float:
	return e.definition.attack_range() * e.definition.strike_reach_share + Balance.DECOY_BODY_RADIUS_M

func _tell_vertices(t: MeshInstance3D) -> PackedVector3Array:
	var pts := PackedVector3Array()
	for i in t.mesh.get_surface_count():
		var a: PackedVector3Array = t.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]
		for v in a: pts.append(t.global_transform * v)
	return pts

## Check actual rendered vertices, not only a declared radius: full sector radius,
## both angular limits, no geometry beyond the game's center-to-center hit test
## (including the target's body radius) despite the actor's independently smoothed rig.
func _sector(e: Enemy, t: MeshInstance3D, radius: float, half: float, radial: bool = false) -> bool:
	if not _shown(t) or t.mesh == null or not t.top_level: return false
	var axis := _flat(e.aim_dir()).normalized()
	if not radial and _flat(-t.global_transform.basis.z).normalized().dot(axis) < 0.999: return false
	if _flat(t.global_position - e.global_position).length() > EPS: return false
	if absf(t.reach - radius) > EPS or absf(t.half_angle - half) > EPS: return false
	var max_r := 0.0
	var min_angle := INF
	var max_angle := -INF
	var cardinal := [false, false, false, false]
	for world_v in _tell_vertices(t):
		var d := _flat(world_v - e.global_position)
		var r := d.length()
		if not world_v.is_finite() or r > radius + EPS: return false
		max_r = maxf(max_r, r)
		if r > radius * 0.15:
			if not radial:
				var angle := atan2(axis.cross(d.normalized()).y, axis.dot(d.normalized()))
				if absf(angle) > half + EPS: return false
				min_angle = minf(min_angle, angle)
				max_angle = maxf(max_angle, angle)
			elif r > radius - 0.03:
				for i in 4:
					cardinal[i] = cardinal[i] or d.normalized().dot(Vector3.FORWARD.rotated(Vector3.UP, PI * float(i) / 2.0)) > 0.995
	return absf(max_r - radius) < EPS and (cardinal.all(func(v: bool) -> bool: return v) if radial
		else (absf(min_angle + half) < 0.025 and absf(max_angle - half) < 0.025))

func _path(e: Enemy, t: MeshInstance3D, length: float) -> bool:
	if not _shown(t) or t.mesh == null or not t.top_level: return false
	var axis := _flat(e.aim_dir()).normalized()
	if _flat(-t.global_transform.basis.z).normalized().dot(axis) < 0.999: return false
	if _flat(t.global_position - e.global_position).length() > EPS: return false
	if absf(t.reach - length) > EPS: return false
	var far := 0.0
	var near := INF
	for world_v in _tell_vertices(t):
		var z := _flat(world_v - e.global_position).dot(axis)
		far = maxf(far, z)
		near = minf(near, z)
		if not world_v.is_finite() or z < -EPS or z > length + EPS: return false
	return absf(far - length) < EPS and near < 0.02

func _start(e: Enemy, kind: StringName, ticks: int = 4) -> bool:
	for i in ticks:
		await _ticks(1)
		if e.state == Enemy.State.WINDUP: break
	var full: bool = e.state == Enemy.State.WINDUP and e.windup_kind() == kind
	check("real CHASE enters %s at the full windup (%s)" % [kind, e.definition.id],
		full and absf(e._timer - e._windup_length()) < EPS, "%.1f ms" % e._timer)
	return full

## Sample the real wind-up until it releases. Charge is a function of its clock;
## layout never contracts while charging, resource IDs do not change between frames.
func _trace(e: Enemy, t: MeshInstance3D, want: float, label: String, radial: bool = false, path: bool = false) -> void:
	var mesh := t.mesh
	var rid := t.get_instance_id()
	var mats: Dictionary = {}
	var previous := -EPS
	var valid := true
	var frames := 0
	var half := deg_to_rad(e.definition.strike_arc_deg * 0.5) if not radial else PI
	var nodes := e._view.get_child_count()
	var left_at_start: float = e._timer
	for i in 100:
		if e.state != Enemy.State.WINDUP: break
		valid = valid and _shown(t) and t.get_instance_id() == rid and t.mesh == mesh
		valid = valid and e._view.get_child_count() == nodes and absf(t.charge - e.windup_progress()) < EPS
		valid = valid and t.charge >= previous - EPS
		valid = valid and (_path(e, t, want) if path else _sector(e, t, want, half, radial))
		var ink := _tell_material(t)
		valid = valid and ink != null and ink.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED
		valid = valid and ink.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED and not ink.no_depth_test
		mats[ink.get_instance_id()] = true
		previous = t.charge
		frames += 1
		await _ticks(1)
	check("%s: entire committed footprint stays fixed in size and actor-locked, progress monotonic until actual release" % label,
		valid and frames > 0 and not _shown(t))
	check("%s: one retained mesh/node and bounded shared charge materials, no per-frame resource churn" % label,
		mats.size() >= 2 and mats.size() <= 6 and t.mesh == mesh and t.get_instance_id() == rid, "%d ink steps" % mats.size())
	check("%s: real remaining windup lasts the same physics ticks" % label,
		absi(frames - ceili(left_at_start / TICK_MS - EPS)) <= 1, "%d ticks from %.1fms" % [frames, left_at_start])

func _melee() -> void:
	await _fresh()
	var e := _enemy(EnemyRegistry.SHADOW_CREATURE)
	# Its rig has not yet turned to the player when it commits.
	e.model_root.rotation.y = PI / 2.0
	await _start(e, &"melee")
	var r := _ring(e)
	var half := deg_to_rad(e.definition.strike_arc_deg * 0.5)
	var reach := _player_reach(e)
	check("Feral first windup tick already shows exact 1.804m ±60° sector, not a growing circle",
		_shown(r) and r.kind == &"melee" and absf(reach - 1.804) < EPS and absf(half - PI / 3.0) < EPS
		and _sector(e, r, reach, half) and absf(e._view.telegraph_radius() - reach) < EPS)
	check("tell follows committed direction immediately even when model yaw is still smoothed",
		absf(angle_difference(e.model_root.rotation.y, 0.0)) > deg_to_rad(20.0)
		and _flat(-r.global_transform.basis.z).dot(Vector3.FORWARD) > 0.999)
	var mesh := r.mesh
	var node_id := r.get_instance_id()
	var first_ink := r.material_override
	melee_ink = first_ink as StandardMaterial3D
	# Visual-only scale change must not change its footprint (actor is the authority).
	var saved: Vector3 = e.model_root.scale
	e.model_root.scale = Vector3.ONE * 0.73
	await _ticks(1)
	check("model scale/rotation cannot shrink or rotate the world-space tell", _sector(e, r, reach, half))
	e.model_root.scale = saved
	# Pause and then hit-stop the actual windup, without advancing a separate VFX clock.
	var timer: float = e._timer
	var charge: float = r.charge
	Pause.request(&"enemy_tell_test")
	await _ticks(18)
	check("pause freezes real windup, exact tell charge, mesh and damage", absf(e._timer - timer) < EPS
		and absf(r.charge - charge) < EPS and r.mesh == mesh and player.health.hp == player.health.max_hp)
	Pause.release(&"enemy_tell_test")
	HitStop.request(500.0)
	await get_tree().process_frame
	timer = e._timer
	await _ticks(6)
	var spent := timer - e._timer
	check("hit-stop scales real windup and tell charge together, not wall time",
		spent > 0.0 and spent < 6.0 * TICK_MS * 0.4 and absf(r.charge - e.windup_progress()) < EPS,
		"%.2f game ms in six ticks" % spent)
	HitStop.reset()
	# Breather and an ordinary chip hit preserve a committed melee attack.
	e.set_engaged(false)
	e.health.apply_damage(1, null)
	check("ordinary damage and breather cannot cancel/reaim a committed melee tell", e.state == Enemy.State.WINDUP
		and e.windup_kind() == &"melee" and _shown(r))
	HitStop.reset()
	_place(e.global_position + Vector3.FORWARD.rotated(Vector3.UP, deg_to_rad(58)) * (reach - 0.025))
	await _trace(e, r, reach, "Feral")
	check("the old 1 HP strike hits inside actual outer edge and arc, then recovery hides warning",
		player.health.hp == player.health.max_hp - 1 and e.last_strike == "hit" and e.state == Enemy.State.RECOVER and _hidden(e))
	# The preceding damage legitimately hit-stops the next few ticks; clear it
	# before measuring another isolated, normal-speed windup.
	HitStop.reset()
	# Repeat with same visual instance; a target outside the angle really dodges.
	e.set_engaged(true)
	e.state = Enemy.State.CHASE
	e._cooldown = 0.0
	_place(e.global_position + Vector3.FORWARD * 0.8)
	await _start(e, &"melee")
	check("repeated Feral windup resets charge, retains node/mesh/first ink", _ring(e).get_instance_id() == node_id
		and _ring(e).mesh == mesh and _ring(e).material_override == first_ink and r.charge < 0.08)
	_place(e.global_position + Vector3.FORWARD.rotated(Vector3.UP, deg_to_rad(63)) * (reach - 0.1))
	await _trace(e, r, reach, "Feral angular dodge")
	check("outside the 60 degree boundary misses by original gameplay rules", e.last_strike == "out_of_arc"
		and player.health.hp == player.health.max_hp - 1)
	e.state = Enemy.State.CHASE
	e._cooldown = 0.0
	_place(e.global_position + Vector3.FORWARD * 0.8)
	await _start(e, &"melee")
	_place(e.global_position + Vector3.FORWARD * (reach + 0.03))
	for i in 50:
		if e.state != Enemy.State.WINDUP: break
		await _ticks(1)
	check("just outside the 1.804m rendered edge really misses", e.last_strike == "out_of_reach" and _hidden(e)
		and player.health.hp == player.health.max_hp - 1)
	await _fresh()
	var d := _enemy(EnemyRegistry.TINY_DEMON)
	await _start(d, &"melee")
	var dr := _ring(d)
	reach = _player_reach(d)
	check("Tiny Demon bite uses its exact shorter 1.642m ±60° sector from first tick",
		_shown(dr) and dr.kind == &"melee" and absf(reach - 1.642) < EPS and _sector(d, dr, reach, PI / 3.0))
	_place(d.global_position + Vector3.FORWARD.rotated(Vector3.UP, deg_to_rad(58)) * (reach - 0.02))
	var ticks := 0
	for i in 45:
		if d.state != Enemy.State.WINDUP: break
		ticks += 1
		await _ticks(1)
	check("bite remains 200ms and deals the original 2 HP once", absi(ticks - ceili(200.0 / TICK_MS - EPS)) <= 1
		and d.last_strike == "hit" and player.health.hp == player.health.max_hp - 2 and _hidden(d), "%d ticks" % ticks)

func _sharing() -> void:
	await _fresh()
	_place(Vector3.ZERO)
	player.health.grant_invulnerability(1e9)
	var a := _enemy(EnemyRegistry.SHADOW_CREATURE, Vector3(0, 0, -0.88))
	var b := _enemy(EnemyRegistry.SHADOW_CREATURE, Vector3(0, 0, 0.88))
	await _ticks(1)
	var ra := _ring(a)
	var rb := _ring(b)
	check("two actual Feral actors have separate tell nodes but share immutable sector mesh and first charge ink",
		a.state == Enemy.State.WINDUP and b.state == Enemy.State.WINDUP and _shown(ra) and _shown(rb)
		and ra != rb and ra.mesh == rb.mesh and ra.material_override == rb.material_override)
	a.stun(1.0)
	await _ticks(2)
	check("hiding one instance does not hide/change the other's independent transform/charge",
		not _shown(ra) and _shown(rb) and _sector(b, rb, _player_reach(b), PI / 3.0) and rb.charge > 0.0)

func _decoy() -> void:
	for vanish in [false, true]:
		await _fresh()
		_place(Vector3(0, 0, -1.2))
		var decoy := SpectralDecoy.new()
		world.add_child(decoy)
		decoy.start(Vector3(0, 0, -0.75), 0.0)
		var e := _enemy(EnemyRegistry.SHADOW_CREATURE)
		check("Feral actually commits to a real SpectralDecoy", e.target_decoy(decoy))
		await _start(e, &"melee")
		var r := _ring(e)
		var reach := _decoy_reach(e)
		check("decoy tell is a separate neutral sector with exact 1.854m radius",
			r.kind == &"decoy" and e._strike_at_decoy and absf(reach - 1.854) < EPS and _sector(e, r, reach, PI / 3.0)
			and absf(r.reach - _decoy_reach(e)) < EPS and r.material_override != melee_ink
			and absf(_tell_material(r).albedo_color.r - _tell_material(r).albedo_color.g) < 0.1)
		if vanish:
			decoy.finish("expired")
			e.forget_decoy(decoy)
			await _ticks(2)
			check("expired committed decoy warning remains neutral, never retargets player",
				_shown(r) and r.kind == &"decoy" and e._strike_at_decoy)
		await _trace(e, r, reach, "decoy")
		check("committed decoy attack cannot hurt player, even if player is still in same sector",
			player.health.hp == player.health.max_hp and not decoy.is_active()
			and e.last_strike == ("no_target" if vanish else "decoy_hit") and _hidden(e), e.last_strike)

func _cat(at: Vector3) -> CharacterBody3D:
	var c: CharacterBody3D = CAT.instantiate()
	c.definition = CatRegistry.get_species(CatRegistry.NORMAL)
	c.personality_id = CatPersonality.LAZY
	world.add_child(c)
	c.global_position = at
	c.set_physics_process(false)
	return c

func _snatch_and_grab() -> void:
	await _fresh()
	var cat := _cat(player.global_position + Vector3(0.5, 0, 0))
	await _ticks(1)
	cat.capture()
	cat.attach_to(player.carry_anchor)
	player._carried_cat = cat
	var d := _enemy(EnemyRegistry.TINY_DEMON)
	d.goal = Enemy.Goal.CARRIED_CAT
	await _start(d, &"snatch")
	var r := _ring(d)
	var reach := _player_reach(d)
	check("snatch is a full radial 1.642m warning, not a falsely locked directional sector", _shown(r)
		and r.kind == &"snatch" and absf(reach - 1.642) < EPS and _sector(d, r, reach, PI, true))
	_place(d.global_position + Vector3.BACK * (reach - 0.02))
	var ticks := 0
	var radial_ok := true
	for i in 50:
		if d.state != Enemy.State.WINDUP: break
		radial_ok = radial_ok and _sector(d, r, reach, PI, true) and absf(r.charge - d.windup_progress()) < EPS
		ticks += 1
		await _ticks(1)
	check("snatch 450ms still loses the cat behind the initial aim, no player HP damage", radial_ok
		and absi(ticks - ceili(450.0 / TICK_MS - EPS)) <= 1 and d.snatches == 1
		and player.health.hp == player.health.max_hp and not player.is_carrying() and cat.is_available() and _hidden(d))
	# Actual loose-cat claim and tether. The player is well away, the cat in grab range.
	await _fresh()
	_place(Vector3(0, 0, -4.0))
	cat = _cat(Vector3(0.6, 0, 0))
	d = _enemy(EnemyRegistry.TINY_DEMON)
	var claim := CatThreats.of(get_tree()).claim_nearest(d, d.global_position, d.definition.steal_search(), d.definition.steal_max_rarity)
	d.goal = Enemy.Goal.LOOSE_CAT
	d._goal_cat = claim
	await _start(d, &"grab")
	var tether: MeshInstance3D = d._view.get_node("Tether") as MeshInstance3D
	check("grab uses only existing live cat tether/claim, not a melee sector or lunge line",
		claim == cat and d.is_grabbing() and _shown(tether) and _hidden(d))
	var from0: Vector3 = tether.global_position
	cat.global_position = Vector3(0, 0, -0.65)
	await _ticks(4)
	check("existing tether still follows the moving claimed cat, not a locked player aim",
		_shown(tether) and tether.global_position.distance_to(from0) > 0.15 and _hidden(d))
	ticks = 4
	for i in 60:
		if d.state != Enemy.State.WINDUP: break
		ticks += 1
		await _ticks(1)
	check("grab remains 650ms and actual theft, tether disappears on release",
		absi(ticks - ceili(650.0 / TICK_MS - EPS)) <= 1 and d.is_holding() and cat.is_stolen()
		and cat.holder == d and not _shown(tether) and _hidden(d), "%d ticks" % ticks)
	check("the grab never damages the player", player.health.hp == player.health.max_hp)

func _wall(at: Vector3) -> void:
	var wall := StaticBody3D.new()
	var c := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = Vector3(3.0, 2.0, 0.15)
	c.shape = b
	c.position.y = 1.0
	wall.add_child(c)
	world.add_child(wall)
	wall.global_position = at

func _lunge() -> void:
	for blocked in [false, true]:
		await _fresh()
		_place(Vector3(0, 0, -3.2))
		var e := _enemy(EnemyRegistry.FAST_SHADOW)
		e.model_root.rotation.y = PI / 2.0
		await _start(e, &"lunge")
		var line := _line(e)
		var length := e.definition.lunge_speed_m * e.definition.lunge_ms / 1000.0
		check("Fast Shadow first tick shows full nominal 3.52m locked path despite smoothed model yaw",
			_shown(line) and line.kind == &"lunge" and absf(length - 3.52) < EPS and _path(e, line, length)
			and absf(angle_difference(e.model_root.rotation.y, 0.0)) > deg_to_rad(20.0) and not _shown(_ring(e)))
		if blocked:
			_wall(e.global_position + Vector3.FORWARD * 1.5)
			e.slow(0.5, 2.0)
			await _ticks(2)
			check("wall/slow does not turn the nominal path into a false safe boundary", _path(e, line, length))
		var origin := e.global_position
		var timer: float = e._timer
		await _trace(e, line, length, "Fast Shadow", false, true)
		check("lunge cue disappears at actual DASH; release still locks original yaw",
			e.state == Enemy.State.DASH and not _shown(line) and e.lunges == 1
			and e.aim_dir().dot(Vector3.FORWARD) > 0.999 and timer <= 450.0)
		for i in 70:
			if e.state != Enemy.State.DASH: break
			await _ticks(1)
		var travelled := _flat(e.global_position - origin).dot(Vector3.FORWARD)
		if blocked:
			check("actual wall/slow shortens real dash, so nominal 3.52m mark is not damage-safe promise",
				travelled < length - 0.3 and player.health.hp == player.health.max_hp and _hidden(e), "%.2f m actual" % travelled)
		else:
			check("ordinary lunge still deals one original hit then recovers", e.last_strike == "hit"
				and player.health.hp == player.health.max_hp - 1 and e.state == Enemy.State.RECOVER and _hidden(e))

func _ranged() -> void:
	await _fresh()
	_place(Vector3(0, 0, -6.8))
	var e := _enemy(EnemyRegistry.SKELETON_CULTIST)
	await _start(e, &"ranged")
	var orb: MeshInstance3D = e._view._orb
	var initial := orb.scale.x
	var steps := 0
	var no_fake_ground := true
	_place(Vector3(6.8, 0, 0))
	var largest := initial
	for i in 60:
		if e.state != Enemy.State.WINDUP: break
		no_fake_ground = no_fake_ground and _hidden(e)
		largest = maxf(largest, orb.scale.x)
		steps += 1
		await _ticks(1)
	var shots := EnemyProjectiles.of(get_tree())
	check("Cultist's 620ms warning remains a growing staff orb, no invented fixed ground aim",
		no_fake_ground and largest > initial + 1.0 and absi(steps - ceili(620.0 / TICK_MS - EPS)) <= 1
		and orb.scale.is_equal_approx(Vector3.ONE) and _hidden(e), "orb max %.2f, ticks %d" % [largest, steps])
	check("projectile is actually aimed at the moved player when released, not old windup direction",
		e.shots == 1 and shots.count() == 1 and _flat(shots._vel[0]).normalized().dot(Vector3.RIGHT) > 0.99
		and e.aim_dir().dot(Vector3.FORWARD) > 0.99)
	e._cooldown = 1e5
	for i in 150:
		if shots.hits > 0: break
		await _ticks(1)
	check("real released projectile still hits for original damage", shots.hits == 1 and player.health.hp == player.health.max_hp - 1)

func _cancel() -> void:
	for kind in [&"stun", &"inactive", &"pull", &"death"]:
		await _fresh()
		var e := _enemy(EnemyRegistry.SHADOW_CREATURE)
		await _start(e, &"melee")
		var r := _ring(e)
		await _ticks(2)
		if kind == &"stun": e.stun(1.0)
		elif kind == &"inactive": e.set_active(false)
		elif kind == &"pull": e.pull_into(Vector3(0, 0, 8), 3.0)
		else: e.health.apply_damage(e.health.hp, null)
		check("%s cancellation hides the committed floor tell immediately" % kind, not _shown(r)
			and e.state != Enemy.State.WINDUP)
		await _ticks(22)
		check("%s cannot leave a stale or damaging warning after interruption" % kind,
			not _shown(r) and player.health.hp == player.health.max_hp)
	# The theft windups intentionally get interrupted by nonlethal damage.
	await _fresh()
	var cat := _cat(player.global_position + Vector3(0.5, 0, 0))
	await _ticks(1)
	cat.capture()
	cat.attach_to(player.carry_anchor)
	player._carried_cat = cat
	var d := _enemy(EnemyRegistry.TINY_DEMON)
	d.goal = Enemy.Goal.CARRIED_CAT
	await _start(d, &"snatch")
	var r := _ring(d)
	d.health.apply_damage(1, null)
	check("a nonlethal hit interrupts real snatch and hides radial tell immediately",
		d.state == Enemy.State.RECOVER and not _shown(r) and player.is_carrying())
	var before := d.strike_count()
	# Recover with the player outside reach of a NEW eligible snatch.
	_place(d.global_position + Vector3.FORWARD * 8.0)
	await _ticks(30)
	check("interrupted snatch never drops cat or hurts player", player.is_carrying()
		and player.health.hp == player.health.max_hp and _hidden(d)
		and d.strike_count() == before and d.snatches == 0,
		"state %s strikes %d→%d, HP %d, carrying %s" % [d.state_name(), before, d.strike_count(), player.health.hp, player.is_carrying()])

	# A lost cat claim cancels the real grab and its old tether immediately.
	await _fresh()
	_place(Vector3(0, 0, -4.0))
	cat = _cat(Vector3(0.6, 0, 0))
	d = _enemy(EnemyRegistry.TINY_DEMON)
	var claim := CatThreats.of(get_tree()).claim_nearest(d, d.global_position, d.definition.steal_search(), d.definition.steal_max_rarity)
	d.goal = Enemy.Goal.LOOSE_CAT
	d._goal_cat = claim
	await _start(d, &"grab")
	var tether: MeshInstance3D = d._view.get_node("Tether") as MeshInstance3D
	d.forget_cat_target(cat)
	check("lost cat commitment immediately clears existing grab tether", d.state == Enemy.State.RECOVER and not _shown(tether))
	d._cooldown = 1e5
	await _ticks(30)
	check("canceled grab leaves cat available", cat.is_available() and not cat.is_stolen() and not _shown(tether))
	await _fresh()
	_place(Vector3(0, 0, -3.2))
	var fast := _enemy(EnemyRegistry.FAST_SHADOW)
	await _start(fast, &"lunge")
	var line := _line(fast)
	fast.stun(1.0)
	check("stun also hides a committed lunge arrow synchronously, before DASH", not _shown(line)
		and fast.state == Enemy.State.RECOVER and fast.lunges == 0)
	await _ticks(30)
	check("canceled lunge cannot damage player from its old path", not _shown(line) and player.health.hp == player.health.max_hp)
