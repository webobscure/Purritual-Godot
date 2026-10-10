class_name CatBeacon
extends Control
## A gold chevron beside the player pointing at an announced cat (a Golden Cat, Gregory)
## while it is loose and not already close, for as long as it stays in the world — the
## half of the announcement that tells the player where to run.

const RING := 92.0
const SIZE := 13.0
const NEAR := 6.0

## Untyped on purpose: a sacrificed cat stays in here, freed, until the next target()
## call drops it, and a typed array (or a typed lambda parameter) cannot hold a freed
## object.
var _targets: Array = []
var _alpha := 0.0
var _dir := Vector2.ZERO
var _anchor := Vector2.ZERO
var _colour := Color(1.0, 0.82, 0.3)

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	Events.cat_announced.connect(func(cat: Node3D, _t: String) -> void: _targets.append(cat))

## The announced cat to point at: still in the world and loose. One being carried or
## thrown is kept, so the beacon comes back if it lands outside the pit.
func target() -> Node3D:
	_targets = _targets.filter(func(c: Variant) -> bool: return is_instance_valid(c) and c.is_inside_tree())
	for c in _targets:
		if c.has_method("is_available") and c.is_available():
			return c
	return null

func strength() -> float:
	return _alpha

func _process(delta: float) -> void:
	var player := get_tree().get_first_node_in_group("player") as Node3D
	var cam := get_viewport().get_camera_3d()
	var cat := target()
	var want := 0.0
	if cat != null and player != null and cam != null:
		var flat := cat.global_position - player.global_position
		flat.y = 0.0
		want = clampf((flat.length() - NEAR) / 3.0, 0.0, 1.0)
		var at := cam.unproject_position(player.global_position)
		var toward := cam.unproject_position(player.global_position + flat.normalized() * 2.0) - at
		if toward.length_squared() > 1e-4:
			_dir = toward.normalized()
		_anchor = at
	_alpha = move_toward(_alpha, want, delta * 3.0)
	visible = _alpha > 0.01
	queue_redraw()

func _draw() -> void:
	# Off screen (the camera has not caught up with a teleport): unproject_position is
	# meaningless there, and far enough out the chevron is too big a number to triangulate.
	if _alpha <= 0.01 or not get_viewport_rect().grow(RING * 2.0).has_point(_anchor):
		return
	var c := Color(_colour, 0.9 * _alpha)
	var tip := _anchor + _dir * (RING + SIZE)
	var base := _anchor + _dir * RING
	var side := Vector2(-_dir.y, _dir.x) * SIZE * 0.75
	draw_colored_polygon(PackedVector2Array([tip, base + side, base + _dir * 3.0, base - side]), c)
	draw_arc(_anchor + _dir * (RING - 10.0), 4.0, 0.0, TAU, 12, Color(c, c.a * 0.7), 1.5)
