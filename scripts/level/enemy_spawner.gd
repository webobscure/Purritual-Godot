class_name EnemySpawner
extends Node3D
## Puts enemies into the world and takes them out. No timers and no waves: today it is the
## debug keys' and the tests' (a WaveDirector will call the same spawn()); in RUN nothing
## spawns on its own, and SLICE never has enemies.
##
## It keeps the level's sequence safe whoever spawned them: when the ritual completes every
## enemy is drawn into the pit (Enemy.pull_into) and gone before the summon — within
## pull_max_s(), after which any straggler is simply removed, so nothing can hold the summon
## up — and when the run is lost they are frozen where they stand.

const ENEMY := preload("res://scenes/entities/enemy.tscn")
## Debug and test placement: a ring this far from the player, on free ground.
const RING_MIN := 8.0
const RING_MAX := 12.0
## Every pull is over well inside RITUAL_COMPLETE's hold, so the summon starts on time.
static func pull_max_s() -> float:
	return (Balance.RITUAL_COMPLETE_HOLD_MS - 250.0) / 1000.0

func _ready() -> void:
	add_to_group("enemy_spawner")
	Events.level_state_changed.connect(_on_level_state)

func spawn(definition: EnemyDefinition, at: Vector3, xp_override: int = -1, natural_wave := false) -> Enemy:
	var enemy: Enemy = ENEMY.instantiate()
	enemy.definition = definition
	enemy.xp_value_override = xp_override
	enemy.wave_loot_run = RunState.run_number if natural_wave else -1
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

## One enemy out of the world, without a reward.
func remove(e: Node) -> void:
	if e.has_method("release_cat"):
		e.release_cat()                 # a thief never takes its cat out of the world with it
	e.remove_from_group("enemies")
	e.queue_free()

## Every enemy out of the world at once — those being drawn into the pit too — without
## rewards.
func clear() -> void:
	for e in alive():
		remove(e)
	for e in get_tree().get_nodes_in_group("enemies_leaving"):
		e.remove_from_group("enemies_leaving")
		e.queue_free()

## The ritual is complete: every enemy is drawn into the pit, nearer ones sooner, all
## within pull_max_s(); then anything left is removed.
func pull_all_into(at: Vector3) -> void:
	for e in alive():
		var d: float = e.global_position.distance_to(at)
		e.pull_into(at, clampf(0.45 + d / 22.0, 0.45, pull_max_s()))
	get_tree().create_timer(pull_max_s() + 0.05, false, true).timeout.connect(clear)   # on physics ticks

func freeze_all() -> void:
	for e in alive():
		e.set_active(false)

func _on_level_state(state_name: String) -> void:
	match state_name:
		"RITUAL_COMPLETE":
			var pit := get_tree().get_first_node_in_group("ritual_pit") as Node3D
			pull_all_into(pit.global_position + Vector3.DOWN * 0.6 if pit != null else Vector3.ZERO)
		"BOSS_SUMMON", "BOSS_FIGHT", "VICTORY":
			clear()
		"DEFEAT":
			freeze_all()
