extends Node3D
## The explorable world: one seed one world, zones where they belong, nothing solid where
## the player must walk, bounds that hold for the player and cats, cats that go round a
## tree, spawns in sensible places, the ritual barrier, the pit compass, and the render
## structure the performance budget depends on.

const MAIN := preload("res://scenes/world/ritual_clearing.tscn")
const CAT := preload("res://scenes/entities/cat.tscn")

var checks: int = 0
var failures: int = 0

func check(name: String, condition: bool, detail: String = "") -> void:
	checks += 1
	if not condition:
		failures += 1
	print("  [%s] %s%s" % ["PASS" if condition else "FAIL", name,
		("   " + detail) if detail != "" else ""])

func _ready() -> void:
	# The vertical slice's economy and its one Common Cat: what this test was written for.
	RunState.requested_mode = RunState.Mode.SLICE
	RunState.begin_run()
	print("=== WORLD ===")
	_layout_and_plan()
	await _in_the_scene()
	print("\n=================================")
	print("checks: %d    failures: %d" % [checks, failures])
	print("RESULT: %s" % ("ALL PASS" if failures == 0 else "FAILURES PRESENT"))
	print("=================================")
	TestExit.quit(get_tree(), 0 if failures == 0 else 1)

func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame

func _plan_hash(plan: Array[Dictionary]) -> int:
	var parts := PackedStringArray()
	for e in plan:
		var t: Transform3D = e["xform"]
		parts.append("%s %.3f %.3f %.3f %.3f" % [e["key"], t.origin.x, t.origin.z, t.basis.x.x, t.basis.x.z])
	return hash("|".join(parts))

# --- pure: layout and plan ---------------------------------------------------------------------

func _layout_and_plan() -> void:
	var a := WorldLayout.new(1234)
	var b := WorldLayout.new(1234)
	var c := WorldLayout.new(98765)
	var pa := WorldBuilder.plan(a)
	var pb := WorldBuilder.plan(b)
	var pc := WorldBuilder.plan(c)
	check("one seed, one world: the same seed plans the same %d decorations" % pa.size(),
		pa.size() == pb.size() and _plan_hash(pa) == _plan_hash(pb))
	check("another seed, another world", _plan_hash(pa) != _plan_hash(pc), "%d vs %d" % [pa.size(), pc.size()])
	var same_paths := true
	for i in a.paths.size():
		same_paths = same_paths and a.paths[i]["points"] == b.paths[i]["points"]
	check("paths and borders come from the seed too", same_paths
		and is_equal_approx(a.noise(Vector2(7, 11)), b.noise(Vector2(7, 11))))

	var l := WorldLayout.new()
	var at_centres := true
	for z in l.zones:
		var cz: Vector2 = z["centre"]
		at_centres = at_centres and l.zone_at_xz(cz) == z["id"]
	check("each zone's centre is in that zone; the pit is in the clearing",
		at_centres and l.zone_at(Vector3.ZERO) == WorldLayout.CLEARING)
	var dirs := {WorldLayout.FOREST: Vector2(0, -1), WorldLayout.SWAMP: Vector2(-1, -1), WorldLayout.GRAVEYARD: Vector2(-1, 1), WorldLayout.RUINS: Vector2(1, 1)}
	var where := true
	for id in dirs:
		var cz: Vector2 = l.zone(id)["centre"]
		var d: Vector2 = dirs[id]
		where = where and signf(cz.x) == signf(d.x) and signf(cz.y) == signf(d.y)
	check("zones lie where the 2D map puts them: forest north, swamp north-west, graveyard south-west, ruins south-east", where)
	var counts := {}
	var land := 0
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for i in 4000:
		var p := Vector2(rng.randf_range(-41, 41), rng.randf_range(-41, 41))
		if p.length() > 41.0 or p.length() < 15.0:
			continue
		land += 1
		var id := l.zone_at_xz(p)
		counts[id] = counts.get(id, 0) + 1
	var shares := []
	var enough := true
	for id in [WorldLayout.FOREST, WorldLayout.SWAMP, WorldLayout.GRAVEYARD, WorldLayout.RUINS]:
		var share := float(counts.get(id, 0)) / float(land)
		shares.append("%s %.0f%%" % [id, share * 100.0])
		enough = enough and share >= 0.12
	check("every zone holds a real share of the land outside the clearing", enough, ", ".join(shares))

	var solids_in_clearing := 0
	var solids_on_paths := 0
	var outside := 0
	var overlaps := 0
	var circles: Array[Vector4] = []      # x, z, radius, piece index
	var landmarks := {}
	var piece := 0
	for e in WorldBuilder.plan(l):
		piece += 1
		if e["kind"] in [&"ancient_pine", &"mega_mushroom", &"crypt", &"arch"]:
			landmarks[e["zone"]] = true
		if e["zone"] == &"edge":
			continue
		for col: Vector3 in e["colliders"]:
			var p := Vector2(col.x, col.y)
			if p.length() < l.clearing_radius + WorldBuilder.CLEARING_APRON - 0.5:
				solids_in_clearing += 1
			if l.path_distance_xz(p) < l.path_width * 0.5:
				solids_on_paths += 1
			if p.length() > l.world_radius:
				outside += 1
			for o in circles:
				# A piece's own colliders may overlap (a crypt is four circles); pieces may not.
				if int(o.w) != piece and Vector2(o.x, o.y).distance_to(p) < o.z + col.z - 0.01:
					overlaps += 1
			circles.append(Vector4(col.x, col.y, col.z, piece))
	check("nothing solid in the clearing, on a path or past the edge",
		solids_in_clearing == 0 and solids_on_paths == 0 and outside == 0,
		"clearing %d, paths %d, outside %d" % [solids_in_clearing, solids_on_paths, outside])
	check("solid pieces never overlap one another", overlaps == 0, "%d overlaps" % overlaps)
	check("every zone has its landmark", landmarks.size() == 4, str(landmarks.keys()))

