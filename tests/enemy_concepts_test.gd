extends Node
## Stage D13-A: the enemy concept blockouts load cleanly and stay isolated. Not part of the
## regression (the concepts are not in the game); run it on its own:
##   ./run_tests.sh res://tests/enemy_concepts_test.tscn
##
## Every concept imports, stays in the enemy triangle budget, gets its shared role
## materials, stands on the ground at about its enemy's size, faces -Z; the preview builds;
## no production scene or script refers to the concepts.

const PREVIEW := "res://scenes/dev/enemy_concepts_preview.tscn"
const PRODUCTION := ["res://scenes/world/ritual_clearing.tscn", "res://scenes/entities/enemy.tscn",
	"res://scripts/enemy/enemy.gd", "res://scripts/enemy/enemy_view.gd", "res://scripts/enemy/enemy_registry.gd"]
## Body heights (staffs, horns and orbs aside the top can run higher): min, max.
const HEIGHT := {&"shadow": Vector2(0.95, 1.35), &"fast": Vector2(0.5, 0.8), &"caster": Vector2(1.25, 1.55),
	&"thief": Vector2(0.55, 0.9)}

var checks := 0
var failures := 0

func check(title: String, condition: bool, detail: String = "") -> void:
	checks += 1
	if not condition:
		failures += 1
	print("  [%s] %s%s" % ["PASS" if condition else "FAIL", title, ("   " + detail) if detail != "" else ""])

func _ready() -> void:
	print("=== ENEMY CONCEPTS (D13-A) ===")
	_run.call_deferred()

