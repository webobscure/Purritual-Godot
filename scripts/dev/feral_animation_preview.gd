extends Node3D
## Isolated D13-B motion review. 1..6 clips, S studio/A arena/G exact gameplay,
## V side/three-quarter, Space freeze, R replay, T transition demonstration.
## Capture: -- --mode=studio|arena|gameplay --clip=run|reel --seconds=4
const VIEW = preload("res://scripts/dev/feral_animation_view.gd")
const GAME_CAMERA = preload("res://scripts/camera/camera_rig.gd")
const SEGMENTS := ["idle", "walk", "run", "attack", "hit", "death"]
const LENGTHS := [4.0, 4.8, 2.8, 2.6, 1.8, 3.2]
var creature: FeralAnimationView
var reference: EnemyConceptView
var cultist: PlayerView
var cam: Camera3D
var studio: Node3D
var arena: Node3D
var _label: Label
var _mode := "studio"
var _clip := "reel"
var _seconds := 0.0
var _time := 0.0
var _side := false
var _capture := false
var _segment := -1
var _transition := false
var _review_centre := Vector3.ZERO

func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--mode="): _mode = arg.trim_prefix("--mode=")
		if arg.begins_with("--clip="): _clip = arg.trim_prefix("--clip=")
		if arg.begins_with("--seconds="): _seconds = float(arg.trim_prefix("--seconds="))
		if arg == "--view=side": _side = true
	_capture = OS.has_feature("movie") or _seconds > 0
	if _capture:
		get_window().content_scale_size = get_window().size
	studio = Node3D.new()
	add_child(studio)
	_build_studio()
	arena = Node3D.new()
	add_child(arena)
	# Reuse the real arena presentation branches before entering the tree.
	# The gameplay root, actors, spawners, level flow and HUD never enter this preview.
	var source := load("res://scenes/world/ritual_clearing.tscn").instantiate() as Node3D
	for child_name in ["WorldEnvironment", "Lighting", "World", "Arena", "RitualPit"]:
		var child := source.get_node(NodePath(child_name))
		source.remove_child(child)
		child.owner = null
		for descendant in child.find_children("*", "", true, false): descendant.owner = null
		arena.add_child(child)
	source.free()
	creature = VIEW.new()
	creature.manual = _capture
	add_child(creature)
	if _capture: creature.player.speed_scale = 0
	reference = EnemyConceptView.new()
	reference.concept = &"feral_a4"
	add_child(reference)
	cultist = PlayerView.new()
	add_child(cultist)
	cultist.rotation.y = PI * .75
	cam = Camera3D.new()
	add_child(cam)
	cam.current = true
	var ui := CanvasLayer.new()
	add_child(ui)
	_label = Label.new()
	_label.position = Vector2(20, 15)
	_label.add_theme_font_size_override("font_size", 18)
	ui.add_child(_label)
	_set_mode(_mode)
	_start_clip("idle" if _clip == "reel" else _clip)
	if _clip == "reel": _segment = 0

func _build_studio() -> void:
	var env := WorldEnvironment.new()
	env.name = "WorldEnvironment"
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("24262b")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("b5bdcb")
	env.environment.ambient_light_energy = .8
	studio.add_child(env)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-45, -35, 0)
	light.light_energy = 1.2
	light.shadow_enabled = true
	studio.add_child(light)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-25, 130, 0)
	fill.light_energy = .4
	studio.add_child(fill)
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(80, 80)
	floor_mesh.mesh = plane
	floor_mesh.position.y = -.002
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("393d44")
	mat.roughness = .95
	floor_mesh.material_override = mat
	studio.add_child(floor_mesh)
	# World-space floor marks expose sliding when the camera tracks the creature.
	for i in range(-30, 31):
		var line := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(20, .001, .006)
		line.mesh = box
		line.position = Vector3(0, 0, i * .25)
		var lm := StandardMaterial3D.new()
		lm.albedo_color = Color("51555c")
		line.material_override = lm
		studio.add_child(line)