# --- in the scene ------------------------------------------------------------------------------

func _in_the_scene() -> void:
	var main := MAIN.instantiate()
	add_child(main)
	var flow: Node = main.flow
	while flow.state_name() != "HUNT":
		await get_tree().process_frame
	var builder: Node = main.get_node("World")
	var player: CharacterBody3D = main.player
	player.control_enabled = false
	check("the level builds the world from the default seed", World.layout.seed == WorldLayout.DEFAULT_SEED
		and builder.layout == World.layout)

	var shapes := 0
	for body in builder.find_children("Solids_*", "StaticBody3D", false, false):
		shapes += body.get_child_count()
	check("every obstacle steering knows about is a collider", shapes == World.obstacle_count() and shapes > 300,
		"%d colliders, %d obstacles" % [shapes, World.obstacle_count()])
	var blocked := 0
	for path in World.layout.paths:
		var pts: PackedVector2Array = path["points"]
		for i in pts.size() - 1:
			var n := int(pts[i].distance_to(pts[i + 1]) / 0.5)
			for k in n:
				var q := pts[i].lerp(pts[i + 1], float(k) / float(n))
				if not World.is_free(Vector3(q.x, 0, q.y), 0.5):
					blocked += 1
	check("every path is walkable end to end", blocked == 0, "%d blocked points" % blocked)

	# Structure the draw-call budget rests on.
	var mmis := builder.find_children("*", "MultiMeshInstance3D", true, false)
	var wrong_layer := mmis.filter(func(m: Node) -> bool: return (m as VisualInstance3D).layers != WorldBuilder.DECOR_LAYER).size()
	var meshes := main.find_children("*", "MeshInstance3D", true, false).size()
	check("decoration is batched: MultiMeshes on the decor layer, few separate meshes left",
		mmis.size() > 50 and wrong_layer == 0 and meshes <= 420,
		"%d multimeshes, %d separate meshes in the scene (701 before)" % [mmis.size(), meshes])
	var flat_shadows := 0
	for m in mmis:
		var name := String(m.name)
		for k in ["bones", "rune", "reeds", "pool", "grass", "rubble", "path_stone", "mushroom@"]:
			if name.begins_with(k) and (m as GeometryInstance3D).cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
				flat_shadows += 1
	check("nothing lying on the ground casts a shadow", flat_shadows == 0, "%d" % flat_shadows)

	# Bounds: the player.
	player.global_position = Vector3(0, 0, 30)
	player.control_enabled = true
	Input.action_press("move_down")
	var furthest := 0.0
	for i in 300:
		await get_tree().physics_frame
		furthest = maxf(furthest, Vector2(player.global_position.x, player.global_position.z).length())
	Input.action_release("move_down")
	check("the player cannot leave the world", furthest <= World.layout.world_radius,
		"furthest %.2f m, edge %.1f m" % [furthest, World.layout.world_radius])
	player.control_enabled = false
	var contained := true
	for i in 200:
		var p := Vector3(randf_range(-80, 80), 0, randf_range(-80, 80))
		contained = contained and World.is_inside(World.contain(p, 1.5), 1.5 - 1e-3)
	check("World.contain always lands inside", contained)

	# Bounds and steering: cats.
	var cat: CharacterBody3D = CAT.instantiate()
	main.add_child(cat)
	cat.global_position = Vector3(0, 0, 38.5)
	player.global_position = Vector3(0, 0, 35.5)          # right behind: it bolts for the edge
	var cat_far := 0.0
	for i in 240:
		await get_tree().physics_frame
		cat_far = maxf(cat_far, Vector2(cat.global_position.x, cat.global_position.z).length())
	check("a cat fleeing toward the edge stays in the world", cat_far <= World.layout.world_radius,
		"furthest %.2f m" % cat_far)
	await _cat_round_a_tree(main, player)

	# Spawns.
	var spawner: Node = main.spawner
	var bad := []
	for i in 300:
		var from := World.contain(Vector3(randf_range(-40, 40), 0, randf_range(-40, 40)), 1.0)
		var s: Vector3 = spawner.spawn_point(from, true)
		var d := s.distance_to(Vector3(from.x, 0, from.z))
		if not World.is_inside(s, 2.0) or not World.is_free(s, 0.7) or Vector2(s.x, s.z).length() < Balance.CAT_MIN_PIT_DISTANCE:
			bad.append(s)
		elif d < Balance.CAT_MIN_PLAYER_DISTANCE - 0.01 or d > Balance.cat_spawn_max_player_distance() + 0.01:
			if s != Vector3(0, 0, -Balance.CAT_MIN_PIT_DISTANCE - 1.0):
				bad.append(s)
	check("cats spawn inside the world, clear of obstacles and the pit, within reach of the player",
		bad.is_empty(), "%d bad of 300" % bad.size())

	# The pit compass.
	var compass: Node = main.get_node("HUD/PitCompass")
	player.global_position = Vector3(26, 0, 0)
	await get_tree().create_timer(0.8).timeout
	var far_strength: float = compass.strength()
	player.global_position = Vector3(3, 0, 0)
	await get_tree().create_timer(0.8).timeout
	check("the pit compass shows far from the pit and hides near it",
		far_strength > 0.9 and compass.strength() < 0.05, "%.2f far, %.2f near" % [far_strength, compass.strength()])

	# The ritual barrier.
	player.global_position = Vector3(0, 0, 25)
	check("hunting: no barrier", not builder.is_barrier_on())
	flow.debug_force_summon()
	while flow.state_name() != "BOSS_SUMMON":
		await get_tree().process_frame
	await get_tree().process_frame
	var pulled := Vector2(player.global_position.x, player.global_position.z).length()
	check("the summon raises the barrier and draws in a player left outside",
		builder.is_barrier_on() and pulled < builder.barrier_radius() - 0.5, "player at %.1f m" % pulled)
	while flow.state_name() != "BOSS_FIGHT":
		await get_tree().process_frame
	await get_tree().create_timer(0.8).timeout
	check("and the compass stays hidden while the god is up", compass.strength() < 0.05)
	var boss: Node3D = flow.boss
	Input.action_press("move_down")
	var p_far := 0.0
	var b_far := 0.0
	for i in 300:
		await get_tree().physics_frame
		p_far = maxf(p_far, Vector2(player.global_position.x, player.global_position.z).length())
		b_far = maxf(b_far, Vector2(boss.global_position.x, boss.global_position.z).length())
	Input.action_release("move_down")
	check("in the fight, neither the player nor the god leaves the clearing",
		p_far < builder.barrier_radius() and b_far < builder.barrier_radius(),
		"player %.2f m, god %.2f m, barrier %.1f m" % [p_far, b_far, builder.barrier_radius()])
	flow.debug_damage_boss(999999)
	var released := false
	for i in 900:
		await get_tree().process_frame
		if player.control_enabled and flow.state_name() == "VICTORY":
			released = true
			break
	await get_tree().process_frame
	check("the barrier comes down when the victory hands control back", released and not builder.is_barrier_on())
	main.queue_free()
	await _frames(2)

