class_name WorldBuilder
extends Node3D
## Builds the explorable world around the ritual clearing from a WorldLayout.
##
## The clearing itself is still the Arena's (scripts/world/arena.gd); this adds what lies
## around it: ground that shades from zone to zone, the four zones' decoration, paths
## out of the clearing, the edge of the world, and the ritual barrier that keeps the boss
## fight in the clearing.
##
## Performance shape, measured on the slice before this existed: 84 % of its ~2150 draw
## calls were shadow passes, because every separate MeshInstance3D is drawn again for
## each shadow cascade and each face of the pit light's cube shadow. So here:
##
##   - each decoration kind (a pine is a trunk and three cones) is merged into ONE mesh
##     with vertex colours, and all of a kind within a 14 m chunk are ONE MultiMesh —
##     one draw per kind per chunk, culled per chunk;
##   - things lying on the ground (bones, runes, reeds, pools, grass) cast no shadow;
##   - decoration lives on its own render layer, which the pit light does not take
##     shadows from, so the forest is not redrawn into six cube faces.
##
## Everything placed is planned first by plan(), a pure function of the layout, so the
## same seed always gives the same world and tests can check the plan without a window.

const RUINS_GATE := preload("res://scripts/world/ruins_gate.gd")
const CAT_REFUGE := preload("res://scripts/world/cat_refuge.gd")
const CHUNK := 14.0
## World decoration's render layer. The camera and the moon see it; the pit light's
## shadow does not take casters from it.
const DECOR_LAYER := 1 << 12
const CELL := 2.3
# Bigger world, coarser open-country sampling and capped visual neighborhood.
# Local solid spacing stays unchanged; no square increase in visible meshes.
const RUN_DECOR_CELL := 3.2
const RUN_CHUNK := 23.0
const RUN_VISIBILITY_END := 55.0
const CLEARING_APRON := 1.6       # no world decoration this close outside the clearing
const EDGE_RING := 5.0            # depth of the treeline beyond the world's edge
const VISIBILITY_END := 72.0
const BARRIER_HEIGHT := 2.4
const BARRIER_ALPHA := 0.16
const THREAT_LAYERS := preload("res://scripts/presentation/threat_layers.gd")
const SEALS := preload("res://scripts/world/pilgrim_seals.gd")
const LANDFORMS := preload("res://scripts/world/pilgrim_landforms.gd")
const SOIL_SHADER := preload("res://shaders/pilgrim_soil.gdshader")
const SOIL_GRAIN := preload("res://assets/environment/pilgrim/soil_grain.png")
const MINERAL_EARTH:=Color("39383c")
const FOREST_DELTA:=Color("34392c")-MINERAL_EARTH
const SWAMP_DELTA:=Color("263a36")-MINERAL_EARTH
const RUINS_DELTA:=Color("4a3c31")-MINERAL_EARTH
const PATH_CLAY:=Color("534b3e")
var _terrain_weights := Vector4.ZERO
const DECOR_SHADER := preload("res://shaders/world_decor.gdshader")
const ROUTE_TRIAL := preload("res://scripts/world/ritual_routes.gd")
const QUIET_BRANCH_VIEW := preload("res://scripts/world/quiet_branch_view.gd")
const SWAMP_CROSSING_VIEW := preload("res://scripts/world/swamp_crossing_view.gd")
const WINDFALL_VIEW := preload("res://scripts/world/forest_windfall_view.gd")
const DISTRICT_WAYMARKS := preload("res://scripts/world/district_waymarks.gd")

@export var world_seed: int = WorldLayout.DEFAULT_SEED
## The explicit D16 scene or -- --route-trial retains its old 41m comparison
## map. Ordinary RUN now uses the larger D20 profile. SLICE stays unchanged.
@export var trial_routes := false

var layout: WorldLayout
var _kinds: Dictionary = {}       # key -> {mesh, emissive_mesh, material, emissive_material, shadow}
var _decor_root: Node3D
var _particles: Array[GPUParticles3D] = []
## Only tiny, collider-free scatter gets a reduced visible-instance count.
## Reeds, landmarks, path stones, pools, gate/refuge and far silhouettes stay full.
const TINY_DENSITY_KINDS := [&"grass", &"dry_grass", &"rubble", &"bones"]
var _density_meshes: Array[MultiMeshInstance3D] = []
var _barrier_body: StaticBody3D
var _barrier_mesh: MeshInstance3D
var _barrier_material: StandardMaterial3D
var _barrier_on: bool = false
var _barrier_tween: Tween

func _ready() -> void:
	add_to_group("world_builder")
	var run := not RunState.is_slice()
	var comparison := trial_routes or OS.get_cmdline_user_args().has("--route-trial")
	layout = WorldLayout.new(RunState.run_seed if run else world_seed, run, run and not comparison)
	World.use_layout(layout)
	_build_ground()
	_decor_root = Node3D.new()
	_decor_root.name = "Decor"
	add_child(_decor_root)
	if not layout.ruins_gate.is_empty():
		var gate := RUINS_GATE.new()
		gate.name = "RuinsGate"
		gate.site = layout.ruins_gate
		add_child(gate)
	_build_decor(plan(layout))
	# Plan after every ordinary decor/gate circle has registered; no existing
	# path, prop or random stream is regenerated to force a shelter.
	if layout.expanded_run:
		layout.cat_refuge=CAT_REFUGE.plan(layout)
		if not layout.cat_refuge.is_empty():
			var refuge:=CAT_REFUGE.new()
			refuge.name="CatRefuge"
			refuge.site=layout.cat_refuge
			add_child(refuge)
	_build_edge()
	_build_far_forest()
	_build_atmosphere()
	_build_barrier()
	if layout.route_variant:
		var routes := ROUTE_TRIAL.new()
		routes.name = "ForkedOmens"
		routes.layout = layout
		add_child(routes)
	if layout.expanded_run:
		var waymarks := DISTRICT_WAYMARKS.new()
		waymarks.name = "DistrictWaymarks"
		waymarks.layout = layout
		add_child(waymarks)
	if not layout.swamp_crossing.is_empty():
		var crossing := SWAMP_CROSSING_VIEW.new()
		crossing.name = "SwampCrossingGuide"
		crossing.data = layout.swamp_crossing
		add_child(crossing)
	if not layout.quiet_branch.is_empty():
		var quiet := QUIET_BRANCH_VIEW.new()
		quiet.name = "QuietBranchGuide"
		quiet.data = layout.quiet_branch
		add_child(quiet)
	ViewModes.props_changed.connect(func(on: bool) -> void: _decor_root.visible = on)
	ViewModes.particles_changed.connect(func(_on: bool) -> void: _sync_graphics())
	Accessibility.graphics_changed.connect(_sync_graphics)
	_sync_graphics()
	Events.level_state_changed.connect(_on_level_state)
	Events.victory_beat.connect(func(beat: String) -> void:
		if beat == "release":
			set_barrier(false))

# --- the plan ------------------------------------------------------------------------------

