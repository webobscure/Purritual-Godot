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
const FELINE_DETAIL := "res://assets/models/cats/c2_cat/export/ritual_feline_detail.png"
## Grounded anatomy for the seven released species. Identity, original rollback
## palettes, rarity, effects and physical scale remain CatRegistry's.
const FELINE_STYLE := {
	# Warm ash calico, not bright toy-beige; the same original patch layout.
	&"normal_cat": {"nose": Color("ad796c"), "ear": Color("aa7e76"), "palette": {
		"fur": Color("b79d83"), "marking": Color("a3673e"), "patch": Color("302b2a"),
		"belly": Color("d2c2ac"), "socks": [Color("cbbbab"), 0.62], "muzzle": [Color("d8c6b5"), 0.47],
		"chest": [Color("c5b29f"), 0.42], "iris": Color("8ca15c"), "iris_inner": Color("b3b872")}},
	# A large natural-looking smoky lilac body remains the heavy species.
	&"fat_cat": {"nose": Color("8b6975"), "ear": Color("8b6f93"), "palette": {
		"fur": Color("82738e"), "marking": Color("665d78"), "patch": Color("453c52"),
		"belly": Color("b2a6b8"), "socks": [Color("b8aebd"), 0.46], "muzzle": [Color("c4b8c5"), 0.40],
		"chest": [Color("afa4b7"), 0.36], "iris": Color("c9a35a"), "iris_inner": Color("e8cd88")}},
	# Keep the original Black base value/rim and pale eyes on a dark floor,
	# but trade the brighter violet patches for natural smoky graphite.
	&"black_cat": {"nose": Color("413638"), "ear": Color("68565e"), "palette": {
		"marking": Color("54505b"), "patch": Color("29272c"), "belly": Color("817b88"),
		"socks": [Color("96909a"), 0.73], "muzzle": [Color("a49da5"), 0.66],
		"chest": [Color("88828d"), 0.56]}},
	# Real ginger tabby, notably warm at the camera. Keep its exact broad
	# authored flank/forehead stripe mask and its recognisable green eyes.
	&"orange_cat": {"baked_undercoat": "res://assets/models/cats/c2_cat/export/orange_tabby_grounded.png", "nose": Color("a87460"), "ear": Color("ae7a59"), "palette": {
		"fur": Color("d08a50"), "marking": Color("a66233"), "patch": Color("794223"),
		"belly": Color("dfb78a"), "socks": [Color("e0bc92"), 0.35], "muzzle": [Color("e3c3a0"), 0.53],
		"chest": [Color("dcb592"), 0.35], "iris": Color("72a782"), "iris_inner": Color("b8d5a5")}},
	# A warm burnished rare coat. Still reflective and sparkling, not chrome
	# or plastic. Metallic/glow/trail identity is otherwise unchanged.
	&"golden_cat": {"nose": Color("92623c"), "ear": Color("b7844c"), "palette": {
		"fur": Color("c59a46"), "marking": Color("9c7334"), "patch": Color("7d512a"),
		"belly": Color("e0bf83"), "socks": [Color("dcc086"), 0.42], "muzzle": [Color("e5c28a"), 0.42],
		"chest": [Color("ddbd85"), 0.36], "metallic": 0.30, "roughness": 0.54,
		"iris": Color("906026"), "iris_inner": Color("d2a15c")}},
	# Preserve actual spectral coat, phase alpha, hover, shadows and luminous
	# iris. Muted internal markings and a cool pigment, not an opaque muzzle.
	&"ghost_cat": {"nose": Color("4e99b1"), "ear": Color("76bdc8"), "palette": {
		"marking": Color("5a9ebc"), "patch": Color("4a7b94"), "belly": Color("d3eaf0"),
		"socks": [Color("d3eaf0"), 0.30], "muzzle": [Color("e0f0f3"), 0.30]}},
	# Actual existing mantle stays on its bones, independent of the body morph.
	# Moss, lichen and pale medicinal eyes remain the identifying species cues.
	&"mushroom_cat": {"nose": Color("56695b"), "ear": Color("797b61"), "palette": {
		"marking": Color("536052"), "patch": Color("3b423e"), "belly": Color("b0ab96"),
		"muzzle": [Color("bcb79f"), 0.46], "chest": [Color("aaa88f"), 0.43] }},
}

static func feline_style(look: Dictionary, look_id: StringName) -> Dictionary:
	if FELINE_STYLE.has(look_id): return FELINE_STYLE[look_id]
	if look.is_empty() and look_id == &"": return FELINE_STYLE[&"normal_cat"]
	return {}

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

static func art_palette(p: Dictionary, feline: Dictionary) -> Dictionary:
	if feline.is_empty(): return p
	var grounded := p.duplicate(true)
	for key in feline.get("palette", {}): grounded[key] = feline.palette[key]
	return grounded

static func make_coat(p: Dictionary, feline: Dictionary = {}) -> ShaderMaterial:
	p = art_palette(p, feline)
	var m := ShaderMaterial.new()
	m.shader = load(COAT_ALPHA_SHADER if p.has("alpha_center") else COAT_SHADER)
	m.set_shader_parameter("coat_mask", load(String(feline.get("baked_undercoat", p.get("mask", COAT_MASK)))))
	if feline.has("baked_undercoat"):
		m.set_shader_parameter("baked_undercoat", true)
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
	if not feline.is_empty():
		m.set_shader_parameter("feline_style", true)
		m.set_shader_parameter("feline_detail", load(FELINE_DETAIL))
		m.set_shader_parameter("nose_color", feline["nose"])
		m.set_shader_parameter("inner_ear_color", feline["ear"])
	for zone in ["socks", "muzzle", "chest"]:
		if p.has(zone):
			m.set_shader_parameter(zone + "_color", p[zone][0])
			m.set_shader_parameter(zone + "_amount", float(p[zone][1]))
	return m

static func make_eye(p: Dictionary, feline: Dictionary = {}) -> ShaderMaterial:
	p = art_palette(p, feline)
	var m := ShaderMaterial.new()
	m.shader = load(EYE_SHADER)
	m.set_shader_parameter("iris_color", p["iris"])
	m.set_shader_parameter("iris_inner", p["iris_inner"])
	for key in ["iris_radius", "pupil_radius", "pupil_slit", "highlight"]:
		m.set_shader_parameter(key, float(STYLE[key]))
	if not feline.is_empty():
		# Adult feline cornea: the coloured iris fills the visible aperture,
		# restrained catchlight, slender vertical pupil, no bright white orb.
		m.set_shader_parameter("iris_radius", 0.94)
		m.set_shader_parameter("pupil_radius", 0.29)
		m.set_shader_parameter("pupil_slit", 0.98)
		m.set_shader_parameter("highlight", 0.16)
		m.set_shader_parameter("sclera_color", Color("2a1e19"))
		m.set_shader_parameter("natural_iris", true)
	m.set_shader_parameter("glow", float(p.get("eye_glow", 0.0)))
	return m
