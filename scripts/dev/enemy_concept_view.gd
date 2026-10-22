class_name EnemyConceptView
extends Node3D
## One enemy concept blockout (Stage D13-A) — NOT a production enemy view.
##
## Loads assets/models/enemy_concepts/export/<concept>.glb (tools/build_enemy_concepts.py),
## turns it to face -Z like the game's characters, and gives each part the shared material
## of its role (the GLB names them EC_<Role>). One material per role for every concept, as a
## crowd would need (docs/art/PURRITUAL_ART_DIRECTION.md: shared materials, no per-enemy
## lights). Static: the concepts have no rig; `bob` adds a gentle idle for the preview.
##
## Nothing in the game uses this; the preview scene (scenes/dev/enemy_concepts_preview.tscn)
## and tests/enemy_concepts_test.gd do.

const DIR := "res://assets/models/enemy_concepts/export/"
const DIRECTIONS := {
	&"imp": "A. Impish Demons",
	&"ab": "B. Ritual Aberrations",
	&"min": "C. Cursed Minions",
}
## The four regular enemies in the code, as the concepts name them.
const ROLES := {
	&"shadow": EnemyRegistry.SHADOW_CREATURE,
	&"fast": EnemyRegistry.FAST_SHADOW,
	&"caster": EnemyRegistry.SKELETON_CULTIST,
	&"thief": EnemyRegistry.TINY_DEMON,
}

## D13-A2: the three grounded Shadow Creature redesigns (tools/build_shadow_concepts.py).
const SHADOWS: Array[StringName] = [&"shadow_hollow", &"shadow_feral", &"shadow_wretched"]

## e.g. &"imp_shadow". Set before the node enters the tree.
var concept: StringName = &"imp_shadow"
var bob: bool = false
## D13-A3: one neutral grey for every surface, to judge the forms without materials.
var clay: bool = false

var triangles: int = 0
var parts: int = 0
var roles_seen: Array[String] = []
var _model: Node3D
var _t: float = 0.0

static var _materials: Dictionary = {}

static func path_of(id: StringName) -> String:
	return DIR + String(id) + ".glb"

static func all_concepts() -> Array[StringName]:
	var out: Array[StringName] = []
	for d in DIRECTIONS:
		for r in ROLES:
			out.append(StringName("%s_%s" % [d, r]))
	return out

func _ready() -> void:
	_t = randf() * TAU
	_model = (load(path_of(concept)) as PackedScene).instantiate()
	_model.name = "Model"
	_model.rotation.y = PI                 # the GLB faces +Z; the game faces -Z
	add_child(_model)
	var box := AABB()
	var first := true
	for mi in _model.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		parts += 1
		triangles += m.mesh.get_faces().size() / 3
		box = m.get_aabb() if first else box.merge(m.get_aabb())
		first = false
		for s in m.mesh.get_surface_count():
			var src := m.mesh.surface_get_material(s)
			var role := src.resource_name.trim_prefix("EC_").trim_prefix("SC_").trim_prefix("FR_") if src != null else ""
			var mat := material_for(role)
			if mat == null:
				push_warning("EnemyConceptView: no material for role '%s' on %s" % [role, m.name])
				continue
			m.set_surface_override_material(s, clay_material() if clay else mat)
			if not roles_seen.has(role):
				roles_seen.append(role)
	var shadow := BlobShadow.create(clampf(maxf(box.size.x, box.size.z) * 0.45, 0.2, 0.6), 0.55)
	add_child(shadow)
	shadow.position = Vector3(0, 0.05, 0)

func _process(delta: float) -> void:
	if bob:
		_t += delta
		_model.position.y = sin(_t * 3.0) * 0.02

