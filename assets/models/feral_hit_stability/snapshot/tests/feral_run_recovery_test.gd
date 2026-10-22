extends "res://tests/feral_hit_test.gd"
const RECOVERY = preload("res://scripts/dev/feral_run_recovery_view.gd")
var samples: Array[Dictionary] = []

func _new_view(mode := "fixed") -> FeralRunRecoveryView:
	var view := RECOVERY.new()
	view.corrected = mode == "fixed"
	view.phase_search = mode not in ["no_search","neither"]
	view.paw_holds = mode not in ["no_holds","neither"]
	view.position = Vector3(1.5,.006,0)
	view.rotation.y = PI*.5
	view.floor_probe = func(_at: Vector3) -> float: return 0
	add_child(view)
	view.request_state(&"run",0)
	return view

func _recovery_case(phase: float, fps: int, mode := "fixed") -> void:
	var view := _new_view(mode)
	var control := _new_view("control")
	var length := view.player.get_animation(&"run").length
	var start := fposmod(phase-2.0/length,1)*length
	view.player.seek(start,true)
	control.player.seek(start,true)
	var skin := _foot_skin(view)
	var trace: Array[Dictionary] = []
	var old_feet: Dictionary = {}
	var old_locks: Dictionary = {}
	var old_bases: Dictionary = {}
	var rotation_drift := 0.0
	var hit_basis_error := 0.0
	var max_step := 0.0
	var drift := 0.0
	var min_skin := 10.0
	var skin_at := 0.0
	var skin_state := ""
	var skin_info := {}
	var gap := 0.0
	var stale := 0
	var pose_error := 0.0
	var hit_error := 0.0
	var cycles := 0.0
	var stable_cycles := 0.0
	var phase_error := 0.0
	var was_stable := false
	var previous_phase := 0.0
	var full_speed_hind_contact := false
	var hind_gather := false
	var first_hind := 10.0
	var first_hind_speed := 0.0
	var push_limb := ""
	var push_start := Vector3.ZERO
	var hind_push_travel := 0.0
	var hind_hip_passed := false
	var push_finished := false
	var first_front_count := 4
	var launch_time := 0.0
	var elapsed := 0.0
	var triggered := false
	var actual_entry := 0.0
	var body_ids: Array[int] = []
	for name_in_rig in ["Root","Pelvis","Spine","Chest","Neck","Head","Scapula_L","Scapula_R"]: body_ids.append(view.skeleton.find_bone(name_in_rig))
	for tick in int(6.5*fps):
		elapsed += 1.0/fps
		var at := elapsed
		if not triggered and at >= 2.0:
			triggered = true
			actual_entry = view.player.current_animation_position/length
			view.request_state(&"hit")
			control.request_state(&"hit")
		view.advance(1.0/fps)
		control.advance(1.0/fps)
		var p := view.player.current_animation_position/length
		if at > 2.60:
			var increment := fposmod(p-previous_phase,1)
			if increment < .1: cycles += increment
			var stable := view.state == &"run" and not view._launch and not view._in_recovery
			if stable and was_stable:
				stable_cycles += increment
				phase_error=maxf(phase_error,absf(increment-1.0/fps/length))
			was_stable=stable
		previous_phase = p
		if view._launch and launch_time == 0: launch_time = at
		if at >= 2 and (view.state == &"hit" or (view._launch and view._launch_age == 0)):
			for bone in view.skeleton.get_bone_count():
				hit_error = maxf(hit_error,view.skeleton.get_bone_pose(bone).origin.distance_to(control.skeleton.get_bone_pose(bone).origin))
				hit_basis_error=maxf(hit_basis_error,(view.skeleton.get_bone_pose(bone).basis.x-control.skeleton.get_bone_pose(bone).basis.x).length())
				hit_basis_error=maxf(hit_basis_error,(view.skeleton.get_bone_pose(bone).basis.y-control.skeleton.get_bone_pose(bone).basis.y).length())
		if at >= 2.58:
			if tick%4 == 0:
				var skin_y := _skin_floor(view,skin)
				if skin_y < min_skin:
					min_skin = skin_y
					skin_at = at
					skin_state = String(view.state)
					var lowest := 10.0
					for influences in skin:
						var point := Vector3.ZERO
						for item in influences: point += (view.skeleton.global_transform*view.skeleton.get_bone_global_pose(item.bone)*(item.point as Vector3))*float(item.weight)
						if point.y < lowest:
							lowest=point.y
							skin_info={"point":str(point),"bones":str(influences)}
			var row := {"t":at,"phase":p,"speed":view.speed,"x":view.position.x,"launch":view._launch,"feet":{}}
			var front_count := 0
			for prefix in view.FEET:
				var foot := view.foot_world(prefix)
				var support := view._phase_stance(&"run",p,prefix)
				if view.state == &"run" and view._locks.has(prefix) and not support: stale += 1
				if old_feet.has(prefix): max_step=maxf(max_step,foot.distance_to(old_feet[prefix]))
				if view._locks.has(prefix) and old_locks.has(prefix): drift=maxf(drift,foot.distance_to(old_locks[prefix]))
				if view._locks.has(prefix):
					old_locks[prefix]=foot
					var paw_basis := view.skeleton.get_bone_global_pose(view._bones[prefix][3]).basis
					if view._launch and old_bases.has(prefix):rotation_drift=maxf(rotation_drift,(paw_basis.x-(old_bases[prefix] as Basis).x).length())
					old_bases[prefix]=paw_basis
				else:
					old_locks.erase(prefix)
					old_bases.erase(prefix)
				old_feet[prefix]=foot
				if prefix.begins_with("F") and foot.y < .03: front_count += 1
				if prefix.begins_with("H"):
					if view._launch and not support and foot.y > .05: hind_gather=true
					if view._launch_age > .1 and view._locks.has(prefix) and first_hind == 10:
						first_hind=at-launch_time
						first_hind_speed=view.speed
						push_limb=prefix
						push_start=view.position
					if view.speed > 1.2 and view._locks.has(prefix): full_speed_hind_contact=true
					if prefix == push_limb and not view._locks.has(prefix): push_finished=true
					if prefix == push_limb and not push_finished:
						hind_push_travel=maxf(hind_push_travel,view.position.distance_to(push_start))
						var hip := view.skeleton.global_transform*view.skeleton.get_bone_global_pose(view._bones[prefix][0]).origin
						if (foot-hip).dot(-view.basis.z) < -.02: hind_hip_passed=true
				for i in 3:
					var a: int=view._bones[prefix][i]
					var b: int=view._bones[prefix][i+1]
					gap=maxf(gap,(view.skeleton.get_bone_global_pose(a)*view.skeleton.get_bone_rest(b).origin).distance_to(view.skeleton.get_bone_global_pose(b).origin))
				row.feet[prefix]={"x":foot.x,"y":foot.y,"lock":view._locks.has(prefix),"stance":support}
			if view._launch and view._launch_age < .10:first_front_count=mini(first_front_count,front_count)
			if view._launch_age > .12:
				var poses: Array[Transform3D]=[]
				for bone in view.skeleton.get_bone_count():poses.append(view.skeleton.get_bone_pose(bone))
				# Sampling raw Run at the same phase must reproduce the entire body.
				view.skeleton.reset_bone_poses()
				view.player.seek(p*length,true)
				for i in body_ids.size():
					var raw := view.skeleton.get_bone_pose(body_ids[i])
					pose_error=maxf(pose_error,raw.origin.distance_to(poses[body_ids[i]].origin))
					pose_error=maxf(pose_error,(raw.basis.x-poses[body_ids[i]].basis.x).length())
					pose_error=maxf(pose_error,(raw.basis.y-poses[body_ids[i]].basis.y).length())
				# Restore the measured pose: no diagnostic sampling may affect next tick.
				for bone in view.skeleton.get_bone_count():view.skeleton.set_bone_pose(bone,poses[bone])
			trace.append(row)
	var name_case := "%s phase %.2f / %d Hz" % [mode,phase,fps]
	if mode == "fixed":
		check(name_case+": unchanged pre-recovery Hit",hit_error < .00001 and hit_basis_error < .00001,"position %.8f basis %.8f"%[hit_error,hit_basis_error])
		check(name_case+": coherent source body phase",pose_error < .001,str(pose_error))
		check(name_case+": no support after swing starts",stale == 0,str(stale))
		check(name_case+": no planted-paw sliding",drift < .002 and rotation_drift < .002,"position %.8f basis %.8f"%[drift,rotation_drift])
		check(name_case+": continuous feet and joints",max_step < .065*60.0/fps and gap < .002,"step %.5f gap %.5f"%[max_step,gap])
		check(name_case+": skinned soles above floor",min_skin > -.003,str(min_skin))
		check(name_case+": fore support then hind gather/propulsion",first_front_count>=1 and hind_gather and first_hind < .35 and first_hind_speed < 1.2 and full_speed_hind_contact and hind_push_travel>.10 and hind_hip_passed,"front %d hind %.3fs at %.3fm/s; push travel %.3fm"%[first_front_count,first_hind,first_hind_speed,hind_push_travel])
		check(name_case+": at least three complete Run cycles",stable_cycles >= 3.0 and phase_error < .0001 and view.state==&"run" and not view._launch,"%.3f original Run cycles / phase error %.6f"%[stable_cycles,phase_error])
	samples.append({"mode":mode,"phase":phase,"fps":fps,"actual_entry_phase":actual_entry,"resume_phase":view.resume_phase,"max_paw_step_m":max_step,"locked_basis_drift":rotation_drift,"hit_basis_error":hit_basis_error,"locked_drift_m":drift,"skin_info":skin_info,"skin_at":skin_at,"skin_state":skin_state,"skin_floor_m":min_skin,"max_joint_gap_m":gap,"stale_lock_frames":stale,"source_body_error":pose_error,"hit_position_error":hit_error,"unmodified_run_cycles":stable_cycles,"unmodified_phase_error":phase_error,"post_hit_cycles":cycles,"hind_push_travel_m":hind_push_travel,"hip_passes_hind_support":hind_hip_passed,"first_hind_contact_s":first_hind,"first_hind_contact_speed":first_hind_speed,"min_initial_fore_support":first_front_count,"trace":trace})
	view.free()
	control.free()

