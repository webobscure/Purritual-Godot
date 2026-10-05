extends Node3D
## COMMON CAT — model review.
##
## A development scene only. It touches nothing in the game: no gameplay script is loaded,
## no autoload state is changed, and the procedural CatView it shows is a fresh instance
## used purely for a size comparison.
##
## Keys
##   1..5   front / side / back / top / gameplay 3-4 camera
##   L      neutral studio lighting  <->  PURRITUAL arena lighting
##   T      turntable on / off
##   P      show / hide the procedural placeholder next to the model
##   G      show / hide the ground grid
##   R      reset rotation

const GLB_PATH := "res://assets/models/cats/common_cat/export/common_cat.glb"

@onready var turntable: Node3D = $Turntable
@onready var model_slot: Node3D = $Turntable/ModelSlot
@onready var placeholder_slot: Node3D = $PlaceholderSlot
@onready var cam: Camera3D = $Camera3D
@onready var studio: Node3D = $StudioLights
@onready var arena_lights: Node3D = $ArenaLights
@onready var env: WorldEnvironment = $WorldEnvironment
@onready var label: Label = $UI/Panel/Info
@onready var grid: MeshInstance3D = $Grid

var _spin: bool = true
var _studio_mode: bool = true
var _view: String = "3/4"
var _model: Node3D
var _missing: bool = false

# Framing per view: camera position and the point it looks at, in metres.
const VIEWS := {
	"front": [Vector3(0.0, 0.22, -1.05), Vector3(0.0, 0.20, 0.0)],
	"side": [Vector3(1.05, 0.22, 0.0), Vector3(0.0, 0.20, 0.0)],
	"back": [Vector3(0.0, 0.22, 1.05), Vector3(0.0, 0.20, 0.0)],
	"top": [Vector3(0.0, 1.15, 0.001), Vector3(0.0, 0.10, 0.0)],
	"3/4": [Vector3(0.62, 0.52, -0.78), Vector3(0.0, 0.18, 0.0)],
}

func _ready() -> void:
	_build_grid()
	_load_model()
	_build_placeholder()
	_set_view("3/4")
	_set_lighting(true)

func _load_model() -> void:
	if not ResourceLoader.exists(GLB_PATH):
		_missing = true
		push_warning("model_review: %s not found — run tools/build_common_cat.py" % GLB_PATH)
		return
	var packed := load(GLB_PATH) as PackedScene
	if packed == null:
		_missing = true
		return
	_model = packed.instantiate()
	model_slot.add_child(_model)

## A live CatView, purely so the new model can be judged against what the game uses today.
func _build_placeholder() -> void:
	var view := CatView.new()
	view.name = "ProceduralCat"
	placeholder_slot.add_child(view)
	# Both cats stand on the same ground at y = 0, side by side, so the size difference
	# is read directly rather than inferred.

func _build_grid() -> void:
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(4.0, 4.0)
	mesh.subdivide_width = 16
	mesh.subdivide_depth = 16
	grid.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.17, 0.18, 0.20)
	mat.roughness = 0.95
	grid.material_override = mat

func _process(delta: float) -> void:
	if _spin:
		turntable.rotation.y += delta * 0.5
	_handle_keys()
	_update_label()

func _handle_keys() -> void:
	if Input.is_key_pressed(KEY_1): _set_view("front")
	if Input.is_key_pressed(KEY_2): _set_view("side")
	if Input.is_key_pressed(KEY_3): _set_view("back")
	if Input.is_key_pressed(KEY_4): _set_view("top")
	if Input.is_key_pressed(KEY_5): _set_view("3/4")
	if Input.is_action_just_pressed("ui_accept"):
		_spin = not _spin

func _unhandled_key_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	match (event as InputEventKey).physical_keycode:
		KEY_L: _set_lighting(not _studio_mode)
		KEY_T: _spin = not _spin
		KEY_P: placeholder_slot.visible = not placeholder_slot.visible
		KEY_G: grid.visible = not grid.visible
		KEY_R: turntable.rotation.y = 0.0

func _set_view(name: String) -> void:
	if not VIEWS.has(name):
		return
	_view = name
	var spec: Array = VIEWS[name]
	cam.position = spec[0]
	cam.look_at(spec[1], Vector3.UP if name != "top" else Vector3.FORWARD)
	# The gameplay view uses the prototype's own FOV so the read matches the game.
	cam.fov = 46.0 if name == "3/4" else 40.0

## Studio: flat and neutral, for judging shape. Arena: the clearing's warm/cool contrast,
## for judging whether the cat survives the game's darkness.
func _set_lighting(studio_on: bool) -> void:
	_studio_mode = studio_on
	studio.visible = studio_on
	arena_lights.visible = not studio_on
	var e := env.environment
	if studio_on:
		e.ambient_light_color = Color(0.55, 0.57, 0.62)
		e.ambient_light_energy = 1.1
		e.background_color = Color(0.20, 0.21, 0.24)
		e.fog_enabled = false
		e.glow_enabled = false
	else:
		e.ambient_light_color = Color(0.36, 0.42, 0.60)
		e.ambient_light_energy = 0.72
		e.background_color = Color(0.027, 0.023, 0.055)
		e.fog_enabled = true
		e.glow_enabled = true

func _update_label() -> void:
	var lines: Array[String] = []
	lines.append("COMMON CAT — model review")
	lines.append("")
	if _missing:
		lines.append("MODEL NOT FOUND")
		lines.append(GLB_PATH)
		lines.append("run:  blender --background --python tools/build_common_cat.py")
	else:
		lines.append("view        %s        lighting  %s" % [_view, "studio" if _studio_mode else "PURRITUAL arena"])
		lines.append("turntable   %s        placeholder  %s" % ["on" if _spin else "off",
			"visible" if placeholder_slot.visible else "hidden"])
		lines.append("")
		lines.append("left: NEW GLB     right: procedural CatView (what the game uses today)")
	lines.append("")
	lines.append("1 front  2 side  3 back  4 top  5 gameplay 3/4")
	lines.append("L lighting   T turntable   P placeholder   G grid   R reset")
	label.text = "\n".join(lines)