## Every decoration to place: {key, zone, xform, shadow, colliders: Array[Vector3(x, z, r)]}.
## Deterministic for a layout. Solid things never overlap, never sit on a path, never stand
## in the clearing or its apron, and leave room to walk between them.
static func plan(l: WorldLayout) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var rng := l.rng_for("decor")
	var solids := {}    # coarse grid of footprints already taken, for spacing
	# The trial's more variable paths additionally protect their entire walkable
	# corridor using actual collider circles, not merely decorative centroids.
	var physical_taken := {}
	var specs: Dictionary = {}
	# One landmark at each zone's heart, placed first so nothing crowds it: the thing a
	# player remembers a zone by and steers toward.
	for z in l.zones:
		var lm: StringName = LANDMARKS[z["id"]]
		var lspec := _cached_spec(specs, lm)
		var c: Vector2 = z["centre"]
		var lscale: float = lspec["scale"][1]
		_take(solids, c, lspec["footprint"] * lscale)
		var landmark := _entry(lm, z["id"], c, PI + l.rng_for("landmark:%s" % z["id"]).randf_range(-0.3, 0.3), lscale, lspec)
		out.append(landmark)
		if l.route_variant:
			_trial_take(physical_taken, landmark)
	if not l.forest_shortcut.is_empty():
		var fork := l.forest_shortcut
		var along: Vector2 = fork.forward
		var yaw := atan2(along.x, along.y)
		var timber := _entry(&"windfall_trunk", WorldLayout.FOREST, fork.timber, yaw, 1.0, _cached_spec(specs, &"windfall_trunk"))
		out.append(timber)
		_take(solids, fork.timber, 3.8)
		_trial_take(physical_taken, timber)
		for pts: PackedVector2Array in [fork.short, fork.long]:
			var kind := &"windfall_claw" if pts.size() == 2 else &"windfall_lantern"
			for end in [0, -1]:
				var heading := (pts[1 if end == 0 else -2]-pts[end]).normalized()
				var sign_at := pts[end]+heading*3.0+heading.orthogonal()*.90
				out.append(_entry(kind,WorldLayout.FOREST,sign_at,yaw,1.0,_cached_spec(specs, kind)))
	if not l.graveyard_watch.is_empty():
		var watch := l.graveyard_watch
		for c: Vector2 in watch.vaults:
			var door := (watch.mid as Vector2)-c
			var crypt := _entry(&"crypt",WorldLayout.GRAVEYARD,c,atan2(door.x,door.y),.65,_cached_spec(specs,&"crypt"))
			out.append(crypt)
			_take(solids,c,1.70)
			_trial_take(physical_taken,crypt)
		# Two raised gate markers at the aisle's actual watch thresholds. On
		# the bypass, groups of votive candles mark a procession instead.
		for sgn in [-1,1]:
			var gate: Vector2 = watch.mid+watch.forward*sgn*WorldLayout.GRAVE_WATCH.WATCH_HALF
			for lateral in [-1,1]:
				var stake: Vector2 = gate+watch.side*WorldLayout.GRAVE_WATCH.WATCH_WIDTH*lateral
				_take(solids,stake,.22)
				out.append(_entry(&"grave_watch_pike",WorldLayout.GRAVEYARD,stake,0,1,_cached_spec(specs,&"grave_watch_pike")))
		for i in [1,2]:
			var candle: Vector2 = watch.long[i]+watch.side*.9
			out.append(_entry(&"candles",WorldLayout.GRAVEYARD,candle,0,1.4,_cached_spec(specs,&"candles")))
	# The gate is real, changeable terrain, not static decoration. Reserve its
	# fixed walls both visually and physically before scattering scenic props.
	if not l.ruins_gate.is_empty():
		for at: Vector2 in l.ruins_gate.fixed:
			_take(solids,at,l.GATE_PLAN.RADIUS)
			_take(physical_taken,at,l.GATE_PLAN.RADIUS)
	var grid_step := RUN_DECOR_CELL if l.expanded_run else CELL
	var steps := int(ceil(l.world_radius * 2.0 / grid_step))
	# Candidates on a jittered grid, then taken in a shuffled order: taken in raster order
	# the spacing rule lined trees up in rows.
	var candidates := []
	for gx in steps:
		for gz in steps:
			candidates.append([Vector2(-l.world_radius + (gx + rng.randf()) * grid_step, -l.world_radius + (gz + rng.randf()) * grid_step),
				rng.randf(), rng.randf(), rng.randf() * TAU, rng.randf(), rng.randf()])
	for i in range(candidates.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = candidates[i]
		candidates[i] = candidates[j]
		candidates[j] = tmp
	for cand in candidates:
		if true:
			var p: Vector2 = cand[0]
			var roll: float = cand[1]
			var pick: float = cand[2]
			var yaw: float = cand[3]
			var size: float = cand[4]
			var bleed: float = cand[5]
			var r := p.length()
			if r < l.clearing_radius + CLEARING_APRON or r > l.world_radius - 0.6:
				continue
			# Leave the exact wet rectangle and its visible edge free of
			# random ground cover/trees; the authored surface supplies its art.
			if WorldLayout.SWAMP_CROSSING.muck_distance(l.swamp_crossing,p)<.6:
				continue
			var sample := l.zone_plan_sample_xz(p)
			var zone: StringName = sample["id"]
			if zone == WorldLayout.CLEARING:
				continue
			var z: Dictionary = sample["zone"]
			var depth: float = sample["depth"]
			var path_distance := l.local_path_distance(p)
			var on_path := path_distance < l.path_width * 0.5 + 0.6
			# Denser toward a zone's heart, thinning toward its borders and the clearing.
			var chance := 0.5 * float(z["density"]) * (0.45 + 0.55 * depth) * clampf((r - l.clearing_radius) / 6.0, 0.35, 1.0)
			# Maintain real district content, not an enlarged empty lawn. Expanded
			# ground gets modestly denser only where the actual collider planner permits.
			if l.expanded_run:
				chance = minf(0.94, chance * (1.55 if path_distance<7.8 else 1.30))
			if roll < chance and not on_path:
				var kind := _weighted(z["decor"], pick)
				# Toward its border a zone gives way to the wild wood around everything,
				# so zones grow into one another instead of ending in bare ground.
				if zone != WorldLayout.FOREST and bleed < (1.0 - depth) * 0.4:
					kind = &"pine" if bleed < (1.0 - depth) * 0.25 else &"dead_tree"
				var spec := _cached_spec(specs, kind)
				var scale := lerpf(spec["scale"][0], spec["scale"][1], size)
				var footprint: float = spec["footprint"] * scale
				if kind == &"gravestone":
					# Graves stand in rough rows facing the same way (and the camera), which
					# is most of what makes a scatter of stones read as a cemetery.
					yaw = PI + (pick - 0.5) * 0.35
					p.y = snappedf(p.y, 2.3) + (size - 0.5) * 0.4
					# The snapped gravestone is a new ground point; refresh the
					# cache before both its corridor and fallback-cover tests.
					path_distance = l.local_path_distance(p)
					if path_distance < l.path_width * 0.5 + 0.6 \
							or p.length() < l.clearing_radius + CLEARING_APRON:
						continue
				if _room(solids, p, footprint):
					var entry := _entry(kind, zone, p, yaw, scale, spec)
					if l.route_variant and not _trial_clear(l, physical_taken, entry):
						continue
					_take(solids, p, footprint)
					out.append(entry)
					if l.route_variant:
						_trial_take(physical_taken, entry)
					continue
			# Ground cover between the larger pieces: not on paths' centres, no collision.
			if roll > 0.62 and path_distance > l.path_width * 0.3:
				var cover := _ground_cover(zone)
				if cover != &"":
					var cspec := _cached_spec(specs, cover)
					out.append(_entry(cover, zone, p, yaw, lerpf(cspec["scale"][0], cspec["scale"][1], size), cspec))
	# The paths: flat stones down the middle, candles where each leaves the clearing.
	var path_rng := l.rng_for("paths_decor")
	for path in l.walkways():
		var primary := path.has("zone")
		var pts: PackedVector2Array = path["points"]
		for i in pts.size() - 1:
			var seg := pts[i + 1] - pts[i]
			# The outer connectors are a weathered pilgrim track, sparser stones
			# than the primary paths; the ground shader still marks the full route.
			var steps2 := int(seg.length() / (1.5 if primary else 2.4))
			for k in steps2:
				var q := pts[i] + seg * (float(k) + path_rng.randf() * 0.6) / float(steps2)
				q += Vector2(-seg.y, seg.x).normalized() * path_rng.randf_range(-0.5, 0.5)
				var sspec := _cached_spec(specs, &"path_stone")
				var entry := _entry(&"path_stone", &"path", q, path_rng.randf() * TAU, path_rng.randf_range(0.8, 1.2), sspec)
				if (not l.expanded_run or not _near_crossroad(l, q)) and WorldLayout.SWAMP_CROSSING.muck_distance(l.swamp_crossing,q)>.4:
					out.append(entry)
		if not primary:
			continue
		var mouth := pts[0] + (pts[1] - pts[0]).normalized() * 3.2
		var side := Vector2(-(pts[1] - pts[0]).y, (pts[1] - pts[0]).x).normalized()
		for sgn in [-1.0, 1.0]:
			var cspec := _cached_spec(specs, &"candles")
			out.append(_entry(&"candles", &"path", mouth + side * sgn * (l.path_width * 0.5 + 0.4), path_rng.randf() * TAU, 1.2, cspec))
	if l.expanded_run:
		# Four authored low-profile junctions using existing shapes/materials.
		# These are safe floor inlays, not collision or new rewards.
		for site in l.crossroads:
			var kind: StringName = CROSSROAD_MARKS[site["zone"]]
			var at: Vector2 = site["at"]
			out.append(_entry(kind, site["zone"], at, atan2(-at.x, -at.y), 1.0, _cached_spec(specs, kind)))
	# The two genuine dead-end viewpoints are marked without adding solid
	# obstacles to their return paths or creating a reward at the boundary.
	if l.expanded_run:
		for vista in l.rim_lookouts:
			var at: Vector2 = vista.at
			var kind := &"crossroad_forest" if vista.id==&"long_ridge" else &"crossroad_grave"
			out.append(_entry(kind, vista.zone, at, atan2(-at.x,-at.y), .85, _cached_spec(specs,kind)))
	# The treeline beyond the edge: a dense dark wall the player never reaches.
	var edge_rng := l.rng_for("edge")
	var ring_count := int(TAU * (l.world_radius + 2.0) / 1.7)
	for i in ring_count:
		for row in 3:
			var a := TAU * (float(i) + edge_rng.randf() * 0.8) / float(ring_count)
			var rr := l.world_radius + 0.8 + float(row) * 1.7 + edge_rng.randf() * 1.2
			var spec := _cached_spec(specs, &"edge_pine")
			var exterior := _entry(&"edge_pine", &"edge", Vector2(cos(a), sin(a)) * rr, edge_rng.randf() * TAU,
				lerpf(spec["scale"][0], spec["scale"][1], edge_rng.randf()), spec)
			# Every tree in this belt is already BEYOND the solid world wall:
			# trunk radius <= .544, tree centre >= R+.8. It stays visual,
			# but 1000+ physically unreachable cylinders are unnecessary.
			# Legacy layout retains its original collision plan verbatim.
			if l.expanded_run: exterior.colliders.clear()
			out.append(exterior)
	return out

const CROSSROAD_MARKS := {
	WorldLayout.FOREST: &"crossroad_forest",
	WorldLayout.SWAMP: &"crossroad_swamp",
	WorldLayout.GRAVEYARD: &"crossroad_grave",
	WorldLayout.RUINS: &"crossroad_ruins",
}

static func _near_crossroad(l: WorldLayout, at: Vector2) -> bool:
	for site in l.crossroads:
		if at.distance_squared_to(site["at"]) < 2.0 * 2.0:
			return true
	return false

const LANDMARKS := {
	WorldLayout.FOREST: &"ancient_pine",
	WorldLayout.SWAMP: &"mega_mushroom",
	WorldLayout.GRAVEYARD: &"crypt",
	WorldLayout.RUINS: &"arch",
}

static func _entry(kind: StringName, zone: StringName, p: Vector2, yaw: float, scale: float, spec: Dictionary) -> Dictionary:
	var basis := Basis(Vector3.UP, yaw).scaled(Vector3.ONE * scale)
	var colliders: Array[Vector3] = []
	for c: Vector3 in spec["colliders"]:
		var local := basis * Vector3(c.x, 0.0, c.y)
		colliders.append(Vector3(p.x + local.x, p.y + local.z, c.z * scale))
	return {"key": StringName("%s@%s" % [kind, zone]), "kind": kind, "zone": zone,
		"xform": Transform3D(basis, Vector3(p.x, 0.0, p.y)), "shadow": spec["shadow"], "colliders": colliders}

static func _weighted(weights: Dictionary, u: float) -> StringName:
	var total := 0.0
	for k in weights:
		total += float(weights[k])
	var t := u * total
	for k in weights:
		t -= float(weights[k])
		if t <= 0.0:
			return k
	return weights.keys()[-1]

static func _ground_cover(zone: StringName) -> StringName:
	match zone:
		WorldLayout.FOREST, WorldLayout.SWAMP:
			return &"grass"
		WorldLayout.GRAVEYARD:
			return &"dry_grass"
		WorldLayout.RUINS:
			return &"rubble"
	return &""

static func _room(taken: Dictionary, p: Vector2, footprint: float) -> bool:
	var c := Vector2i(floori(p.x / 4.0), floori(p.y / 4.0))
	for dx in range(-2, 3):
		for dz in range(-2, 3):
			var occupants = taken.get(c + Vector2i(dx, dz))
			if occupants == null:
				continue
			for o: Vector3 in occupants:
				# 0.9 m between footprints: room for the player (0.8 m across) to pass.
				if Vector2(o.x, o.y).distance_to(p) < o.z + footprint + 0.9:
					return false
	return true

static func _take(taken: Dictionary, p: Vector2, footprint: float) -> void:
	var c := Vector2i(floori(p.x / 4.0), floori(p.y / 4.0))
	if not taken.has(c):
		taken[c] = []
	taken[c].append(Vector3(p.x, p.y, footprint))

## Keep the path's full width safe for a carrying player in the trial. Actual
## collider extents (including offset parts of logs/graves/walls) govern this,
## while default-map generation retains the original planner byte for byte.
static func _trial_clear(l: WorldLayout, taken: Dictionary, entry: Dictionary) -> bool:
	for col: Vector3 in entry["colliders"]:
		var at := Vector2(col.x, col.y)
		if at.length() - col.z < l.clearing_radius + CLEARING_APRON \
				or at.length() + col.z > l.world_radius - 0.2:
			return false
		# Muck extends slightly beyond the normal protected path width.
		# Test actual collider extents, not a decoration's centroid.
		if WorldLayout.SWAMP_CROSSING.muck_distance(l.swamp_crossing,at) < col.z+.35:
			return false
		if l.local_path_distance(at) < l.path_width * 0.5 + col.z + 0.5:
			return false
		if not _room(taken, at, col.z):
			return false
	return true

static func _trial_take(taken: Dictionary, entry: Dictionary) -> void:
	# A single piece can own overlapping parts (e.g. the crypt) by design.
	for col: Vector3 in entry["colliders"]:
		_take(taken, Vector2(col.x, col.y), col.z)

# --- kinds ---------------------------------------------------------------------------------

## What a kind is made of, in its own space: parts [mesh, Transform3D, colour, emissive],
## solid colliders [Vector3(x, z, radius)], footprint for spacing, scale range, shadow.
static func _cached_spec(cache: Dictionary, kind: StringName) -> Dictionary:
	if not cache.has(kind): cache[kind]=_kind_spec(kind)
	return cache[kind]

static func _kind_spec(kind: StringName) -> Dictionary:
	var T := func(pos: Vector3, rot: Vector3 = Vector3.ZERO, scl: Vector3 = Vector3.ONE) -> Transform3D:
		return Transform3D(Basis.from_euler(rot).scaled(scl), pos)
	var spec := {"parts": [], "colliders": [], "footprint": 0.5, "scale": [0.85, 1.15], "shadow": true}
	if kind in [&"windfall_trunk", &"windfall_claw", &"windfall_lantern"]:
		return WINDFALL_VIEW.kind_spec(kind, T)
	match kind:
		&"pine", &"edge_pine":
			var leaf := Palette.ZONE_FOREST_DECOR if kind == &"pine" else Palette.FAR_FOREST.lerp(Palette.ZONE_FOREST_DECOR, 0.4)
			var leaf2 := Palette.ZONE_FOREST_DECOR_ALT if kind == &"pine" else leaf
			spec["parts"] = [
				[Resources.cylinder(0.14, 0.26, 2.2, 7), T.call(Vector3(0, 1.1, 0)), Palette.BARK, false],
				[Resources.cylinder(0.001, 1.35, 2.1, 8), T.call(Vector3(0, 2.6, 0)), leaf, false],
				[Resources.cylinder(0.001, 1.05, 1.8, 8), T.call(Vector3(0, 3.6, 0)), leaf.lerp(leaf2, 0.5), false],
				[Resources.cylinder(0.001, 0.70, 1.5, 8), T.call(Vector3(0, 4.5, 0)), leaf2, false],
			]
			spec["colliders"] = [Vector3(0, 0, 0.32)]
			spec["footprint"] = 0.85
			spec["scale"] = [0.8, 1.3] if kind == &"pine" else [1.1, 1.7]
		&"ancient_pine":
			spec = _kind_spec(&"pine")
			spec["colliders"] = [Vector3(0, 0, 0.32)]
			spec["scale"] = [2.3, 2.3]
			spec["footprint"] = 1.0
		&"mega_mushroom":
			spec = _kind_spec(&"giant_mushroom")
			spec["scale"] = [2.4, 2.4]
		&"obelisk":
			var ob := Palette.ZONE_GRAVEYARD_DECOR_ALT
			spec["parts"] = [
				[Resources.box(Vector3(0.9, 0.3, 0.9)), T.call(Vector3(0, 0.15, 0)), Palette.ZONE_GRAVEYARD_DECOR, false],
				[Resources.cylinder(0.22, 0.34, 2.4, 4), T.call(Vector3(0, 1.5, 0), Vector3(0, PI * 0.25, 0)), ob, false],
				[Resources.cylinder(0.001, 0.25, 0.45, 4), T.call(Vector3(0, 2.92, 0), Vector3(0, PI * 0.25, 0)), ob, false],
			]
			spec["colliders"] = [Vector3(0, 0, 0.55)]
			spec["footprint"] = 0.9
		&"grave_watch_pike":
			# Consecrated iron tooth, a ribbed warden's post; visual only.
			spec.parts = [
				[Resources.cylinder(.12,.22,.25,5),T.call(Vector3(0,.125,0)),Palette.STONE,false],
				[Resources.cylinder(.055,.085,.68,5),T.call(Vector3(0,.55,0)),Palette.BONE,false],
				[Resources.cylinder(.001,.13,.23,4),T.call(Vector3(0,1.0,0)),Palette.CANDLE,true],
				[Resources.box(Vector3(.38,.09,.09)),T.call(Vector3(0,.73,0)),Palette.BONE,false]]
			spec.shadow = false
		&"crypt":
			var cr := Palette.ZONE_GRAVEYARD_DECOR
			spec["parts"] = [
				[Resources.box(Vector3(3.4, 2.2, 3.0)), T.call(Vector3(0, 1.1, 0)), cr, false],
				[Resources.box(Vector3(3.8, 0.3, 3.4)), T.call(Vector3(0, 2.35, 0)), Palette.ZONE_GRAVEYARD_DECOR_ALT, false],
				[Resources.cylinder(0.001, 2.5, 1.2, 4), T.call(Vector3(0, 3.1, 0), Vector3(0, PI * 0.25, 0), Vector3(1.0, 1.0, 0.9)), cr, false],
				[Resources.box(Vector3(1.1, 1.6, 0.1)), T.call(Vector3(0, 0.8, 1.52)), Color(0.03, 0.03, 0.05), false],
				[Resources.sphere(0.07, 4, 6), T.call(Vector3(-0.75, 1.7, 1.56)), Palette.CANDLE, true],
				[Resources.sphere(0.07, 4, 6), T.call(Vector3(0.75, 1.7, 1.56)), Palette.CANDLE, true],
			]
			spec["colliders"] = [Vector3(-0.9, -0.8, 1.0), Vector3(0.9, -0.8, 1.0), Vector3(-0.9, 0.8, 1.0), Vector3(0.9, 0.8, 1.0)]
			spec["footprint"] = 2.6
			spec["scale"] = [1.0, 1.0]
		&"arch":
			var ar := Palette.ZONE_RUINS_DECOR_ALT
			spec["parts"] = [
				[Resources.cylinder(0.4, 0.46, 3.6, 10), T.call(Vector3(-1.6, 1.8, 0)), ar, false],
				[Resources.cylinder(0.4, 0.46, 3.6, 10), T.call(Vector3(1.6, 1.8, 0)), ar, false],
				[Resources.box(Vector3(4.4, 0.6, 1.0)), T.call(Vector3(0, 3.85, 0)), ar.lightened(0.05), false],
				[Resources.box(Vector3(1.2, 0.035, 1.2)), T.call(Vector3(0, 0.02, 0.0), Vector3(0, PI * 0.25, 0)), Palette.ZONE_RUINS_ACCENT, true],
			]
			spec["colliders"] = [Vector3(-1.6, 0, 0.55), Vector3(1.6, 0, 0.55)]
			spec["footprint"] = 2.2
			spec["scale"] = [1.0, 1.0]
		&"log":
			spec["parts"] = [
				[Resources.cylinder(0.26, 0.30, 2.6, 8), T.call(Vector3(0, 0.27, 0), Vector3(0, 0, PI * 0.5)), Palette.BARK, false],
				[Resources.cylinder(0.27, 0.27, 0.04, 8), T.call(Vector3(1.31, 0.27, 0), Vector3(0, 0, PI * 0.5)), Palette.BONE.darkened(0.55), false],
			]
			spec["colliders"] = [Vector3(-0.8, 0, 0.32), Vector3(0, 0, 0.32), Vector3(0.8, 0, 0.32)]
			spec["footprint"] = 1.4
			spec["shadow"] = true
		&"rock":
			spec["parts"] = [
				[Resources.sphere(0.6, 5, 7), T.call(Vector3(0, 0.22, 0), Vector3.ZERO, Vector3(1.3, 0.75, 1.0)), Palette.STONE, false],
				[Resources.sphere(0.36, 4, 6), T.call(Vector3(0.55, 0.12, 0.35), Vector3.ZERO, Vector3(1.0, 0.7, 1.1)), Palette.STONE_LIGHT, false],
			]
			spec["colliders"] = [Vector3(0, 0, 0.7)]
			spec["footprint"] = 0.95
			spec["scale"] = [0.7, 1.4]
		&"mushroom":
			spec["parts"] = [
				[Resources.cylinder(0.045, 0.06, 0.26, 6), T.call(Vector3(0, 0.13, 0)), Palette.MUSHROOM_STEM, false],
				[Resources.sphere(0.15, 5, 8), T.call(Vector3(0, 0.29, 0), Vector3.ZERO, Vector3(1, 0.6, 1)), Palette.MUSHROOM_CAP, true],
				[Resources.cylinder(0.035, 0.045, 0.18, 6), T.call(Vector3(0.24, 0.09, 0.1)), Palette.MUSHROOM_STEM, false],
				[Resources.sphere(0.11, 5, 8), T.call(Vector3(0.24, 0.2, 0.1), Vector3.ZERO, Vector3(1, 0.6, 1)), Palette.MUSHROOM_CAP, true],
			]
			spec["shadow"] = false
			spec["footprint"] = 0.4
		&"giant_mushroom":
			spec["parts"] = [
				[Resources.cylinder(0.22, 0.34, 2.0, 8), T.call(Vector3(0, 1.0, 0)), Palette.MUSHROOM_STEM.darkened(0.25), false],
				[Resources.sphere(1.1, 6, 10), T.call(Vector3(0, 2.05, 0), Vector3.ZERO, Vector3(1, 0.42, 1)), Palette.ZONE_SWAMP_DECOR_ALT, true],
			]
			spec["colliders"] = [Vector3(0, 0, 0.42)]
			spec["footprint"] = 1.2
			spec["scale"] = [0.7, 1.35]
		&"reeds":
			var parts := []
			for i in 6:
				var a := TAU * float(i) / 6.0
				parts.append([Resources.cylinder(0.001, 0.035, 1.2, 4),
					T.call(Vector3(cos(a) * 0.22, 0.6, sin(a) * 0.22), Vector3(sin(a) * 0.12, 0, cos(a) * 0.12)),
					Palette.ZONE_SWAMP_DECOR.lightened(0.15), false])
			spec["parts"] = parts
			spec["shadow"] = false
			spec["footprint"] = 0.35
		&"path_stone":
			spec["parts"] = [
				[Resources.cylinder(0.32, 0.36, 0.06, 7), T.call(Vector3(0, 0.02, 0), Vector3.ZERO, Vector3(1.25, 1, 0.9)), Palette.STONE_LIGHT, false],
				[Resources.cylinder(0.2, 0.24, 0.05, 6), T.call(Vector3(0.45, 0.015, 0.2), Vector3.ZERO, Vector3(1.1, 1, 0.8)), Palette.STONE, false],
			]
			spec["shadow"] = false
			spec["footprint"] = 0.3
		&"pool":
			spec["parts"] = [
				[Resources.cylinder(1.5, 1.5, 0.03, 16), T.call(Vector3(0, 0.012, 0)), Color(0.05, 0.11, 0.095), false],
				[Resources.cylinder(0.22, 0.22, 0.02, 8), T.call(Vector3(0.6, 0.03, 0.3)), Palette.ZONE_SWAMP_DECOR.lightened(0.25), false],
				[Resources.cylinder(0.16, 0.16, 0.02, 8), T.call(Vector3(-0.5, 0.03, -0.4)), Palette.ZONE_SWAMP_DECOR.lightened(0.25), false],
			]
			spec["shadow"] = false
			spec["footprint"] = 1.7
			spec["scale"] = [0.8, 1.6]
		&"dead_tree":
			spec["parts"] = [
				[Resources.cylinder(0.11, 0.24, 3.2, 6), T.call(Vector3(0, 1.6, 0)), Palette.BARK.lightened(0.12), false],
				[Resources.cylinder(0.04, 0.09, 1.4, 5), T.call(Vector3(0.45, 2.5, 0), Vector3(0, 0, -0.9)), Palette.BARK.lightened(0.12), false],
				[Resources.cylinder(0.035, 0.08, 1.1, 5), T.call(Vector3(-0.35, 2.05, 0.1), Vector3(0.2, 0, 0.8)), Palette.BARK.lightened(0.12), false],
			]
			spec["colliders"] = [Vector3(0, 0, 0.3)]
			spec["footprint"] = 0.9
			spec["scale"] = [0.8, 1.25]
		&"gravestone":
			var g := Palette.ZONE_GRAVEYARD_DECOR_ALT
			spec["parts"] = [
				[Resources.box(Vector3(0.62, 0.8, 0.16)), T.call(Vector3(0, 0.45, 0)), g, false],
				[Resources.cylinder(0.31, 0.31, 0.16, 10), T.call(Vector3(0, 0.85, 0), Vector3(PI * 0.5, 0, 0)), g, false],
				[Resources.box(Vector3(0.82, 0.1, 0.36)), T.call(Vector3(0, 0.05, 0.02)), Palette.ZONE_GRAVEYARD_DECOR, false],
			]
			spec["colliders"] = [Vector3(0, 0, 0.42)]
			spec["footprint"] = 0.85
			spec["scale"] = [0.85, 1.25]
		&"bones":
			spec["parts"] = [
				[Resources.capsule(0.05, 0.4), T.call(Vector3(0, 0.05, 0), Vector3(PI * 0.5, 0.6, 0)), Palette.BONE, false],
				[Resources.capsule(0.045, 0.32), T.call(Vector3(0.08, 0.05, 0.05), Vector3(PI * 0.5, -0.7, 0)), Palette.BONE, false],
				[Resources.sphere(0.09, 5, 7), T.call(Vector3(-0.22, 0.07, 0.12)), Palette.BONE, false],
			]
			spec["shadow"] = false
			spec["footprint"] = 0.3
		&"candles":
			var parts2 := []
			for i in 3:
				var off := Vector3(cos(i * 2.1) * 0.16, 0, sin(i * 2.1) * 0.16)
				var h := 0.22 + 0.08 * float(i)
				parts2.append([Resources.cylinder(0.045, 0.055, h, 6), T.call(off + Vector3(0, h * 0.5, 0)), Palette.BONE, false])
				parts2.append([Resources.sphere(0.045, 4, 6), T.call(off + Vector3(0, h + 0.05, 0)), Palette.CANDLE, true])
			spec["parts"] = parts2
			spec["shadow"] = false
			spec["footprint"] = 0.35
		&"pillar":
			var s := Palette.ZONE_RUINS_DECOR_ALT
			spec["parts"] = [
				[Resources.box(Vector3(1.0, 0.25, 1.0)), T.call(Vector3(0, 0.12, 0)), Palette.ZONE_RUINS_DECOR, false],
				[Resources.cylinder(0.36, 0.42, 3.0, 10), T.call(Vector3(0, 1.75, 0)), s, false],
				[Resources.box(Vector3(0.95, 0.25, 0.95)), T.call(Vector3(0, 3.35, 0)), s, false],
			]
			spec["colliders"] = [Vector3(0, 0, 0.55)]
			spec["footprint"] = 1.0
			spec["scale"] = [0.85, 1.2]
		&"broken_pillar":
			var s2 := Palette.ZONE_RUINS_DECOR_ALT
			spec["parts"] = [
				[Resources.box(Vector3(1.0, 0.25, 1.0)), T.call(Vector3(0, 0.12, 0)), Palette.ZONE_RUINS_DECOR, false],
				[Resources.cylinder(0.36, 0.42, 1.2, 10), T.call(Vector3(0, 0.85, 0), Vector3(0.08, 0, 0.05)), s2, false],
				[Resources.cylinder(0.36, 0.36, 1.5, 10), T.call(Vector3(1.0, 0.36, 0.3), Vector3(0, 0.4, PI * 0.5)), s2, false],
			]
			spec["colliders"] = [Vector3(0, 0, 0.55), Vector3(0.95, 0.3, 0.38)]
			spec["footprint"] = 1.3
		&"statue":
			# Whoever built this was also, unmistakably, doing the cat thing.
			var st := Palette.ZONE_RUINS_DECOR_ALT.lightened(0.08)
			spec["parts"] = [
				[Resources.box(Vector3(1.1, 0.6, 1.1)), T.call(Vector3(0, 0.3, 0)), Palette.ZONE_RUINS_DECOR, false],
				[Resources.sphere(0.55, 7, 10), T.call(Vector3(0, 1.05, 0.05), Vector3.ZERO, Vector3(1.0, 1.15, 1.15)), st, false],
				[Resources.sphere(0.36, 7, 10), T.call(Vector3(0, 1.78, 0.32)), st, false],
				[Resources.cylinder(0.001, 0.13, 0.3, 5), T.call(Vector3(-0.19, 2.12, 0.32)), st, false],
				[Resources.cylinder(0.001, 0.13, 0.3, 5), T.call(Vector3(0.19, 2.12, 0.32)), st, false],
				[Resources.sphere(0.06, 4, 6), T.call(Vector3(-0.13, 1.84, 0.64)), Palette.ZONE_RUINS_ACCENT, true],
				[Resources.sphere(0.06, 4, 6), T.call(Vector3(0.13, 1.84, 0.64)), Palette.ZONE_RUINS_ACCENT, true],
			]
			spec["colliders"] = [Vector3(0, 0, 0.72)]
			spec["footprint"] = 1.15
			spec["scale"] = [0.9, 1.3]
		&"rune":
			spec["parts"] = [
				[Resources.box(Vector3(1.0, 0.03, 1.0)), T.call(Vector3(0, 0.015, 0), Vector3(0, PI * 0.25, 0)), Palette.ZONE_RUINS_DECOR, false],
				[Resources.box(Vector3(0.6, 0.035, 0.08)), T.call(Vector3(0, 0.02, 0)), Palette.ZONE_RUINS_ACCENT, true],
				[Resources.box(Vector3(0.08, 0.035, 0.6)), T.call(Vector3(0, 0.02, 0)), Palette.ZONE_RUINS_ACCENT, true],
			]
			spec["shadow"] = false
			spec["footprint"] = 0.75
		&"wall":
			var w := Palette.ZONE_RUINS_DECOR
			spec["parts"] = [
				[Resources.box(Vector3(3.0, 1.5, 0.45)), T.call(Vector3(0, 0.75, 0)), w, false],
				[Resources.box(Vector3(1.2, 0.6, 0.45)), T.call(Vector3(-0.9, 1.8, 0)), w, false],
				[Resources.box(Vector3(0.7, 0.3, 0.5)), T.call(Vector3(1.9, 0.15, 0.4), Vector3(0, 0.5, 0)), Palette.ZONE_RUINS_DECOR_ALT, false],
			]
			spec["colliders"] = [Vector3(-1.1, 0, 0.4), Vector3(0, 0, 0.4), Vector3(1.1, 0, 0.4)]
			spec["footprint"] = 1.9
		&"crossroad_forest", &"crossroad_swamp", &"crossroad_grave", &"crossroad_ruins":
			# A small, distinct, walkable mosaic at each actual meeting of three
			# routes. Weathered matte palette; faint inlay instead of noisy beacons.
			var colour: Color = {
				&"crossroad_forest": Palette.ZONE_FOREST_ACCENT,
				&"crossroad_swamp": Palette.ZONE_SWAMP_ACCENT,
				&"crossroad_grave": Palette.ZONE_GRAVEYARD_ACCENT,
				&"crossroad_ruins": Palette.ZONE_RUINS_ACCENT,
			}[kind]
			var parts := [[Resources.cylinder(1.40, 1.46, 0.09, 12), T.call(Vector3(0, 0.055, 0)), Palette.STONE.darkened(0.10), false],
				[Resources.cylinder(1.16, 1.20, 0.035, 12), T.call(Vector3(0, 0.114, 0)), colour.darkened(0.62), false]]
			# Three route branches etched into the floor, no protruding collision.
			for a in [0.0, 2.12, -2.12]:
				var v := Vector3(sin(a), 0.0, cos(a))
				parts.append([Resources.box(Vector3(0.08, 0.028, 0.82)), T.call(v * 0.82 + Vector3.UP * 0.14, Vector3(0.0, a, 0.0)), colour.lightened(0.12), true])
			match kind:
				&"crossroad_forest":
					# Three pine-bough wedges carved into green stone.
					for i in 3:
						parts.append([Resources.box(Vector3(0.57 - i * 0.10, 0.025, 0.08)), T.call(Vector3(0, 0.14, -0.24 + i * 0.17), Vector3(0, PI * 0.06, 0)), colour, true])
				&"crossroad_swamp":
					# Low turquoise stepping stones around a dark water motif.
					for i in 4:
						var a := TAU * float(i) / 4.0
						parts.append([Resources.cylinder(0.18, 0.21, 0.025, 7), T.call(Vector3(cos(a) * 0.29, 0.14, sin(a) * 0.29)), colour, true])
				&"crossroad_grave":
					# Paired salt-white remembrance slabs.
					for side in [-1.0, 1.0]:
						parts.append([Resources.box(Vector3(0.18, 0.025, 0.53)), T.call(Vector3(side * 0.19, 0.14, 0)), colour.lightened(0.24), true])
				&"crossroad_ruins":
					# Broken square-in-square geometric mosaic.
					parts.append([Resources.box(Vector3(0.60, 0.026, 0.60)), T.call(Vector3(0, 0.14, 0), Vector3(0, PI * 0.25, 0)), colour.darkened(0.25), false])
					parts.append([Resources.box(Vector3(0.32, 0.025, 0.32)), T.call(Vector3(0, 0.16, 0), Vector3(0, PI * 0.25, 0)), colour, true])
			spec["parts"] = parts
			spec["shadow"] = false
			spec["footprint"] = 1.4
			spec["scale"] = [1.0, 1.0]
		&"grass":
			spec["parts"] = [
				[Resources.cylinder(0.001, 0.09, 0.42, 4), T.call(Vector3(0, 0.2, 0), Vector3(0.12, 0, 0)), Palette.GRASS, false],
				[Resources.cylinder(0.001, 0.07, 0.34, 4), T.call(Vector3(0.12, 0.16, 0.05), Vector3(0, 0, -0.2)), Palette.GRASS.darkened(0.15), false],
				[Resources.cylinder(0.001, 0.07, 0.3, 4), T.call(Vector3(-0.1, 0.14, -0.06), Vector3(-0.15, 0, 0.15)), Palette.GRASS.lightened(0.05), false],
			]
			spec["shadow"] = false
			spec["footprint"] = 0.2
		&"dry_grass":
			spec["parts"] = [
				[Resources.cylinder(0.001, 0.08, 0.36, 4), T.call(Vector3(0, 0.17, 0), Vector3(0.15, 0, 0)), Color(0.27, 0.26, 0.22), false],
				[Resources.cylinder(0.001, 0.06, 0.3, 4), T.call(Vector3(0.1, 0.14, 0.05), Vector3(0, 0, -0.25)), Color(0.22, 0.21, 0.19), false],
			]
			spec["shadow"] = false
			spec["footprint"] = 0.2
		&"rubble":
			spec["parts"] = [
				[Resources.box(Vector3(0.3, 0.15, 0.25)), T.call(Vector3(0, 0.07, 0), Vector3(0, 0.4, 0.1)), Palette.ZONE_RUINS_DECOR_ALT, false],
				[Resources.box(Vector3(0.2, 0.1, 0.2)), T.call(Vector3(0.25, 0.05, 0.12), Vector3(0, -0.3, 0)), Palette.ZONE_RUINS_DECOR, false],
			]
			spec["shadow"] = false
			spec["footprint"] = 0.25
	return spec

# --- building -----------------------------------------------------------------------------

func _build_decor(entries: Array[Dictionary]) -> void:
	var batches := {}    # Vector2i chunk -> key -> Array[Transform3D]
	var density_safe := {} # per whole batch: fail closed if even one solid entry
	var bodies := {}     # Vector2i chunk -> StaticBody3D
	for e in entries:
		var xform: Transform3D = e["xform"]
		var chunk_size := RUN_CHUNK if layout.expanded_run else CHUNK
		var chunk := Vector2i(floori(xform.origin.x / chunk_size), floori(xform.origin.z / chunk_size))
		if not batches.has(chunk):
			batches[chunk] = {}
			density_safe[chunk] = {}
		if not batches[chunk].has(e["key"]):
			batches[chunk][e["key"]] = []
			density_safe[chunk][e["key"]] = true
		density_safe[chunk][e["key"]] = bool(density_safe[chunk][e["key"]]) and e["kind"] in TINY_DENSITY_KINDS and not bool(e["shadow"]) and e["colliders"].is_empty()
		if layout.expanded_run and e.zone==&"edge":
			xform.origin.y += LANDFORMS.exterior_support(Vector2(xform.origin.x,xform.origin.z),layout.world_radius)
		batches[chunk][e["key"]].append(xform)
		if not _kinds.has(e["key"]):
			_kinds[e["key"]] = _make_kind(e["kind"])
		for c: Vector3 in e["colliders"]:
			if not bodies.has(chunk):
				var body := StaticBody3D.new()
				body.name = "Solids_%d_%d" % [chunk.x, chunk.y]
				body.collision_layer = 1
				body.collision_mask = 0
				add_child(body)
				bodies[chunk] = body
			var shape := CollisionShape3D.new()
			var cyl := CylinderShape3D.new()
			cyl.radius = c.z
			cyl.height = 3.0
			shape.shape = cyl
			bodies[chunk].add_child(shape)
			shape.position = Vector3(c.x, 1.5, c.y)
			World.add_obstacle(Vector3(c.x, 0.0, c.y), c.z)
	for chunk in batches:
		for key in batches[chunk]:
			var kind: Dictionary = _kinds[key]
			var xforms: Array = batches[chunk][key]
			var low_count := xforms.size()
			if density_safe[chunk][key]:
				low_count = maxi(1, ceili(xforms.size() * 0.4))
			for which in ["mesh", "emissive_mesh"]:
				if kind[which] == null:
					continue
				var mm := MultiMesh.new()
				mm.transform_format = MultiMesh.TRANSFORM_3D
				mm.mesh = kind[which]
				mm.instance_count = xforms.size()
				for i in xforms.size():
					mm.set_instance_transform(i, xforms[i])
				var mmi := MultiMeshInstance3D.new()
				mmi.name = "%s_%d_%d%s" % [key, chunk.x, chunk.y, "_glow" if which == "emissive_mesh" else ""]
				mmi.multimesh = mm
				mmi.material_override = kind["material"] if which == "mesh" else kind["emissive_material"]
				mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if kind["shadow"] \
					else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				mmi.layers = DECOR_LAYER
				mmi.visibility_range_end = RUN_VISIBILITY_END if layout.expanded_run else VISIBILITY_END
				_decor_root.add_child(mmi)
				if low_count < xforms.size():
					mmi.set_meta(&"graphics_low_count",low_count)
					mmi.set_meta(&"graphics_high_prefix",xforms.slice(0,low_count))
					mmi.set_meta(&"graphics_low_prefix",_density_sample(xforms,low_count))
					mmi.set_meta(&"graphics_dense",true)
					_density_meshes.append(mmi)

## MultiMesh draws a prefix. Sample it evenly through the original stable
## order (no RNG). Only replace that prefix while low mode is active, then
## restore its exact authored transforms on full mode. The rest never changes.
static func _density_sample(xforms:Array,low_count:int)->Array:
	var selected:Array=[]
	for i in low_count:selected.append(xforms[floori(float(i)*xforms.size()/low_count)])
	return selected

func _sync_graphics()->void:
	var ambient := Accessibility.graphics_enabled(&"graphics_background_particles")
	var dense := Accessibility.graphics_enabled(&"graphics_dense_decor")
	for p in _particles:
		if not is_instance_valid(p):continue
		var enabled:=ViewModes.particles and ambient
		if p.emitting!=enabled:p.emitting=enabled
		p.visible = ambient # immediate no draw; combat and altar emitters not here
	for mmi in _density_meshes:
		if not is_instance_valid(mmi) or bool(mmi.get_meta(&"graphics_dense"))==dense:continue
		var prefix:Array=mmi.get_meta(&"graphics_high_prefix" if dense else &"graphics_low_prefix")
		for i in prefix.size():mmi.multimesh.set_instance_transform(i,prefix[i])
		mmi.multimesh.visible_instance_count=-1 if dense else int(mmi.get_meta(&"graphics_low_count"))
		mmi.set_meta(&"graphics_dense",dense)

## One kind's parts merged into one mesh (and one more for its glowing parts), coloured
## per vertex, so the whole kind is one draw.
func _make_kind(kind: StringName) -> Dictionary:
	var spec := _kind_spec(kind)
	var plain := []
	var glow := []
	var glow_colour := Color.WHITE
	for source in spec["parts"]:
		# Lower only render cover, after the exact seeded placement/physical
		# plan. Collider-bearing kinds keep original visible silhouette.
		var part: Array = source.duplicate()
		part[1] = THREAT_LAYERS.decor_transform(kind,source[1],spec["colliders"])
		if part[3]:
			glow.append(part)
			glow_colour = part[2]
		else:
			plain.append(part)
	var mat := ShaderMaterial.new()
	mat.shader = DECOR_SHADER
	if kind == &"pool":
		mat.set_shader_parameter("roughness_value", 0.12)
		mat.set_shader_parameter("specular_value", 0.6)
	var emat := ShaderMaterial.new()
	emat.shader = DECOR_SHADER
	emat.set_shader_parameter("emission_colour", Vector3(glow_colour.r, glow_colour.g, glow_colour.b))
	emat.set_shader_parameter("emission_energy", 1.6 if kind in [&"candles", &"rune", &"statue", &"crypt", &"arch"] else 0.7)
	var base_mesh:ArrayMesh = null
	var glint:ArrayMesh = null
	if layout.expanded_run:
		match kind:
			&"pine", &"edge_pine", &"ancient_pine": base_mesh=LANDFORMS.pine(kind==&"edge_pine",kind==&"ancient_pine")
			&"rock": base_mesh=LANDFORMS.rock()
			&"pool":
				base_mesh=LANDFORMS.peat_pool()
				mat.set_shader_parameter("peat_shore",true)
				mat.set_shader_parameter("soil_detail",SOIL_GRAIN)
				mat.set_shader_parameter("roughness_value",.63)
				mat.set_shader_parameter("specular_value",.21)
			&"dead_tree": base_mesh=LANDFORMS.snag()
			&"crypt": base_mesh=LANDFORMS.ossuary()
			&"arch":
				base_mesh=SEALS.join(LANDFORMS.pilgrim_gate(),SEALS.threshold(true,false))
				glint=SEALS.threshold(true,true)
				emat.set_shader_parameter("emission_colour",Vector3(.32,.23,.13))
				emat.set_shader_parameter("emission_energy",.12)
			&"rune":
				base_mesh=SEALS.threshold(false,false)
				glint=SEALS.threshold(false,true)
				emat.set_shader_parameter("emission_colour",Vector3(.32,.23,.13))
				emat.set_shader_parameter("emission_energy",.12)
			&"crossroad_forest", &"crossroad_swamp", &"crossroad_grave", &"crossroad_ruins":
				base_mesh=SEALS.waystone(kind,false)
				glint=SEALS.waystone(kind,true)
				var ink:=SEALS.tone(kind)
				emat.set_shader_parameter("emission_colour",Vector3(ink.r,ink.g,ink.b))
				# Narrow contrast-safe inlays instead of a bright body.
				emat.set_shader_parameter("emission_energy",.29)
			&"gravestone": base_mesh=LANDFORMS.marker()
			&"pillar": base_mesh=LANDFORMS.column()
			&"log":base_mesh=LANDFORMS.forest_windthrow()
			&"broken_pillar":base_mesh=LANDFORMS.fallen_column()
			&"rubble":base_mesh=LANDFORMS.spalls()
			&"reeds", &"dry_grass":base_mesh=LANDFORMS.rush_patch(kind==&"dry_grass")
			&"giant_mushroom", &"mega_mushroom":
				base_mesh=LANDFORMS.bog_fungus(false)
				glint=LANDFORMS.bog_fungus(true)
				emat.set_shader_parameter("emission_colour",Vector3(.25,.15,.13))
				emat.set_shader_parameter("emission_energy",.26)
	if base_mesh==null and not plain.is_empty(): base_mesh=_merge(plain)
	return {
		"mesh": base_mesh,
		"emissive_mesh": glint if glint!=null else (_merge(glow) if not glow.is_empty() else null),
		"material": mat,
		"emissive_material": emat,
		"shadow": spec["shadow"],
	}

static func _merge(parts: Array) -> ArrayMesh:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colours := PackedColorArray()
	var indices := PackedInt32Array()
	for part in parts:
		var arrays: Array = (part[0] as Mesh).surface_get_arrays(0)
		var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var idx = arrays[Mesh.ARRAY_INDEX]
		var xf: Transform3D = part[1]
		var nb := xf.basis.inverse().transposed()
		var base := verts.size()
		for i in v.size():
			verts.append(xf * v[i])
			normals.append((nb * n[i]).normalized())
			colours.append(part[2])
		if idx == null or (idx as PackedInt32Array).is_empty():
			for i in v.size():
				indices.append(base + i)
		else:
			for i: int in idx:
				indices.append(base + i)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = normals
	arr[Mesh.ARRAY_COLOR] = colours
	arr[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return mesh

## One mesh for all the ground outside the clearing, shaded by zone: each vertex blends the
## zones' ground colours by how strongly it belongs to each, with noise between a zone's
## two tones, and paths worn into it. No hard borders, no tiles.
func _build_ground() -> void:
	var extent := layout.world_radius + 26.0
	var step := 1.6 if layout.expanded_run else 1.4
	var n := int(ceil(extent * 2.0 / step))
	var verts := PackedVector3Array()
	var colours := PackedColorArray()
	var indices := PackedInt32Array()
	# Fixed grid: allocate exactly once. Same vertex/triangle order and
	# geometry, avoiding thousands of short temporary triangle arrays.
	var soil_uv:=PackedVector2Array()
	var soil_uv2:=PackedVector2Array()
	var stride := n+1
	if layout.expanded_run:
		soil_uv.resize(stride*stride);soil_uv2.resize(stride*stride)
	verts.resize(stride*stride)
	colours.resize(stride*stride)
	indices.resize(n*n*6)
	for iz in stride:
		for ix in stride:
			var p := Vector2(-extent + ix * step, -extent + iz * step)
			var i:=iz*stride+ix
			verts[i]=Vector3(p.x, -0.015, p.y)
			colours[i]=_ground_colour(p)
			if layout.expanded_run:
				verts[i].y+=LANDFORMS.exterior_height(p,layout.world_radius)
				soil_uv[i]=Vector2(_terrain_weights.x,_terrain_weights.y)
				soil_uv2[i]=Vector2(_terrain_weights.z,_terrain_weights.w)
	for iz in n:
		for ix in n:
			var a := iz * stride + ix
			var i:=(iz*n+ix)*6
			indices[i]=a;indices[i+1]=a+1;indices[i+2]=a+stride
			indices[i+3]=a+1;indices[i+4]=a+stride+1;indices[i+5]=a+stride
	var normals := PackedVector3Array()
	normals.resize(verts.size())
	normals.fill(Vector3.UP)
	if layout.expanded_run:
		for iz in range(1,n):
			for ix in range(1,n):
				var i:=iz*stride+ix
				if verts[i].y>-.0149:
					normals[i]=(verts[i+stride]-verts[i-stride]).cross(verts[i+1]-verts[i-1]).normalized()
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = normals
	arr[Mesh.ARRAY_COLOR] = colours
	arr[Mesh.ARRAY_INDEX] = indices
	if layout.expanded_run:
		arr[Mesh.ARRAY_TEX_UV]=soil_uv
		arr[Mesh.ARRAY_TEX_UV2]=soil_uv2
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.96
	mat.metallic_specular = 0.12
	var ground := MeshInstance3D.new()
	ground.name = "Ground"
	ground.mesh = mesh
	ground.material_override = mat
	if layout.expanded_run:
		var trail:=ShaderMaterial.new()
		trail.shader=SOIL_SHADER
		trail.set_shader_parameter("grain",SOIL_GRAIN)
		ground.material_override=trail
	ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ground)    # layer 1: blob shadows (decals) project onto it

func _ground_colour(p: Vector2) -> Color:
	_terrain_weights=Vector4.ZERO
	var r:=p.length()
	# Beyond the fade's upper endpoint the original final blend is exactly
	# the far-forest color. No zone/path noise is visible there.
	if r>=layout.world_radius+6.0:
		return Color(Palette.FAR_FOREST.r,Palette.FAR_FOREST.g,Palette.FAR_FOREST.b,1.0)
	var total := 0.0
	var colour := Color(0, 0, 0)
	# The same high-frequency tone sample applies to every district here.
	var tone_mix:=clampf(0.5+layout.noise(p*3.1)*1.4,0.0,1.0)
	for z in layout.zones:
		var c: Vector2 = z["centre"]
		var s := p.distance_to(c) / float(z["radius"]) + layout.noise(p + Vector2(31.7, -12.3) * float(z["radius"])) * layout.border_wobble
		var w := exp(-6.0 * s)
		var tone: Color = (z["ground"] as Color).lerp(z["ground_alt"], tone_mix)
		colour += tone * w
		if layout.expanded_run:
			match z.id:
				WorldLayout.FOREST: _terrain_weights.x=w
				WorldLayout.SWAMP: _terrain_weights.y=w
				WorldLayout.RUINS: _terrain_weights.z=w
		total += w
	colour = colour / maxf(total, 1e-6)
	# Near the clearing the land takes on the clearing's own ground, so its disc does not
	# sit on the world like a coin.
	colour = Palette.GROUND_BASE.lerp(colour, smoothstep(layout.clearing_radius - 0.5, layout.clearing_radius + 7.0, r))
	var d := layout.local_path_distance(p)
	var road:=1.0-smoothstep(layout.path_width*.3,layout.path_width*.6,d)
	if layout.expanded_run:
		_terrain_weights/=maxf(total,1e-6)
		_terrain_weights.w=road
		# Forest umber/lichen, swamp peat, graveyard stone dust, ruins baked clay.
		var damp:=clampf(0.5+layout.noise(p*.48)*1.8,0.,1.)
		var district:=MINERAL_EARTH + FOREST_DELTA*_terrain_weights.x
		district += SWAMP_DELTA*_terrain_weights.y
		district += RUINS_DELTA*_terrain_weights.z
		var blend:=smoothstep(layout.clearing_radius+1.,layout.clearing_radius+9.,r)
		colour=colour.lerp(district.darkened(.29*damp),blend*.76)
		colour=colour.lerp(PATH_CLAY,road*(.60+.12*damp)*blend)
	else:
		colour=colour.lerp(Palette.PATH_EARTH,road*.8)
	# Beyond the edge the ground falls into the dark under the treeline.
	colour = colour.lerp(Palette.FAR_FOREST, smoothstep(layout.world_radius - 1.0, layout.world_radius + 6.0, r))
	return Color(colour.r, colour.g, colour.b, 1.0)

## The edge of the world: a ring of invisible walls just inside the treeline.
func _build_edge() -> void:
	var bounds := StaticBody3D.new()
	bounds.name = "WorldBounds"
	bounds.collision_layer = 1
	bounds.collision_mask = 0
	add_child(bounds)
	var segments := 96 if layout.expanded_run else 64
	var r := layout.world_radius
	for i in segments:
		var a := TAU * float(i) / float(segments)
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(TAU * r / float(segments) + 0.5, 5.0, 0.6)
		shape.shape = box
		bounds.add_child(shape)
		shape.position = Vector3(cos(a) * (r + 0.3), 2.5, sin(a) * (r + 0.3))
		shape.rotation = Vector3(0, -a + PI * 0.5, 0)

## Silhouettes far beyond the treeline, so the frame never ends in a black void. They are
## what the clearing's far forest used to be, moved out to the new edge and batched.
func _build_far_forest() -> void:
	var rng := layout.rng_for("far_forest")
	var xforms := {0: [], 1: []}
	for ring in 2:
		var count := 92 + ring * 30 if layout.expanded_run else 60 + ring * 24
		var radius := layout.world_radius + 11.0 + float(ring) * 8.0
		for i in count:
			var a := TAU * float(i) / float(count) + rng.randf_range(-0.04, 0.04)
			var rr := radius + rng.randf_range(-2.0, 2.0)
			var s := rng.randf_range(1.6, 2.3) + float(ring) * 0.5
			xforms[ring].append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.9, 1.3), s)),
				Vector3(cos(a) * rr, LANDFORMS.exterior_support(Vector2(cos(a),sin(a))*rr,layout.world_radius) if layout.expanded_run else 0., sin(a) * rr)))
	for ring in 2:
		var shade := Palette.FAR_FOREST.lerp(Color(0.018, 0.022, 0.036), float(ring))
		var mesh := _merge([
			[Resources.cylinder(0.18, 0.3, 2.0, 5), Transform3D(Basis(), Vector3(0, 1.0, 0)), shade, false],
			[Resources.cylinder(0.001, 1.4, 2.6, 6), Transform3D(Basis(), Vector3(0, 2.8, 0)), shade, false],
			[Resources.cylinder(0.001, 0.95, 2.0, 6), Transform3D(Basis(), Vector3(0, 4.0, 0)), shade, false],
		])
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = xforms[ring].size()
		for i in xforms[ring].size():
			mm.set_instance_transform(i, xforms[ring][i])
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "FarForest_%d" % ring
		mmi.multimesh = mm
		var mat := StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.vertex_color_is_srgb = true
		mat.roughness = 1.0
		mmi.material_override = mat
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.layers = DECOR_LAYER
		_decor_root.add_child(mmi)

