class_name PitCompass
extends Control
## A small chevron beside the player pointing home to the ritual pit, once the player is
## out of the clearing. It fades in between 13 and 18 m from the pit and is not shown at
## all while the boss is up (the fight never leaves the clearing).
##
## Presentation only: it reads the player, the pit and the camera and moves nothing.

const NEAR := 13.0
const FAR := 18.0
const RING := 74.0            # px from the player's feet
const SIZE := 11.0

var _shown_states := ["HUNT", "INTRO", "RITUAL_COMPLETE"]
var _state := "INTRO"
var _alpha := 0.0
var _dir := Vector2.ZERO
var _anchor := Vector2.ZERO

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	Events.level_state_changed.connect(func(s: String) -> void: _state = s)

func _process(delta: float) -> void:
	var player := get_tree().get_first_node_in_group("player") as Node3D
	var pit := get_tree().get_first_node_in_group("ritual_pit") as Node3D
	var cam := get_viewport().get_camera_3d()
	var want := 0.0
	if player != null and pit != null and cam != null and _state in _shown_states:
		var flat := pit.global_position - player.global_position
		flat.y = 0.0
		want = clampf((flat.length() - NEAR) / (FAR - NEAR), 0.0, 1.0)
		var at := cam.unproject_position(player.global_position)
		var toward := cam.unproject_position(player.global_position + flat.normalized() * 2.0) - at
		if toward.length_squared() > 1e-4:
			_dir = toward.normalized()
		_anchor = at
	_alpha = move_toward(_alpha, want, delta * 2.5)
	visible = _alpha > 0.01
	queue_redraw()

## How strongly it shows right now, 0..1. For tests.
func strength() -> float:
	return _alpha

func _draw() -> void:
	# Off screen (the camera has not caught up with a teleport): unproject_position is
	# meaningless there, and far enough out the chevron is too big a number to triangulate.
	if _alpha <= 0.01 or not get_viewport_rect().grow(RING * 2.0).has_point(_anchor):
		return
	var c := Color(Palette.RITUAL_WARM, 0.75 * _alpha)
	var tip := _anchor + _dir * (RING + SIZE)
	var base := _anchor + _dir * RING
	var side := Vector2(-_dir.y, _dir.x) * SIZE * 0.7
	draw_colored_polygon(PackedVector2Array([tip, base + side, base + _dir * 3.0, base - side]), c)
	draw_circle(_anchor + _dir * (RING - 9.0), 2.2, Color(c, c.a * 0.6))
