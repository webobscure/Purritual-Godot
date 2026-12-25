extends Node
## Stage D12-B1: the cultist visual prototype loads cleanly and stays isolated. Not part of
## the regression (the prototype is not in the game); run it on its own:
##   ./run_tests.sh res://tests/cultist_proto_test.tscn
##
## It checks the asset (imports, parts, triangle budget, every surface gets its game
## material), the view (faces -Z, scarf pivot, glow switch, personal light), the preview
## scene, and that no production scene or script refers to the prototype.

const PREVIEW := "res://scenes/dev/cultist_prototype_preview.tscn"
const PRODUCTION := ["res://scenes/world/ritual_clearing.tscn", "res://scenes/entities/player.tscn",
	"res://scripts/player/player.gd", "res://scripts/presentation/player_view.gd",
	"res://scripts/presentation/cultist_model.gd"]

var checks := 0
var failures := 0

func check(title: String, condition: bool, detail: String = "") -> void:
	checks += 1
	if not condition:
		failures += 1
	print("  [%s] %s%s" % ["PASS" if condition else "FAIL", title, ("   " + detail) if detail != "" else ""])

func _ready() -> void:
	print("=== CULTIST PROTOTYPE (D12-B1) ===")
	_run.call_deferred()

func _run() -> void:
	check("the GLB imported", ResourceLoader.exists(CultistProtoView.MODEL))
	var view := CultistProtoView.new()
	add_child(view)
	await get_tree().process_frame
	check("10 draw parts (one per material, the scarf's tail and band apart)", view.parts == 10, "%d" % view.parts)
	check("triangles within the prototype's budget (<= 15 000, D12-B1.1)", view.triangles > 5000 and view.triangles <= 15000,
		"%d" % view.triangles)
	var all_set := true
	var missing := []
	for mi in view.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		for s in m.mesh.get_surface_count():
			if m.get_surface_override_material(s) == null:
				all_set = false
				missing.append("%s/%d" % [m.name, s])
	check("every surface has its game material", all_set, str(missing))
	var aabb := AABB()
	var first := true
	for mi in view.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		var box := m.global_transform * m.get_aabb()
		aabb = box if first else aabb.merge(box)
		first = false
	check("stands on the ground, ~1.35 m tall like the production cultist", absf(aabb.position.y) < 0.05
		and aabb.size.y > 1.25 and aabb.size.y < 1.45, "%s" % aabb)
	var eyes: MeshInstance3D = view.find_child("CultistProto_Eyes", true, false)
	check("faces -Z (the eyes are in front)", eyes != null and (eyes.global_transform * eyes.get_aabb()).get_center().z < -0.2)
	check("the scarf's tail hangs from its own pivot", view.find_child("ScarfPivot", true, false) != null
		and view.find_child("CultistProto_ScarfTail", true, false).get_parent().name == "ScarfPivot")
	view.glow = false
	var dark := view._eye_materials.all(func(m: StandardMaterial3D) -> bool: return not m.emission_enabled) and not view._light.visible
	view.glow = true
	var lit := view._eye_materials.all(func(m: StandardMaterial3D) -> bool: return m.emission_enabled) and view._light.visible
	var cloth_ok := true
	for mi in view.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		for s in m.mesh.get_surface_count():
			var mat := m.get_surface_override_material(s) as StandardMaterial3D
			if mat != null and mat.vertex_color_use_as_albedo:
				var arrays := m.mesh.surface_get_arrays(s)
				cloth_ok = cloth_ok and arrays[Mesh.ARRAY_COLOR] != null and (arrays[Mesh.ARRAY_COLOR] as PackedColorArray).size() > 0
	check("the fabrics carry the build's cloth colour (vertex colours present where the material reads them)", cloth_ok)
	check("glow switches emission and the personal light off and on", dark and lit)
	view.queue_free()
	# The preview scene.
	var p: Node = load(PREVIEW).instantiate()
	add_child(p)
	await get_tree().process_frame
	await get_tree().process_frame
	check("the preview scene builds the prototype, the production cultist and a camera",
		p.proto != null and p.old != null and p.cam != null and p.cam.current)
	p.queue_free()
	# Isolation.
	var leaks := []
	for path in PRODUCTION:
		var text := FileAccess.get_file_as_string(path)
		# The rigged build (D12-B3) is the player's model; its GLB keeps the build's
		# "CultistProto_" node and material names, so only the static prototype's folder
		# and class count as a leak.
		if text.contains("cultist_proto/") or text.contains("CultistProtoView"):
			leaks.append(path)
	check("no production scene or script refers to the prototype", leaks.is_empty(), str(leaks))
	print("checks: %d    failures: %d\nRESULT: %s" % [checks, failures, "ALL PASS" if failures == 0 else "FAILURES PRESENT"])
	TestExit.quit(get_tree(), 0 if failures == 0 else 1)
