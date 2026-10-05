extends Node3D
## The Ritual Pit: the visual centre of the arena and the only scoring object in the slice.
##
## Owns the energy total. A cat that lands inside is consumed exactly once — the guard
## lives on the cat (`consume()` flips a one-way flag), so even if two frames of overlap
## fire, the second is refused.

signal energy_changed(energy: int, target: int)

@export var pit_radius: float = 1.84
@export var target_energy: int = 30

var energy: int = 0
var _stage: int = 0
var _accepting: bool = true
var _rings: Array[MeshInstance3D] = []
var _runes: Array[MeshInstance3D] = []
var _core: MeshInstance3D
var _core_material: StandardMaterial3D
var _pit_light: OmniLight3D
var _embers: GPUParticles3D
var _column: GPUParticles3D
var _pulse: float = 0.0
var _intensity: float = 1.0
var _summoning: bool = false
var _summon_t: float = 0.0
var _rune_materials: Array[StandardMaterial3D] = []
var _inrush: GPUParticles3D

func _ready() -> void:
	add_to_group("ritual_pit")
	pit_radius = Balance.pit_radius()
	target_energy = Balance.RITUAL_TARGET
	_build()
	_apply_stage_visuals(0.0)

func _physics_process(_delta: float) -> void:
	if not _accepting:
		return
	# Cats are checked by proximity rather than an Area3D so a fast ballistic cat cannot
	# tunnel through the trigger between physics frames.
	for cat in get_tree().get_nodes_in_group("cats"):
		if not (cat is Node3D):
			continue
		var c := cat as Node3D
		if not c.has_method("is_thrown") or not c.is_thrown():
			continue
		var flat := c.global_position - global_position
		flat.y = 0.0
		if flat.length() <= pit_radius and c.global_position.y <= 1.6:
			_swallow(c)

func _swallow(cat: Node3D) -> void:
	if not cat.has_method("consume") or not cat.consume():
		return
	var value: int = cat.energy_value if "energy_value" in cat else Balance.ENERGY_PER_COMMON_CAT
	_sacrifice_effect(cat.global_position)
	add_energy(value)
	Events.cat_sacrificed.emit(cat, value)
	cat.queue_free()

func add_energy(amount: int) -> void:
	if not _accepting:
		return
	energy = mini(target_energy, energy + amount)
	energy_changed.emit(energy, target_energy)
	Events.ritual_energy_changed.emit(energy, target_energy)
	_check_stage()
	if energy >= target_energy:
		_accepting = false
		Events.ritual_complete.emit()

## Drives the pit through the summon. `t` runs 0..1 across the cinematic.
##
## The pit is the hero object of the scene, so the summon is expressed here rather than in
## the level flow: rings spin up, the core floods, and particles reverse direction to be
## drawn inward before the boss erupts.
func set_summon_progress(t: float) -> void:
	_summoning = true
	_summon_t = clampf(t, 0.0, 1.0)
	var e := _summon_t
	if _pit_light != null:
		_pit_light.light_energy = 14.0 + e * 42.0
		_pit_light.omni_range = 18.0 + e * 14.0
		_pit_light.light_color = Palette.RITUAL_CHARGED.lerp(Palette.MAGIC_VIOLET, e * 0.55)
	if _core_material != null:
		_core_material.emission_energy_multiplier = 2.6 + e * 9.0
	for mat in _rune_materials:
		mat.emission_energy_multiplier = 2.4 + e * 6.0
	if _column != null:
		_column.emitting = true
		var pm := _column.process_material as ParticleProcessMaterial
		if pm != null:
			# Particles are pulled toward the centre as the god comes up.
			pm.gravity = Vector3(0, 1.2 + e * 16.0, 0)
			pm.radial_accel_min = -18.0 * e
			pm.radial_accel_max = -6.0 * e
	if _inrush != null:
		_inrush.emitting = e > 0.12

func summon_finished() -> void:
	_summoning = false
	if _inrush != null:
		_inrush.emitting = false
	if _column != null:
		var pm := _column.process_material as ParticleProcessMaterial
		if pm != null:
			pm.radial_accel_min = 0.0
			pm.radial_accel_max = 0.0

func fraction() -> float:
	return 0.0 if target_energy <= 0 else clampf(float(energy) / float(target_energy), 0.0, 1.0)

func set_accepting(on: bool) -> void:
	_accepting = on

func _check_stage() -> void:
	var f := fraction()
	for i in range(Balance.RITUAL_STAGES.size()):
		if f >= Balance.RITUAL_STAGES[i] and _stage <= i:
			_stage = i + 1
			Events.ritual_stage_reached.emit(_stage)
			Events.camera_shake.emit(0.2 + 0.18 * float(_stage))
	_apply_stage_visuals(f)

