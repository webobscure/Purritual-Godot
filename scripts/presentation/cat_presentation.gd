class_name CatPresentation
extends Node3D
## How a cat looks — the one node cat.gd creates under its ModelRoot.
##
## Holds both views of the cat, the procedural CatView and the rigged CatModelView (whose
## model CatVisualModel chooses), and shows one of them. F9 (ViewModes) switches every cat at once, including cats that
## are mid-flee, being carried or in the air.
##
## Switching changes the picture only. The cat's state lives in cat.gd and is never
## touched here; the view that is switched in is handed the cat's CURRENT pose without
## reacting to it, so a cat already in the player's hands does not replay its capture.
##
## ModelRoot above this node is where gameplay turns the cat to face its motion and spins
## it in flight. Both views sit under it, so both inherit exactly that and add none of
## their own.

## The species' look (CatDefinition.look), set by cat.gd before this enters the tree, and
## the species id it belongs to (materials are shared per species). Empty: the Common Cat
## exactly as modelled.
var look: Dictionary = {}
var look_id: StringName = &""
## Rolled by Cat before entry, independently of species/materials. No new RNG.
var temperament_id: StringName = &""
const TemperamentStyle := preload("res://scripts/presentation/cat_temperament_style.gd")
var _temperament_state := &""
var _temperament_age := 0.0
var _manner: Dictionary = TemperamentStyle.neutral()

var _rigged: CatModelView
var _procedural: CatView
var _active: Node3D
var _pose: String = CatPose.IDLE
var _speed01: float = 0.0

var _solidity: float = 1.0
## TIRED's cue (Stage D5-A): a soft pool of pale violet under a tired cat, breathing slowly.
## Made on the first TIRED and kept, hidden, after. The tired clip itself is the model's.
const TIRED_POOL := Color(0.74, 0.68, 1.0, 0.42)
var _tired_pool: Decal
var _t: float = 0.0
var _trail: GPUParticles3D
var _sparkle: GPUParticles3D

func _ready() -> void:
	set_process(false)
	scale = look.get("scale", Vector3.ONE)
	ViewModes.cat_presentation_changed.connect(_show)
	_show(ViewModes.rigged_cats)
	if look.has("trail"):
		_trail = _motes(look["trail"], 24, 0.9, 0.05, false)
	if look.has("sparkle"):
		_sparkle = _motes(look["sparkle"], 14, 1.1, 0.25, true)

## Actual motion is observed after move_and_slide(). Intent and visual
## cadence never feed back into the character or the catch simulation.
func observe_floor_speed(metres_per_second: float) -> void:
	if is_instance_valid(_rigged) and _active == _rigged:
		_rigged.observe_floor_speed(metres_per_second)

## Forward the state pose to whichever view is showing.
func set_pose(pose: String, speed01: float = 0.0) -> void:
	if pose in [CatPose.TIRED,CatPose.CARRIED,CatPose.THROWN]:
		clear_temperament()
	_pose = pose
	_speed01 = speed01
	if _active != null:
		_active.set_pose(pose, speed01)
	if _trail != null:
		_trail.emitting = pose in CatPose.LOCOMOTION and speed01 > 0.15 and _solidity > 0.5
	_show_tired(pose == CatPose.TIRED)

## Only actual free-cat AI observations. The state and countdown are read
## from the existing controller; this method does not choose a transition.
func observe_temperament(state:StringName,yaw:float,remaining:float,delta:float)->void:
	if not TemperamentStyle.supports(temperament_id):return
	if state!=_temperament_state:
		_temperament_state=state
		_temperament_age=0.0
	_temperament_age+=maxf(0.0,delta)
	_manner=TemperamentStyle.score(temperament_id,state,_temperament_age,remaining,yaw,Accessibility.reduced)
	if is_instance_valid(_active):_active.set_temperament_pose(_manner)

func clear_temperament()->void:
	_temperament_state=&""
	_temperament_age=0.0
	if _manner.cue==TemperamentStyle.NONE:return
	_manner=TemperamentStyle.neutral()
	if is_instance_valid(_active):_active.set_temperament_pose(_manner,true)

## Non-HUD observability for the real-scene animation regression.
func temperament_cue()->StringName:
	return _manner.cue

func _show_tired(on: bool) -> void:
	if on and _tired_pool == null:
		_tired_pool = GroundMark.pool(0.5, TIRED_POOL, 0.7)
		_tired_pool.name = "TiredPool"
		_tired_pool.size.y = 0.3
		_tired_pool.visible = false
		add_child(_tired_pool)
	if _tired_pool != null and _tired_pool.visible != on:
		_tired_pool.visible = on
		set_process(on)

## True while the tired cue shows. For tests.
func shows_tired() -> bool:
	return _tired_pool != null and _tired_pool.visible

func _process(delta: float) -> void:
	_t += delta
	_tired_pool.modulate.a = TIRED_POOL.a * (0.75 + 0.25 * sin(_t * 1.9))

## 1 solid, 0 ethereal (the Ghost Cat's phase). Both views follow.
func set_solidity(amount: float) -> void:
	_solidity = amount
	for view in [_rigged, _procedural]:
		if view != null:
			view.set_solidity(amount)

func solidity() -> float:
	return _solidity

## Motes in the species' colour: a trail left behind while it runs, or a sparkle round it.
func _motes(colour: Color, amount: int, life: float, radius: float, always: bool) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.name = "Sparkle" if always else "Trail"
	var mat := ParticleProcessMaterial.new()
	mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	mat.emission_sphere_radius = radius
	mat.direction = Vector3(0, 1, 0)
	mat.spread = 60.0
	mat.initial_velocity_min = 0.05
	mat.initial_velocity_max = 0.25
	mat.gravity = Vector3(0, 0.15 if always else -0.1, 0)
	mat.scale_min = 0.5
	mat.scale_max = 1.0
	mat.color = colour
	p.process_material = mat
	var mesh := SphereMesh.new()
	mesh.radius = 0.025
	mesh.height = 0.05
	mesh.radial_segments = 5
	mesh.rings = 3
	p.draw_pass_1 = mesh
	p.material_override = Stylized.emissive(colour, 2.4)
	p.amount = amount
	p.lifetime = life
	p.local_coords = always
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.emitting = always
	add_child(p)
	p.position = Vector3(0, 0.22, 0.05)
	return p

func is_rigged() -> bool:
	return _active != null and _active == _rigged

## The view currently shown. For tests and debug only.
func active_view() -> Node3D:
	return _active

func _show(rigged: bool) -> void:
	var target: Node3D = _ensure_rigged() if rigged else _ensure_procedural()
	if target == _active:
		return
	if _active != null:
		_active.set_active(false)
	_active = target
	_active.set_active(true)
	_active.sync_pose(_pose, _speed01)
	_active.set_solidity(_solidity)
	_active.set_temperament_pose(_manner,true)

## Built on first use and then kept: switching back and forth never rebuilds a view, so
## F9 cannot grow the scene tree.
func _ensure_rigged() -> CatModelView:
	if _rigged == null:
		_rigged = CatModelView.new()
		_rigged.name = "RiggedCatView"
		add_child(_rigged)
		_rigged.apply_look(look, look_id)
	return _rigged

func _ensure_procedural() -> CatView:
	if _procedural == null:
		_procedural = CatView.new()
		_procedural.name = "ProceduralCatView"
		add_child(_procedural)
		_procedural.apply_look(look)
	return _procedural
