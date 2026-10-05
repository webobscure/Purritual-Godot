extends Node3D
## Floating damage numbers. Listens on the event bus, so nothing has to know it exists.

func _ready() -> void:
	Events.damage_number.connect(_spawn)

func _spawn(world_position: Vector3, amount: int, colour: Color) -> void:
	var label := Label3D.new()
	label.text = str(amount)
	label.font_size = 64
	label.pixel_size = 0.006
	label.modulate = colour
	label.outline_size = 12
	label.outline_modulate = Color(0, 0, 0, 0.85)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	add_child(label)
	label.global_position = world_position + Vector3(randf_range(-0.3, 0.3), 0, randf_range(-0.3, 0.3))

	var seconds := Balance.DAMAGE_NUMBER_MS / 1000.0
	var tween := label.create_tween()
	tween.set_parallel(true)
	tween.tween_property(label, "global_position:y", label.global_position.y + 1.3, seconds)
	tween.tween_property(label, "modulate:a", 0.0, seconds).set_delay(seconds * 0.45)
	tween.chain().tween_callback(label.queue_free)
