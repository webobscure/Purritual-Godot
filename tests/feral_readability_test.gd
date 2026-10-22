extends Node3D
const VIEW = preload("res://scripts/dev/feral_readability_view.gd")
var checks := 0
var failures := 0
var records: Array[Dictionary] = []
func check(title: String, passed: bool, detail := "") -> void:
	checks += 1
	if not passed: failures += 1
	print("  [%s] %s %s" % ["PASS" if passed else "FAIL", title, detail])
func _ready() -> void:
	_run.call_deferred()
func _actor(variant := "ash") -> FeralReadabilityView:
	var actor := VIEW.new()
	actor.variant = variant
	actor.position.y = .006
	actor.floor_probe = func(_at: Vector3) -> float: return 0
	actor.automatic_recovery = false
	add_child(actor)
	return actor
func _sequence(title: String, events: Array, duration: float) -> void:
	var actor := _actor()
	var event_index := 0
	var previous_locks: Dictionary = {}
	var previous_head := actor.skeleton.get_bone_global_pose(actor.skeleton.find_bone("Head")).origin
	var max_step := 0.0
	var max_height_step := 0.0
	var max_slide := 0.0
	var max_gap := 0.0
	var worst_gap := ""
	var lowest := 10.0
	var bad := false
	for tick in range(roundi(duration * 60)):
		var t := float(tick) / 60
		while event_index < events.size() and t >= float(events[event_index][0]):
			actor.request_state(StringName(events[event_index][1]))
			event_index += 1
		actor.advance(1.0 / 60)
		var head := actor.skeleton.get_bone_global_pose(actor.skeleton.find_bone("Head")).origin
		max_step = maxf(max_step, head.distance_to(previous_head))
		max_height_step = maxf(max_height_step, absf(head.y - previous_head.y))
		previous_head = head
		for prefix in VIEW.FEET:
			var foot := actor.foot_world(prefix)
			if actor._locks.has(prefix) and previous_locks.has(prefix): max_slide = maxf(max_slide, foot.distance_to(previous_locks[prefix]))
			if actor._locks.has(prefix): previous_locks[prefix] = foot
			else: previous_locks.erase(prefix)
			if actor.state != &"death": lowest = minf(lowest, foot.y - .022)
			for link in range(3):
				var a := actor.skeleton.find_bone("%s_%d" % [prefix, link])
				var b := actor.skeleton.find_bone("%s_%d" % [prefix, link + 1])
				var tail := actor.skeleton.get_bone_global_pose(a) * actor.skeleton.get_bone_rest(b).origin
				var gap := tail.distance_to(actor.skeleton.get_bone_global_pose(b).origin)
				if gap > max_gap: max_gap = gap; worst_gap = "%s_%d @ %.3f %s" % [prefix, link, t, actor.state]
		for bone in actor.skeleton.get_bone_count(): bad = bad or not actor.skeleton.get_bone_global_pose(bone).is_finite()
	check(title + ": finite and continuous", not bad and max_step < .10 and max_height_step < .06, "head step %.4f / height %.4f" % [max_step, max_height_step])
	check(title + ": planted feet", max_slide < .004, "%.6f m" % max_slide)
	check(title + ": connected legs / floor", max_gap < .002 and lowest > -.003, "joint %.7f / floor %.4f %s" % [max_gap, lowest, worst_gap])
	records.append({"sequence":title,"max_head_step_m":max_step,"max_height_step_m":max_height_step,"max_planted_drift_m":max_slide,"max_joint_gap_m":max_gap,"min_sole_height_m":lowest})
	if actor.state == &"death":
		var end := actor.skeleton.get_bone_global_pose(actor.skeleton.find_bone("Head"))
		actor.request_state(&"run")
		actor.advance(.5)
		check(title + ": terminal death", actor.state == &"death" and end.origin.distance_to(actor.skeleton.get_bone_global_pose(actor.skeleton.find_bone("Head")).origin) < .001)
	actor.free()
func _run() -> void:
	print("=== FERAL READABILITY (D13-B2) ===")
	var colours: Dictionary = {}
	for variant in ["current", "slate", "ash", "crowd"]:
		var actor := _actor(variant)
		var triangles := 0
		var surfaces := 0
		for node in actor.model.find_children("*", "MeshInstance3D", true, false):
			var mesh := node as MeshInstance3D
			for surface in mesh.mesh.get_surface_count():
				surfaces += 1
				var arrays := mesh.mesh.surface_get_arrays(surface)
				triangles += (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
				if mesh.name.contains("Hide"):
					colours[variant] = arrays[Mesh.ARRAY_COLOR]
					var mat := mesh.get_surface_override_material(surface) as StandardMaterial3D
					check(variant + ": no emissive hide", not mat.emission_enabled)
					if variant != "current": check(variant + ": no rim effect", not mat.rim_enabled)
		check(variant + ": rig, materials and budget", actor.skeleton.get_bone_count() == 27 and surfaces == 4 and triangles == (7040 if variant == "crowd" else 13910))
		for clip in VIEW.CLIPS: check(variant + ": clip " + clip, actor.player.has_animation(clip))
		actor.free()
	check("two distinct pigment variants", colours["current"] != colours["slate"] and colours["slate"] != colours["ash"])
	_sequence("idle-walk-run-attack-recovery", [[1,"walk"],[3,"run"],[5,"attack"],[6.8,"idle"]], 8)
	_sequence("walk-hit-walk-run-hit-run", [[0,"walk"],[2,"hit"],[2.8,"walk"],[4,"run"],[6,"hit"],[6.8,"run"]], 8)
	for incoming in ["idle", "walk", "run", "attack", "hit"]:
		_sequence(incoming + "-death", [[0,incoming],[.28 if incoming == "hit" else .75,"death"]], 3.5)
	for pair in [["run",.2],["run",.45],["run",.63],["walk",1.1],["attack",.20],["attack",.44],["hit",.10],["hit",.55]]:
		_sequence("interrupt-%s-%.2f" % [pair[0],pair[1]], [[0,pair[0]],[pair[1],"death"]],3.4)
	var preview: Node3D = load("res://scenes/dev/feral_readability_preview.tscn").instantiate()
	add_child(preview)
	await get_tree().process_frame
	check("eight development-only animated actors", preview.actors.size() == 8 and preview.find_children("*", "CharacterBody3D", true, false).is_empty())
	check("actual gameplay camera", is_equal_approx(preview.camera.fov,46) and preview.camera.global_position.distance_to(Vector3(-4,12.65,20.2)) < .01)
	preview.queue_free()
	var leaks: Array[String] = []
	for path in ["res://project.godot","res://scenes/entities/enemy.tscn","res://scenes/world/ritual_clearing.tscn","res://scripts/enemy/enemy.gd","res://scripts/enemy/enemy_view.gd","res://scripts/enemy/enemy_registry.gd"]:
		var source := FileAccess.get_file_as_string(path)
		if source.contains("feral_readability"): leaks.append(path)
	check("no production integration", leaks.is_empty(),str(leaks))
	var file := FileAccess.open("res://assets/models/feral_readability/review/transition_measurements.json",FileAccess.WRITE)
	file.store_string(JSON.stringify({"checks":checks,"failures":failures,"sequences":records},"  "))
	file.close()
	print("checks: %d    failures: %d\nRESULT: %s" % [checks,failures,"ALL PASS" if failures==0 else "FAILURES PRESENT"])
	TestExit.quit(get_tree(),0 if failures==0 else 1)
