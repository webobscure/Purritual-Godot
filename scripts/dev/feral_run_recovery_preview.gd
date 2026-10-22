extends "res://scripts/dev/feral_readability_preview.gd"
## Focused Hit review. Reuses unchanged studio/arena construction, never gameplay actors.
const HIT_VIEW = preload("res://scripts/dev/feral_run_recovery_view.gd")
var revision := "fixed"
var angle := "side"
var gait: StringName = &"run"
var sequence := "single"
var entry := .08
var hit_actor: FeralRunRecoveryView
var _episode := -1
var _event := false
var _returned := false
var _episode_time := 0.0
var _event_time := 2.0
var _phase := .18
var _travel_focus := Vector3.ZERO

func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--revision="): revision=arg.trim_prefix("--revision=")
		if arg.begins_with("--view="): angle=arg.trim_prefix("--view=")
		if arg.begins_with("--gait="): gait=StringName(arg.trim_prefix("--gait="))
		if arg.begins_with("--sequence="): sequence=arg.trim_prefix("--sequence=")
		if arg.begins_with("--entry="): entry=float(arg.trim_prefix("--entry="))
		if arg.begins_with("--phase="): _phase=float(arg.trim_prefix("--phase="))
	mode = "crowd" if angle == "arena" else "hit"
	count = 1
	duration = 39.0 if sequence == "phases" else 6.5
	_event_time = 2.0
	super._ready()
	for actor in actors: actor.free()
	actors.clear()
	_reset_episode(0)
	label.add_theme_font_size_override("font_size",14)

func _reset_episode(index: int) -> void:
	if is_instance_valid(hit_actor): hit_actor.free()
	_episode = index
	_event = false
	_returned = false
	var phases := [.02,.18,.36,.54,.72,.90]
	if sequence == "phases":
		gait = &"run"
		_phase = phases[index%6]
	hit_actor = HIT_VIEW.new()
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

func _process(delta: float) -> void:
	if not is_instance_valid(hit_actor): return
	_time += delta
	var index := mini(5,floori(_time/6.5)) if sequence == "phases" else 0
	if index != _episode: _reset_episode(index)
	_episode_time = fposmod(_time,6.5) if sequence == "phases" else _time
	if revision != "raw_run" and not _event and _episode_time >= _event_time:
		_event = true
		print("RECOVERY_EVENT t=",_episode_time," actual_entry_phase=",hit_actor.player.current_animation_position/hit_actor.player.get_animation(gait).length)
		var blend := entry if sequence == "raw" else .22
		if sequence == "raw" and revision.ends_with("raw"): blend=0
		hit_actor.request_state(&"hit",blend)
	if angle == "arena": hit_actor.position.y=move_toward(hit_actor.position.y,floor_at(hit_actor.position)+.006,delta*.16)
	hit_actor.advance(delta)
	if angle != "arena":
		var focus := Vector3(-2.0,.30,0) if angle == "overview" else hit_actor.position+Vector3(0,.35,0)
		camera.position = focus + (Vector3(-1.75,.70,2.35) if angle == "threequarter" else Vector3(0,2.2,8.8) if angle == "overview" else Vector3(0,.55,2.85) if angle == "grid" else Vector3(0,.38,2.65))
		camera.fov = 46 if angle == "overview" else 35
		camera.look_at(focus)
	# No state label or event cue in the clean render. Marked derivatives add a timeline pulse.
	label.text = "D13-B2 · RUN RECOVERY / %s\n%s · %s · phase %.2f" % [revision.to_upper(),angle.to_upper(),String(gait).to_upper() if sequence != "raw" else "CLIP / BLEND DIAGNOSTIC",_phase]
	if _time >= duration: get_tree().quit()

func _build_studio() -> void:
	super._build_studio()
	# Survey grid is fixed in world space; the close camera follows the animal.
	for i in range(-8,9):
		var line := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(20,.001,.007)
		line.mesh = box
		line.position = Vector3(0,.001,float(i)*.25)
		var material := StandardMaterial3D.new()
		material.albedo_color = Color("535961")
		line.material_override = material
		studio.add_child(line)
	for i in range(-8,4):
		var tick := Label3D.new()
		tick.text = "%dm" % i
		tick.position = Vector3(float(i),.008,.7)
		tick.rotation.x = -PI*.5
		tick.font_size = 40
		tick.pixel_size = .003
		tick.modulate = Color("9097a0")
		studio.add_child(tick)
