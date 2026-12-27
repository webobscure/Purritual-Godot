extends Node3D
## D13-C5: the Shadow Creature drawn as the Feral, in the shipped RUN scene. The registry
## (four original adversaries plus four regional specialists, no Feral id; the Shadow's numbers, wave weight and cap as before; only
## its look's shape changed), the waves (they spawn Shadow Creatures and each is the Feral —
## one view, no blob beside it), the F1 developer spawn, the model (the approved Ash Feral and
## its clips), combat with the real player and Health — chase, wind-up ring, strike, Hit, back
## to the run, Death — with the body owned by Enemy, feral_combat_test's paw-support checks as
## they are, the Spectral Decoy, and spawning, the pull into the pit and the freeze on DEFEAT.

const MAIN := preload("res://scenes/world/ritual_clearing.tscn")
const VIEW := "res://scripts/enemy/feral_view.gd"
const CANDIDATE_MODEL := "res://assets/models/feral_readability/export/feral_ash.glb"
## The Shadow Creature's rules as they were before D13-C5 (HEAD c37f02b).
const SHADOW_RULES := {"max_hp": 30, "damage": 1, "move_speed_px": 55.0, "chase_speed_px": 175.0,
	"detection_radius_px": 380.0, "attack_range_px": 52.0, "attack_windup_ms": 320.0, "attack_cooldown_ms": 1100.0,
	"recovery_ms": 260.0, "body_radius_px": 22.0, "knockback_resistance": 0.2, "xp_value": 1, "attack_kind": &"melee",
	"steals_cats": false, "strike_arc_deg": 120.0, "strike_reach_share": 1.35, "steer_every_frames": 4,
	"pursue_beyond_detection": true}
const SHADOW_SPAWN := {"from_s": 0.0, "full_s": 0.0, "weight": 1.0, "ritual_weight": 0.0, "breather_mult": 1.0, "cap": 0, "zone_mult": {}}

var checks: int = 0
var failures: int = 0
var _main: Node
var _shadow: EnemyDefinition

class FakeDecoy extends Node3D:
	func is_active() -> bool:
		return true

func check(name: String, condition: bool, detail: String = "") -> void:
	checks += 1
	if not condition:
		failures += 1
	print("  [%s] %s%s" % ["PASS" if condition else "FAIL", name, ("   " + detail) if detail != "" else ""])

func _ticks(n: int) -> void:
	for i in n:
		await get_tree().physics_frame

func _ready() -> void:
	print("=== SHADOW CREATURE AS THE FERAL (D13-C5) ===")
	_shadow = EnemyRegistry.get_enemy(EnemyRegistry.SHADOW_CREATURE)
	_registration()
	await _start()
	await _waves()
	await _debug_spawn()
	await _model()
	await _combat()
	await _decoy_thread()
	await _spawn_pull_and_freeze()
	print("\n=================================")
	print("checks: %d    failures: %d" % [checks, failures])
	print("RESULT: %s" % ("ALL PASS" if failures == 0 else "FAILURES PRESENT"))
	print("=================================")
	TestExit.quit(get_tree(), 0 if failures == 0 else 1)

func _start() -> void:
	RunState.requested_mode = RunState.Mode.RUN
	RunState.requested_seed = 2026
	_main = MAIN.instantiate()
	add_child(_main)
	while _main.flow.state_name() != "HUNT":
		await get_tree().process_frame
	_main.spawner.set_enabled(false)
	_main.waves.active = false
	_main.enemy_spawner.clear()
	for c in get_tree().get_nodes_in_group("cats"):
		c.queue_free()
	_main.player.control_enabled = false
	_main.player.auto_attack = false
	_main.player.global_position = Vector3(0, 0, 20)
	_main.player.get_node("Health").grant_invulnerability(1e12)
	await _ticks(2)

func _views_of(e: Enemy) -> Array:
	return e.model_root.get_children().filter(func(n: Node) -> bool: return n is EnemyView)

# --- registration ---------------------------------------------------------------------------------

