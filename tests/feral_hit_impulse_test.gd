extends "res://tests/feral_run_recovery_test.gd"
const IMPULSE = preload("res://scripts/dev/feral_hit_impulse_view.gd")
var equivalence: Array[Dictionary] = []

func _preview_conditions(scene_path: String) -> Dictionary:
	var preview: Node3D = load(scene_path).instantiate()
	preview.set("angle", "arena")
	add_child(preview)
	var camera := preview.get("camera") as Camera3D
	var arena := preview.get("arena") as Node3D
	var actor := preview.get("hit_actor") as FeralRunRecoveryView
	var environment := get_viewport().world_3d.environment
	var lights: Array[Dictionary] = []
	for node in arena.find_children("*", "Light3D", true, false):
		var light := node as Light3D
		lights.append({"type":light.get_class(),"transform":light.global_transform,"energy":light.light_energy,"color":light.light_color,"shadow":light.shadow_enabled})
	var result := {"camera":camera.global_transform,"fov":camera.fov,"near":camera.near,"far":camera.far,"projection":camera.projection,"lights":lights,"environment":environment.resource_path,"ambient_energy":environment.ambient_light_energy,"ambient_color":environment.ambient_light_color,"actor_start":actor.global_transform,"material":actor.variant,"model":actor.model.scene_file_path,"hit_duration":actor.hit_clip.length,"entry_blend":actor.entry_blend}
	preview.free()
	return result

func _new_view(mode := "fixed") -> FeralRunRecoveryView:
	var view := IMPULSE.new()
	view.corrected = mode == "fixed"
	view.phase_search = mode not in ["no_search","neither"]
	view.paw_holds = mode not in ["no_holds","neither"]
	view.position = Vector3(1.5,.006,0)
	view.rotation.y = PI*.5
	view.floor_probe = func(_at: Vector3) -> float: return 0
	add_child(view)
	view.request_state(&"run",0)
	return view

func _same_simulation(phase: float, fps: int) -> void:
	var view := _new_view()
	var baseline := RECOVERY.new()
	baseline.position = view.position
	baseline.rotation = view.rotation
	baseline.floor_probe = view.floor_probe
	add_child(baseline)
	baseline.request_state(&"run", 0)
	var length := view.player.get_animation(&"run").length
	var start := fposmod(phase - 2.0 / length, 1.0) * length
	view.player.seek(start, true)
	baseline.player.seek(start, true)
	var simulation_equal := true
	var supports_equal := true
	var recovery_error := 0.0
	var leg_error := 0.0
	var head_difference := 0.0
	var attachment_error := 0.0
	var attachment_bone := ""
	var original_scales := true
	var recovery_tick := -1
	var baseline_recovery_tick := -1
	for tick in int(6.5 * fps):
		if tick == 2 * fps:
			view.request_state(&"hit")
			baseline.request_state(&"hit")
		view.advance(1.0 / fps)
		baseline.advance(1.0 / fps)
		if recovery_tick < 0 and view._launch: recovery_tick = tick
		if baseline_recovery_tick < 0 and baseline._launch: baseline_recovery_tick = tick
		simulation_equal = simulation_equal and view.position == baseline.position and view.rotation == baseline.rotation and view.scale == baseline.scale and view.speed == baseline.speed and view.state == baseline.state and view.age == baseline.age and view._gait_clock == baseline._gait_clock and view._launch == baseline._launch and view._launch_age == baseline._launch_age and view.resume_phase == baseline.resume_phase
		supports_equal = supports_equal and view._locks == baseline._locks and view._steps == baseline._steps and view._bridges == baseline._bridges and view._released == baseline._released
		for prefix in view.FEET:
			for bone: int in view._bones[prefix]:
				var a := view.skeleton.get_bone_global_pose(bone)
				var b := baseline.skeleton.get_bone_global_pose(bone)
				leg_error = maxf(leg_error, a.origin.distance_to(b.origin))
				leg_error = maxf(leg_error, (a.basis.x - b.basis.x).length())
		for bone in view.skeleton.get_bone_count():
			original_scales = original_scales and view.skeleton.get_bone_pose_scale(bone).is_equal_approx(baseline.skeleton.get_bone_pose_scale(bone))
			var offset_error := view.skeleton.get_bone_pose(bone).origin.distance_to(baseline.skeleton.get_bone_pose(bone).origin)
			if offset_error > attachment_error:
				attachment_error = offset_error
				attachment_bone = view.skeleton.get_bone_name(bone)
			if view.state != &"hit" or view.age >= .44:
				var a := view.skeleton.get_bone_pose(bone)
				var b := baseline.skeleton.get_bone_pose(bone)
				recovery_error = maxf(recovery_error, a.origin.distance_to(b.origin))
				recovery_error = maxf(recovery_error, (a.basis.x - b.basis.x).length())
		if view.state == &"hit" and absf(view.age - .08) < 1.1 / fps:
			var head := view.skeleton.find_bone("Head")
			head_difference = maxf(head_difference, view.skeleton.get_bone_global_pose(head).origin.distance_to(baseline.skeleton.get_bone_global_pose(head).origin))
	var title := "impulse %.2f / %d Hz" % [phase, fps]
	check(title + ": identical root, clocks, speed, phase and recovery onset", simulation_equal and recovery_tick == baseline_recovery_tick)
	check(title + ": identical support decisions and placement bridges", supports_equal)
	check(title + ": baseline leg transforms preserved", leg_error < .00001, str(leg_error))
	check(title + ": exact baseline pose before/after upper impulse", recovery_error < .000001, str(recovery_error))
	check(title + ": attachment offsets/scales preserved; head displacement exists", original_scales and attachment_error < .00001 and head_difference > .05, "attachment %.9f m (%s); head delta %.5f m" % [attachment_error, attachment_bone, head_difference])
	equivalence.append({"phase":phase,"fps":fps,"simulation_equal":simulation_equal,"supports_equal":supports_equal,"max_leg_transform_error":leg_error,"max_attachment_offset_error_m":attachment_error,"max_attachment_offset_bone":attachment_bone,"outside_impulse_pose_error":recovery_error,"head_origin_delta_at_peak_m":head_difference,"recovery_tick":recovery_tick,"baseline_recovery_tick":baseline_recovery_tick})
	view.free()
	baseline.free()

