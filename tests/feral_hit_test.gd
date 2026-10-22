extends Node3D
const VIEW = preload("res://scripts/dev/feral_hit_view.gd")
var checks := 0
var failures := 0
var records: Array[Dictionary] = []
var diagnostics: Array[Dictionary] = []
func _foot_skin(view: FeralHitView) -> Array:
	var data: Array = []
	for node in view.model.find_children("*","MeshInstance3D",true,false):
		var mesh := node as MeshInstance3D
		for surface in mesh.mesh.get_surface_count():
			var arrays := mesh.mesh.surface_get_arrays(surface)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
			var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
			for i in vertices.size():
				if vertices[i].y > .13: continue
				var influences: Array = []
				for j in 4:
					var weight := weights[i*4+j]
					if weight < .00001:continue
					var bind := bones[i*4+j]
					var bone := mesh.skin.get_bind_bone(bind)
					if bone < 0:bone=view.skeleton.find_bone(mesh.skin.get_bind_name(bind))
					influences.append({"bone":bone,"point":mesh.skin.get_bind_pose(bind)*vertices[i],"weight":weight})
				data.append(influences)
	return data
func _skin_floor(view: FeralHitView, data: Array) -> float:
	var poses: Array[Transform3D] = []
	for i in view.skeleton.get_bone_count():poses.append(view.skeleton.global_transform*view.skeleton.get_bone_global_pose(i))
	var lowest := 10.0
	for influences in data:
		var point := Vector3.ZERO
		for item in influences:point += (poses[item.bone]*(item.point as Vector3))*float(item.weight)
		lowest=minf(lowest,point.y)
	return lowest
func check(title: String, good: bool, detail := "") -> void:
	checks += 1
	if not good: failures += 1
	print("  [%s] %s %s" % ["PASS" if good else "FAIL",title,detail])
func _ready() -> void: _run.call_deferred()
func actor() -> FeralHitView:
	var view := VIEW.new()
	view.position.y = .006
	view.floor_probe = func(_at: Vector3) -> float: return 0
	add_child(view)
	return view
func _case(gait: StringName, phase: float, blend: float) -> void:
	var view := actor()
	var skin := _foot_skin(view)
	view.entry_blend = blend
	view.request_state(gait,0)
	view.player.seek(phase*view.player.get_animation(gait).length,true)
	view.advance(1.0/120)
	var before_phase := view.player.current_animation_position / view.player.get_animation(gait).length
	view.request_state(&"hit")
	var previous: Dictionary = {}
	var old_locks: Dictionary = {}
	var worst_step := 0.0
	var worst_at := ""
	var worst_drift := 0.0
	var gap := 0.0
	var lowest := 10.0
	var finite := true
	var head_before := view.skeleton.get_bone_global_pose(view.skeleton.find_bone("Head")).origin
	var impulse := 0.0
	var step_height := 0.0
	var catch_target_error := 0.0
	var skin_low := 10.0
	var min_caught_support := 4
	for tick in 240:
		view.advance(1.0/120)
		if view.state == &"hit" and view.age >= .24:
			var contacts := 0
			for prefix in view.FEET:
				if view.foot_world(prefix).y < .030: contacts+=1
			min_caught_support=mini(min_caught_support,contacts)
		if tick%4 == 0:skin_low=minf(skin_low,_skin_floor(view,skin))
		if tick < 18:
			impulse = maxf(impulse,head_before.distance_to(view.skeleton.get_bone_global_pose(view.skeleton.find_bone("Head")).origin))
		for prefix in view.FEET:
			var foot := view.foot_world(prefix)
			if previous.has(prefix) and foot.distance_to(previous[prefix]) > worst_step:
				worst_step = foot.distance_to(previous[prefix])
				worst_at = "%s at %.3f %s" % [prefix,float(tick)/120,view.state]
			if view._locks.has(prefix) and old_locks.has(prefix): worst_drift = maxf(worst_drift,foot.distance_to(old_locks[prefix]))
			if view._locks.has(prefix): old_locks[prefix] = foot
			else: old_locks.erase(prefix)
			previous[prefix] = foot
			lowest = minf(lowest,foot.y-.022)
			if view.state == &"hit" and view._steps.has(prefix): step_height = maxf(step_height,foot.y-.025)
			if view.state == &"hit" and view._locks.has(prefix): catch_target_error = maxf(catch_target_error,foot.distance_to(view._locks[prefix]))
			for i in 3:
				var a := view.skeleton.find_bone(prefix+"_"+str(i))
				var b := view.skeleton.find_bone(prefix+"_"+str(i+1))
				gap = maxf(gap,(view.skeleton.get_bone_global_pose(a)*view.skeleton.get_bone_rest(b).origin).distance_to(view.skeleton.get_bone_global_pose(b).origin))
		for i in view.skeleton.get_bone_count(): finite = finite and view.skeleton.get_bone_global_pose(i).is_finite()
	var name_case := "%s phase %.2f blend %.2f" % [gait,phase,blend]
	check(name_case+": continuous contact", finite and worst_step < .045 and gap < .002 and lowest > -.002,"paw step %.4f gap %.5f floor %.4f %s" % [worst_step,gap,lowest,worst_at])
	check(name_case+": stable support",worst_drift<.002 and catch_target_error<.002,"drift %.5f error %.5f" % [worst_drift,catch_target_error])
	check(name_case+": deformed foot skin above floor",skin_low>-.003,"%.5f m"%skin_low)
	check(name_case+": weight caught after placement",min_caught_support>=1,"%d grounded paws minimum"%min_caught_support)
	check(name_case+": resumed gait",view.state==gait and view.resume_phase>=0 and view.resume_phase<1,"phase %.4f -> %.4f" % [before_phase,view.resume_phase])
	var phase_distance := absf(before_phase-view.resume_phase)
	check(name_case+": retains phase neighbourhood",minf(phase_distance,1-phase_distance)<.30)
	if blend <= .10: check(name_case+": early head impulse",impulse>.025,"%.4f m" % impulse)
	records.append({"gait":gait,"phase":phase,"entry_blend":blend,"actual_entry_phase":before_phase,"impulse_150ms_m":impulse,"max_paw_step_120hz_m":worst_step,"locked_drift_m":worst_drift,"max_leg_gap_m":gap,"min_paw_sole_m":lowest,"min_deformed_foot_skin_m":skin_low,"min_grounded_paws_after_240ms":min_caught_support,"resume_phase":view.resume_phase,"catch_limb":view.catch_limb,"catch_step_height_m":step_height})
	view.free()

