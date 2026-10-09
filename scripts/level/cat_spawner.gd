extends Node3D
## Keeps a small population of cats alive while the hunt is running.
##
## The 2D build allows 11 alive on a 4200 px map; the slice keeps its own cap and interval.
## Where a cat appears follows the 2D rule (GameConfig.cats): not too near the player, not
## too far from them — so in a world 82 m across there is always one within reach — never
## by the pit, and never inside a tree or a grave (World.is_free).

const CAT := preload("res://scenes/entities/cat.tscn")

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

func spawn_one() -> Node3D:
	var player := get_tree().get_first_node_in_group("player") as Node3D
	var cat := CAT.instantiate()
	get_tree().current_scene.add_child(cat)
	cat.global_position = spawn_point(player.global_position if player != null else Vector3.ZERO, player != null)
	Events.cat_spawned.emit(cat)
	return cat

## A free spot inside the world, away from the pit, in the band round the player.
func spawn_point(player_at: Vector3, near_player: bool) -> Vector3:
	var spot := Vector3(0, 0, -Balance.CAT_MIN_PIT_DISTANCE - 1.0)
	for attempt in range(48):
		var a := randf() * TAU
		var p: Vector3
		if near_player:
			var d := randf_range(Balance.CAT_MIN_PLAYER_DISTANCE, Balance.cat_spawn_max_player_distance())
			p = player_at + Vector3(cos(a) * d, 0.0, sin(a) * d)
		else:
			var r := randf_range(Balance.CAT_MIN_PIT_DISTANCE, World.layout.world_radius - 2.0)
			p = Vector3(cos(a) * r, 0.0, sin(a) * r)
		p.y = 0.0
		if Vector2(p.x, p.z).length() < Balance.CAT_MIN_PIT_DISTANCE:
			continue
		if not World.is_inside(p, 2.0) or not World.is_free(p, 0.7):
			continue
		return p
	return spot