func _registration() -> void:
	var ids := EnemyRegistry.all().map(func(d: EnemyDefinition) -> String: return String(d.id))
	ids.sort()
	check("eight released kinds including all four original ids; no Feral id", ids == ["fast_shadow", "forest_rootsnarer", "graveyard_bellringer", "marsh_lantern", "ruins_sentinel", "shadow_creature", "skeleton_cultist", "tiny_demon"]
		and not ids.has("feral"), str(ids))
	var differs := []
	for k in SHADOW_RULES:
		if _shadow.get(k) != SHADOW_RULES[k]:
			differs.append("%s=%s" % [k, _shadow.get(k)])
	check("the Shadow Creature's id, numbers, attack and decoy rule as before", _shadow.id == &"shadow_creature"
		and _shadow.display_name == "Shadow Creature" and differs.is_empty() and _shadow.target_weights == {EnemyDefinition.Target.PLAYER: 1.0},
		str(differs))
	check("…its wave weight and cap as before (weight 1 from the start, no cap of its own)", _shadow.spawn == SHADOW_SPAWN, str(_shadow.spawn))
	check("…only its look's shape is the Feral; the palette stays (ring, death puff)", _shadow.look.get("shape") == &"feral"
		and _shadow.look.get("eyes") == Color("ff5c7a") and _shadow.look.get("accent") == Color("6b3dff"))
	var shapes := {}
	for id in [EnemyRegistry.FAST_SHADOW, EnemyRegistry.SKELETON_CULTIST, EnemyRegistry.TINY_DEMON]:
		shapes[id] = EnemyRegistry.get_enemy(id).look.get("shape")
	check("the other kinds keep their own looks", shapes == {EnemyRegistry.FAST_SHADOW: &"slim", EnemyRegistry.SKELETON_CULTIST: &"skeleton",
		EnemyRegistry.TINY_DEMON: &"imp"}, str(shapes))

# --- the waves ---------------------------------------------------------------------------------------

func _waves() -> void:
	var waves = _main.waves
	var keep: float = waves.run_time
	var picked := {}
	for t in [10.0, 200.0, 400.0]:
		waves.run_time = t
		for i in 150:
			var k: EnemyDefinition = waves.pick_kind(Vector3(6, 0, 6))
			if k != null:
				picked[k.id] = int(picked.get(k.id, 0)) + 1
	waves.run_time = keep
	check("the WaveDirector picks among the clearing roster; the Shadow Creature still the most", not picked.has(&"feral")
		and picked.keys().all(func(id: StringName) -> bool: return EnemyRegistry.get_enemy(id) != null)
		and int(picked.get(EnemyRegistry.SHADOW_CREATURE, 0)) > picked.values().max() - 1, str(picked))
	# The waves themselves, running: what they bring.
	waves.active = true
	for i in 600:
		await get_tree().physics_frame
		if _main.enemy_spawner.alive_count() >= 6: break
	waves.active = false
	var alive: Array = _main.enemy_spawner.alive()
	var shadows := alive.filter(func(e: Enemy) -> bool: return e.definition.id == EnemyRegistry.SHADOW_CREATURE)
	check("a running wave brings Shadow Creatures", shadows.size() >= 1, "%d alive, %d shadows; by kind %s" % [alive.size(), shadows.size(), waves.spawned_by_kind])
	check("…each drawn as the Feral, with one view — no blob beside it", shadows.all(func(e: Enemy) -> bool:
		var vs := _views_of(e)
		return vs.size() == 1 and vs[0].get_script().resource_path == VIEW))
	check("…the other kinds keep their own view", alive.filter(func(e: Enemy) -> bool: return e.definition.id != EnemyRegistry.SHADOW_CREATURE)
		.all(func(e: Enemy) -> bool: return _views_of(e).size() == 1 and _views_of(e)[0].get_script().resource_path != VIEW))
	_main.enemy_spawner.clear()
	await _ticks(2)

## F1 (developer mode): its single and group spawns are Shadow Creatures — Ferals now.
func _debug_spawn() -> void:
	var was = DevMode.override
	DevMode.override = 1
	_main.debug_overlay.visible = true
	for action in [&"debug_enemy_spawn"]:
		var e := InputEventAction.new()
		e.action = action
		e.pressed = true
		Input.parse_input_event(e)
		await get_tree().process_frame
		await get_tree().process_frame
		e = InputEventAction.new()
		e.action = action
		e.pressed = false
		Input.parse_input_event(e)
		await get_tree().process_frame
	await _ticks(2)
	var alive: Array = _main.enemy_spawner.alive()
	check("F1's spawn key: a Shadow Creature, drawn as the Feral", alive.size() == 1 and alive[0].definition.id == EnemyRegistry.SHADOW_CREATURE
		and _views_of(alive[0]).size() == 1 and _views_of(alive[0])[0].get_script().resource_path == VIEW, "%d alive" % alive.size())
	_main.debug_overlay.visible = false
	DevMode.override = was
	_main.enemy_spawner.clear()
	await _ticks(2)