## Escalation: runes light in groups, glow and particles rise with progress.
func _apply_stage_visuals(f: float) -> void:
	if _summoning:
		return
	_intensity = 1.0 + f * 3.0
	if _pit_light != null:
		_pit_light.light_energy = 7.5 + f * 10.5
		_pit_light.light_color = Palette.RITUAL_WARM.lerp(Palette.RITUAL_CHARGED, f)
	if _embers != null:
		_embers.amount = int(60 + f * 150.0)
	if _core_material != null:
		_core_material.emission_energy_multiplier = 0.25 + f * 2.4
	var lit := int(round(f * float(_runes.size())))
	for i in range(_runes.size()):
		var mat := _runes[i].material_override as StandardMaterial3D
		if mat == null:
			continue
		mat.emission_energy_multiplier = 2.4 if i < lit else 0.15
	for i in range(_rings.size()):
		var rmat := _rings[i].material_override as StandardMaterial3D
		if rmat != null:
			rmat.emission_energy_multiplier = 0.8 + f * 2.6
	if _column != null:
		_column.emitting = f >= 1.0

func _process(delta: float) -> void:
	_pulse += delta
	# Slow counter-rotation on the rings: cheap, and it stops the pit reading as a static
	# black circle without needing a shader.
	var spin_boost := 1.0 + _summon_t * 14.0 if _summoning else 1.0
	for i in range(_rings.size()):
		var dir := 1.0 if i % 2 == 0 else -1.0
		_rings[i].rotation.y += delta * 0.12 * dir * _intensity * spin_boost
	if _core_material != null and not _summoning:
		var f := fraction()
		var beat := 0.5 + 0.5 * sin(_pulse * (1.4 + f * 3.0))
		_core_material.emission_energy_multiplier = (0.25 + f * 2.4) * (0.75 + 0.25 * beat)

# --- construction -----------------------------------------------------------------------

func _build() -> void:
	# The hole: a deep dark well, several stacked rings so it reads as having depth rather
	# than being a black disc painted on the ground.
	var depth := 3.2
	for i in range(5):
		var t := float(i) / 4.0
		var r := pit_radius * (1.0 - t * 0.45)
		var shade := Palette.RITUAL_DEEP.lerp(Color(0.10, 0.05, 0.06), 1.0 - t)
		var ring := Stylized.cylinder(r, r * 0.92, depth / 5.0, shade)
		Stylized.place(self, ring, Vector3(0, -0.25 - t * (depth / 5.0), 0))

	# The glowing core at the bottom.
	_core = Stylized.cylinder(pit_radius * 0.55, pit_radius * 0.55, 0.05, Palette.RITUAL_WARM)
	# Pulsed every frame, so it cannot be shared.
	_core_material = Stylized.unique_emissive(Palette.RITUAL_WARM, 0.3)
	_core.material_override = _core_material
	Stylized.place(self, _core, Vector3(0, -depth * 0.75, 0))

	# Rim stones.
	for i in range(14):
		var a := TAU * float(i) / 14.0
		var stone := Stylized.box(
			Vector3(randf_range(0.30, 0.48), randf_range(0.34, 0.60), randf_range(0.30, 0.48)),
			Palette.STONE)
		Stylized.place(self, stone,
			Vector3(cos(a) * (pit_radius + 0.38), 0.12, sin(a) * (pit_radius + 0.38)),
			Vector3.ONE, Vector3(0, a + randf_range(-0.3, 0.3), randf_range(-0.12, 0.12)))

	# Concentric rings, counter-rotating.
	for i in range(3):
		var rr := pit_radius + 1.25 + float(i) * 1.15
		var ring_mesh := Stylized.torus(rr - 0.06, rr + 0.06, Palette.RITUAL_WARM, 1.0)
		# Each ring brightens independently with ritual progress.
		var rmat := Stylized.unique_emissive(Palette.RITUAL_WARM, 1.0)
		rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		rmat.albedo_color.a = 0.55 - float(i) * 0.12
		ring_mesh.material_override = rmat
		Stylized.place(self, ring_mesh, Vector3(0, 0.03 + float(i) * 0.01, 0), Vector3.ONE, Vector3(PI * 0.5, 0, 0))
		_rings.append(ring_mesh)

	# Rune marks that light up as the ritual fills.
	for i in range(12):
		var a2 := TAU * float(i) / 12.0 + 0.16
		var r2 := pit_radius + 3.7
		var rune := Stylized.box(Vector3(0.16, 0.02, 0.70), Palette.RITUAL_RUNE)
		# Runes light in groups as energy rises, so each needs its own material.
		var rune_mat := Stylized.unique_emissive(Palette.RITUAL_RUNE, 0.15)
		rune.material_override = rune_mat
		_rune_materials.append(rune_mat)
		Stylized.place(self, rune, Vector3(cos(a2) * r2, 0.04, sin(a2) * r2), Vector3.ONE, Vector3(0, -a2, 0))
		_runes.append(rune)

	# Warm key light rising out of the hole.
	_pit_light = OmniLight3D.new()
	_pit_light.light_color = Palette.RITUAL_WARM
	# Raised alongside the scene's new ambient and fill so the pit keeps its lead as the
	# brightest object on screen — point 7 of the readability pass.
	_pit_light.light_energy = 7.5
	_pit_light.omni_range = 19.0
	_pit_light.shadow_enabled = true
	add_child(_pit_light)
	_pit_light.position = Vector3(0, 1.0, 0)

	_embers = _make_particles(Palette.RITUAL_WARM, 60, 3.4, pit_radius * 0.8, 2.1, 0.35)
	add_child(_embers)
	_embers.position = Vector3(0, 0.3, 0)
	_embers.emitting = true

	# The column only runs when the ritual is full.
	_column = _make_particles(Palette.RITUAL_CHARGED, 160, 2.2, pit_radius * 0.5, 9.0, 1.2)
	add_child(_column)
	_column.position = Vector3(0, 0.4, 0)
	_column.emitting = false

	# Wide ring of motes that rush inward during the summon.
	_inrush = _make_particles(Palette.MAGIC_VIOLET, 140, 1.6, 9.0, 1.2, 0.6)
	var ipm := _inrush.process_material as ParticleProcessMaterial
	ipm.radial_accel_min = -14.0
	ipm.radial_accel_max = -22.0
	ipm.spread = 6.0
	add_child(_inrush)
	_inrush.position = Vector3(0, 0.6, 0)
	_inrush.emitting = false

