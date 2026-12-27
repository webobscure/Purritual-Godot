extends Node3D
## Keeps a small population of cats alive while the hunt is running.
##
## The 2D build allows 11 alive on a 4200 px map; the slice keeps its own cap and interval.
## Where a cat appears follows the 2D rule (GameConfig.cats): not too near the player, not
## too far from them — even in the expanded RUN 188 m across — never
## by the pit, and never inside a tree or a grave (World.is_free).

const CAT := preload("res://scenes/entities/cat.tscn")
## Expanded RUN only: one quiet ordinary cat may drift back into a local hunt
## after a long, confirmed absence. Existing spawn and reward streams stay intact.
const MIGRATION_STREAM := &"cats_offscreen_migration"
const MIGRATION_FAR := 34.0
const MIGRATION_LOCAL := 20.0
const MIGRATION_GRACE := 6.0
const MIGRATION_SAMPLE := 0.25
## Only the optional Forked Omens controller listens to this. It reports a real
## regular spawn, not a capture, offering, or alternative scoring event.
signal omen_spawned(cat: Node3D, ticket: int)

@export var max_alive: int = 4
@export var interval_ms: float = 3200.0

var _timer: float = 0.0
var _enabled: bool = false
## At most one optional reservation. The timed spawn loop remains the only
## authority for its population slot. Empty on every ordinary run.
var _omen: Dictionary = {}
var _remote_age: Dictionary = {} # instance id -> quiet/offscreen game seconds
var _migration_sample_left: float = 0.0

func _ready() -> void:
	RunState.run_started.connect(_forget_migration)
	if RunState.is_slice():
		max_alive = Balance.CAT_MAX_ALIVE
		interval_ms = Balance.CAT_SPAWN_INTERVAL_MS
	else:
		max_alive = Balance.RUN_CAT_MAX_ALIVE
		interval_ms = Balance.RUN_CAT_SPAWN_INTERVAL_MS

func set_enabled(on: bool) -> void:
	_enabled = on
	if on:
		_timer = 0.0
	else:
		_forget_migration()

func _forget_migration() -> void:
	_omen.clear()
	_remote_age.clear()
	_migration_sample_left = 0.0

func alive_count() -> int:
	var n := 0
	for cat in get_tree().get_nodes_in_group("cats"):
		if is_instance_valid(cat):
			n += 1
	return n

## On physics ticks (Stage C2): thieves act on cats, so when a cat appears is part of what one
## seed must replay, and frame time is not.
func _physics_process(delta: float) -> void:
	if not _enabled:
		return
	if World.layout.expanded_run:
		_sample_remote_cats(delta)
	_timer -= delta * 1000.0
	if _timer <= 0.0:
		_timer = interval_ms
		var count := alive_count()
		if count < max_alive:
			if not _spawn_reserved_omen():
				if World.layout.expanded_run:
					# Deeper destination: keep one ordinary slot for the already
					# reserved marked quarry, never consume it with a remote filler.
					if count < _regular_population_cap():
						_spawn_expanded_regular()
					else:
						_migrate_far_normal()
				else:
					spawn_one()
		elif count == max_alive and World.layout.expanded_run:
			# A capped remote population must not make an explored district
			# permanently barren. No new or removed cat, no species reroll.
			_migrate_far_normal()

## `species` forces one (debug and tests); otherwise the spot decides.
func spawn_one(species: CatDefinition = null) -> Node3D:
	var player := get_tree().get_first_node_in_group("player") as Node3D
	var at := spawn_point(player.global_position if player != null else Vector3.ZERO, player != null)
	return _spawn_at(at, species if species != null else choose_species(at))

func _spawn_at(at: Vector3, species: CatDefinition) -> Node3D:
	var cat := CAT.instantiate()
	cat.definition = species
	cat.serial = RunState.next_serial(&"cat")
	if cat.definition.unique:
		RunState.unique_spawned[cat.definition.id] = true
	get_tree().current_scene.add_child(cat)
	cat.global_position = at
	Events.cat_spawned.emit(cat)
	if cat.definition.announce_on_spawn:
		Events.cat_announced.emit(cat, cat.definition.announce_text)
	return cat

