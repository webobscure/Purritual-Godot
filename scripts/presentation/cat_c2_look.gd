class_name CatC2Look
extends RefCounted
## How a species looks on the C2 model.
##
## The Common Cat recolours its imported material slots (CatModelView.apply_look). C2 has
## one coat and one eye material instead, both shaders: the coat mixes fur, ginger markings
## and dark patches from a mask texture, a lighter belly from the surface normal, and
## socks / muzzle / chest from the mesh's "Zones" vertex colour. A species is a palette of
## those parameters.
##
## The implemented species use the palettes approved in D5-M3A / D5-M3A.1. Any other
## species gets a palette derived from its registry look, so a species implemented later
## is never drawn untextured. Nothing here is gameplay: CatDefinition keeps its look, its
## scale and its anim_speed, and CatPresentation keeps applying the scale.

const COAT_SHADER := "res://shaders/cat/cat_coat.gdshader"
const COAT_ALPHA_SHADER := "res://shaders/cat/cat_coat_alpha.gdshader"
const EYE_SHADER := "res://shaders/cat/cat_eye.gdshader"
const COAT_MASK := "res://assets/models/cats/c2_cat/export/c2_coat_mask.png"

## Coat and eye rendering shared by every species.
const STYLE := {
	"belly_amount": 0.22, "rim_amount": 0.07, "rim_tint": 0.4, "roughness": 0.84,
	"iris_radius": 0.66, "pupil_radius": 0.26, "pupil_slit": 0.45, "highlight": 0.8,
}

## Approved species palettes. Zones are [colour, amount].
const PALETTE := {
	&"normal_cat": {"fur": Color(0.84, 0.80, 0.74), "marking": Color(0.86, 0.50, 0.22), "patch": Color(0.20, 0.19, 0.21),
		"belly": Color(0.92, 0.89, 0.84), "socks": [Color(0.93, 0.91, 0.86), 0.75], "muzzle": [Color(0.94, 0.92, 0.88), 0.6],
		"chest": [Color(0.93, 0.91, 0.86), 0.5], "iris": Color(0.56, 0.74, 0.24), "iris_inner": Color(0.86, 0.86, 0.38)},
	# Orange's own UV-baked broad flank bars and forehead marks, rather than
	# recolouring the Common Cat's irregular calico patches. Same rig and scale.
	&"orange_cat": {"fur": Color("f08a3c"), "marking": Color("c25c1b"), "patch": Color("8e3b13"),
		"mask": "res://assets/models/cats/c2_cat/export/orange_tabby_mask.png", "belly": Color("ffd0a1"),
		"socks": [Color("ffcb91"), 0.35], "muzzle": [Color("ffe0b6"), 0.6], "chest": [Color("ffd6a8"), 0.35],
		"iris": Color("2ecf8f"), "iris_inner": Color("a0f4be")},
	&"fat_cat": {"fur": Color("9d8fd6"), "marking": Color("6b5ba8"), "patch": Color("4f4380"), "belly": Color("dcd3ff"),
		"socks": [Color("dcd3ff"), 0.5], "muzzle": [Color("e4dcff"), 0.45], "chest": [Color("d6cbff"), 0.4],
		"iris": Color("ffd166"), "iris_inner": Color("fff0b8"), "fat": 1.0},
	# Graphite rather than black, lighter zones, a little specular and rim: it reads by value
	# contrast and silhouette. Body glow 0.14, eye glow 1.0 (the Common Black: 0.25 / 3.0).
	&"black_cat": {"fur": Color(0.25, 0.24, 0.31), "marking": Color(0.34, 0.32, 0.42), "patch": Color(0.15, 0.14, 0.19),
		"belly": Color(0.52, 0.50, 0.62), "belly_boost": 0.5, "socks": [Color(0.58, 0.56, 0.66), 0.8],
		"muzzle": [Color(0.62, 0.60, 0.70), 0.75], "chest": [Color(0.52, 0.50, 0.62), 0.6],
		"rim_boost": 0.33, "rim_tint": 0.15, "roughness": 0.7, "specular": 0.35,
		"iris": Color("ffe066"), "iris_inner": Color("fff6c0"), "eye_glow": 1.0,
		"glow": Color("4a3d80"), "glow_energy": 0.14},
	# Moss-dark coat, dry lichen paws and pale medicinal eyes. The actual
	# shelf fungus silhouette is the bone-mounted MushroomMantle, not a decal.
	&"mushroom_cat": {"fur": Color("718272"), "marking": Color("4d5550"), "patch": Color("3b4240"),
		"belly": Color("b8b29a"), "socks": [Color("c8c0a3"), 0.6], "muzzle": [Color("c1bc9e"), 0.5],
		"chest": [Color("adae91"), 0.45], "iris": Color("cedd86"), "iris_inner": Color("ebdfac"),
		"roughness": 0.90, "rim_boost": 0.14, "eye_glow": 0.16},
	# See-through in the middle, solid at the edge; hovers a little (the visual child only).
	&"ghost_cat": {"fur": Color("8fd8ff"), "marking": Color("4aa8d8"), "patch": Color("3b88b8"), "belly": Color("dff4ff"),
		"socks": [Color("dff4ff"), 0.3], "muzzle": [Color("eefaff"), 0.3],
		"iris": Color("e8fbff"), "iris_inner": Color("ffffff"), "eye_glow": 1.2,
		"glow": Color("8fd8ff"), "glow_energy": 0.35, "alpha_center": 0.32, "alpha_edge": 0.9, "shadow": false, "hover": 0.06},
	&"golden_cat": {"fur": Color(1.0, 0.76, 0.24), "marking": Color(0.80, 0.52, 0.08), "patch": Color(0.55, 0.33, 0.05),
		"belly": Color(1.0, 0.92, 0.62), "socks": [Color(1.0, 0.9, 0.6), 0.4], "muzzle": [Color(1.0, 0.92, 0.66), 0.4],
		"chest": [Color(1.0, 0.9, 0.6), 0.35], "metallic": 0.35, "roughness": 0.45, "specular": 0.5,
		"iris": Color(0.35, 0.18, 0.02), "iris_inner": Color(0.6, 0.35, 0.05),
		"glow": Color("ffc93c"), "glow_energy": 0.12},
}

