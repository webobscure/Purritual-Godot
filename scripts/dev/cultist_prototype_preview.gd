extends Node3D
## Preview of the cultist visual prototype (Stage D12-B1). Not part of the game.
##
## The new cultist (CultistProtoView) stands beside the production one (PlayerView) on a
## patch of clearing ground, under the arena's own environment and lights (copied from
## scenes/world/ritual_clearing.tscn). Keys:
##   LEFT / RIGHT   orbit          UP / DOWN   camera height
##   1..5           front, side, back, three-quarter, gameplay-like view
##   G              glow on/off (emission and the personal light)
##   O              show / hide the production cultist

var proto: CultistProtoView
var old: PlayerView
var cam: Camera3D
var _yaw: float = 0.0
var _pitch: float = 12.0
var _dist: float = 3.4
var _target := Vector3(0.0, 0.7, 0.0)

func _ready() -> void:
	_build_world()
	proto = CultistProtoView.new()
	proto.name = "CultistPrototype"
	add_child(proto)
	old = PlayerView.new()
	old.name = "ProductionCultist"
	add_child(old)
	old.position = Vector3(1.2, 0, 0)
	cam = Camera3D.new()
	cam.fov = 40.0
	add_child(cam)
	cam.current = true
	_place_camera()

func view(index: int) -> void:
	match index:
		1: _yaw = 0.0; _pitch = 10.0; _dist = 3.4
		2: _yaw = 90.0; _pitch = 10.0; _dist = 3.4
		3: _yaw = 180.0; _pitch = 10.0; _dist = 3.4
		4: _yaw = -40.0; _pitch = 18.0; _dist = 3.4
		5: _yaw = 0.0; _pitch = 41.3; _dist = 17.5    # the game camera's angle and distance
	_place_camera()

func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed):
		return
	match (event as InputEventKey).keycode:
		KEY_LEFT: _yaw -= 15.0
		KEY_RIGHT: _yaw += 15.0
		KEY_UP: _pitch = minf(80.0, _pitch + 5.0)
		KEY_DOWN: _pitch = maxf(-5.0, _pitch - 5.0)
		KEY_1, KEY_2, KEY_3, KEY_4, KEY_5: view((event as InputEventKey).keycode - KEY_0)
		KEY_G: proto.glow = not proto.glow
		KEY_O: old.visible = not old.visible
	_place_camera()

func _place_camera() -> void:
	if cam == null:
		return
	var y := deg_to_rad(_yaw)
	var p := deg_to_rad(_pitch)
	# Yaw 0 looks at the cultist's face: it faces -Z, so the camera stands at -Z.
	var off := Vector3(sin(y) * cos(p), sin(p), -cos(y) * cos(p)) * _dist
	cam.global_position = _target + off
	cam.look_at(_target, Vector3.UP)

func _build_world() -> void:
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.016, 0.014, 0.036)
	sky_mat.sky_horizon_color = Color(0.062, 0.058, 0.098)
	sky_mat.ground_bottom_color = Color(0.012, 0.012, 0.024)
	sky_mat.ground_horizon_color = Color(0.052, 0.050, 0.086)
	sky_mat.energy_multiplier = 0.35
	var sky := Sky.new()
	sky.sky_material = sky_mat
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.background_energy_multiplier = 0.6
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.36, 0.42, 0.60)
	env.ambient_light_energy = 0.72
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = 1.6
	env.ssao_enabled = true
	env.ssao_intensity = 1.3
	env.glow_enabled = true
	env.glow_intensity = 0.6
	env.glow_bloom = 0.2
	env.fog_enabled = true
	env.fog_light_color = Color(0.105, 0.100, 0.175)
	env.fog_density = 0.03
	env.fog_sky_affect = 0.55
	env.fog_aerial_perspective = 0.35
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.1
	env.adjustment_contrast = 1.06
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var moon := DirectionalLight3D.new()
	moon.transform = str_to_var("Transform3D(0.7071, -0.5, 0.5, 0, 0.7071, 0.7071, -0.7071, -0.5, 0.5, 0, 16, 0)")
	moon.light_color = Color(0.58, 0.68, 1.0)
	moon.light_energy = 0.7
	moon.shadow_enabled = true
	add_child(moon)
	var fill := DirectionalLight3D.new()
	fill.transform = str_to_var("Transform3D(1, 0, 0, 0, 0.866, 0.5, 0, -0.5, 0.866, 0, 12, 14)")
	fill.light_color = Color(0.52, 0.62, 0.92)
	fill.light_energy = 0.34
	fill.light_specular = 0.0
	add_child(fill)
	var ground := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 6.0
	disc.bottom_radius = 6.0
	disc.height = 0.2
	ground.mesh = disc
	ground.material_override = Resources.material(Palette.GROUND_BASE, 0.95)
	ground.position.y = -0.1
	add_child(ground)