## The shared game material for a role, made once.
static func material_for(role: String) -> StandardMaterial3D:
	if _materials.has(role):
		return _materials[role]
	var m := StandardMaterial3D.new()
	match role:
		# Darker and greyer than the cultist's robe, so the player stays the brightest thing.
		"Skin": _matte(m, Color("221a30"), 0.8, 0.7, Color("6b3dff"), 0.04)
		"SkinDeep": _matte(m, Color("1f1a2e"), 0.8, 0.85)
		"Red": _matte(m, Color("a82640"), 0.7, 0.5, Color("ff5a3c"), 0.08)
		"Bone": _matte(m, Color("cdbf9c"), 0.7, 0.35)
		"Cloth": _matte(m, Color("261d33"), 0.9, 0.45)
		"Burlap": _matte(m, Color("6a5338"), 0.95, 0.3)
		"Horn": _matte(m, Color("3a2c4a"), 0.6, 0.45)
		"Metal":
			_matte(m, Color("7d7280"), 0.4, 0.3)
			m.metallic = 0.5
		"Ember": _glow(m, Color("ff8a2b"), 1.2)
		"Core": _glow(m, Color("b86bff"), 2.0)
		"Teal": _glow(m, Color("64ffcf"), 3.0)
		"EyeHostile": _glow(m, Color("ff4f6d"), 3.2)
		"EyeTeal": _glow(m, Color("64ffcf"), 4.0)
		"EyeAmber": _glow(m, Color("ffc85c"), 3.5)
		# D13-A2: dark, desaturated flesh carrying the build's tone variation (vertex
		# colour), a moonlit rim to part it from the ground; bone and claw; dim eyes.
		"Flesh":
			_matte(m, Color("554e4b"), 0.85, 0.75)
			m.vertex_color_use_as_albedo = true
			m.rim_tint = 0.1
		"Chitin": _matte(m, Color("8a7f6c"), 0.55, 0.5)
		"Claw": _matte(m, Color("2e2822"), 0.45, 0.35)
		"Eye": _glow(m, Color("ff4a3d"), 6.0)
		# D13-A3: the Feral's hide carries its whole pigment in the vertex colour; matte,
		# low specular, a skin-grain normal; bone-yellow teeth, dark horn claws, small wet
		# eyes with only a faint ember in them.
		"Hide":
			m.albedo_color = Color.WHITE
			m.vertex_color_use_as_albedo = true
			m.roughness = 0.88
			m.metallic_specular = 0.22
			m.normal_enabled = true
			m.normal_texture = _grain()
			m.normal_scale = 0.35
			m.uv1_triplanar = true
			m.uv1_world_triplanar = false
			m.uv1_scale = Vector3(14, 14, 14)
			m.rim_enabled = true
			m.rim = 0.22
			m.rim_tint = 0.3
		"Tooth": _matte(m, Color("b8ab8a"), 0.5, 0.15)
		"Talon": _matte(m, Color("2a231d"), 0.42, 0.15)
		"EyeWet":
			m.albedo_color = Color("2a0b06")
			m.roughness = 0.12
			m.metallic_specular = 0.9
			m.emission_enabled = true
			m.emission = Color("ff5a2a")
			m.emission_energy_multiplier = 0.25
		_: return null
	m.resource_name = "EnemyConcept_" + role
	_materials[role] = m
	return m

static func _matte(m: StandardMaterial3D, c: Color, rough: float, rim: float, emission := Color.BLACK, energy := 0.0) -> void:
	m.albedo_color = c
	m.roughness = rough
	m.rim_enabled = true
	m.rim = rim
	m.rim_tint = 0.6
	if energy > 0.0:
		m.emission_enabled = true
		m.emission = emission
		m.emission_energy_multiplier = energy

static var _clay: StandardMaterial3D
static var _grain_tex: NoiseTexture2D

static func clay_material() -> StandardMaterial3D:
	if _clay == null:
		_clay = StandardMaterial3D.new()
		_clay.albedo_color = Color(0.56, 0.55, 0.53)
		_clay.roughness = 0.72
		_clay.metallic_specular = 0.35
	return _clay

static func _grain() -> NoiseTexture2D:
	if _grain_tex == null:
		var n := FastNoiseLite.new()
		n.noise_type = FastNoiseLite.TYPE_CELLULAR
		n.frequency = 0.06
		_grain_tex = NoiseTexture2D.new()
		_grain_tex.width = 256
		_grain_tex.height = 256
		_grain_tex.seamless = true
		_grain_tex.as_normal_map = true
		_grain_tex.bump_strength = 6.0
		_grain_tex.noise = n
	return _grain_tex

static func _glow(m: StandardMaterial3D, c: Color, energy: float) -> void:
	m.albedo_color = c
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = energy
	m.roughness = 0.5
