class_name RitualRoutePlan
extends RefCounted
## Pure, seeded options for the experimental fork. No gameplay random stream,
## property of RunState, current player, scene tree or spawn authority is used.
## Short and long offers lead to actual different existing cat behaviours.

const HEARTH := &"hearth"
const WHISPER := &"whisper"
const GATE_RADIUS := 10.6
const NEAR_ZONES := [WorldLayout.FOREST, WorldLayout.SWAMP]
const FAR_ZONES := [WorldLayout.GRAVEYARD, WorldLayout.RUINS]
const SPECIES := {
	WorldLayout.FOREST: [CatRegistry.FAT, CatRegistry.NORMAL],
	WorldLayout.SWAMP: [CatRegistry.FAT, CatRegistry.NORMAL],
	WorldLayout.GRAVEYARD: [CatRegistry.BLACK, CatRegistry.GHOST],
	WorldLayout.RUINS: [CatRegistry.BLACK],
}
const TRADEOFF := {
	CatRegistry.FAT: "+1 MAX HP · SLOW CARRY",
	CatRegistry.NORMAL: "STANDARD CARRY · SIMPLE OFFERING",
	CatRegistry.BLACK: "+LUCK · BLINKS",
	CatRegistry.GHOST: "WILD MAGIC · PHASES",
}

static func options(layout: WorldLayout) -> Array[Dictionary]:
	if not layout.route_variant:
		return []
	var rng := layout.rng_for("forked_omens")
	var near_id: StringName = NEAR_ZONES[rng.randi_range(0, NEAR_ZONES.size() - 1)]
	var far_id: StringName = FAR_ZONES[rng.randi_range(0, FAR_ZONES.size() - 1)]
	return [_option(layout, rng, HEARTH, near_id), _option(layout, rng, WHISPER, far_id)]

## Only the expanded RUN gets a second, finite chapter. Each new seal points
## into the other district of its family; chapter I's seed stream is untouched.
static func second_options(layout: WorldLayout, first: Array[Dictionary]) -> Array[Dictionary]:
	if not layout.expanded_run or first.size() != 2:
		return []
	var rng := layout.rng_for("forked_omens_ii")
	var near_id: StringName = NEAR_ZONES[1] if first[0]["zone"] == NEAR_ZONES[0] else NEAR_ZONES[0]
	var far_id: StringName = FAR_ZONES[1] if first[1]["zone"] == FAR_ZONES[0] else FAR_ZONES[0]
	return [_option(layout, rng, HEARTH, near_id, first[0]["species"]),
		_option(layout, rng, WHISPER, far_id, first[1]["species"])]

static func _option(layout: WorldLayout, rng: RandomNumberGenerator, id: StringName, zone_id: StringName, avoid: StringName = &"") -> Dictionary:
	var kinds: Array = SPECIES[zone_id].duplicate()
	if kinds.size() > 1:
		kinds.erase(avoid)
	var species: StringName = kinds[rng.randi_range(0, kinds.size() - 1)]
	var definition := CatRegistry.get_species(species)
	var path := path_for(layout, zone_id)
	var end := path[-1]
	var gate := path[0].normalized() * GATE_RADIUS
	var candidates := _candidates(layout, zone_id, path, id == HEARTH)
	var result := {"id": id, "zone": zone_id, "species": species, "name": definition.display_name.to_upper(),
		"base_energy": definition.ritual_energy, "tradeoff": TRADEOFF[species],
		"gate": Vector3(gate.x, 0.0, gate.y), "anchor": Vector3(end.x, 0.0, end.y), "path": path,
		"candidates": candidates}
	if layout.expanded_run: result["trail_metres"]=layout.trail_length(path,true)
	return result

static func path_for(layout: WorldLayout, zone_id: StringName) -> PackedVector2Array:
	for path in layout.paths:
		if path["zone"] == zone_id:
			return path["points"]
	return PackedVector2Array()

## Prioritise the original path end (which the builder deliberately protects),
## then real free-space candidates in that same district. If the player has
## moved up the trail by the next spawn tick, the farther/lateral candidates
## can still satisfy the normal near-player band. The actual spawner validates
## circles, bounds, distance and current occupancy before creating a cat.
static func _candidates(layout: WorldLayout, zone_id: StringName, path: PackedVector2Array, near: bool) -> PackedVector3Array:
	var out := PackedVector3Array()
	var end := path[-1]
	var tangent := (path[-1] - path[-2]).normalized()
	var across := Vector2(-tangent.y, tangent.x)
	for shift in [0.0, -0.75, 0.75, -1.35, 1.35]:
		_append(layout, out, zone_id, end + across * float(shift))
	# Stay on the near bank for Hearth, deeper along the outer paths for Whisper.
	# The end itself already differs by 3–6m; widening candidate arcs is a fallback
	# for an occupied landing or a player who reached the destination first.
	var rmin := 18.0 if near else 23.0
	var rmax := 26.5 if near else 33.5
	if layout.expanded_run:
		# Longer ordinary RUN links offer real mid-trail and outer choices.
		# A far target can wait until the player approaches; no spawn beyond
		# the original ordinary player's distance band is forced.
		# Reserve only genuine district depth, not the mouth at the altar.
		# As you follow the route, normal spawn range reaches that destination.
		rmin = end.length() - (8.0 if near else 12.0)
		rmax = minf(end.length()+9.0, layout.world_radius-3.0)
		for t in [0.12,0.22,0.32]:
			var along := end.lerp(path[-2],float(t))
			if along.length()>=rmin: _append(layout,out,zone_id,along)
	for radial in [0.0, 1.5, -1.5, 3.0, -3.0, 5.0, 7.0]:
		var radius := clampf(end.length() + float(radial), rmin, rmax)
		for angle in [0.0, -0.12, 0.12, -0.24, 0.24, -0.36, 0.36]:
			_append(layout, out, zone_id, end.normalized().rotated(float(angle)) * radius)
	return out

static func _append(layout: WorldLayout, out: PackedVector3Array, zone_id: StringName, point: Vector2) -> void:
	if layout.zone_at_xz(point) != zone_id or point.length() > layout.world_radius - 2.0:
		return
	var at := Vector3(point.x, 0.0, point.y)
	for old in out:
		if at.distance_squared_to(old) < 0.09:
			return
	out.append(at)