## Each zone gets one soft light in its accent colour and one particle system, so it reads
## as a place, not a colour: fireflies in the forest, low mist on the graves, dust over
## the ruins, spores over the swamp. No shadows; a handful of lights in all.
func _build_atmosphere() -> void:
	for z in layout.zones:
		var c: Vector2 = z["centre"]
		var light := OmniLight3D.new()
		light.name = "ZoneLight_%s" % z["id"]
		light.light_color = z["accent"]
		light.light_energy = 0.9
		light.omni_range = float(z["radius"]) * 0.9
		light.omni_attenuation = 1.4
		light.shadow_enabled = false
		add_child(light)
		light.position = Vector3(c.x, 3.2, c.y)
		var p := GPUParticles3D.new()
		p.name = "ZoneMotes_%s" % z["id"]
		var mat := ParticleProcessMaterial.new()
		mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		var rad := float(z["radius"]) * 0.75
		mat.emission_box_extents = Vector3(rad, 1.2, rad)
		mat.direction = Vector3(0, 1, 0)
		mat.spread = 180.0
		mat.initial_velocity_min = 0.05
		mat.initial_velocity_max = 0.3
		mat.gravity = Vector3(0, 0.03, 0)
		mat.scale_min = 0.025
		mat.scale_max = 0.07
		mat.color = z["accent"]
		p.process_material = mat
		var mesh := SphereMesh.new()
		mesh.radius = 0.05
		mesh.height = 0.1
		mesh.radial_segments = 5
		mesh.rings = 3
		p.draw_pass_1 = mesh
		p.material_override = Stylized.emissive(z["accent"], 2.2)
		p.amount = 50
		p.lifetime = 7.0
		p.visibility_aabb = AABB(Vector3(-rad, -1, -rad), Vector3(rad * 2, 5, rad * 2))
		add_child(p)
		p.position = Vector3(c.x, 1.3, c.y)
		p.emitting = true
		_particles.append(p)

