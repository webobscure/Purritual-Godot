extends Node3D
## Thief art regression: reflective eyes persist, and only real commits brighten.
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
	print("=== TINY DEMON: ACTUAL SNATCH, GRAB, FLIGHT AND RELEASE ===")
	await _snatch_and_grab()
	await _cancelled_gaze()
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

func _player_reach(e: Enemy) -> float:
	return e.definition.attack_range() * e.definition.strike_reach_share + Balance.player_radius()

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
	check("Idle low amber iris is present but is not the committed warning", d._view._eyes[0].material_override==d._view._eye_material and d._view._eye_material.emission_energy_multiplier<2.0)
	d.goal = Enemy.Goal.CARRIED_CAT
	await _start(d, &"snatch")
	check("actually committed snatch lights small amber pupil, separate from radial warning", d._view._eyes[0].material_override==d._view._thief_signal and d._view._thief_signal.emission_energy_multiplier>d._view._eye_material.emission_energy_multiplier)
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
	check("Loose-cat approach retains ordinary amber iris",d._view._eyes[0].material_override==d._view._eye_material and d._view._eye_material.emission_energy_multiplier<2.0)
	await _start(d, &"grab")
	check("real claimed-cat grab lights pupil without replacing tether",d._view._eyes[0].material_override==d._view._thief_signal and d._view._thief_signal.emission_energy_multiplier>d._view._eye_material.emission_energy_multiplier)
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
	var before_flight: float=d.global_position.distance_to(player.global_position)
	await _ticks(24)
	check("Tiny Demon holding cat flees from player, cat remains attached",d.is_holding() and cat.holder==d and d.global_position.distance_to(player.global_position)>before_flight+.2)
	check("Ordinary amber iris on retreat, tether hidden", d._view._eyes[0].material_override==d._view._eye_material and d._view._eye_material.emission_energy_multiplier<2.0 and not _shown(tether))
	d.release_cat()
	check("real cat release detaches cat and holder as before", not d.is_holding() and cat.is_available())

func _cancelled_gaze()->void:
	await _fresh()
	var c:=_cat(player.global_position+Vector3(.5,0,0))
	await _ticks(1)
	c.capture()
	c.attach_to(player.carry_anchor)
	player._carried_cat=c
	var e:=_enemy(EnemyRegistry.TINY_DEMON)
	var v=e._view
	check("both idle lenses use same warm, pigmented, emissive but non-warning surface",
		v._eyes.size()==2 and v._eyes[0].material_override==v._eye_material
		and v._eyes[1].material_override==v._eye_material and v._eye_material.emission_enabled
		and v._eye_material.vertex_color_use_as_albedo
		and v._eye_material.emission_operator==BaseMaterial3D.EMISSION_OP_MULTIPLY)
	var iris:Mesh=v._eyes[0].mesh
	var cg:PackedColorArray=iris.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	check("iris has a dark limbus, colored highlight and true narrow geometry",
		cg.size()>=60 and cg[0]!=cg[4] and iris.get_aabb().size.x>iris.get_aabb().size.y*1.6)
	var hide:StandardMaterial3D=v._body.mesh.surface_get_material(0)
	check("actual baked body carries original color/normal/roughness maps",
		hide.resource_path=="res://assets/models/processional/thief/hide.tres"
		and hide.normal_enabled and hide.uv1_triplanar and hide.albedo_texture!=null
		and hide.normal_texture!=null and hide.roughness_texture!=null)
	var decoy:=SpectralDecoy.new()
	world.add_child(decoy)
	decoy.start(Vector3(.5,0,0),0.)
	check("a real decoy does not lure a Tiny Demon or invent an attack warning",
		not e.target_decoy(decoy) and v._eyes[0].material_override==v._eye_material)
	e.goal=Enemy.Goal.CARRIED_CAT
	await _start(e,&"snatch")
	check("both eyes use only the committed surface on a real snatch",
		v._eyes[0].material_override==v._thief_signal and v._eyes[1].material_override==v._thief_signal)
	e.health.apply_damage(1,null)
	check("cancelling the actual snatch clears both warning eyes synchronously",
		e.state==Enemy.State.RECOVER and not _shown(_ring(e))
		and v._eyes[0].material_override==v._eye_material and v._eyes[1].material_override==v._eye_material)
