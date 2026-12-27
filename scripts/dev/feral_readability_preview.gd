extends Node3D
const StaticDecor := preload("res://scripts/presentation/static_decor_batch.gd")
## D13-B2 only. Scripted presentation paths, no production enemy/AI/combat.
const VIEW = preload("res://scripts/dev/feral_readability_view.gd")
const CAMERA = preload("res://scripts/camera/camera_rig.gd")
const OUT := "res://assets/models/feral_readability/review/"
var actors: Array[FeralReadabilityView] = []
var cultist: PlayerView
var camera: Camera3D
var arena: Node3D
var studio: Node3D
var label: Label
var centre := Vector3(-4, 0, 7)
var mode := "crowd"
var variant := "ash"
var death_from := "run"
var count := 8
var frozen := false
var duration := 18.0
var _time := 0.0
var _stage := -1
var _ground_patches: Array[Vector4] = []
var _bench := false
var _bench_path := ""
var _bench_rows: Array[Dictionary] = []
var _last_frame := 0
var _warmup := 0
var _anim_us := 0

func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--mode="): mode = arg.trim_prefix("--mode=")
		if arg.begins_with("--variant="): variant = arg.trim_prefix("--variant=")
		if arg.begins_with("--death-from="): death_from = arg.trim_prefix("--death-from=")
		if arg.begins_with("--count="): count = int(arg.trim_prefix("--count="))
		if arg.begins_with("--seconds="): duration = float(arg.trim_prefix("--seconds="))
		if arg.begins_with("--bench-out="): _bench_path = arg.trim_prefix("--bench-out=")
		if arg == "--frozen": frozen = true
	_bench = mode == "benchmark"
	if OS.has_feature("movie"): get_window().content_scale_size = get_window().size
	arena = Node3D.new()
	add_child(arena)
	var source: Node3D = load("res://scenes/world/ritual_clearing.tscn").instantiate()
	for name_in_source in ["WorldEnvironment", "Lighting", "World", "Arena", "RitualPit"]:
		var child := source.get_node(NodePath(name_in_source))
		source.remove_child(child)
		child.owner = null
		for descendant in child.find_children("*", "", true, false): descendant.owner = null
		arena.add_child(child)
	source.free()
	for record in StaticDecor.records(arena.get_node("Arena/Ground")):
		if record.mesh is CylinderMesh:
			var cylinder := record.mesh as CylinderMesh
			var at:Vector3=record.transform.origin
			var top := at.y+cylinder.height*.5
			_ground_patches.append(Vector4(at.x,at.z,cylinder.top_radius,top))
	studio = Node3D.new()
	add_child(studio)
	_build_studio()
	var lab := mode in ["transitions", "hit", "death", "clips"]
	arena.visible = not lab
	studio.visible = lab
	get_viewport().world_3d.environment = (studio.get_node("Environment") if lab else arena.get_node("WorldEnvironment")).environment
	if lab: centre = Vector3.ZERO; count = 1
	cultist = PlayerView.new()
	add_child(cultist)
	cultist.position = centre
	cultist.position.y = floor_at(centre)
	cultist.rotation.y = PI
	cultist.visible = not lab
	for i in count:
		var actor := VIEW.new()
		actor.variant = variant
		actor.floor_probe = func(at: Vector3) -> float: return 0.0 if lab else floor_at(at)
		if _bench:
			actor.position = centre + Vector3((i % 10 - 4.5) * 1.2, .046, (floori(float(i) / 10.0) - 2.5) * 1.3)
			actor.rotation.y = PI * .75
		elif lab:
			actor.position = Vector3(1.8, .006, 0)
			actor.rotation.y = PI * .5
		else:
			var angle := TAU * float(i) / count + .13
			actor.position = centre + Vector3(cos(angle) * 4.4, .006, sin(angle) * 4.4)
			actor.position.y += floor_at(actor.position)
			actor.rotation.y = atan2(-(centre.x - actor.position.x), -(centre.z - actor.position.z))
		add_child(actor)
		for node in actor.model.find_children("*", "MeshInstance3D", true, false): node.lod_bias = 1000.0
		actors.append(actor)
		if _bench:
			actor.move_actor = false
			actor.request_state(&"run", 0)
			actor.player.seek(float(i % 7) * .1, true)
			actor.frozen = frozen
	camera = Camera3D.new()
	add_child(camera)
	camera.current = true
	if not lab: _game_camera()
	var ui := CanvasLayer.new()
	add_child(ui)
	label = Label.new()
	label.position = Vector2(16, 12)
	label.add_theme_font_size_override("font_size", 16)
	ui.add_child(label)
	if _bench:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		Engine.max_fps = 0
		RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
		_last_frame = Time.get_ticks_usec()
		_warmup = _last_frame
		RenderingServer.frame_post_draw.connect(_measure_frame)
		print("BENCH_READY ", count, " / ", variant, " frozen=", frozen)

func _build_studio() -> void:
	var env := WorldEnvironment.new()
	env.name = "Environment"
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("24262b")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_energy = .8
	studio.add_child(env)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-45, -35, 0)
	key.shadow_enabled = true
	studio.add_child(key)
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(80, 80)
	floor_mesh.mesh = plane
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("393d44")
	floor_mesh.material_override = material
	floor_mesh.position.y = -.002
	studio.add_child(floor_mesh)
	for i in range(-40, 41):
		var line := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(.005, .001, 4)
		line.mesh = box
		line.position.x = i * .25
		var lm := StandardMaterial3D.new()
		lm.albedo_color = Color("535961")
		line.material_override = lm
		studio.add_child(line)

