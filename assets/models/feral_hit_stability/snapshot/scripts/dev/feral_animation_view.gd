class_name FeralAnimationView
extends Node3D
## D13-B art-only wrapper. No gameplay actor, collisions, damage, or AI.
const MODEL := preload("res://assets/models/feral_animation/export/feral_d13b.glb")
const CLIPS: Array[StringName] = [&"idle", &"walk", &"run", &"attack", &"hit", &"death"]
const SPEED := {&"walk": 0.19736842105263155, &"run": 1.3953488372093024}
var model: Node3D
var player: AnimationPlayer
var skeleton: Skeleton3D
var clip: StringName = &"idle"
var elapsed := 0.0
var frozen := false
var manual := false
var travel := true
var origin := Vector3.ZERO

func _ready() -> void:
	model = MODEL.instantiate()
	model.rotation.y = PI
	add_child(model)
	player = model.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	skeleton = model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		# Imported rest AABBs miss the lunge and sideways collapse.
		m.custom_aabb = AABB(Vector3(-1.5, -0.3, -2), Vector3(3, 2, 4))
		for s in m.mesh.get_surface_count():
			var src := m.mesh.surface_get_material(s)
			var role := src.resource_name.trim_prefix("FR_")
			m.set_surface_override_material(s, EnemyConceptView.material_for(role))
	for c in CLIPS:
		var anim := player.get_animation(c)
		anim.loop_mode = Animation.LOOP_LINEAR if c in [&"idle", &"walk", &"run"] else Animation.LOOP_NONE
	origin = position
	play_clip(clip, 0.0)

func play_clip(next: StringName, blend := 0.12) -> void:
	clip = next
	elapsed = 0.0
	# Locomotion position is retained across transitions; the preview controls resets.
	origin = position
	player.play(clip, blend)
	player.advance(0.0)

func sample(seconds: float) -> void:
	elapsed = seconds
	var duration := player.get_animation(clip).length
	var t := fposmod(seconds, duration) if clip in [&"idle", &"walk", &"run"] else minf(seconds, duration)
	player.seek(t, true)
	if travel:
		position = origin + basis * Vector3(0, 0, -float(SPEED.get(clip, 0.0)) * seconds)

func _process(delta: float) -> void:
	if manual or frozen:
		return
	elapsed += delta
	if travel:
		position = origin + basis * Vector3(0, 0, -float(SPEED.get(clip, 0.0)) * elapsed)

func set_frozen(value: bool) -> void:
	frozen = value
	player.speed_scale = 0.0 if value else 1.0
