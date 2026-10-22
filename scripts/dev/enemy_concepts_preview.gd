extends Node3D
## Preview of the D13-A enemy concepts. Not part of the game.
##
## The cultist (PlayerView) and a common cat stand in a row with one direction's four
## enemies, on clearing ground under the arena's environment and lights. Keys:
##   1 / 2 / 3      A. Impish Demons, B. Ritual Aberrations, C. Cursed Minions
##   LEFT / RIGHT   orbit          UP / DOWN   camera height
##   G              the game camera's angle and distance
##   T              turn the enemies (front, 3/4, side, back)

const SLOTS := {&"fast": -3.3, &"shadow": -1.6, &"caster": 2.6, &"thief": 3.85}

var cam: Camera3D
var direction: StringName = &"imp"
var enemies: Array[EnemyConceptView] = []
var cultist: PlayerView
var _yaw: float = 0.0
var _pitch: float = 10.0
var _dist: float = 11.0
var _turn: int = 0

func _ready() -> void:
	_build_world()
	cultist = PlayerView.new()
	add_child(cultist)
	cultist.rotation.y = PI
	var cat := CatPresentation.new()
	add_child(cat)
	cat.position = Vector3(1.25, 0, 0)
	cat.rotation.y = PI * 0.8
	cam = Camera3D.new()
	cam.fov = 30.0
	add_child(cam)
	cam.current = true
	show_direction(direction)
	_place_camera()

func show_direction(d: StringName) -> void:
	direction = d
	for e in enemies:
		e.queue_free()
	enemies.clear()
	for r in SLOTS:
		var e := EnemyConceptView.new()
		e.concept = StringName("%s_%s" % [d, r])
		e.bob = true
		add_child(e)
		e.position = Vector3(SLOTS[r], 0, 0)
		enemies.append(e)
	_apply_turn()

func _apply_turn() -> void:
	var yaw: float = [PI, PI - 0.65, PI * 0.5, 0.0][_turn]
	for e in enemies:
		e.rotation.y = yaw

func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed):
		return
	match (event as InputEventKey).keycode:
		KEY_1: show_direction(&"imp")
		KEY_2: show_direction(&"ab")
		KEY_3: show_direction(&"min")
		KEY_LEFT: _yaw -= 15.0
		KEY_RIGHT: _yaw += 15.0
		KEY_UP: _pitch = minf(80.0, _pitch + 5.0)
		KEY_DOWN: _pitch = maxf(-5.0, _pitch - 5.0)
		KEY_G: _yaw = 0.0; _pitch = 41.3; _dist = 17.5
		KEY_T:
			_turn = (_turn + 1) % 4
			_apply_turn()
	_place_camera()

func _place_camera() -> void:
	var y := deg_to_rad(_yaw)
	var p := deg_to_rad(_pitch)
	var target := Vector3(0.2, 0.6, 0)
	cam.global_position = target + Vector3(sin(y) * cos(p), sin(p), cos(y) * cos(p)) * _dist
	cam.look_at(target, Vector3.UP)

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
	env.glow_enabled = true
	env.glow_intensity = 0.6
	env.glow_bloom = 0.2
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
	disc.top_radius = 7.0
	disc.bottom_radius = 7.0
	disc.height = 0.2
	ground.mesh = disc
	ground.material_override = Resources.material(Palette.GROUND_BASE, 0.95)
	ground.position.y = -0.1
	add_child(ground)
