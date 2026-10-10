class_name EnemySpawner
extends Node3D
## Puts enemies into the world and takes them out. No timers and no waves: today it is the
## debug keys' and the tests' (a WaveDirector will call the same spawn()); in RUN nothing
## spawns on its own, and SLICE never has enemies.
##
## It keeps the level's sequence safe whoever spawned them: enemies are gone before the
## ritual completes into the summon (for now simply removed; drawn into the pit later),
## and frozen where they stand when the run is lost.

const ENEMY := preload("res://scenes/entities/enemy.tscn")
## Debug and test placement: a ring this far from the player, on free ground.
const RING_MIN := 8.0
const RING_MAX := 12.0

func _ready() -> void:
	add_to_group("enemy_spawner")
	Events.level_state_changed.connect(_on_level_state)

func spawn(definition: EnemyDefinition, at: Vector3) -> Enemy:
	var enemy: Enemy = ENEMY.instantiate()
	enemy.definition = definition
	enemy.serial = RunState.next_serial(&"enemy")
	get_tree().current_scene.add_child(enemy)
	enemy.global_position = Vector3(at.x, 0.0, at.z)
	Events.enemy_spawned.emit(enemy)
	return enemy

## `count` enemies round the player, each on free ground inside the world.
func spawn_group(definition: EnemyDefinition, count: int) -> Array[Enemy]:
	var out: Array[Enemy] = []
	var player := get_tree().get_first_node_in_group("player") as Node3D
	var centre := player.global_position if player != null else Vector3.ZERO
	var rng := RunState.rng(RunState.STREAM_ENEMIES)
	for i in count:
		out.append(spawn(definition, _free_point(centre, rng)))
	return out

func _free_point(centre: Vector3, rng: RandomNumberGenerator) -> Vector3:
	var radius := definition_radius()
	for attempt in 32:
		var a := rng.randf() * TAU
		var d := rng.randf_range(RING_MIN, RING_MAX)
		var p := centre + Vector3(cos(a) * d, 0.0, sin(a) * d)
		if World.is_inside(p, 1.5) and World.is_free(p, radius):
			return p
	return World.contain(centre + Vector3(RING_MIN, 0.0, 0.0), 1.5)

func definition_radius() -> float:
	return EnemyRegistry.get_enemy(EnemyRegistry.SHADOW_CREATURE).body_radius() + 0.2

func alive() -> Array:
	return get_tree().get_nodes_in_group("enemies")

func alive_count() -> int:
	return alive().size()

## Every enemy out of the world at once, without rewards.
func clear() -> void:
	for e in alive():
		e.remove_from_group("enemies")
		e.queue_free()

func freeze_all() -> void:
	for e in alive():
		e.set_active(false)

func _on_level_state(state_name: String) -> void:
	match state_name:
		"RITUAL_COMPLETE", "BOSS_SUMMON", "BOSS_FIGHT", "VICTORY":
			clear()
		"DEFEAT":
			freeze_all()