func _make_particles(colour: Color, amount: int, life: float, radius: float,
		speed: float, gravity_up: float) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	var mat := ParticleProcessMaterial.new()
	mat.direction = Vector3(0, 1, 0)
	mat.spread = 18.0
	mat.initial_velocity_min = speed * 0.35
	mat.initial_velocity_max = speed
	mat.gravity = Vector3(0, gravity_up, 0)
	mat.scale_min = 0.03
	mat.scale_max = 0.10
	mat.color = colour
	mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	mat.emission_sphere_radius = radius
	p.process_material = mat
	var mesh := SphereMesh.new()
	mesh.radius = 0.05
	mesh.height = 0.1
	mesh.radial_segments = 6
	mesh.rings = 4
	p.draw_pass_1 = mesh
	p.material_override = Stylized.emissive(colour, 3.0)
	p.amount = amount
	p.lifetime = life
	return p

## Stylized, bloodless: a meow, a flash, an expanding ring, sparks, and the cat is gone.
func _sacrifice_effect(at: Vector3) -> void:
	AudioManager.play("cat_meow")
	Events.camera_shake.emit(0.30)
	Events.hit_stop.emit(Balance.HIT_STOP_SMALL_MS)

	# An expanding ring of light on the ground — the clearest "that counted" signal.
	var ring := Stylized.torus(pit_radius * 0.5, pit_radius * 0.62, Palette.RITUAL_CHARGED, 4.0)
	var ring_mat := Stylized.unique_emissive(Palette.RITUAL_CHARGED, 4.0)
	ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring.material_override = ring_mat
	add_child(ring)
	ring.position = Vector3(0, 0.12, 0)
	ring.rotation = Vector3(PI * 0.5, 0, 0)
	var rt := ring.create_tween()
	rt.set_parallel(true)
	rt.tween_property(ring, "scale", Vector3(3.4, 3.4, 3.4), 0.55).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	rt.tween_property(ring_mat, "albedo_color:a", 0.0, 0.55)
	rt.chain().tween_callback(ring.queue_free)
	var burst := _make_particles(Palette.RITUAL_CHARGED, 70, 0.8, 0.5, 6.0, -2.0)
	burst.one_shot = true
	burst.explosiveness = 0.95
	add_child(burst)
	burst.global_position = at
	burst.emitting = true
	get_tree().create_timer(1.6).timeout.connect(func() -> void:
		if is_instance_valid(burst): burst.queue_free())

	var flash := OmniLight3D.new()
	flash.light_color = Palette.RITUAL_CHARGED
	flash.light_energy = 14.0
	flash.omni_range = 9.0
	add_child(flash)
	flash.global_position = at
	var tween := flash.create_tween()
	tween.tween_property(flash, "light_energy", 0.0, 0.45)
	tween.tween_callback(flash.queue_free)