# --- model -----------------------------------------------------------------------------------------

func _spawn(at: Vector3) -> Enemy:
	return _main.enemy_spawner.spawn(_shadow, at)

func _model() -> void:
	var e := _spawn(Vector3(4, 0, 20))
	await _ticks(2)
	var view = e._view
	check("its view is the Feral view", view != null and view.get_script() != null and view.get_script().resource_path == VIEW)
	var pose = view.pose
	check("the approved Ash model is loaded", pose != null and pose.model != null and pose.model.scene_file_path == CANDIDATE_MODEL and pose.variant == "ash")
	var clips_ok := true
	for clip in [&"idle", &"walk", &"run", &"attack", &"hit", &"death"]:
		clips_ok = clips_ok and pose.player.has_animation(clip)
	check("all six clips present", clips_ok)
	var materials_ok := true
	var meshes: Array = pose.model.find_children("*", "MeshInstance3D", true, false)
	for mesh: MeshInstance3D in meshes:
		for s in mesh.mesh.get_surface_count():
			var m := mesh.get_surface_override_material(s)
			materials_ok = materials_ok and m != null and m.resource_name.begins_with("FeralB2_") and m.resource_name.ends_with("_pigment")
	check("Ash materials on every surface", not meshes.is_empty() and materials_ok)
	check("the hit clip of the approved B is loaded", pose.hit_clip != null and not pose._hit_tracks.is_empty())
	check("paws stand on the arena's ground patches", not view._patches.is_empty() and view.probe.is_valid(), "patches %d" % view._patches.size())
	check("the model never moves the root", pose.move_actor == false and pose.automatic_recovery == false)
	_main.enemy_spawner.clear()
	await _ticks(2)

# --- combat ----------------------------------------------------------------------------------------

func _combat() -> void:
	var player: Node3D = _main.player
	var e := _spawn(player.global_position + Vector3(4.5, 0, 0))
	var view = e._view
	var pose = view.pose
	var seen_game := {}
	var seen_pose := {}
	var ring := 0.0
	var anchor := 0.0
	var view_offset := 0.0
	var stale := 0
	var contacts := 0
	var drift := 0.0
	var old_locks := {}
	var strikes := e.strike_count()
	for tick in 360:
		await get_tree().physics_frame
		seen_game[e.state_name()] = true
		seen_pose[String(pose.state)] = true
		ring = maxf(ring, view.telegraph_radius())
		anchor = maxf(anchor, pose.position.distance_to(Vector3(0, .006, 0)))
		view_offset = maxf(view_offset, view.position.length())
		var s := _supports(e, pose, old_locks)
		stale += s.x
		contacts += s.y
		drift = maxf(drift, s.z)
	check("it chases and winds up a melee strike", seen_game.has("CHASE") and seen_game.has("WINDUP"), str(seen_game.keys()))
	check("the strike lands by the game's clock", e.strike_count() > strikes)
	check("the model runs and attacks", seen_pose.has("run") and seen_pose.has("attack"), str(seen_pose.keys()))
	check("the wind-up sector shows the full center-to-center strike reach",
		absf(ring - (_shadow.attack_range() * _shadow.strike_reach_share + Balance.player_radius())) <= .001, "%.3f" % ring)
	check("the view and the model stay at the body's origin (Enemy moves the root)", anchor < .000001 and view_offset < .000001)
	e._cooldown = 1e9                       # no new wind-up during the reaction
	await _ticks(60)
	var hp := e.health.hp
	e.health.apply_damage(1, player)
	await _ticks(1)
	check("a hit costs 1 HP and starts the Hit reaction", e.health.hp == hp - 1 and pose.state == &"hit")
	var back := false
	for tick in 60:
		await get_tree().physics_frame
		var s := _supports(e, pose, old_locks)
		stale += s.x
		contacts += s.y
		drift = maxf(drift, s.z)
		if pose.state != &"hit":
			back = true
			break
	check("after Hit it returns to its locomotion", back and pose.state in [&"run", &"walk", &"idle"], String(pose.state))
	for tick in 90:
		await get_tree().physics_frame
		var s := _supports(e, pose, old_locks)
		stale += s.x
		contacts += s.y
		drift = maxf(drift, s.z)
	# feral_combat_test's support checks, unchanged in criterion and threshold.
	check("world-planted paws stay at reachable supports", contacts > 100 and drift < .002, "contacts %d max error %.6fm" % [contacts, drift])
	check("no stale locomotion support after swing release", stale == 0, str(stale))
	var at := e.global_position
	var body: WeakRef = weakref(e)
	e.health.apply_damage(100, player)
	check("a lethal hit: dead at once, Death, collisions off", e.is_dead() and view.corpse and pose.state == &"death"
		and e.collision_layer == 0 and e.collision_mask == 0)
	check("the ring is gone with the death", not view._ring.visible)
	await _ticks(30)
	check("the body is removed after .42 s, the collapse goes on where it fell", body.get_ref() == null and is_instance_valid(view)
		and pose.state == &"death" and view.global_position.distance_to(at) < .001)
	await _ticks(130)
	check("the corpse presentation is removed after its clip", not is_instance_valid(view))