## A cat bolting straight at a tree goes round it — without touching it — and gets past.
func _cat_round_a_tree(main: Node, player: CharacterBody3D) -> void:
	var tree := Vector3.INF
	for o: Vector3 in World.obstacles_near(Vector3(0, 0, -26), 12.0):
		var c := Vector3(o.x, 0, o.y)
		if o.z < 0.4 and World.is_free(c + Vector3(-3.2, 0, 0), 0.6) and World.is_free(c + Vector3(4.5, 0, 0), 0.6) \
				and World.is_free(c + Vector3(-5.0, 0, 0), 0.6) and World.obstacles_near(c, 2.0).size() == 1:
			tree = Vector3(o.x, o.z, o.y)
			break
	if tree == Vector3.INF:
		check("(found a lone tree to test against)", false)
		return
	var centre := Vector3(tree.x, 0, tree.z)
	var cat: CharacterBody3D = CAT.instantiate()
	main.add_child(cat)
	cat.global_position = centre + Vector3(-3.2, 0, 0.05)
	player.global_position = centre + Vector3(-5.0, 0, 0.05)
	var closest := INF
	var start := cat.global_position
	for i in 150:
		await get_tree().physics_frame
		closest = minf(closest, Vector2(cat.global_position.x - centre.x, cat.global_position.z - centre.z).length())
	var past := cat.global_position.x > centre.x + 0.8
	check("a cat fleeing straight at a tree goes round it and on",
		past and closest >= tree.y + Balance.cat_radius() - 0.05,
		"closest %.2f m (trunk %.2f + cat %.2f), moved %.1f m, past %s" % [closest, tree.y, Balance.cat_radius(),
			start.distance_to(cat.global_position), past])
	cat.queue_free()
