extends Node3D
## The Ritual Clearing.
##
## A dark enchanted forest clearing with a cute-occult ritual at its centre. Built from
## primitives because there are no environment models yet, but composed deliberately —
## the brief's bar is "presentable", not "default cubes".
##
## Everything here is scenery. The only value gameplay reads is `arena_radius`.

@export var arena_radius: float = 14.0

var _prop_roots: Array[Node3D] = []
var _particle_nodes: Array[GPUParticles3D] = []

func _ready() -> void:
	ViewModes.props_changed.connect(_set_props_visible)
	ViewModes.particles_changed.connect(_set_particles_enabled)
	_build_ground()
	_build_trees()
	_build_far_forest()
	_build_stones_and_ruins()
	_build_small_props()
	_build_bounds()

func _build_ground() -> void:
	var ground := Node3D.new()
	ground.name = "Ground"
	add_child(ground)

	var disc := Stylized.cylinder(arena_radius, arena_radius, 0.4, Palette.GROUND_BASE)
	Stylized.place(ground, disc, Vector3(0, -0.2, 0))

	# Trodden patches and lighter clumps. A single flat colour over a whole arena is what
	# makes a prototype look unfinished.
	for i in range(30):
		var angle := randf() * TAU
		var radius := sqrt(randf()) * (arena_radius - 1.0)
		var size := randf_range(1.1, 3.0)
		var shade := Palette.GROUND_PATCH_A.lerp(Palette.GROUND_PATCH_B, randf())
		Stylized.place(ground, Stylized.cylinder(size, size, 0.06, shade),
			Vector3(cos(angle) * radius, 0.01, sin(angle) * radius))

	# Boundary band: the ground lightens slightly in the last two metres before the wall.
	# It marks where the playable area ends without drawing a visible fence, and it is the
	# cue the player reads at the edge of the frame.
	for i in range(64):
		var a0 := TAU * float(i) / 64.0
		var patch := Stylized.cylinder(1.5, 1.5, 0.05, Palette.GROUND_PATCH_A.lerp(Palette.STONE, 0.35), 8)
		Stylized.place(ground, patch,
			Vector3(cos(a0) * (arena_radius - 1.1), 0.02, sin(a0) * (arena_radius - 1.1)))

	for i in range(70):
		var a := randf() * TAU
		var r := sqrt(randf()) * (arena_radius - 1.4)
		# Skip the pit apron so the ritual reads clean.
		if Vector2(cos(a) * r, sin(a) * r).length() < 5.4:
			continue
		Stylized.place(ground, Stylized.cone(randf_range(0.07, 0.15), randf_range(0.2, 0.45), Palette.GRASS),
			Vector3(cos(a) * r, 0.05, sin(a) * r), Vector3.ONE,
			Vector3(randf_range(-0.2, 0.2), randf() * TAU, randf_range(-0.2, 0.2)))

## A ring of dark trees just outside the play area: they frame the fight and give the
## camera enclosure without blocking the top-down read.
func _build_trees() -> void:
	var trees := Node3D.new()
	trees.name = "Trees"
	add_child(trees)
	_prop_roots.append(trees)
	var count := 26
	for i in range(count):
		var a := TAU * float(i) / float(count) + randf_range(-0.10, 0.10)
		var r := arena_radius + randf_range(1.2, 4.0)
		var h := randf_range(4.5, 8.0)
		var trunk := Stylized.cylinder(0.16, 0.30, h, Palette.BARK)
		Stylized.place(trees, trunk, Vector3(cos(a) * r, h * 0.5 - 0.2, sin(a) * r),
			Vector3.ONE, Vector3(randf_range(-0.05, 0.05), 0, randf_range(-0.05, 0.05)))
		# Canopy: three stacked cones, darkest at the bottom.
		for j in range(3):
			var t := float(j) / 2.0
			var cr := (1.5 - t * 0.55) * randf_range(0.9, 1.1)
			Stylized.place(trees, Stylized.cone(cr, 1.7, Palette.FOLIAGE.lerp(Color(0.04, 0.07, 0.06), 1.0 - t)),
				Vector3(cos(a) * r, h * 0.62 + float(j) * 0.95, sin(a) * r))