func _set_mode(next: String) -> void:
	_mode = next
	_review_centre = Vector3.ZERO if _mode == "studio" else Vector3(-3, 0, 7)
	studio.visible = _mode == "studio"
	arena.visible = _mode != "studio"
	studio.get_node("WorldEnvironment").environment.background_mode = Environment.BG_COLOR
	# WorldEnvironment selection is explicit; hidden nodes still register environments.
	get_viewport().world_3d.environment = (studio.get_node("WorldEnvironment") if _mode == "studio" else arena.get_node("WorldEnvironment")).environment
	reference.visible = _mode == "gameplay"
	cultist.visible = _mode != "studio"
	_replay()

func _replay() -> void:
	_time = 0
	creature.position = _review_centre + Vector3(1.0 if _mode == "gameplay" else 0, .006 if _mode == "studio" else .045, 0)
	creature.rotation.y = PI * .5 if _mode == "studio" else -PI * .65
	creature.origin = creature.position
	reference.position = _review_centre + Vector3(-1.35, .045, 0)
	reference.rotation.y = -PI * .65
	cultist.position = _review_centre + Vector3(-.6, .04, 1.35)
	creature.play_clip(creature.clip, 0.0)
	_place_camera()

func _start_clip(next: String) -> void:
	_replay()
	creature.play_clip(StringName(next), 0.0)
	_update_label()

func _place_camera() -> void:
	if _mode == "gameplay":
		# Use the actual camera rig's _apply_rig()/view_from(), including below-centre tilt.
		var rig := Node3D.new()
		rig.set_script(GAME_CAMERA)
		var pivot := Node3D.new()
		pivot.name = "Pivot"
		rig.add_child(pivot)
		var actual := Camera3D.new()
		actual.name = "Camera3D"
		pivot.add_child(actual)
		add_child(rig)
		cam.global_transform = rig.view_from(_review_centre + Vector3(0, 1.05, 0))
		cam.fov = actual.fov
		rig.free()
	else:
		var focus := creature.position + Vector3(0, .36, 0)
		cam.fov = 35
		cam.position = focus + (Vector3(0, .40, 2.55) if _side else Vector3(1.8, .85, 2.45)) * (1.8 if _mode == "arena" else 1.0)
		cam.look_at(focus)

func _update_label() -> void:
	_label.text = "D13-B / FERAL   •   %s   •   %s\n%s" % [_mode.to_upper(), String(creature.clip).to_upper(), "A4 STATIC (left)  /  ANIMATED (right)  •  CULTIST: SCALE" if _mode == "gameplay" else "1–6 clips   S studio   A arena   G gameplay   V side   SPACE pause   R replay   T transitions"]

func _process(delta: float) -> void:
	if creature == null: return
	if creature.frozen: return
	_time += delta
	if _clip == "reel":
		var at := _time
		var total := 0.0
		for length in LENGTHS: total += length
		var reel_time := fposmod(_time, total)
		var idx := 0
		while idx < LENGTHS.size() - 1 and reel_time >= LENGTHS[idx]:
			reel_time -= LENGTHS[idx]
			idx += 1
		if idx != _segment:
			_segment = idx
			_start_clip(SEGMENTS[idx])
			_time = at
		if _capture: creature.sample(reel_time)
	else:
		if _capture: creature.sample(_time)
	if _mode != "gameplay": _place_camera()
	if _transition and creature.player.current_animation_position >= creature.player.current_animation_length - .03:
		creature.play_clip(&"idle")
		_transition = false
	if _seconds > 0 and _time >= _seconds: get_tree().quit()

func _unhandled_key_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed): return
	var key := (event as InputEventKey).keycode
	if key >= KEY_1 and key <= KEY_6:
		_clip = SEGMENTS[key - KEY_1]
		_start_clip(_clip)
	match key:
		KEY_S: _set_mode("studio")
		KEY_A: _set_mode("arena")
		KEY_G: _set_mode("gameplay")
		KEY_V: _side = not _side; _place_camera()
		KEY_SPACE: creature.set_frozen(not creature.frozen)
		KEY_R: _replay()
		KEY_T:
			creature.play_clip(&"attack", .12)
			_transition = true
	_update_label()