func _run() -> void:
	var ids := EnemyConceptView.all_concepts()
	check("twelve concepts: three directions x the four enemies in the registry", ids.size() == 12
		and EnemyConceptView.ROLES.values().all(func(id: StringName) -> bool: return EnemyRegistry.get_enemy(id) != null))
	var budget := []
	var unmatched := []
	var sizes := []
	var facing := []
	var shared := {}
	for id in ids:
		check("%s imported" % id, ResourceLoader.exists(EnemyConceptView.path_of(id)))
		var v := EnemyConceptView.new()
		v.concept = id
		add_child(v)
		await get_tree().process_frame
		if v.triangles < 1000 or v.triangles > 4000:
			budget.append("%s %d" % [id, v.triangles])
		for mi in v.find_children("*", "MeshInstance3D", true, false):
			var m := mi as MeshInstance3D
			for s in m.mesh.get_surface_count():
				var mat := m.get_surface_override_material(s)
				if mat == null:
					unmatched.append("%s/%s" % [id, m.name])
				else:
					shared[mat] = true
		var box := AABB()
		var first := true
		var eyes := Vector3.ZERO
		for mi in v.find_children("*", "MeshInstance3D", true, false):
			var m := mi as MeshInstance3D
			var b := m.global_transform * m.get_aabb()
			box = b if first else box.merge(b)
			first = false
			if m.name.contains("Eye"):
				eyes = b.get_center()
		var role := StringName(String(id).get_slice("_", 1))
		var h: Vector2 = HEIGHT[role]
		if absf(box.position.y) > 0.12 or box.end.y < h.x or box.end.y > h.y:
			sizes.append("%s y %.2f..%.2f" % [id, box.position.y, box.end.y])
		if eyes.z > 0.05:
			facing.append("%s eyes z %.2f" % [id, eyes.z])
		v.queue_free()
	check("every concept within the enemy budget (1 000-4 000 triangles)", budget.is_empty(), str(budget))
	check("every surface gets its role's material", unmatched.is_empty(), str(unmatched))
	check("the materials are shared: one per role for all twelve (<= 14)", shared.size() <= 14, "%d" % shared.size())
	check("each stands on the ground at about its enemy's size", sizes.is_empty(), str(sizes))
	check("each faces -Z (the eyes are not behind; the Grasp's eye looks up from the back of the hand)", facing.is_empty(), str(facing))
	# D13-A2: the three grounded Shadow Creature redesigns.
	const SHADOW_HEIGHT := {&"shadow_hollow": Vector2(1.0, 1.25), &"shadow_feral": Vector2(0.7, 0.95),
		&"shadow_wretched": Vector2(1.15, 1.4)}
	var bad := []
	for id in EnemyConceptView.SHADOWS:
		var v := EnemyConceptView.new()
		v.concept = id
		add_child(v)
		await get_tree().process_frame
		var box := AABB()
		var first := true
		var eyes := Vector3.ZERO
		var flesh_colours := false
		for mi in v.find_children("*", "MeshInstance3D", true, false):
			var m := mi as MeshInstance3D
			var b := m.global_transform * m.get_aabb()
			box = b if first else box.merge(b)
			first = false
			if m.name.contains("Eye"):
				eyes = b.get_center()
			for k in m.mesh.get_surface_count():
				if m.get_surface_override_material(k) == null:
					bad.append("%s/%s no material" % [id, m.name])
			if m.name.contains("Flesh"):
				var arr := m.mesh.surface_get_arrays(0)
				flesh_colours = arr[Mesh.ARRAY_COLOR] != null and (arr[Mesh.ARRAY_COLOR] as PackedColorArray).size() > 0
		var h: Vector2 = SHADOW_HEIGHT[id]
		if v.triangles < 5000 or v.triangles > 9000: bad.append("%s %d tris" % [id, v.triangles])
		if absf(box.position.y) > 0.05 or box.end.y < h.x or box.end.y > h.y: bad.append("%s y %.2f..%.2f" % [id, box.position.y, box.end.y])
		if eyes.z > -0.2: bad.append("%s eyes z %.2f" % [id, eyes.z])
		if not flesh_colours: bad.append("%s flesh has no tone variation" % id)
		if not ["Flesh", "Chitin", "Claw", "Eye"].all(func(r: String) -> bool: return v.roles_seen.has(r)): bad.append("%s roles %s" % [id, v.roles_seen])
		v.queue_free()
	check("D13-A2: three Shadow redesigns, 5 000-9 000 triangles, on the ground at their height, facing -Z, flesh tone variation, the four roles",
		bad.is_empty(), str(bad))
	# D13-A3: the Feral quality pass, and its decimated cut.
	var a3 := []
	for id in [&"feral_a3", &"feral_a3_lod", &"feral_a4", &"feral_a4_lod"]:
		var v := EnemyConceptView.new()
		v.concept = id
		add_child(v)
		await get_tree().process_frame
		var hide_colours := false
		for mi in v.find_children("*", "MeshInstance3D", true, false):
			var m := mi as MeshInstance3D
			for k in m.mesh.get_surface_count():
				if m.get_surface_override_material(k) == null: a3.append("%s/%s no material" % [id, m.name])
			if m.name.contains("Hide"):
				var arr := m.mesh.surface_get_arrays(0)
				hide_colours = arr[Mesh.ARRAY_COLOR] != null and (arr[Mesh.ARRAY_COLOR] as PackedColorArray).size() > 0
		if not hide_colours: a3.append("%s hide has no pigment" % id)
		if not ["Hide", "Tooth", "Talon", "EyeWet"].all(func(r: String) -> bool: return v.roles_seen.has(r)): a3.append("%s roles %s" % [id, v.roles_seen])
		var limit := 14000 if String(id).ends_with("_lod") else 160000
		if v.triangles > limit: a3.append("%s %d tris" % [id, v.triangles])
		v.queue_free()
	check("D13-A3/A4: the Feral (both passes) and their LOD cuts load with pigment and their four materials, within their budgets", a3.is_empty(), str(a3))
	var p: Node = load(PREVIEW).instantiate()
	add_child(p)
	await get_tree().process_frame
	await get_tree().process_frame
	check("the preview builds the cultist and four enemies", p.cultist != null and p.enemies.size() == 4)
	p.show_direction(&"min")
	await get_tree().process_frame
	check("…and switches direction", p.enemies.size() == 4 and p.direction == &"min")
	p.queue_free()
	var leaks := []
	for path in PRODUCTION:
		var text := FileAccess.get_file_as_string(path)
		if text.contains("enemy_concept") or text.contains("EnemyConcept"):
			leaks.append(path)
	check("no production scene or script refers to the concepts", leaks.is_empty(), str(leaks))
	print("checks: %d    failures: %d\nRESULT: %s" % [checks, failures, "ALL PASS" if failures == 0 else "FAILURES PRESENT"])
	TestExit.quit(get_tree(), 0 if failures == 0 else 1)
