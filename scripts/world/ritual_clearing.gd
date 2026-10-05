extends Node3D
## Wires the slice together and owns nothing else.
##
## The level's sequencing lives in LevelFlow, scoring in RitualPit, population in
## CatSpawner. This script only creates them, hands them to each other once, and fades in.

const PLAYER := preload("res://scenes/entities/player.tscn")

@export var arena_radius: float = 14.0

@onready var camera_rig: Node3D = $CameraRig
@onready var arena: Node3D = $Arena
@onready var pit: Node3D = $RitualPit
@onready var spawner: Node3D = $CatSpawner
@onready var flow: Node = $LevelFlow
@onready var debug_overlay: CanvasLayer = $DebugOverlay
@onready var fade: ColorRect = $Fade/Rect

var player: Node3D
var _moon_energy: float = 0.7
var _fill_energy: float = 0.34
var _ambient_energy: float = 0.55

func _ready() -> void:
	randomize()
	_moon_energy = ($Lighting/Moonlight as DirectionalLight3D).light_energy
	_fill_energy = ($Lighting/Fill as DirectionalLight3D).light_energy
	_ambient_energy = ($WorldEnvironment as WorldEnvironment).environment.ambient_light_energy
	arena.arena_radius = arena_radius
	spawner.arena_radius = arena_radius

	player = PLAYER.instantiate()
	add_child(player)
	player.global_position = Vector3(0, 0, 7.5)

	camera_rig.bind_pit(pit)
	camera_rig.set_target(player)
	flow.bind(pit, spawner, player)
	debug_overlay.bind(flow, pit)

	Events.boss_defeated.connect(_on_victory)
	ViewModes.lighting_changed.connect(_set_lighting)
	Events.world_dim.connect(_apply_world_dim)
	ViewModes.simplified_changed.connect(_set_simplified)

	# Intro fade-in.
	fade.color = Color(0, 0, 0, 1)
	var tween := create_tween()
	tween.tween_property(fade, "color:a", 0.0, Balance.INTRO_MS / 1000.0)

## Dims everything except the pit, so the summon can make the pit the only light source.
func _apply_world_dim(factor: float) -> void:
	if not ViewModes.lighting:
		return
	var moon := $Lighting/Moonlight as DirectionalLight3D
	moon.light_energy = _moon_energy * factor
	var fill := $Lighting/Fill as DirectionalLight3D
	fill.light_energy = _fill_energy * factor
	var env := ($WorldEnvironment as WorldEnvironment).environment
	env.ambient_light_energy = _ambient_energy * factor

## Lighting off falls back to flat ambient, so shapes can be judged without the mood.
func _set_lighting(on: bool) -> void:
	var lighting := $Lighting as Node3D
	lighting.visible = on
	var env := ($WorldEnvironment as WorldEnvironment).environment
	env.ambient_light_energy = 0.55 if on else 2.2
	env.fog_enabled = on
	env.glow_enabled = on

## Simplified presentation strips decoration and effects in one keypress, so the
## gameplay-critical shapes can be compared against the dressed scene.
func _set_simplified(on: bool) -> void:
	ViewModes.props = not on
	ViewModes.props_changed.emit(not on)
	ViewModes.particles = not on
	ViewModes.particles_changed.emit(not on)

## The kitten: the actual punchline. It climbs out of the pit once the god is gone.
func _on_victory() -> void:
	var kitten := preload("res://scenes/entities/cat.tscn").instantiate()
	add_child(kitten)
	kitten.global_position = Vector3(0, -1.0, 0)
	kitten.scale = Vector3(0.62, 0.62, 0.62)
	kitten.arena_radius = arena_radius
	# It rises out of the hole, then behaves like any other cat.
	var tween := create_tween()
	tween.tween_interval(Balance.VICTORY_BEAT_MS / 1000.0 * 2.0)
	tween.tween_property(kitten, "global_position:y", 0.0, 1.1).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_callback(func() -> void: AudioManager.play("cat_meow"))
