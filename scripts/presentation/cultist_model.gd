class_name CultistModel
extends Node3D
## The cultist's model and its game materials (Stage D12-B1, in production since D12-B3).
##
## Loads `model_path` (a GLB built by tools/build_cultist_proto.py), turns it to face -Z
## like the rest of the game, and gives every part its game material by the GLB material's
## name. PlayerView builds on it for the player.
##
## Materials, tuned for the arena's moonlight (docs/art/PURRITUAL_ART_DIRECTION.md §3, §5):
##   Robe        deep indigo-violet fabric, matte, a soft rim so it parts from dark ground
##   Hood        a value lighter than the robe: the hood is the silhouette
##   Gold        antique gold trims and fittings: low metal, warm, readable without light
##   Scarf       rust, the one saturated colour: direction and the back view
##   Leather     boots, belt, gloves
##   FaceShadow  the dark inside the hood
##   Eyes        amber emission — the face
##   Candle      lantern glass and the amulet's gem, a low warm emission
##
## Every instance makes its own materials, so changing one (a damage flash, say) never
## shows on another. The fabrics carry a colour attribute from the build
## (tools/build_cultist_proto.py, paint_cloth): lighter high up and on faces turned to the
## sky, darker toward the hem and in the folds' valleys, a faint noise. It multiplies the
## palette colour, which is raised by CLOTH_GAIN in linear so the attribute's neutral value
## is exactly the palette. A fine triplanar noise adds a weave for close views; at the
## gameplay camera it averages out.
##
## `glow` off removes every emission and the personal light, to check that the character
## reads without them.

## The build names every material with this prefix.
const MATERIAL_PREFIX := "CultistProto_"
const ROBE := Color("37323b")
const HOOD := Color("514957")
const GOLD := Color("c4a475")
const SCARF := Color("a14d37")
const LEATHER := Color("3b3031")
const VOID := Color("060409")
const EYES := Color("f5c27b")
const EYE_ENERGY := 1.65
const CANDLE := Color("ffbd5c")
## Must match CLOTH_GAIN in tools/build_cultist_proto.py.
const CLOTH_GAIN := 1.3

static var _weave: NoiseTexture2D

var glow: bool = true:
	set(v):
		glow = v
		_apply_glow()

## The GLB to show; set before the node enters the tree.
var model_path: String = ""

var _model: Node3D
var _eye_materials: Array[StandardMaterial3D] = []
var _candle_materials: Array[StandardMaterial3D] = []
var _light: OmniLight3D
var _t: float = 0.0
var triangles: int = 0
var parts: int = 0

func _ready() -> void:
	var scene: PackedScene = load(model_path)
	_model = scene.instantiate()
	_model.name = "Model"
	_model.rotation.y = PI                 # the GLB faces +Z; the game faces -Z
	add_child(_model)
	var mats := _materials()
	for mi in _model.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		parts += 1
		triangles += m.mesh.get_faces().size() / 3
		for s in m.mesh.get_surface_count():
			var src := m.mesh.surface_get_material(s)
			var key := src.resource_name.trim_prefix(MATERIAL_PREFIX) if src != null else ""
			if mats.has(key):
				m.set_surface_override_material(s, mats[key])
			else:
				push_warning("CultistModel: no material for '%s' on %s" % [key, m.name])
	# Contact shadow, so the cultist is planted on the ground rather than floating.
	var shadow := BlobShadow.create(0.42, 0.6)
	add_child(shadow)
	shadow.position = Vector3(0, 0.05, 0)
	# Personal light so the player separates from a dark floor without lighting the map.
	_light = OmniLight3D.new()
	_light.light_color = EYES
	_light.light_energy = 0.65
	_light.omni_range = 3.4
	_light.shadow_enabled = false
	add_child(_light)
	# In front of the face, not inside the hood: inside, it lit the face shadow brown.
	_light.position = Vector3(0, 0.92, -0.55)
	_apply_glow()

## The eyes pulse faintly. Presentation only.
func _process(delta: float) -> void:
	_t += delta
	if glow:
		var e := EYE_ENERGY + sin(_t * 2.3) * 0.14
		for m in _eye_materials:
			m.emission_energy_multiplier = e

func _materials() -> Dictionary:
	var eyes := _emissive(EYES, EYE_ENERGY)
	_eye_materials.append(eyes)
	var candle := _emissive(CANDLE, 1.1)
	_candle_materials.append(candle)
	# Unshaded: the inside of the hood is a void, whatever light is near it.
	var void_mat := StandardMaterial3D.new()
	void_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	void_mat.albedo_color = VOID
	return {
		"Robe": _cloth(ROBE, 0.28),
		"Hood": _cloth(HOOD, 0.30),
		"Scarf": _cloth(SCARF, 0.25),
		"Leather": _fabric(LEATHER, 0.25, 0.75),
		"Gold": _gold(),
		"FaceShadow": void_mat,
		"Eyes": eyes,
		"Candle": candle,
	}

func _fabric(colour: Color, rim: float, roughness: float = 0.9) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = colour
	m.roughness = roughness
	m.metallic_specular = 0.25
	m.rim_enabled = true
	m.rim = rim
	m.rim_tint = 0.55
	return m

## Fabric with the build's colour attribute and a fine weave.
func _cloth(colour: Color, rim: float) -> StandardMaterial3D:
	var lin := colour.srgb_to_linear()
	var raised := Color(lin.r * CLOTH_GAIN, lin.g * CLOTH_GAIN, lin.b * CLOTH_GAIN).linear_to_srgb()
	var m := _fabric(raised, rim)
	m.vertex_color_use_as_albedo = true
	m.detail_enabled = true
	m.detail_blend_mode = BaseMaterial3D.BLEND_MODE_MUL
	m.detail_albedo = _weave_texture()
	m.detail_uv_layer = BaseMaterial3D.DETAIL_UV_2
	m.uv2_triplanar = true
	m.uv2_world_triplanar = false
	m.uv2_scale = Vector3(9.0, 9.0, 9.0)
	return m

static func _weave_texture() -> NoiseTexture2D:
	if _weave == null:
		var noise := FastNoiseLite.new()
		noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		noise.frequency = 0.09
		noise.fractal_octaves = 2
		var ramp := Gradient.new()
		ramp.set_color(0, Color(0.88, 0.88, 0.88))
		ramp.set_color(1, Color(1.0, 1.0, 1.0))
		_weave = NoiseTexture2D.new()
		_weave.width = 128
		_weave.height = 128
		_weave.seamless = true
		_weave.noise = noise
		_weave.color_ramp = ramp
	return _weave

func _gold() -> StandardMaterial3D:
	# Low metal on purpose: full metal reflects the black night sky and turns dark brown.
	var m := StandardMaterial3D.new()
	m.albedo_color = GOLD
	m.metallic = 0.3
	m.roughness = 0.59
	m.metallic_specular = 0.49
	m.rim_enabled = true
	m.rim = 0.20
	m.rim_tint = 0.8
	return m

func _emissive(colour: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = colour
	m.emission_enabled = true
	m.emission = colour
	m.emission_energy_multiplier = energy
	m.roughness = 0.5
	return m

func _apply_glow() -> void:
	if _light == null:
		return
	_light.visible = glow
	for m in _eye_materials + _candle_materials:
		m.emission_enabled = glow
