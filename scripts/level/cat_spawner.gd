extends Node3D
## Keeps a small population of cats alive while the hunt is running.
##
## The 2D build allows 11 alive on a 4200 px map; this arena is 28 m across, so the cap and
## the interval are slice values, not ported ones.

const CAT := preload("res://scenes/entities/cat.tscn")

@export var arena_radius: float = 14.0
@export var max_alive: int = 4
@export var interval_ms: float = 3200.0

var _timer: float = 0.0
var _enabled: bool = false

func _ready() -> void:
	max_alive = Balance.CAT_MAX_ALIVE
	interval_ms = Balance.CAT_SPAWN_INTERVAL_MS

func set_enabled(on: bool) -> void:
	_enabled = on
	if on:
		_timer = 0.0

func alive_count() -> int:
	var n := 0
	for cat in get_tree().get_nodes_in_group("cats"):
		if is_instance_valid(cat):
			n += 1
	return n

func _process(delta: float) -> void:
	if not _enabled:
		return
	_timer -= delta * 1000.0
	if _timer <= 0.0:
		_timer = interval_ms
		if alive_count() < max_alive:
			spawn_one()

## Spawns away from the pit and away from the player, so a cat never appears underfoot.
func spawn_one() -> Node3D:
	var player := get_tree().get_first_node_in_group("player") as Node3D
	var spot := Vector3.ZERO
	for attempt in range(24):
		var a := randf() * TAU
		var r := randf_range(Balance.CAT_MIN_PIT_DISTANCE, arena_radius - 2.0)
		spot = Vector3(cos(a) * r, 0.0, sin(a) * r)
		var ok: bool = spot.length() >= Balance.CAT_MIN_PIT_DISTANCE
		if ok and player != null:
			ok = spot.distance_to(player.global_position) >= Balance.CAT_MIN_PLAYER_DISTANCE
		if ok:
			break
	var cat := CAT.instantiate()
	get_tree().current_scene.add_child(cat)
	cat.global_position = spot
	cat.arena_radius = arena_radius
	Events.cat_spawned.emit(cat)
	return cat
