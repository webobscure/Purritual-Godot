class_name WorldLayout
extends RefCounted
## The shape of the explorable world, from one seed.
##
## Legacy is a 41 m circle around the ritual pit; expanded RUN is a 94 m circle
## with longer district trails and an outer ring of connected crossroads. The ritual
## clearing still keeps its 14 m at the centre; four zones lie around it where the 2D build puts them
## (src/world/Zone.ts): the Dark Forest to the north, the Sodden Swamp north-west, the
## Graveyard south-west, the Ancient Ruins south-east. "North" is up the screen: the
## camera never rotates and looks along -Z, so north is -Z.
##
## A point belongs to the zone whose centre is nearest relative to the zone's size — the
## 2D rule (ZoneRegistry.zoneAt) — with seeded noise added so borders wander instead of
## running as arcs. Everything random about the world (borders, paths, every decoration)
## comes from this seed, so one seed is one world.

const QUIET_BRANCH := preload("res://scripts/world/quiet_branch.gd")
const SWAMP_CROSSING := preload("res://scripts/world/swamp_crossing.gd")
const WINDFALL := preload("res://scripts/world/forest_windfall.gd")
const GRAVE_WATCH := preload("res://scripts/world/graveyard_watch.gd")
const GATE_PLAN := preload("res://scripts/world/ruins_gate_plan.gd")
const DEFAULT_SEED := 20261009
const LEGACY_RADIUS := 41.0
const EXPANDED_RADIUS := 94.0
const PATH_CELL := 8.0
const PATH_LOCAL_REACH := 8.0

const CLEARING := &"clearing"
const FOREST := &"forest"
const SWAMP := &"swamp"
const GRAVEYARD := &"graveyard"
const RUINS := &"ruins"

var seed: int
## D16 opt-in route geometry stays reproducible. D20 ordinary RUN chooses the
## larger seeded profile explicitly; old fixtures and SLICE use the legacy profile.
var route_variant: bool = false
var expanded_run: bool = false
var route_rotation: int = 0
var route_mirrored: bool = false
var world_radius: float = LEGACY_RADIUS
var clearing_radius: float = 14.0
## How far the border noise can push a zone's edge, as a share of the zone's radius.
var border_wobble: float = 0.22
var path_width: float = 3.2

var zones: Array[Dictionary] = []
## Each path: {zone, points: PackedVector2Array}. Points are XZ, from the clearing's edge
## into the zone, gently bent by the seed.
var paths: Array[Dictionary] = []
## D20: four walkable connectors form a loop between the actual primary
## endpoints. Keep primary paths separate for the omens and arena entrances.
var links: Array[Dictionary] = []
var crossroads: Array[Dictionary] = []
var forest_shortcut: Dictionary = {}
var swamp_crossing: Dictionary = {}
var graveyard_watch: Dictionary = {}
## Two short outward branches from different wide radial loops. Their actual
## endpoints can be discovered/pinned after a player reaches the cairn.
var ruins_gate: Dictionary = {}
var quiet_branch: Dictionary = {}
## Optional site validated against actual registered decorations by WorldBuilder.
var cat_refuge: Dictionary = {}
var rim_lookouts: Array[Dictionary] = []
var _walkways: Array[Dictionary] = []
var _path_cells: Dictionary = {} # expanded-only exact local segment index

var _noise := FastNoiseLite.new()