## The palette for a species: its approved one, or one derived from its registry look. An
## empty look (the Common Cat's "as modelled") is the Normal Cat.
static func palette(look: Dictionary, look_id: StringName) -> Dictionary:
	if PALETTE.has(look_id):
		return PALETTE[look_id]
	if look.is_empty():
		return PALETTE[&"normal_cat"]
	return derive(look)

## The key materials are shared under: one set per palette.
static func palette_key(look: Dictionary, look_id: StringName) -> String:
	if PALETTE.has(look_id):
		return String(look_id)
	if look.is_empty():
		return "normal_cat"
	return "derived:%s:%d" % [look_id, look.hash()]

## A palette from a registry look, scaled the way the approved ones were: the C2 shaders'
## glow and eye glow read about half as strong as the Common Cat's emission values.
static func derive(look: Dictionary) -> Dictionary:
	var base: Dictionary = PALETTE[&"normal_cat"]
	var fur: Color = look.get("fur", base["fur"])
	var marking: Color = look.get("marking", base["marking"])
	var eye: Color = look.get("eye", base["iris"])
	var p := {
		"fur": fur, "marking": marking, "patch": marking.darkened(0.45), "belly": fur.lightened(0.3),
		"socks": [fur.lightened(0.3), 0.4], "muzzle": [fur.lightened(0.35), 0.35],
		"iris": eye, "iris_inner": eye.lightened(0.5),
	}
	if look.has("eye_glow"):
		p["eye_glow"] = float(look["eye_glow"]) * 0.4
	if look.has("glow"):
		p["glow"] = look["glow"]
		p["glow_energy"] = float(look.get("glow_energy", 0.3)) * 0.55
	if float(look.get("alpha", 1.0)) < 1.0:
		p["alpha_center"] = float(look["alpha"]) * 0.5
		p["alpha_edge"] = 0.9
	if not bool(look.get("shadow", true)):
		p["shadow"] = false
	return p

static func make_coat(p: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(COAT_ALPHA_SHADER if p.has("alpha_center") else COAT_SHADER)
	m.set_shader_parameter("coat_mask", load(String(p.get("mask", COAT_MASK))))
	m.set_shader_parameter("fur_color", p["fur"])
	m.set_shader_parameter("marking_color", p["marking"])
	m.set_shader_parameter("patch_color", p["patch"])
	m.set_shader_parameter("belly_color", p["belly"])
	m.set_shader_parameter("belly_amount", float(STYLE["belly_amount"]) + float(p.get("belly_boost", 0.0)))
	m.set_shader_parameter("roughness_value", float(p.get("roughness", STYLE["roughness"])))
	m.set_shader_parameter("metallic_value", float(p.get("metallic", 0.0)))
	m.set_shader_parameter("specular_value", float(p.get("specular", 0.2)))
	m.set_shader_parameter("rim_amount", clampf(float(STYLE["rim_amount"]) + float(p.get("rim_boost", 0.0)), 0.0, 1.0))
	m.set_shader_parameter("rim_tint", float(p.get("rim_tint", STYLE["rim_tint"])))
	m.set_shader_parameter("glow_color", p.get("glow", Color.BLACK))
	m.set_shader_parameter("glow_energy", float(p.get("glow_energy", 0.0)))
	m.set_shader_parameter("alpha_center", float(p.get("alpha_center", 1.0)))
	m.set_shader_parameter("alpha_edge", float(p.get("alpha_edge", 1.0)))
	m.set_shader_parameter("use_zones", true)
	for zone in ["socks", "muzzle", "chest"]:
		if p.has(zone):
			m.set_shader_parameter(zone + "_color", p[zone][0])
			m.set_shader_parameter(zone + "_amount", float(p[zone][1]))
	return m

static func make_eye(p: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(EYE_SHADER)
	m.set_shader_parameter("iris_color", p["iris"])
	m.set_shader_parameter("iris_inner", p["iris_inner"])
	for key in ["iris_radius", "pupil_radius", "pupil_slit", "highlight"]:
		m.set_shader_parameter(key, float(STYLE[key]))
	m.set_shader_parameter("glow", float(p.get("eye_glow", 0.0)))
	return m
