class_name WorldLayout
extends RefCounted
## The shape of the explorable world, from one seed.
##
## A circle 41 m in radius around the ritual pit (the 2D build's 4200 px map is 84 m
## across at Scale's 50 px/m — the same land, made round). The ritual clearing keeps its
## 14 m at the centre; four zones lie around it where the 2D build puts them
## (src/world/Zone.ts): the Dark Forest to the north, the Sodden Swamp north-west, the
## Graveyard south-west, the Ancient Ruins south-east. "North" is up the screen: the
## camera never rotates and looks along -Z, so north is -Z.
##
## A point belongs to the zone whose centre is nearest relative to the zone's size — the
## 2D rule (ZoneRegistry.zoneAt) — with seeded noise added so borders wander instead of
## running as arcs. Everything random about the world (borders, paths, every decoration)
## comes from this seed, so one seed is one world.

const DEFAULT_SEED := 20261009

const CLEARING := &"clearing"
const FOREST := &"forest"
const SWAMP := &"swamp"
const GRAVEYARD := &"graveyard"
const RUINS := &"ruins"

var seed: int
## Opt-in D16 route trial only. The original compass layout stays the default.
var route_variant: bool = false
var route_rotation: int = 0
var route_mirrored: bool = false
var world_radius: float = 41.0
var clearing_radius: float = 14.0
## How far the border noise can push a zone's edge, as a share of the zone's radius.
var border_wobble: float = 0.22
var path_width: float = 3.2

var zones: Array[Dictionary] = []
## Each path: {zone, points: PackedVector2Array}. Points are XZ, from the clearing's edge
## into the zone, gently bent by the seed.
var paths: Array[Dictionary] = []

var _noise := FastNoiseLite.new()

func _init(p_seed: int = DEFAULT_SEED, p_route_variant: bool = false) -> void:
	seed = p_seed
	route_variant = p_route_variant
	_noise.seed = p_seed
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise.frequency = 0.045
	_noise.fractal_octaves = 2
	# Centre, radius and look per zone. Directions are the 2D centres seen from the hub;
	# distances are pulled in so every zone lies inside the round world.
	zones = [
		_zone(FOREST, "DARK FOREST", Vector2(0.0, -1.0), 26.0, 18.0,
			Palette.ZONE_FOREST_GROUND, Palette.ZONE_FOREST_GROUND_ALT, Palette.ZONE_FOREST_ACCENT,
			{&"pine": 9.0, &"rock": 2.0, &"mushroom": 2.0, &"log": 1.0}, 1.3),
		_zone(SWAMP, "THE SODDEN SWAMP", Vector2(-0.80, -0.60), 27.0, 15.0,
			Palette.ZONE_SWAMP_GROUND, Palette.ZONE_SWAMP_GROUND_ALT, Palette.ZONE_SWAMP_ACCENT,
			{&"giant_mushroom": 6.0, &"reeds": 6.0, &"dead_tree": 2.0, &"rock": 1.0, &"pool": 4.0, &"mushroom": 2.0}, 1.2),
		_zone(GRAVEYARD, "GRAVEYARD", Vector2(-0.85, 0.53), 27.0, 16.0,
			Palette.ZONE_GRAVEYARD_GROUND, Palette.ZONE_GRAVEYARD_GROUND_ALT, Palette.ZONE_GRAVEYARD_ACCENT,
			{&"gravestone": 9.0, &"dead_tree": 3.0, &"bones": 4.0, &"candles": 1.5, &"obelisk": 1.2}, 1.35),
		_zone(RUINS, "ANCIENT RUINS", Vector2(0.85, 0.53), 27.0, 16.5,
			Palette.ZONE_RUINS_GROUND, Palette.ZONE_RUINS_GROUND_ALT, Palette.ZONE_RUINS_ACCENT,
			{&"pillar": 4.0, &"broken_pillar": 2.0, &"rock": 3.0, &"statue": 2.0, &"rune": 3.0, &"wall": 2.0}, 0.95),
	]
	if route_variant:
		# District geography changes on the trial's run seed, in its own stream.
		# Rotation/reflection preserves the angular spacing and the hub. Near/far
		# districts differ in actual path length, not only in their presentation.
		var variety := rng_for("route_layout")
		route_rotation = variety.randi_range(0, 7)
		route_mirrored = variety.randf() < 0.5
		for z in zones:
			var direction: Vector2 = (z["centre"] as Vector2).normalized()
			if route_mirrored:
				direction.x = -direction.x
			direction = direction.rotated(float(route_rotation) * TAU / 8.0)
			var near: bool = z["id"] in [FOREST, SWAMP]
			z["centre"] = direction * (variety.randf_range(24.5, 26.0) if near else variety.randf_range(29.0, 30.5))
	# Which cats live where — Zone.ts catWeights, catBlocklist and rarityModifiers.
	# Rarity indices are CatDefinition.Rarity: 0 common ... 4 legendary.
	_cats(FOREST, {&"normal_cat": 1.6, &"orange_cat": 1.3, &"fat_cat": 1.1, &"ghost_cat": 0.6},
		[&"skeleton_cat"], {0: 1.15})
	_cats(GRAVEYARD, {&"skeleton_cat": 3.0, &"ghost_cat": 2.2, &"black_cat": 1.6, &"normal_cat": 0.5},
		[&"mushroom_cat"], {2: 1.35, 3: 1.2})
	_cats(RUINS, {&"golden_cat": 2.5, &"gregory": 2.0, &"black_cat": 1.4, &"star_cat": 2.0, &"normal_cat": 0.35},
		[], {2: 1.4, 3: 1.5, 4: 1.8})
	_cats(SWAMP, {&"mushroom_cat": 3.5, &"fat_cat": 1.6, &"ghost_cat": 1.2, &"normal_cat": 0.7},
		[&"skeleton_cat"], {1: 1.4, 3: 1.1})
	var rng := rng_for("paths")
	for z in zones:
		var c: Vector2 = z["centre"]
		var dir := c.normalized()
		var side := Vector2(-dir.y, dir.x)
		var start := dir * (clearing_radius - 1.0)
		# The D16 landmark approach leaves a little more room for the largest
		# crypt's footprint as orientations vary; default map remains identical.
		var end := c - dir * (4.5 if route_variant else 3.0)
		var mid := (start + end) * 0.5 + side * rng.randf_range(-3.5, 3.5)
		paths.append({"zone": z["id"], "points": PackedVector2Array([start, mid, end])})

