extends Node3D
## The Ritual Clearing.
##
## A dark enchanted forest clearing with a cute-occult ritual at its centre. Built from
## primitives because there are no environment models yet, but composed deliberately —
## the brief's bar is "presentable", not "default cubes".
##
## Everything here is scenery. The only value gameplay reads is `arena_radius`.
##
## Since the world grew past the clearing, the clearing no longer owns the far treeline or
## the walls — WorldBuilder builds those at the world's edge — and its ring of trees opens
## where the paths lead out. Its random placement now comes from the world's seed, so one
## seed is one clearing as well. Things lying on the ground cast no shadow: those shadows
## could not be seen, and each was a draw in every shadow pass.

const LANDFORMS := preload("res://scripts/world/pilgrim_landforms.gd")
const SOIL_GRAIN := preload("res://assets/environment/pilgrim/arena_chalk.png")
const StaticDecor := preload("res://scripts/presentation/static_decor_batch.gd")

@export var arena_radius: float = 14.0

var _prop_roots: Array[Node3D] = []
var _rng: RandomNumberGenerator
var _particle_nodes: Array[GPUParticles3D] = []
## Groups preserve whole tiny mushroom clusters, not disconnected stems/caps.
## The grass/bones/ornamental mushrooms are purely visual; landmark props stay.
var _micro_groups: Array = []

func _ready() -> void:
	_rng = World.layout.rng_for("clearing")
	ViewModes.props_changed.connect(_set_props_visible)
	ViewModes.particles_changed.connect(_set_particles_enabled)
	_build_ground()
	_no_shadows(get_node("Ground"))
	_build_trees()
	_build_stones_and_ruins()
	_build_small_props()
	# Authored noninteractive render roots only; keep lights/particles,
	# distinct resources and each parent's visibility policy intact.
	for scenery_name in ["Ground","Trees","Props"]:
		StaticDecor.compact(get_node_or_null(scenery_name))
	Accessibility.graphics_changed.connect(_sync_graphics)
	_sync_graphics()

## Only the experimental map: keep the actual four path mouths and rune seals
## legible from the camera, not buried in the older clearing's decorative
## ring of stones. No collider, radius, or original-map prop is changed.
func _trial_entrance(at: Vector2, width: float) -> bool:
	if not World.layout.route_variant:
		return false
	for path in World.layout.paths:
		var points: PackedVector2Array = path["points"]
		var direction := points[0].normalized()
		if WorldLayout._segment_distance(at, direction * 8.5, points[0] + direction * 1.4) < width:
			return true
	return false

func _build_ground() -> void:
	var ground := Node3D.new()
	ground.name = "Ground"
	add_child(ground)

	var disc := Stylized.cylinder(arena_radius, arena_radius, 0.4, Palette.GROUND_BASE)
	if World.layout.expanded_run: disc.material_override=LANDFORMS.arena_soil(Palette.GROUND_BASE,SOIL_GRAIN)
	Stylized.place(ground, disc, Vector3(0, -0.2, 0))

	# Trodden patches and lighter clumps. A single flat colour over a whole arena is what
	# makes a prototype look unfinished.
	var inner_caps: Array[MeshInstance3D] = []
	for i in range(30):
		var angle := _rng.randf() * TAU
		var radius := sqrt(_rng.randf()) * (arena_radius - 1.0)
		var size := _rng.randf_range(1.1, 3.0)
		var shade := Palette.GROUND_PATCH_A.lerp(Palette.GROUND_PATCH_B, _rng.randf())
		var patch := Stylized.cylinder(size, size, 0.06, shade)
		if World.layout.expanded_run: patch.material_override=LANDFORMS.arena_soil(shade,SOIL_GRAIN)
		Stylized.place(ground, patch, Vector3(cos(angle) * radius, 0.0, sin(angle) * radius))
		inner_caps.append(patch)
	_separate_ground_caps(inner_caps, 0.005, 0.019)

	# Boundary band: the ground lightens slightly in the last two metres before the wall.
	# It marks where the playable area ends without drawing a visible fence, and it is the
	# cue the player reads at the edge of the frame.
	var rim_caps: Array[MeshInstance3D] = []
	for i in range(64):
		var a0 := TAU * float(i) / 64.0
		var rim_shade:=Palette.GROUND_PATCH_A.lerp(Palette.STONE,.35)
		var patch := Stylized.cylinder(1.5, 1.5, 0.05, rim_shade, 8)
		if World.layout.expanded_run: patch.material_override=LANDFORMS.arena_soil(rim_shade,SOIL_GRAIN)
		Stylized.place(ground, patch,
			Vector3(cos(a0) * (arena_radius - 1.1), 0.0, sin(a0) * (arena_radius - 1.1)))
		rim_caps.append(patch)
	_separate_ground_caps(rim_caps, 0.021, 0.029)

	for i in range(70):
		var a := _rng.randf() * TAU
		var r := sqrt(_rng.randf()) * (arena_radius - 1.4)
		# The optional route trial keeps the waymarks clear of little scenery.
		if _trial_entrance(Vector2(cos(a) * r, sin(a) * r), 1.2):
			continue
		# Skip the pit apron so the ritual reads clean.
		if Vector2(cos(a) * r, sin(a) * r).length() < 5.4:
			continue
		Stylized.place(ground, Stylized.cone(_rng.randf_range(0.07, 0.15), _rng.randf_range(0.2, 0.45) * .44, Palette.GRASS),
			Vector3(cos(a) * r, 0.05, sin(a) * r), Vector3.ONE,
			Vector3(_rng.randf_range(-0.2, 0.2), _rng.randf() * TAU, _rng.randf_range(-0.2, 0.2)))
		_register_micro(ground,ground.get_child_count()-1)