func _init(p_seed: int = DEFAULT_SEED, p_route_variant: bool = false, p_expanded_run: bool = false) -> void:
	seed = p_seed
	expanded_run = p_expanded_run
	route_variant = p_route_variant or expanded_run
	if expanded_run:
		world_radius = EXPANDED_RADIUS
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
			if expanded_run:
				# Separate inner-biome expeditions from deeper, dangerous ruins.
				# Same draws and stable rotations/reflections, actual distance now matters.
				var band := Vector2(49,52) if z.id == FOREST else (Vector2(53,56) if near else (Vector2(70,73) if z.id == GRAVEYARD else Vector2(76,79)))
				z["centre"] = direction * variety.randf_range(band.x,band.y)
				z["radius"] = float(z["radius"]) * 2.12
			else:
				z["centre"] = direction * (variety.randf_range(24.5, 26.0) if near else variety.randf_range(29.0, 30.5))
	# Which cats live where — Zone.ts catWeights, catBlocklist and rarityModifiers.
	# Rarity indices are CatDefinition.Rarity: 0 common ... 4 legendary.
	_cats(FOREST, {&"normal_cat": 1.6, &"orange_cat": 1.3, &"fat_cat": 1.1, &"ghost_cat": 0.6},
		[&"skeleton_cat"], {0: 1.15})
	_cats(GRAVEYARD, {&"skeleton_cat": 3.0, &"ghost_cat": 2.2, &"black_cat": 1.6, &"normal_cat": 0.5},
		[&"mushroom_cat"], {2: 1.35, 3: 1.2})
	_cats(RUINS, {&"golden_cat": 2.5, &"gregory": 2.0, &"black_cat": 1.4, &"star_cat": 2.0, &"normal_cat": 0.35},
		[], {2: 1.4, 3: 1.5, 4: 1.8})
	_cats(SWAMP, {&"mushroom_cat": 1.25, &"fat_cat": 1.6, &"ghost_cat": 1.2, &"normal_cat": 0.7},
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
		var points := PackedVector2Array([start,mid,end])
		if expanded_run:
			# Different silhouettes, not a rescaled identical set of spokes.
			# A short forest bank, meandering swamp, longer graveyard/ruins road.
			# All bends are within their district sector, before the landmark.
			var bend_sign := -1.0 if mid.dot(side)<0.0 else 1.0
			var bend := {FOREST: 4.0, SWAMP: 8.0, GRAVEYARD: 10.0, RUINS: 12.0}[z.id] as float
			mid = start.lerp(end,.48) + side*bend*bend_sign
			points = PackedVector2Array([start,mid,end])
			if not near_zone(z.id):
				points.insert(2, start.lerp(end,.78) - side*bend*.52*bend_sign)
		paths.append({"zone": z["id"], "points": points})
	_walkways.append_array(paths)
	if expanded_run:
		_build_outer_links()
		_walkways.append_array(links)
		var windfall := WINDFALL.plan(paths, links, rng_for("forest_windfall"))
		# The straight side is already part of a connector. Add only its bypass.
		if WINDFALL.fits(self,windfall):
			forest_shortcut = windfall
			_walkways.append({"id": &"windfall_bank", "points": forest_shortcut.long})
		_build_rim_lookouts()
		swamp_crossing = SWAMP_CROSSING.plan(self, rng_for("swamp_crossing"))
		if not swamp_crossing.is_empty():
			_walkways.append({"id": &"swamp_dry_bank", "points": swamp_crossing.long})
		graveyard_watch = GRAVE_WATCH.plan(self)
		if not graveyard_watch.is_empty():
			_walkways.append({"id": &"graveyard_watch_aisle", "points": graveyard_watch.aisle})
			_walkways.append({"id": &"graveyard_pall_path", "points": graveyard_watch.long})
		ruins_gate = GATE_PLAN.plan(self)
		if not ruins_gate.is_empty():
			_walkways.append({"id":GATE_PLAN.TRACK_ID, "points":ruins_gate.short})
		quiet_branch = QUIET_BRANCH.plan(self)
		if not quiet_branch.is_empty():
			_walkways.append({"id":QUIET_BRANCH.TRACK_ID,"points":quiet_branch.path})
		_index_paths()

static func near_zone(id: StringName) -> bool:
	return id in [FOREST,SWAMP]

## Exact walking distance along the marked primary road from the altar.
## Metadata shared by spawning, signs, future authored variants and tests.
func trail_length(points: PackedVector2Array, include_hub: bool = false) -> float:
	if points.is_empty(): return 0.0
	var metres := points[0].length() if include_hub else 0.0
	for i in points.size()-1: metres += points[i].distance_to(points[i+1])
	return metres

## All nearby geometry within PATH_LOCAL_REACH is indexed, in cells touched
## by its expanded bounding box. Visual/placement threshold uses only local
## segments; exact unlimited queries (including diagnostic tests) still work.
func _index_paths() -> void:
	_path_cells.clear()
	for track in _walkways:
		var pts: PackedVector2Array = track.points
		for i in pts.size()-1:
			var a := pts[i]
			var b := pts[i+1]
			var lo := Vector2i(((a.min(b)-Vector2.ONE*PATH_LOCAL_REACH)/PATH_CELL).floor())
			var hi := Vector2i(((a.max(b)+Vector2.ONE*PATH_LOCAL_REACH)/PATH_CELL).floor())
			for x in range(lo.x,hi.x+1):
				for y in range(lo.y,hi.y+1):
					var key := Vector2i(x,y)
					if not _path_cells.has(key): _path_cells[key]=[]
					_path_cells[key].append([a,b])

func local_path_distance(p: Vector2) -> float:
	if not expanded_run: return path_distance_xz(p)
	var best := PATH_LOCAL_REACH
	for seg in _path_cells.get(Vector2i((p/PATH_CELL).floor()),[]):
		best = minf(best,_segment_distance(p,seg[0],seg[1]))
	return best

## Actual walking spurs to the rim; later district variants can add their own
## endpoints through the same map_junctions() and walkways() interfaces.
func _build_rim_lookouts() -> void:
	# Only the two broader gaps between districts: a short forest-facing
	# overlook and a distant burial-facing ridge. Both actually hit the rim.
	var by_span: Array[Dictionary] = links.duplicate()
	by_span.sort_custom(func(a: Dictionary,b: Dictionary) -> bool:
		var p: PackedVector2Array = a.points
		var q: PackedVector2Array = b.points
		return absf(p[0].angle_to(p[-1]))>absf(q[0].angle_to(q[-1])))
	for i in 2:
		var leg := by_span[i]
		var points: PackedVector2Array = leg.points
		# First viewpoint has an accessible approach from the nearer
		# forest, before traversing the entire rim. The second lies deeper
		# between the far districts and offers an actual longer expedition.
		var idx := points.size() >> 1
		if i==0:
			if near_zone(leg.from): idx=3
			elif near_zone(leg.to): idx=points.size()-4
		var anchor := points[idx]
		var end := anchor.normalized()*(world_radius-1.6)
		var id := &"long_ridge" if i==0 else &"far_cairn"
		var track := PackedVector2Array([anchor,end])
		var spot := {"id": id,"at":end,"zone":zone_at_xz(end),"label":"Outer ridge" if i==0 else "Far cairn",
			"from":leg.from,"to":leg.to,"points":track}
		rim_lookouts.append(spot)
		_walkways.append({"id":id,"points":track})

## Four district nameplates, real windfall forks and reached lookout endpoints.
## This is generation metadata; the journal only publishes physical discovery.
func map_junctions() -> Array[Dictionary]:
	var out: Array[Dictionary] = crossroads.duplicate()
	if not forest_shortcut.is_empty(): out.append_array(forest_shortcut.junctions)
	out.append_array(rim_lookouts)
	if not swamp_crossing.is_empty(): out.append_array(swamp_crossing.junctions)
	if not graveyard_watch.is_empty(): out.append_array(graveyard_watch.junctions)
	if not ruins_gate.is_empty(): out.append(ruins_gate.junction)
	if not quiet_branch.is_empty(): out.append_array(quiet_branch.junctions)
	return out

## All paths that are actually worn into the ground and protected from solids.
## Only primary `paths` have their start inside the ritual clearing.
func walkways() -> Array[Dictionary]:
	return _walkways

## The four actual district routes meet on an outer pilgrimage loop. The
## tangential legs keep the loop away from the original district landmarks;
## the held radius prevents shortcuts crossing the pit or another trail.
func _build_outer_links() -> void:
	var ordered: Array[Dictionary] = []
	for path in paths:
		var pts: PackedVector2Array = path["points"]
		var anchor: Vector2 = pts[-1]
		ordered.append({"zone": path["zone"], "at": anchor, "angle": fposmod(anchor.angle(), TAU)})
	ordered.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["angle"]) < float(b["angle"]))
	var ring_rng := rng_for("outer_pilgrimage")
	for i in ordered.size():
		var a: Dictionary = ordered[i]
		var b: Dictionary = ordered[(i + 1) % ordered.size()]
		var p: Vector2 = a["at"]
		var q: Vector2 = b["at"]
		var aa: float = a["angle"]
		var bb: float = b["angle"]
		if bb <= aa:
			bb += TAU
		# A short tangential bend at each junction, then an arc outside all
		# landmark centres. At least about 6m sideways from the near landmarks.
		var inset := minf(0.24, (bb - aa) * 0.26)
		var first := aa + inset
		var last := bb - inset
		var rim := ring_rng.randf_range(83.5, 89.0)
		var pts := PackedVector2Array([p, Vector2.from_angle(first) * p.length(), Vector2.from_angle(first) * rim])
		var segments := maxi(1, ceili((last - first) / 0.22))
		for j in range(1, segments + 1):
			var t := float(j) / segments
			pts.append(Vector2.from_angle(lerpf(first, last, t)) * (rim + sin(t * PI) * 1.0))
		pts.append(Vector2.from_angle(last) * q.length())
		pts.append(q)
		links.append({"from": a["zone"], "to": b["zone"], "points": pts})
		crossroads.append({"zone": a["zone"], "at": p, "from": ordered[(i - 1 + ordered.size()) % ordered.size()]["zone"], "to": b["zone"]})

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