func _zone(id: StringName, name: String, dir: Vector2, dist: float, radius: float,
		ground: Color, ground_alt: Color, accent: Color, decor: Dictionary, density: float) -> Dictionary:
	return {"id": id, "name": name, "centre": dir.normalized() * dist, "radius": radius,
		"ground": ground, "ground_alt": ground_alt, "accent": accent, "decor": decor, "density": density}

func _cats(id: StringName, weights: Dictionary, blocklist: Array, rarity_mods: Dictionary) -> void:
	var z := zone(id)
	z["cat_weights"] = weights
	z["cat_blocklist"] = blocklist
	z["rarity_mods"] = rarity_mods

## The clearing has no cats of its own in 2D (its tables are empty); a spawn that lands in
## it rolls on these neutral weights.
func clearing_zone() -> Dictionary:
	return {"id": CLEARING, "cat_weights": {}, "cat_blocklist": [], "rarity_mods": {}}

## A zone's data for a ground point, the clearing included.
func zone_data_at(p: Vector3) -> Dictionary:
	var id := zone_at(p)
	return clearing_zone() if id == CLEARING else zone(id)

## A generator for one named part of the world. The same seed and tag always give the
## same numbers, and no part of the world shares a sequence with another — adding trees
## to the forest does not move a single gravestone.
func rng_for(tag: String) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%d:%s" % [seed, tag])
	return rng

func zone(id: StringName) -> Dictionary:
	for z in zones:
		if z["id"] == id:
			return z
	return {}

func noise(p: Vector2) -> float:
	return _noise.get_noise_2dv(p)

## Which zone a ground point (XZ) belongs to.
func zone_at_xz(p: Vector2) -> StringName:
	if p.length() < clearing_radius + noise(p * 2.0) * 1.2:
		return CLEARING
	var best := FOREST
	var best_score := INF
	for z in zones:
		var score := _score(z, p)
		if score < best_score:
			best_score = score
			best = z["id"]
	return best

func zone_at(p: Vector3) -> StringName:
	return zone_at_xz(Vector2(p.x, p.z))

## How deep into its zone a point is: 1 at the heart, 0 at (and past) the border.
func zone_depth_xz(p: Vector2) -> float:
	var id := zone_at_xz(p)
	if id == CLEARING:
		return 1.0
	return clampf(1.0 - _score(zone(id), p), 0.0, 1.0)

## The 2D rule — distance over radius — plus a wobble so borders wander.
func _score(z: Dictionary, p: Vector2) -> float:
	var c: Vector2 = z["centre"]
	return p.distance_to(c) / float(z["radius"]) + noise(p + Vector2(31.7, -12.3) * float(z["radius"])) * border_wobble

## Distance from a ground point to the nearest path's centre line.
func path_distance_xz(p: Vector2) -> float:
	var best := INF
	for path in paths:
		var pts: PackedVector2Array = path["points"]
		for i in pts.size() - 1:
			best = minf(best, _segment_distance(p, pts[i], pts[i + 1]))
	return best

func is_inside(p: Vector3, margin: float = 0.0) -> bool:
	return Vector2(p.x, p.z).length() <= world_radius - margin

func distance_to_edge(p: Vector3) -> float:
	return world_radius - Vector2(p.x, p.z).length()

## The nearest point at least `margin` inside the world.
func contain(p: Vector3, margin: float = 0.0) -> Vector3:
	var flat := Vector2(p.x, p.z)
	var limit := world_radius - margin
	if flat.length() <= limit:
		return p
	flat = flat.normalized() * limit
	return Vector3(flat.x, p.y, flat.y)

static func _segment_distance(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0)
	return p.distance_to(a + ab * t)