## Give intersecting opaque caps a stable depth order without changing their
## footprints, materials, RNG stream or the physical gameplay floor.
## Disjoint caps reuse a layer. Keeping the rim above the interior also avoids
## fighting where these two families meet. The lowest path stone at an exit
## tops out at .032 m (min scale .8); even the highest rim stays below it,
## the flat ritual runes (.050 m), and the combat warnings.
func _separate_ground_caps(caps: Array[MeshInstance3D], low: float, high: float) -> void:
	var layers: Array[PackedVector3Array] = []
	var assignment := PackedInt32Array()
	for cap in caps:
		var mesh := cap.mesh as CylinderMesh
		var disc := Vector3(cap.position.x, cap.position.z, mesh.top_radius)
		var layer := 0
		while layer < layers.size():
			var clear := true
			for other in layers[layer]:
				var radius := disc.z + other.z
				if Vector2(disc.x - other.x, disc.y - other.y).length_squared() <= radius * radius:
					clear = false
					break
			if clear:
				break
			layer += 1
		if layer == layers.size():
			layers.append(PackedVector3Array())
		layers[layer].append(disc)
		assignment.append(layer)
	var step := (high - low) / maxi(1, layers.size() - 1)
	for i in caps.size():
		var cap := caps[i]
		var mesh := cap.mesh as CylinderMesh
		cap.position.y = high - assignment[i] * step - mesh.height * 0.5