func _diagnostic(kind: String, blend: float) -> float:
	var view := actor()
	view.move_actor = false
	view.contact_ik = false
	if kind != "layer":
		view.polished = false
		if kind == "new":
			var library := view.player.get_animation_library("").duplicate(true) as AnimationLibrary
			library.remove_animation(&"hit");library.add_animation(&"hit",view.hit_clip)
			view.player.remove_animation_library("");view.player.add_animation_library("",library)
	else: view.entry_blend = blend
	var head := view.skeleton.find_bone("Head")
	var neck := view.skeleton.find_bone("Neck")
	var chest := view.skeleton.find_bone("Chest")
	var end := Vector3(0,.19,0)
	var baseline := view.skeleton.get_bone_global_pose(head)*end
	view.request_state(&"hit",blend)
	var points: Array[Dictionary] = []
	var at_tenth := 0.0
	for tick in 72:
		view.advance(1.0/120)
		var offset := (view.skeleton.get_bone_global_pose(head)*end-baseline).length()
		if tick == 11: at_tenth=offset
		points.append({"time":float(tick+1)/120,"nose_displacement_m":offset,"neck_position":str(view.skeleton.get_bone_global_pose(neck).origin),"chest_position":str(view.skeleton.get_bone_global_pose(chest).origin)})
	diagnostics.append({"kind":kind,"blend":blend,"nose_at_100ms_m":at_tenth,"samples":points})
	view.free()
	return at_tenth
func _run() -> void:
	print("=== FERAL FOCUSED HIT ===")
	for gait in [&"walk",&"run"]:
		for phase in [.02,.18,.36,.54,.72,.90]: _case(gait,phase,.08)
	for blend in [.05,.10,.22]: _case(&"run",.18,blend)
	var view := actor()
	check("Ash preserved / 27 bones",view.variant=="ash" and view.skeleton.get_bone_count()==27)
	check("recoil tracks and duration",view._hit_tracks.size()>=7 and is_equal_approx(view.hit_clip.length,.6),str(view._hit_tracks.size()))
	view.request_state(&"run",0)
	view.advance(.20)
	view.request_state(&"hit")
	view.advance(.10)
	view.request_state(&"death")
	for i in 180:view.advance(1.0/60)
	view.request_state(&"walk")
	check("hit can die; death remains terminal",view.state==&"death")
	view.free()
	for kind in ["old","new"]:
		_diagnostic(kind,0)
		_diagnostic(kind,.22)
	var raw := _diagnostic("layer",0)
	var long_blend := _diagnostic("layer",.22)
	for blend in [.05,.08,.10]:
		var short_blend := _diagnostic("layer",blend)
		check("entry %.2f preserves impulse"%blend,short_blend>raw*.8 and short_blend>long_blend*1.4,"100ms %.4f / raw %.4f / 220ms %.4f"%[short_blend,raw,long_blend])
	var f := FileAccess.open("res://assets/models/feral_hit/review/contact_measurements.json",FileAccess.WRITE)
	f.store_string(JSON.stringify({"checks":checks,"failures":failures,"cases":records},"  "));f.close()
	f=FileAccess.open("res://assets/models/feral_hit/review/blend_diagnostic.json",FileAccess.WRITE)
	f.store_string(JSON.stringify(diagnostics,"  "));f.close()
	print("checks: %d    failures: %d\nRESULT: %s" % [checks,failures,"ALL PASS" if failures==0 else "FAILURES PRESENT"])
	TestExit.quit(get_tree(),0 if failures==0 else 1)
