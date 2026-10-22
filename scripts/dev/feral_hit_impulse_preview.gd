extends "res://scripts/dev/feral_final_review_preview.gd"
## Exact single-shot setup of the frozen candidate, with one upper-body variant.
const IMPULSE = preload("res://scripts/dev/feral_hit_impulse_view.gd")

func _reset_episode(index: int) -> void:
	if is_instance_valid(hit_actor): hit_actor.free()
	_episode = index
	_event = false
	_returned = false
	var phases := [.02,.18,.36,.54,.72,.90]
	if sequence == "phases":
		gait = &"run"
		_phase = phases[index%6]
	hit_actor = IMPULSE.new()
	hit_actor.corrected = revision == "fixed"
	hit_actor.phase_search = revision not in ["no_search", "neither"]
	hit_actor.paw_holds = revision not in ["no_holds", "neither"]
	hit_actor.entry_blend = entry
	hit_actor.automatic_recovery = true
	hit_actor.floor_probe = func(at: Vector3) -> float: return floor_at(at) if angle == "arena" else 0.0
	hit_actor.position = centre + Vector3(3.4 if gait == &"run" else 1.2,.006,1.8) if angle == "arena" else Vector3(1.5,.006,0)
	hit_actor.position.y += hit_actor.floor_probe.call(hit_actor.position)
	hit_actor.rotation.y = PI*.5
	add_child(hit_actor)
	for node in hit_actor.model.find_children("*","MeshInstance3D",true,false): node.lod_bias=1000.0
	if sequence == "raw":
		hit_actor.polished = false
		if revision.begins_with("new"):
			var library := hit_actor.player.get_animation_library("").duplicate(true) as AnimationLibrary
			library.remove_animation(&"hit")
			library.add_animation(&"hit",hit_actor.hit_clip)
			hit_actor.player.remove_animation_library("")
			hit_actor.player.add_animation_library("",library)
	else:
		hit_actor.request_state(gait,0)
		var length := hit_actor.player.get_animation(gait).length
		var start_phase := fposmod(_phase-_event_time/length,1)
		hit_actor.player.seek(start_phase*length,true)
	_travel_focus = Vector3(0,.35,0)

	if angle == "arena":
		hit_actor.position.z -= 4.6
		hit_actor.position.y = floor_at(hit_actor.position) + .006