## The initial decor planner needs both the winning district and its depth.
## Evaluate the same score/border rule once (same order/tie rule), rather
## than repeating every noise sample in zone_at_xz + zone_depth_xz. The
## ordinary per-actor zone_at path stays allocation-free and untouched.
func zone_plan_sample_xz(p: Vector2) -> Dictionary:
	if p.length() < clearing_radius + noise(p * 2.0) * 1.2:
		return {"id": CLEARING, "zone": {}, "depth": 1.0}
	var best: Dictionary = zones[0]
	var best_score := INF
	for z in zones:
		var score := _score(z, p)
		if score < best_score:
			best_score = score
			best = z
	return {"id": best["id"], "zone": best, "depth": clampf(1.0-best_score,0.0,1.0)}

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
	for path in _walkways:
		var pts: PackedVector2Array = path["points"]
		for i in pts.size() - 1:
			best = minf(best, _segment_distance(p, pts[i], pts[i + 1]))
	return best

## Movement surfaces are stateless: the player's actual ground position is
## the only input. No slowdown outside the small authored rectangle, even on
## the other (dry) path through this same biome.
## Presence is derived from the actual local authored core, not a zone-wide
## buff. The wave clock owns all temporary/single-use behaviour.
func is_quiet_branch_at(p: Vector3) -> bool:
	return QUIET_BRANCH.contains(quiet_branch,Vector2(p.x,p.z))

func swamp_speed_factor(p: Vector3) -> float:
	return SWAMP_CROSSING.movement_factor(swamp_crossing,Vector2(p.x,p.z))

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