func _run() -> void:
	print("=== FERAL UPPER HIT IMPULSE ===")
	# Reuse the existing recovery/contact assertions, including CPU-skinned soles.
	for phase in [.02, .18, .36, .54, .72, .90]:
		for fps in [60, 120]:
			_recovery_case(phase, fps)
			_same_simulation(phase, fps)
	check("impulse peak 80ms; 16 percent settling; fully gone by 440ms", absf(IMPULSE.impulse_at(.08) - 1.0) < .000001 and absf(IMPULSE.impulse_at(.28) + .16) < .000001 and IMPULSE.impulse_at(0) == 0 and IMPULSE.impulse_at(.44) == 0 and IMPULSE.impulse_at(.6) == 0)
	var view := _new_view()
	check("Ash and 27-bone rig unchanged", view.variant == "ash" and view.skeleton.get_bone_count() == 27)
	view.request_state(&"hit")
	view.advance(.08)
	view.request_state(&"death")
	for tick in 120: view.advance(1.0 / 60)
	view.request_state(&"run")
	check("death interrupts upper impulse and stays terminal", view.state == &"death" and view._underlay.is_empty())
	view.free()
	var control_conditions := _preview_conditions("res://scenes/dev/feral_final_review_preview.tscn")
	var variant_conditions := _preview_conditions("res://scenes/dev/feral_hit_impulse_preview.tscn")
	check("A/B camera, lane, lighting, Ash, model and Hit timing match", control_conditions == variant_conditions and not control_conditions.lights.is_empty())
	var file := FileAccess.open("res://assets/models/feral_hit_impulse/review/contact_measurements.json", FileAccess.WRITE)
	file.store_string(JSON.stringify({"checks":checks,"failures":failures,"cases":samples,"baseline_equivalence":equivalence,"ab_conditions_equal":control_conditions == variant_conditions,"control_conditions":control_conditions,"variant_conditions":variant_conditions}, "  "))
	file.close()
	print("checks: %d    failures: %d\nRESULT: %s" % [checks, failures, "ALL PASS" if failures == 0 else "FAILURES PRESENT"])
	TestExit.quit(get_tree(), 0 if failures == 0 else 1)