func _run() -> void:
	print("=== FERAL RUN RECOVERY ===")
	# First reproduce exactly the 60 Hz / 2.0 s movie trigger, not a rounded phase.
	for mode in ["control","no_search","no_holds","neither","fixed"]:_recovery_case(.18,60,mode)
	for phase in [.02,.18,.36,.54,.72,.90]:
		if phase != .18:_recovery_case(phase,60)
		_recovery_case(phase,120)
	var view := _new_view()
	check("Ash and 27-bone rig preserved",view.variant=="ash" and view.skeleton.get_bone_count()==27)
	view.request_state(&"hit")
	view.advance(.6)
	view.request_state(&"death")
	for tick in 120:view.advance(1.0/60)
	view.request_state(&"run")
	check("recovery can die; death remains terminal",view.state==&"death")
	view.free()
	var f:=FileAccess.open("res://assets/models/feral_run_recovery/review/contact_measurements.json",FileAccess.WRITE)
	f.store_string(JSON.stringify({"checks":checks,"failures":failures,"cases":samples},"  "))
	f.close()
	print("checks: %d    failures: %d\nRESULT: %s"%[checks,failures,"ALL PASS" if failures==0 else "FAILURES PRESENT"])
	TestExit.quit(get_tree(),0 if failures==0 else 1)
