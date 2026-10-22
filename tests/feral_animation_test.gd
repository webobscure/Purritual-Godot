extends Node3D
## D13-B: verify the imported moving rig, contacts, loop seams, transitions and isolation.
const VIEW = preload("res://scripts/dev/feral_animation_view.gd")
var checks := 0
var failures := 0

func check(title: String, ok: bool, detail := "") -> void:
	checks += 1
	if not ok: failures += 1
	print("  [%s] %s %s" % ["PASS" if ok else "FAIL", title, detail])

func bone_world(v: FeralAnimationView, name: String) -> Vector3:
	return v.skeleton.global_transform * v.skeleton.get_bone_global_pose(v.skeleton.find_bone(name)).origin

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	print("=== FERAL ANIMATION (D13-B) ===")
	var v := VIEW.new()
	v.manual = true
	add_child(v)
	v.player.speed_scale = 0
	await get_tree().process_frame
	check("27-bone quadruped imported", v.skeleton.get_bone_count() == 27)
	var triangles := 0
	var invalid_weights := 0
	var surfaces := 0
	for node in v.model.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		check("skin attached: " + mesh.name, mesh.skin != null and mesh.get_node_or_null(mesh.skeleton) == v.skeleton)
		for s in mesh.mesh.get_surface_count():
			surfaces += 1
			var arrays := mesh.mesh.surface_get_arrays(s)
			var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			triangles += indices.size() / 3
			var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
			for i in range(0, weights.size(), 4):
				if absf(weights[i] + weights[i+1] + weights[i+2] + weights[i+3] - 1) > .001: invalid_weights += 1
			check("approved material on " + mesh.name, mesh.get_surface_override_material(s) != null)
	check("practical prototype budget", triangles == 13910 and surfaces == 4, "%d triangles / %d surfaces" % [triangles, surfaces])
	check("all imported vertex weights normalized", invalid_weights == 0)
	for clip in VIEW.CLIPS:
		check("clip exists: " + clip, v.player.has_animation(clip))
		v.play_clip(clip, 0)
		var duration := v.player.get_animation(clip).length
		var first: Array[Transform3D] = []
		v.sample(0)
		for i in v.skeleton.get_bone_count(): first.append(v.skeleton.get_bone_global_pose(i))
		var movement := 0.0
		var joint_gap := 0.0
		var bad := false
		for step in range(1, 13):
			v.sample(duration * float(step) / 12.0)
			for i in v.skeleton.get_bone_count():
				var pose := v.skeleton.get_bone_global_pose(i)
				bad = bad or not pose.is_finite()
				movement = maxf(movement, pose.origin.distance_to(first[i].origin))
			for prefix in ["FL", "FR", "HL", "HR"]:
				for link in range(3):
					var parent := v.skeleton.find_bone("%s_%d" % [prefix, link])
					var child := v.skeleton.find_bone("%s_%d" % [prefix, link + 1])
					var tail := v.skeleton.get_bone_global_pose(parent) * v.skeleton.get_bone_rest(child).origin
					joint_gap = maxf(joint_gap, tail.distance_to(v.skeleton.get_bone_global_pose(child).origin))
		check("finite articulated movement: " + clip, not bad and movement > .002, "max %.4f m" % movement)
		check("imported leg joints stay connected: " + clip, joint_gap < .002, "max %.7f m" % joint_gap)
		if clip in [&"idle", &"walk", &"run"]:
			var seam := 0.0
			for i in v.skeleton.get_bone_count(): seam = maxf(seam, v.skeleton.get_bone_global_pose(i).origin.distance_to(first[i].origin))
			check("loop seam: " + clip, seam < .0001, "%.6f m" % seam)
		if clip == &"death":
			var head := bone_world(v, "Head")
			v.sample(duration + 1)
			check("death holds terminal collapse", head.distance_to(bone_world(v, "Head")) < .00001 and head.y < .35)
	# Measure the exported paw bones in WORLD space, including matched actor translation.
	for clip in [&"walk", &"run"]:
		v.position = Vector3.ZERO
		v.rotation.y = .7
		v.play_clip(clip, 0)
		var duration := v.player.get_animation(clip).length
		var duty := .76 if clip == &"walk" else .43
		var offsets := {"HL":0.0,"FL":.25,"HR":.51,"FR":.77} if clip == &"walk" else {"HL":0.0,"HR":.12,"FL":.47,"FR":.59}
		var drift := 0.0
		for pre in offsets:
			var t: float = fposmod(.15 - float(offsets[pre]), 1.0) * duration
			v.sample(t)
			var point := bone_world(v, pre + "_3")
			v.sample(t + duration * .06)
			drift = maxf(drift, point.distance_to(bone_world(v, pre + "_3")))
		check("exported planted paws: " + clip, drift < .003, "max %.6f m" % drift)
	# Blend each live loop and recoverable reaction into idle, sampling across blend time.
	var transition_bad := false
	for clip in [&"walk", &"run", &"attack", &"hit"]:
		v.play_clip(clip, 0)
		v.sample(v.player.get_animation(clip).length * .6)
		var head := bone_world(v, "Head")
		v.play_clip(&"idle", .12)
		for i in range(6):
			v.player.advance(.02)
			var next := bone_world(v, "Head")
			transition_bad = transition_bad or not next.is_finite() or head.distance_to(next) > .3
			head = next
	check("reaction/locomotion blends remain finite without a head snap", not transition_bad)
	v.queue_free()
	var preview: Node3D = load("res://scenes/dev/feral_animation_preview.tscn").instantiate()
	add_child(preview)
	await get_tree().process_frame
	check("dedicated preview has creature, A4 reference and cultist", preview.creature != null and preview.reference != null and preview.cultist != null)
	preview._set_mode("gameplay")
	await get_tree().process_frame
	check("actual gameplay camera defaults", is_equal_approx(preview.cam.fov, 46.0) and preview.cam.global_position.distance_to(Vector3(-3, 12.65, 20.2)) < .01)
	check("art preview has no enemy actors or spawners", preview.find_children("*", "CharacterBody3D", true, false).is_empty() and preview.get_node_or_null("LevelFlow") == null)
	preview.queue_free()
	var leaks: Array[String] = []
	for path in ["res://scripts/enemy/enemy.gd", "res://scripts/enemy/enemy_view.gd", "res://scripts/enemy/enemy_registry.gd", "res://scenes/entities/enemy.tscn", "res://scenes/world/ritual_clearing.tscn", "res://project.godot"]:
		var text := FileAccess.get_file_as_string(path)
		if text.contains("feral_animation") or text.contains("feral_d13b"): leaks.append(path)
	check("no production references", leaks.is_empty(), str(leaks))
	print("checks: %d    failures: %d\nRESULT: %s" % [checks, failures, "ALL PASS" if failures == 0 else "FAILURES PRESENT"])
	TestExit.quit(get_tree(), 0 if failures == 0 else 1)