# --- the ritual barrier -----------------------------------------------------------------------

## Keeps the boss fight in the clearing: from the summon to the victory's close-up, a ring
## the player and the god cannot cross, shown as a faint veil. Gameplay never needed it
## while the arena WAS the clearing; with a forest outside, the god would otherwise chase
## the player through it.
func _build_barrier() -> void:
	_barrier_body = StaticBody3D.new()
	_barrier_body.name = "RitualBarrier"
	_barrier_body.collision_layer = 0
	_barrier_body.collision_mask = 0
	add_child(_barrier_body)
	var r := barrier_radius()
	var segments := 40
	for i in segments:
		var a := TAU * float(i) / float(segments)
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(TAU * r / float(segments) + 0.4, 6.0, 0.6)
		shape.shape = box
		_barrier_body.add_child(shape)
		shape.position = Vector3(cos(a) * (r + 0.3), 3.0, sin(a) * (r + 0.3))
		shape.rotation = Vector3(0, -a + PI * 0.5, 0)
	var tube := CylinderMesh.new()
	tube.top_radius = r
	tube.bottom_radius = r
	tube.height = BARRIER_HEIGHT
	tube.radial_segments = 64
	tube.cap_top = false
	tube.cap_bottom = false
	_barrier_material = StandardMaterial3D.new()
	_barrier_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_barrier_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_barrier_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_barrier_material.albedo_color = Color(Palette.MAGIC_VIOLET, 0.0)
	_barrier_mesh = MeshInstance3D.new()
	_barrier_mesh.name = "RitualBarrierVeil"
	_barrier_mesh.mesh = tube
	_barrier_mesh.material_override = _barrier_material
	_barrier_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_barrier_mesh.visible = false
	add_child(_barrier_mesh)
	_barrier_mesh.position = Vector3(0, BARRIER_HEIGHT * 0.5, 0)