## Optional trial path: reserve one existing timed spawn. No cat is added here,
## no normal timer is reset, no population cap is bypassed, and no existing
## cat can be removed or relocated. All existing scoring still lives in the pit.
func reserve_omen(species: CatDefinition, zone: StringName, candidates: PackedVector3Array, ticket: int) -> bool:
	if not _enabled or RunState.is_slice() or not World.layout.route_variant or not _omen.is_empty() \
			or species == null or species.unique or not species.implemented or not species.unlocked_by_default \
			or ticket < 0 or candidates.is_empty():
		return false
	var district := World.layout.zone(zone)
	if district.is_empty() or not species.can_spawn_in(zone) or species.id in district.get("cat_blocklist", []) \
			or float(district.get("cat_weights", {}).get(species.id, 1.0)) <= 0.0:
		return false
	# Refuse an impossible trail before committing a choice. At the actual tick
	# we check the player's current band and neighbours as well.
	var possible := false
	for at in candidates:
		if _omen_ground_ok(at, zone):
			possible = true
			break
	if not possible:
		return false
	_omen = {"species": species, "zone": zone, "points": candidates.duplicate(), "ticket": ticket, "run": RunState.run_number}
	return true

func has_reserved_omen(ticket: int) -> bool:
	return not _omen.is_empty() and _omen.get("ticket", -1) == ticket and _omen.get("run", -1) == RunState.run_number

func cancel_omen(ticket: int) -> void:
	if not _omen.is_empty() and _omen.get("ticket", -1) == ticket:
		_omen.clear()

func _omen_ground_ok(at: Vector3, zone: StringName) -> bool:
	return at.is_finite() and is_zero_approx(at.y) and Vector2(at.x, at.z).length() >= min_pit_distance() \
		and World.is_inside(at, 2.0) and World.is_free(at, 0.7) and World.zone_at(at) == zone

## Called only from the ordinary interval/cap branch. If the player has not
## got round to the trail, let ordinary cats spawn and keep the reservation.
func _spawn_reserved_omen() -> bool:
	if _omen.is_empty():
		return false
	if _omen.get("run", -1) != RunState.run_number or not (_omen["species"] as CatDefinition).can_spawn_in(_omen["zone"]):
		_omen.clear()
		return false
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player == null or not player.health.is_alive():
		return false
	var from := Vector3(player.global_position.x, 0.0, player.global_position.z)
	for at: Vector3 in _omen["points"]:
		var distance := at.distance_to(from)
		if distance < min_player_distance() or distance > Balance.cat_spawn_max_player_distance() \
				or not _omen_ground_ok(at, _omen["zone"]):
			continue
		var crowded := false
		for cat: Node3D in get_tree().get_nodes_in_group("cats"):
			if cat.global_position.distance_squared_to(at) < 1.0:
				crowded = true
				break
		if crowded:
			continue
		var species: CatDefinition = _omen["species"]
		var ticket: int = _omen["ticket"]
		_omen.clear()
		var cat := _spawn_at(at, species)
		# Protect even a common omen from offscreen population migration.
		cat.set_meta(&"omen_target", true)
		omen_spawned.emit(cat, ticket)
		return true
	return false

## A regular expanded-map tick may wait instead of using the legacy fixed
## origin fallback if a distant/edge player's actual band has no valid sample.
## Debug/test `spawn_one` and the explicit D16/SLICE remain unchanged.
func _regular_population_cap() -> int:
	if not World.layout.expanded_run: return max_alive
	var controller := get_tree().get_first_node_in_group("ordinary_omen_route")
	var reserve_slot: bool = not _omen.is_empty() or (is_instance_valid(controller) and controller.wants_population_slot())
	return maxi(0,max_alive-1) if reserve_slot else max_alive

