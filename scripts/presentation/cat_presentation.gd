class_name CatPresentation
extends Node3D
## How a cat looks — the one node cat.gd creates under its ModelRoot.
##
## Holds both views of the COMMON CAT, the procedural CatView and the rigged CatModelView,
## and shows one of them. F9 (ViewModes) switches every cat at once, including cats that
## are mid-flee, being carried or in the air.
##
## Switching changes the picture only. The cat's state lives in cat.gd and is never
## touched here; the view that is switched in is handed the cat's CURRENT pose without
## reacting to it, so a cat already in the player's hands does not replay its capture.
##
## ModelRoot above this node is where gameplay turns the cat to face its motion and spins
## it in flight. Both views sit under it, so both inherit exactly that and add none of
## their own.

var _rigged: CatModelView
var _procedural: CatView
var _active: Node3D
var _pose: String = CatPose.IDLE
var _speed01: float = 0.0

func _ready() -> void:
	ViewModes.cat_presentation_changed.connect(_show)
	_show(ViewModes.rigged_cats)

## The only call cat.gd makes. Forwarded to whichever view is showing.
func set_pose(pose: String, speed01: float = 0.0) -> void:
	_pose = pose
	_speed01 = speed01
	if _active != null:
		_active.set_pose(pose, speed01)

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

## Built on first use and then kept: switching back and forth never rebuilds a view, so
## F9 cannot grow the scene tree.
func _ensure_rigged() -> CatModelView:
	if _rigged == null:
		_rigged = CatModelView.new()
		_rigged.name = "RiggedCatView"
		add_child(_rigged)
	return _rigged

func _ensure_procedural() -> CatView:
	if _procedural == null:
		_procedural = CatView.new()
		_procedural.name = "ProceduralCatView"
		add_child(_procedural)
	return _procedural