## A second, much darker treeline well beyond the play area.
##
## Purely to kill the black void: without it the arena ends and the frame becomes empty,
## which reads as a bug rather than as night. These are silhouettes — no lights, no
## collision, and they do not extend where the player can go, because ArenaBounds is
## unchanged.
func _build_far_forest() -> void:
	var far := Node3D.new()
	far.name = "FarForest"
	add_child(far)
	_prop_roots.append(far)

	# Two staggered rings, the outer one taller and darker, so the treeline has depth.
	for ring in range(2):
		var count := 34 + ring * 12
		var radius := arena_radius + 8.0 + float(ring) * 7.0
		var shade := Palette.FAR_FOREST.lerp(Color(0.018, 0.022, 0.036), float(ring))
		for i in range(count):
			var a := TAU * float(i) / float(count) + randf_range(-0.05, 0.05)
			var r := radius + randf_range(-1.6, 1.6)
			var h := randf_range(7.0, 13.0) + float(ring) * 3.0
			var pos := Vector3(cos(a) * r, 0.0, sin(a) * r)
			Stylized.place(far, Stylized.cylinder(0.18, 0.34, h * 0.45, shade, 6),
				pos + Vector3(0, h * 0.22, 0))
			# Two cones is enough at this distance; they are never seen up close.
			Stylized.place(far, Stylized.cone(randf_range(1.5, 2.4), h * 0.55, shade, 7),
				pos + Vector3(0, h * 0.52, 0))
			Stylized.place(far, Stylized.cone(randf_range(1.0, 1.7), h * 0.40, shade, 7),
				pos + Vector3(0, h * 0.78, 0))

func _build_stones_and_ruins() -> void:
	var props := Node3D.new()
	props.name = "Props"
	add_child(props)
	_prop_roots.append(props)

	# Standing stones.
	var count := 9
	for i in range(count):
		var a := TAU * float(i) / float(count) + 0.35
		var r := arena_radius - 1.4
		var h := randf_range(1.9, 3.2)
		Stylized.place(props, Stylized.box(Vector3(randf_range(0.5, 0.85), h, randf_range(0.45, 0.7)), Palette.STONE),
			Vector3(cos(a) * r, h * 0.5 - 0.1, sin(a) * r), Vector3.ONE,
			Vector3(randf_range(-0.06, 0.06), a + randf_range(-0.4, 0.4), randf_range(-0.07, 0.07)))
		# Candle at the base of every other stone, with a small warm light.
		if i % 2 == 0:
			var cx := cos(a) * (r - 1.0)
			var cz := sin(a) * (r - 1.0)
			Stylized.place(props, Stylized.cylinder(0.07, 0.09, 0.34, Palette.BONE), Vector3(cx, 0.17, cz))
			var flame := Stylized.sphere(0.055, Palette.CANDLE, 6, 8)
			flame.material_override = Stylized.emissive(Palette.CANDLE, 4.0)
			Stylized.place(props, flame, Vector3(cx, 0.40, cz))
			var light := OmniLight3D.new()
			light.light_color = Palette.CANDLE
			light.light_energy = 1.6
			light.omni_range = 3.8
			light.shadow_enabled = false
			props.add_child(light)
			light.position = Vector3(cx, 0.5, cz)

	# Broken columns — three, toppled, suggesting the clearing used to be something.
	for i in range(3):
		var a2 := TAU * float(i) / 3.0 + 1.1
		var r2 := arena_radius - 4.2
		var base := Vector3(cos(a2) * r2, 0.0, sin(a2) * r2)
		Stylized.place(props, Stylized.cylinder(0.42, 0.48, 1.6, Palette.STONE_LIGHT), base + Vector3(0, 0.8, 0))
		Stylized.place(props, Stylized.cylinder(0.38, 0.42, 1.1, Palette.STONE_LIGHT),
			base + Vector3(0.9, 0.35, 0.4), Vector3.ONE, Vector3(0, 0, PI * 0.5))
		Stylized.place(props, Stylized.box(Vector3(1.0, 0.18, 1.0), Palette.STONE), base + Vector3(0, 0.08, 0))