func _spawn_expanded_regular() -> void:
	var p := get_tree().get_first_node_in_group("player") as Node3D
	if p == null or not p.health.is_alive():
		return
	var at := spawn_point(p.global_position, true)
	if _local_ground_ok(at, p.global_position) and not _crowded(at):
		_spawn_at(at, choose_species(at))

func _local_ground_ok(at: Vector3, from: Vector3) -> bool:
	var distance := Vector2(at.x - from.x, at.z - from.z).length()
	return at.is_finite() and is_zero_approx(at.y) and distance >= min_player_distance() \
		and distance <= Balance.cat_spawn_max_player_distance() and Vector2(at.x, at.z).length() >= min_pit_distance() \
		and World.is_inside(at, 2.0) and World.is_free(at, 0.7)

func _crowded(at: Vector3) -> bool:
	for c: Node3D in get_tree().get_nodes_in_group("cats"):
		if is_instance_valid(c) and not c.is_queued_for_deletion() and c.global_position.distance_squared_to(at) < 1.8 * 1.8:
			return true
	return false

## Use the same conservative steady-camera envelope and 80px margin as the
## real wave spawner, not smoothed/shaking render-frame camera positions.
## Missing proper follow rig or director means no migration (fail closed).
func _outside_camera(cam: Camera3D, at: Vector3) -> bool:
	if cam == null:
		return false
	var rig := cam.get_parent().get_parent() if cam.get_parent() != null else null
	if rig == null or not rig.has_method("steady_focuses") or rig.steady_focuses().is_empty():
		return false
	var waves := get_tree().get_first_node_in_group("wave_director")
	return waves != null and not waves.is_visible(at)

## Never touch a rare/unique/announced, marked, engaged, ownership-bound,
## pursued, catching or leash-targeted cat. Keep even a thrown/dropped
## ordinary cat until it has truly been quiet and offscreen for six seconds.
func _remote_candidate(c: Node3D, p: Node3D, cam: Camera3D, threats: Node, leash: Node) -> bool:
	if not is_instance_valid(c) or c.is_queued_for_deletion() or c.definition == null \
			or c.definition.id != CatRegistry.NORMAL or c.definition.unique or c.definition.announce_on_spawn \
			or c.get_meta(&"omen_target", false) or c.has_scored() or c.ownership() != c.Ownership.FREE \
			or c.state not in [c.State.IDLE, c.State.WANDER] or p.is_grabbing(c):
		return false
	if threats != null and threats.claimant_of(c) != null:
		return false
	if leash != null and (leash.target == c or leash.selected == c):
		return false
	return c.global_position.distance_squared_to(p.global_position) >= MIGRATION_FAR * MIGRATION_FAR \
		and _outside_camera(cam, c.global_position)

## Time only advances on the actual pausable physics clock. A short sample
## avoids scanning beyond the existing eleven cats every frame.
func _sample_remote_cats(delta: float) -> void:
	_migration_sample_left += delta
	if _migration_sample_left < MIGRATION_SAMPLE:
		return
	var elapsed := _migration_sample_left
	_migration_sample_left = 0.0
	var p := get_tree().get_first_node_in_group("player") as Node3D
	var cam := get_viewport().get_camera_3d()
	if p == null or not p.health.is_alive() or not p.control_enabled or cam == null:
		_remote_age.clear()
		return
	var threats := get_tree().get_first_node_in_group("cat_threats")
	var leash := get_tree().get_first_node_in_group("spectral_leash")
	var next := {}
	for c: Node3D in get_tree().get_nodes_in_group("cats"):
		if _remote_candidate(c, p, cam, threats, leash):
			var k := c.get_instance_id()
			next[k] = float(_remote_age[k]) + elapsed if _remote_age.has(k) else 0.0
	_remote_age = next

