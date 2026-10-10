extends Node3D
## One-shot impact effects. Kept small and readable — the brief asks for enough feedback to
## judge feel, not a particle showcase.

func _ready() -> void:
	add_to_group("effects")

func paw_impact(at: Vector3) -> void:
	_burst(at, Color(1.0, 0.64, 0.26), 34, 3.2, 0.42)

func player_hit(at: Vector3) -> void:
	_burst(at, Color(1.0, 0.36, 0.34), 22, 2.6, 0.34)

func boss_hit(at: Vector3) -> void:
	_burst(at, Color(1.0, 0.86, 0.55), 14, 2.0, 0.26)

## A soft puff, where a cat blinked out and where it came back: legible, not a flash.
func puff(at: Vector3, colour: Color) -> void:
	_burst(at, colour, 18, 1.4, 0.45, 0.4)

func _burst(at: Vector3, colour: Color, amount: int, speed: float, life: float, gravity: float = -6.0) -> void:
	var p := GPUParticles3D.new()
	var mat := ParticleProcessMaterial.new()
	mat.direction = Vector3(0, 1, 0)
	mat.spread = 70.0
	mat.initial_velocity_min = speed * 0.4
	mat.initial_velocity_max = speed
	mat.gravity = Vector3(0, gravity, 0)
	mat.scale_min = 0.04
	mat.scale_max = 0.13
	mat.color = colour
	p.process_material = mat
	var mesh := SphereMesh.new()
	mesh.radius = 0.07
	mesh.height = 0.14
	mesh.radial_segments = 6
	mesh.rings = 4
	p.draw_pass_1 = mesh
	p.material_override = Stylized.emissive(colour, 2.6)
	p.amount = amount
	p.lifetime = life
	p.one_shot = true
	p.explosiveness = 0.92
	add_child(p)
	p.global_position = at
	p.emitting = true
	# Self-cleaning, so a long fight does not accumulate hundreds of dead emitters.
	# Game time, not wall time: a pause holds the puff and its clean-up together.
	get_tree().create_timer(life + 0.6, false).timeout.connect(p.queue_free)