func _build_small_props() -> void:
	var props := get_node_or_null("Props")
	if props == null:
		return
	# Mushroom clusters, faintly glowing — the "cute" half of cute-occult.
	for i in range(12):
		var a := randf() * TAU
		var r := randf_range(6.0, arena_radius - 1.8)
		var centre := Vector3(cos(a) * r, 0.0, sin(a) * r)
		for j in range(randi_range(2, 4)):
			var off := Vector3(randf_range(-0.35, 0.35), 0, randf_range(-0.35, 0.35))
			var sh := randf_range(0.10, 0.22)
			Stylized.place(props, Stylized.cylinder(0.035, 0.045, sh, Palette.MUSHROOM_STEM), centre + off + Vector3(0, sh * 0.5, 0))
			var cap := Stylized.sphere(randf_range(0.075, 0.13), Palette.MUSHROOM_CAP, 8, 10)
			cap.material_override = Stylized.emissive(Palette.MUSHROOM_CAP, 0.6)
			Stylized.place(props, cap, centre + off + Vector3(0, sh + 0.02, 0), Vector3(1.0, 0.6, 1.0))

	# Scattered bones.
	for i in range(16):
		var a3 := randf() * TAU
		var r3 := randf_range(5.2, arena_radius - 2.0)
		Stylized.place(props, Stylized.capsule(0.05, randf_range(0.2, 0.42), Palette.BONE),
			Vector3(cos(a3) * r3, 0.06, sin(a3) * r3), Vector3.ONE, Vector3(PI * 0.5, randf() * TAU, 0))

	# Low ground mist: wide, slow, nearly flat. Sits under the props and gives the clearing
	# depth without hiding anything the player needs to see.
	var mist := GPUParticles3D.new()
	mist.name = "GroundMist"
	var mm := ParticleProcessMaterial.new()
	mm.direction = Vector3(1, 0, 0.3)
	mm.spread = 12.0
	mm.initial_velocity_min = 0.08
	mm.initial_velocity_max = 0.25
	mm.gravity = Vector3.ZERO
	mm.scale_min = 1.4
	mm.scale_max = 3.2
	mm.color = Color(0.42, 0.45, 0.62, 0.05)
	mm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	mm.emission_box_extents = Vector3(arena_radius, 0.15, arena_radius)
	mist.process_material = mm
	var mist_mesh := QuadMesh.new()
	mist_mesh.size = Vector2(2.2, 2.2)
	mist.draw_pass_1 = mist_mesh
	var mist_mat := StandardMaterial3D.new()
	mist_mat.albedo_color = Color(0.5, 0.55, 0.75, 0.05)
	mist_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mist_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mist_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mist_mat.vertex_color_use_as_albedo = true
	mist.material_override = mist_mat
	mist.amount = 26
	mist.lifetime = 14.0
	add_child(mist)
	mist.position = Vector3(0, 0.25, 0)
	_particle_nodes.append(mist)

	# Drifting motes over the whole clearing.
	var motes := GPUParticles3D.new()
	motes.name = "Motes"
	var mat := ParticleProcessMaterial.new()
	mat.direction = Vector3(0, 1, 0)
	mat.spread = 180.0
	mat.initial_velocity_min = 0.05
	mat.initial_velocity_max = 0.35
	mat.gravity = Vector3(0, 0.05, 0)
	mat.scale_min = 0.02
	mat.scale_max = 0.06
	mat.color = Palette.CANDLE
	mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	mat.emission_box_extents = Vector3(arena_radius, 3.0, arena_radius)
	motes.process_material = mat
	var mesh := SphereMesh.new()
	mesh.radius = 0.04
	mesh.height = 0.08
	mesh.radial_segments = 5
	mesh.rings = 3
	motes.draw_pass_1 = mesh
	motes.material_override = Stylized.emissive(Palette.CANDLE, 1.4)
	motes.amount = 110
	motes.lifetime = 9.0
	add_child(motes)
	motes.position = Vector3(0, 2.2, 0)
	_particle_nodes.append(motes)

func _set_props_visible(on: bool) -> void:
	for root in _prop_roots:
		if is_instance_valid(root):
			root.visible = on

func _set_particles_enabled(on: bool) -> void:
	for p in _particle_nodes:
		if is_instance_valid(p):
			p.emitting = on

func _build_bounds() -> void:
	var bounds := StaticBody3D.new()
	bounds.name = "ArenaBounds"
	add_child(bounds)
	# A ring of thin walls: cheaper and more predictable than a cylinder, and invisible.
	var segments := 22
	for i in range(segments):
		var a := TAU * float(i) / float(segments)
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(TAU * arena_radius / float(segments) + 0.4, 5.0, 0.5)
		shape.shape = box
		bounds.add_child(shape)
		shape.position = Vector3(cos(a) * (arena_radius + 0.2), 2.5, sin(a) * (arena_radius + 0.2))
		shape.rotation = Vector3(0, -a + PI * 0.5, 0)