## A ring of dark trees just outside the play area: they frame the fight and give the
## camera enclosure without blocking the top-down read.
func _build_trees() -> void:
	var trees := Node3D.new()
	trees.name = "Trees"
	add_child(trees)
	_prop_roots.append(trees)
	var count := 26
	for i in range(count):
		var a := TAU * float(i) / float(count) + _rng.randf_range(-0.10, 0.10)
		var r := arena_radius + _rng.randf_range(1.2, 4.0)
		var h := _rng.randf_range(4.5, 8.0)
		if World.layout.path_distance_xz(Vector2(cos(a) * r, sin(a) * r)) < World.layout.path_width * 0.5 + 1.2:
			continue    # the way out to a zone
		var trunk := Stylized.cylinder(0.16, 0.30, h, Palette.BARK)
		# The ring stands between the camera and anyone walking out of the clearing:
		# see-through, like the world's trees (shaders/world_decor.gdshader).
		trunk.material_override = WorldBuilder.see_through_material(Palette.BARK)
		Stylized.place(trees, trunk, Vector3(cos(a) * r, h * 0.5 - 0.2, sin(a) * r),
			Vector3.ONE, Vector3(_rng.randf_range(-0.05, 0.05), 0, _rng.randf_range(-0.05, 0.05)))
		# Canopy: three stacked cones, darkest at the bottom.
		for j in range(3):
			var t := float(j) / 2.0
			var cr := (1.5 - t * 0.55) * _rng.randf_range(0.9, 1.1)
			var leaf := Palette.FOLIAGE.lerp(Color(0.04, 0.07, 0.06), 1.0 - t)
			var canopy := Stylized.cone(cr, 1.7, leaf)
			canopy.material_override = WorldBuilder.see_through_material(leaf)
			var crown_scale:=Vector3.ONE
			var crown_yaw:=0.0
			if World.layout.expanded_run:
				canopy.mesh=LANDFORMS.arena_boughs()
				crown_scale=Vector3(cr,1.44,cr)
				crown_yaw=a+float(j)*2.37
			Stylized.place(trees, canopy,
				Vector3(cos(a) * r, h * 0.62 + float(j) * 0.95, sin(a) * r),crown_scale,Vector3(0,crown_yaw,0))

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
		var h := _rng.randf_range(1.9, 3.2)
		if _trial_entrance(Vector2(cos(a) * r, sin(a) * r), 1.65):
			continue
		var size:=Vector3(_rng.randf_range(0.5,0.85),h,_rng.randf_range(0.45,0.7))
		var stele:=Stylized.box(size,Palette.STONE)
		var stele_scale:=Vector3.ONE
		if World.layout.expanded_run:
			stele.mesh=LANDFORMS.standing_stone()
			stele_scale=size
		Stylized.place(props, stele,
			Vector3(cos(a) * r, h * 0.5 - 0.1, sin(a) * r), stele_scale,
			Vector3(_rng.randf_range(-0.06, 0.06), a + _rng.randf_range(-0.4, 0.4), _rng.randf_range(-0.07, 0.07)))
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
		if _trial_entrance(Vector2(base.x, base.z), 2.0):
			continue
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
		var a := _rng.randf() * TAU
		var r := _rng.randf_range(6.0, arena_radius - 1.8)
		var centre := Vector3(cos(a) * r, 0.0, sin(a) * r)
		if _trial_entrance(Vector2(centre.x, centre.z), 1.6):
			continue
		var first:=props.get_child_count()
		for j in range(_rng.randi_range(2, 4)):
			var off := Vector3(_rng.randf_range(-0.35, 0.35), 0, _rng.randf_range(-0.35, 0.35))
			var sh := _rng.randf_range(0.10, 0.22)
			_flat(Stylized.place(props, Stylized.cylinder(0.035, 0.045, sh, Palette.MUSHROOM_STEM), centre + off + Vector3(0, sh * 0.5, 0)))
			var cap := Stylized.sphere(_rng.randf_range(0.075, 0.13), Palette.MUSHROOM_CAP, 8, 10)
			cap.material_override = Stylized.emissive(Palette.MUSHROOM_CAP, 0.6)
			_flat(Stylized.place(props, cap, centre + off + Vector3(0, sh + 0.02, 0), Vector3(1.0, 0.6, 1.0)))
		_register_micro(props,first)

	# Scattered bones.
	for i in range(16):
		var a3 := _rng.randf() * TAU
		var r3 := _rng.randf_range(5.2, arena_radius - 2.0)
		if _trial_entrance(Vector2(cos(a3) * r3, sin(a3) * r3), 1.4):
			continue
		_flat(Stylized.place(props, Stylized.capsule(0.05, _rng.randf_range(0.2, 0.42), Palette.BONE),
			Vector3(cos(a3) * r3, 0.06, sin(a3) * r3), Vector3.ONE, Vector3(PI * 0.5, _rng.randf() * TAU, 0)))
		_register_micro(props,props.get_child_count()-1)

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
	var ambient := Accessibility.graphics_enabled(&"graphics_background_particles")
	for p in _particle_nodes:
		if is_instance_valid(p):
			var enabled:=on and ambient
			if p.emitting!=enabled:p.emitting=enabled
			p.visible = ambient

func _register_micro(parent:Node,first:int)->void:
	var group:Array[Node3D]=[]
	for i in range(first,parent.get_child_count()):
		var n:=parent.get_child(i) as Node3D
		if n!=null:
			# 087 static render batches must partition tagged nodes by this flag.
			# Whole clusters retain the same flag, never detached stems/caps.
			n.set_meta(&"graphics_micro_low_keep",_micro_groups.size()%5<2)
			group.append(n)
	if not group.is_empty():_micro_groups.append(group)

func _sync_graphics()->void:
	_set_particles_enabled(ViewModes.particles)
	var dense:=Accessibility.graphics_enabled(&"graphics_dense_decor")
	# 087 may have replaced some tagged static nodes with a homogeneous
	# MultiMeshInstance carrying the same low-keep flag. Freed singles are
	# skipped; boundaries, trees and untagged props never enter this list.
	for group in _micro_groups:
		for n in group:
			if is_instance_valid(n):n.visible = dense or bool(n.get_meta(&"graphics_micro_low_keep",true))
	for mmi:MultiMeshInstance3D in find_children("*","MultiMeshInstance3D",true,false):
		if mmi.has_meta(&"graphics_micro_low_keep"):
			mmi.visible = dense or bool(mmi.get_meta(&"graphics_micro_low_keep"))

func _flat(node: Node3D) -> Node3D:
	(node as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node

func _no_shadows(root: Node) -> void:
	for n in root.find_children("*", "GeometryInstance3D", true, false):
		(n as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
