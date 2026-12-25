extends Node3D
## Keeps a small population of cats alive while the hunt is running.
##
## The 2D build allows 11 alive on a 4200 px map; the slice keeps its own cap and interval.
## Where a cat appears follows the 2D rule (GameConfig.cats): not too near the player, not
## too far from them — so in a world 82 m across there is always one within reach — never
## by the pit, and never inside a tree or a grave (World.is_free).

const CAT := preload("res://scenes/entities/cat.tscn")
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

func _ready() -> void:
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
		_omen.clear()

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
	_timer -= delta * 1000.0
	if _timer <= 0.0:
		_timer = interval_ms
		if alive_count() < max_alive:
			if not _spawn_reserved_omen():
				spawn_one()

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
	if district.is_empty() or species.id in district.get("cat_blocklist", []) \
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
	if _omen.get("run", -1) != RunState.run_number:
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
		omen_spawned.emit(cat, ticket)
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
		return p
	return spot