## One tick of feral_combat_test's support checks: (stale supports, contacts, lock drift).
func _supports(e: Enemy, pose, old_locks: Dictionary) -> Vector3:
	var stale := 0
	var contacts := 0
	var drift := 0.0
	for foot in pose.FEET:
		var key: String = str(e.serial) + String(foot)
		if pose._locks.has(foot):
			contacts += 1
			var target: Vector3 = pose._locks[foot]
			if old_locks.has(key) and (old_locks[key] as Vector3).distance_to(target) < .00001:
				drift = maxf(drift, pose.foot_world(foot).distance_to(target))
			old_locks[key] = target
			if pose.state in [&"run", &"walk"] and not pose._phase_stance(pose.state, pose.player.current_animation_position / pose.player.current_animation_length, foot):
				stale += 1
				print("STALE_SUPPORT ", {"serial": e.serial, "foot": foot, "state": String(pose.state), "age": pose.age,
					"phase": pose.player.current_animation_position / pose.player.current_animation_length, "game": e.state_name()})
		else:
			old_locks.erase(key)
	return Vector3(stale, contacts, drift)

# --- Spectral Decoy -------------------------------------------------------------------------------

func _decoy_thread() -> void:
	var player: Node3D = _main.player
	var e := _spawn(player.global_position + Vector3(5, 0, 2))
	await _ticks(30)
	e.state = Enemy.State.CHASE
	e.engaged = true
	check("the Shadow Creature still falls for the decoy", e.falls_for_decoy() and e.may_target_decoy())
	var decoy := FakeDecoy.new()
	add_child(decoy)
	decoy.global_position = player.global_position + Vector3(-3, 0, 0)
	e._decoy = decoy
	await _ticks(3)
	check("lured: the decoy thread shows, the turn reaction runs", e._view.is_lured_shown() and e._view._attention > 0.0)
	e._decoy = null
	await _ticks(3)
	check("released: the thread is gone", not e._view.is_lured_shown())
	decoy.queue_free()
	_main.enemy_spawner.clear()
	await _ticks(2)

# --- spawn, pull, freeze -------------------------------------------------------------------------

func _spawn_pull_and_freeze() -> void:
	var group: Array[Enemy] = _main.enemy_spawner.spawn_group(_shadow, 3)
	await _ticks(2)
	check("spawn_group places them on free ground, each the Feral", group.size() == 3 and group.all(func(e: Enemy) -> bool:
		return World.is_inside(e.global_position) and e._view.get_script().resource_path == VIEW))
	_main.enemy_spawner.freeze_all()
	await _ticks(5)
	check("DEFEAT's freeze holds them, the model idles", group.all(func(e: Enemy) -> bool: return not e.active and e._view.pose.state == &"idle"))
	var refs := group.map(func(e: Enemy) -> WeakRef: return weakref(e))
	var pit: Vector3 = _main.pit.global_position
	_main.enemy_spawner.pull_all_into(pit + Vector3.DOWN * .6)
	await _ticks(int((EnemySpawner.pull_max_s() + .2) * 60.0))
	check("the ritual's pull takes them all, nothing left behind", _main.enemy_spawner.alive_count() == 0
		and get_tree().get_nodes_in_group("enemies_leaving").is_empty() and refs.all(func(r: WeakRef) -> bool: return r.get_ref() == null))