func floor_at(at: Vector3) -> float:
	var height := 0.0
	for patch in _ground_patches:
		if Vector2(at.x - patch.x, at.z - patch.y).length() < patch.z:
			height = maxf(height, patch.w)
	return height

func _game_camera() -> void:
	var rig := Node3D.new()
	rig.set_script(CAMERA)
	var pivot := Node3D.new()
	pivot.name = "Pivot"
	rig.add_child(pivot)
	var actual := Camera3D.new()
	actual.name = "Camera3D"
	pivot.add_child(actual)
	add_child(rig)
	camera.global_transform = rig.view_from(centre + Vector3(0, 1.05, 0))
	camera.fov = actual.fov
	rig.free()

func _process(delta: float) -> void:
	_time += delta
	if actors.is_empty() and not _bench: return
	if mode == "crowd":
		if not OS.has_feature("movie"):
			var input := Vector3(float(Input.is_key_pressed(KEY_D)) - float(Input.is_key_pressed(KEY_A)), 0, float(Input.is_key_pressed(KEY_S)) - float(Input.is_key_pressed(KEY_W)))
			centre += input.limit_length() * delta * 1.8
			cultist.position = centre + Vector3(0, floor_at(centre), 0)
			_game_camera()
		for i in actors.size():
			var actor := actors[i]
			if actor.state == &"death": continue
			actor.position.y = move_toward(actor.position.y, floor_at(actor.position) + .006, delta * .16)
			var distance := Vector2(actor.position.x - centre.x, actor.position.z - centre.z).length()
			if actor.state not in [&"attack", &"hit"]:
				var next: StringName = &"walk" if _time < 1.4 + float(i) * .06 or distance < 2.6 else &"run"
				if distance < 2.05: next = &"idle"
				actor.request_state(next)
			if distance > 2.05:
				var yaw := atan2(-(centre.x - actor.position.x), -(centre.z - actor.position.z))
				actor.rotation.y = lerp_angle(actor.rotation.y, yaw, minf(1, delta * 2))
			if _time > 8 + float(i) * .18 and _time < 8.05 + float(i) * .18: actor.request_state(&"attack")
			if i == 2 and _time > 11 and _time < 11.05: actor.request_state(&"hit")
			if i == 5 and _time > 13 and _time < 13.05: actor.request_state(&"death")
	elif mode in ["transitions", "hit", "death", "clips"]:
		_timeline()
	var start := Time.get_ticks_usec()
	for actor in actors: actor.advance(delta)
	_anim_us = Time.get_ticks_usec() - start
	if mode in ["transitions", "hit", "death", "clips"]:
		var focus := actors[0].position + Vector3(0, .35, 0)
		camera.position = focus + Vector3(0, .38, 2.65)
		camera.fov = 35
		camera.look_at(focus)
	label.text = "D13-B2 / %s / %s\n%s" % [variant.to_upper(), mode.to_upper(), "8 FERALS • WASD move cultist • development preview" if mode == "crowd" else (String(actors[0].state).to_upper() if actors.size() else "ARENA BASELINE")]
	if not _bench and duration > 0 and _time >= duration: get_tree().quit()

func _timeline() -> void:
	var actor := actors[0]
	var next: StringName = &"idle"
	if mode == "transitions":
		next = &"idle" if _time < 1 else &"walk" if _time < 3 else &"run" if _time < 5 else &"attack" if _time < 6.8 else &"idle" if _time < 8 else &"walk"
	elif mode == "hit":
		next = &"walk" if _time < 2 else &"hit" if _time < 2.8 else &"walk" if _time < 4 else &"run" if _time < 6 else &"hit" if _time < 6.8 else &"run"
	elif mode == "death":
		next = StringName(death_from) if _time < (.28 if death_from == "hit" else .75) else &"death"
	else:
		var lengths := [4.0, 3.2, 2.8, 2.0, 1.2, 3.0]
		var at := _time
		var index := 0
		while index < 5 and at >= lengths[index]: at -= lengths[index]; index += 1
		next = VIEW.CLIPS[index]
	var stage := String(next).hash()
	if stage != _stage:
		_stage = stage
		actor.automatic_recovery = false
		actor.request_state(next)

func _measure_frame() -> void:
	var now := Time.get_ticks_usec()
	if now - _warmup > 2000000:
		if _bench_rows.is_empty(): print("BENCH_SAMPLING")
		var rid := get_viewport().get_viewport_rid()
		_bench_rows.append({"frame_ms": float(now - _last_frame) / 1000, "animation_contact_us": _anim_us, "render_cpu_ms": RenderingServer.viewport_get_measured_render_time_cpu(rid) + RenderingServer.get_frame_setup_time_cpu(), "render_setup_cpu_ms": RenderingServer.get_frame_setup_time_cpu(), "viewport_cpu_ms": RenderingServer.viewport_get_measured_render_time_cpu(rid), "render_gpu_ms": RenderingServer.viewport_get_measured_render_time_gpu(rid), "draw_calls": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), "primitives": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)})
	_last_frame = now
	if now - _warmup >= 7000000:
		var report := {"count": count, "variant": variant, "frozen": frozen, "resolution": get_viewport().get_visible_rect().size, "driver": RenderingServer.get_current_rendering_driver_name(), "renderer": RenderingServer.get_current_rendering_method(), "gpu": RenderingServer.get_video_adapter_name(), "cpu": OS.get_processor_name(), "samples": _bench_rows}
		var file := FileAccess.open(_bench_path, FileAccess.WRITE)
		file.store_string(JSON.stringify(report))
		file.close()
		get_tree().quit()
