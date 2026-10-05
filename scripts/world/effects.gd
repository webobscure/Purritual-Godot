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

func _burst(at: Vector3, colour: Color, amount: int, speed: float, life: float) -> void:
	var p := GPUParticles3D.new()
	var mat := ParticleProcessMaterial.new()
	mat.direction = Vector3(0, 1, 0)
	mat.spread = 70.0
	mat.initial_velocity_min = speed * 0.4
	mat.initial_velocity_max = speed
	mat.gravity = Vector3(0, -6.0, 0)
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
	get_tree().create_timer(life + 0.6).timeout.connect(func() -> void:
		if is_instance_valid(p):
			p.queue_free())