func _migrate_far_normal() -> bool:
	if not _enabled or not World.layout.expanded_run or RunState.is_slice():
		return false
	var count := alive_count()
	if count < _regular_population_cap() or count > max_alive: return false
	var p := get_tree().get_first_node_in_group("player") as Node3D
	var cam := get_viewport().get_camera_3d()
	if p == null or not p.health.is_alive() or not p.control_enabled or cam == null:
		return false
	var cats := get_tree().get_nodes_in_group("cats")
	# No migration when a loose cat is already within an ordinary local hunt.
	for c: Node3D in cats:
		if is_instance_valid(c) and c.is_available() and c.global_position.distance_squared_to(p.global_position) <= MIGRATION_LOCAL * MIGRATION_LOCAL:
			return false
	var threats := get_tree().get_first_node_in_group("cat_threats")
	var leash := get_tree().get_first_node_in_group("spectral_leash")
	var chosen: Node3D
	var farthest := 0.0
	for c: Node3D in cats:
		if float(_remote_age.get(c.get_instance_id(), 0.0)) < MIGRATION_GRACE or not _remote_candidate(c, p, cam, threats, leash):
			continue
		var d := c.global_position.distance_squared_to(p.global_position)
		if chosen == null or d > farthest or (is_equal_approx(d, farthest) and c.serial < chosen.serial):
			chosen = c
			farthest = d
	if chosen == null:
		return false
	# Dedicated stream: no new species, serial, personality, reward or old
	# spawn-point draw. Abort rather than visibly pop in or use a bad fallback.
	var rng := RunState.rng(MIGRATION_STREAM)
	for i in 48:
		var a := rng.randf() * TAU
		var dist := rng.randf_range(maxf(min_player_distance(), 12.0), minf(Balance.cat_spawn_max_player_distance(), 19.5))
		var at := Vector3(p.global_position.x + cos(a) * dist, 0, p.global_position.z + sin(a) * dist)
		if _local_ground_ok(at, p.global_position) and not _crowded(at) and _outside_camera(cam, at):
			chosen.teleport_to(at)
			_remote_age.erase(chosen.get_instance_id())
			return true
	return false

## SLICE: the slice's Common Cat, always. RUN: by the zone the spot lies in, the player's
## luck and how full the ritual is (CatRegistry.pick).
func choose_species(at: Vector3) -> CatDefinition:
	if RunState.is_slice():
		return CatRegistry.slice_common()
	var pit := get_tree().get_first_node_in_group("ritual_pit")
	var progress: float = pit.fraction() if pit != null else 0.0
	return CatRegistry.pick(World.layout.zone_data_at(at), RunState.value(RunState.LUCK), progress,
		RunState.rng(RunState.STREAM_CATS_SPAWN), RunState.unique_spawned)

func min_pit_distance() -> float:
	return Balance.CAT_MIN_PIT_DISTANCE if RunState.is_slice() else Balance.run_cat_min_pit_distance()

func min_player_distance() -> float:
	return Balance.CAT_MIN_PLAYER_DISTANCE if RunState.is_slice() else Balance.run_cat_min_player_distance()

## A free spot inside the world, away from the pit, in the band round the player.
func spawn_point(player_at: Vector3, near_player: bool) -> Vector3:
	var spot := Vector3(0, 0, -min_pit_distance() - 1.0)
	var rng := RunState.rng(RunState.STREAM_CATS_SPAWN_POINT)
	for attempt in range(48):
		var a := rng.randf() * TAU
		var p: Vector3
		if near_player:
			var d := rng.randf_range(min_player_distance(), Balance.cat_spawn_max_player_distance())
			p = player_at + Vector3(cos(a) * d, 0.0, sin(a) * d)
		else:
			var r := rng.randf_range(min_pit_distance(), World.layout.world_radius - 2.0)
			p = Vector3(cos(a) * r, 0.0, sin(a) * r)
		p.y = 0.0
		if Vector2(p.x, p.z).length() < min_pit_distance():
			continue
		if not World.is_inside(p, 2.0) or not World.is_free(p, 0.7):
			continue
		if World.layout.expanded_run and _crowded(p):
			continue
		return p
	return spot
