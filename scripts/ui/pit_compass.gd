class_name PitCompass
extends Control
## Normally an altar and a directional nib point to the pit, fading in at 13–18 m.
## Empty-handed hunters may point the same nib at a personally marked, visited
## crossroads. Carrying a cat always points home; boss fights show neither marker.
##
## Presentation only: it reads the player, the pit and the camera and moves nothing.

const Glyph := preload("res://scripts/presentation/wayfinding_glyphs.gd")
const Waypoint := preload("res://scripts/ui/pilgrim_waypoint.gd")
const NEAR := 13.0
const FAR := 18.0
const RING := 74.0            # px from the player's feet
const SIZE := 16.0

var _shown_states := ["HUNT", "INTRO", "RITUAL_COMPLETE"]
var _state := "INTRO"
var _shrine: Node2D
var _flag: Node2D
var _waypoint: Waypoint
var _pointing_to_flag := false
var _last_target_id: StringName = &""
var _alpha := 0.0
var _dir := Vector2.ZERO
var _anchor := Vector2.ZERO

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shrine = Glyph.home_node(SIZE)
	add_child(_shrine)
	Events.level_state_changed.connect(func(s: String) -> void: _state = s)

## The flag's notched cloth and pole read without colour, unlike the symmetrical
## altar, toothed danger sign or stamped seal. Only the small nib rotates.
func bind_waypoint(row: Waypoint) -> void:
	_waypoint = row
	_flag = Node2D.new()
	_flag.name = "WaypointFlag"
	add_child(_flag)
	_flag.hide()
	_flag_face([Vector2(-.65,-.95),Vector2(.89,-.95),Vector2(.55,-.42),Vector2(.89,.11),Vector2(-.31,.11),Vector2(-.31,.97),Vector2(-.65,.97)], Glyph.EDGE)
	_flag_face([Vector2(-.54,-.84),Vector2(.67,-.84),Vector2(.38,-.42),Vector2(.67,0),Vector2(-.43,0),Vector2(-.43,.85),Vector2(-.54,.85)], Glyph.PAPER)

func _flag_face(points: Array, ink: Color) -> void:
	var shape := Polygon2D.new()
	var pts := PackedVector2Array()
	for p: Vector2 in points: pts.append(p * SIZE)
	shape.polygon = pts
	shape.color = ink
	_flag.add_child(shape)

func is_pointing_to_waypoint() -> bool:
	return _pointing_to_flag

func _process(delta: float) -> void:
	var player := get_tree().get_first_node_in_group("player") as Node3D
	var pit := get_tree().get_first_node_in_group("ritual_pit") as Node3D
	var cam := get_viewport().get_camera_3d()
	var want := 0.0
	_pointing_to_flag = false
	if player != null and pit != null and cam != null and _state in _shown_states:
		# Carrying always restores the altar without opening a menu; the personal
		# mark stays on paper and becomes active again when both hands are free.
		_pointing_to_flag = _state == "HUNT" and is_instance_valid(_waypoint) and _waypoint.marked_id != &"" and not player.is_carrying()
		var next_id := _waypoint.marked_id if _pointing_to_flag else &""
		if next_id != _last_target_id:
			# Never carry a distant target's opacity/bearing onto a nearby one.
			_last_target_id = next_id
			_alpha = 0.0
			_dir = Vector2.ZERO
		var target := _waypoint.marker_position if _pointing_to_flag else pit.global_position
		var flat := target - player.global_position
		flat.y = 0.0
		if _pointing_to_flag:
			want = clampf((flat.length() - 2.0) / 3.0, 0.0, 1.0)
		else:
			want = clampf((flat.length() - NEAR) / (FAR - NEAR), 0.0, 1.0)
		var at := cam.unproject_position(player.global_position)
		var toward := cam.unproject_position(player.global_position + flat.normalized() * 2.0) - at
		if toward.length_squared() > 1e-4:
			_dir = toward.normalized()
		_anchor = at
	_alpha = move_toward(_alpha, want, delta * 2.5)
	visible = _alpha > 0.01 and not _dir.is_zero_approx() and get_viewport_rect().grow(RING * 2.0).has_point(_anchor)
	_shrine.position = _anchor + _dir * RING
	_shrine.modulate.a = _alpha
	_shrine.visible = not _pointing_to_flag
	if _flag:
		_flag.visible = _pointing_to_flag
		_flag.position = _shrine.position
		_flag.modulate.a = _alpha
	queue_redraw()

## How strongly it shows right now, 0..1. For tests.
func strength() -> float:
	return _alpha

func _draw() -> void:
	# Off screen (the camera has not caught up with a teleport): unproject_position is
	# meaningless there, and far enough out the chevron is too big a number to triangulate.
	if _alpha <= 0.01 or not get_viewport_rect().grow(RING * 2.0).has_point(_anchor):
		return
	if _dir.is_zero_approx():
		return
	var centre := _anchor + _dir * RING
	# The shrine or flag stands upright. Only the small nib rotates towards
	# the selected destination; it is not the arrow used on the ground for a lunge.
	var side := Vector2(-_dir.y, _dir.x)
	var base := centre + _dir * (SIZE - 1.0)
	var tip := centre + _dir * (SIZE + 12.0)
	draw_colored_polygon(PackedVector2Array([tip, base + side * 6.5, base - side * 6.5]), Color(Glyph.EDGE, _alpha))
	draw_colored_polygon(PackedVector2Array([tip - _dir * 3.5, base + side * 3.3, base - side * 3.3]), Color(Glyph.PAPER, _alpha))