func barrier_radius() -> float:
	return layout.clearing_radius + 0.6

func is_barrier_on() -> bool:
	return _barrier_on

func set_barrier(on: bool) -> void:
	if on == _barrier_on:
		return
	_barrier_on = on
	_barrier_body.collision_layer = 1 if on else 0
	if on:
		# Anyone already outside is drawn in, so the barrier never shuts someone out.
		var player := get_tree().get_first_node_in_group("player") as Node3D
		if player != null:
			var flat := Vector2(player.global_position.x, player.global_position.z)
			if flat.length() > barrier_radius() - 1.0:
				flat = flat.normalized() * (barrier_radius() - 2.0)
				player.global_position = Vector3(flat.x, player.global_position.y, flat.y)
	if _barrier_tween != null:
		_barrier_tween.kill()
	_barrier_mesh.visible = true
	_barrier_tween = create_tween()
	_barrier_tween.tween_property(_barrier_material, "albedo_color:a", BARRIER_ALPHA if on else 0.0, 0.8)
	if not on:
		_barrier_tween.tween_callback(func() -> void: _barrier_mesh.visible = false)

static var _see_through_cache := {}

## A plain-coloured material with the decoration's see-through, for tall things built
## outside this builder (the clearing's ring of trees). Shared per colour.
static func see_through_material(colour: Color) -> ShaderMaterial:
	var key := colour.to_html()
	if not _see_through_cache.has(key):
		var mat := ShaderMaterial.new()
		mat.shader = DECOR_SHADER
		mat.set_shader_parameter("use_vertex_colour", false)
		mat.set_shader_parameter("albedo_colour", Vector3(colour.r, colour.g, colour.b))
		_see_through_cache[key] = mat
	return _see_through_cache[key]

## Where the player is, for the decoration's see-through (shaders/world_decor.gdshader).
func _process(_delta: float) -> void:
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player != null:
		RenderingServer.global_shader_parameter_set(&"player_position", player.global_position)

func _on_level_state(state_name: String) -> void:
	match state_name:
		"BOSS_SUMMON", "BOSS_FIGHT", "VICTORY":
			if state_name != "VICTORY" or _barrier_on:
				set_barrier(true)
		_:
			set_barrier(false)
