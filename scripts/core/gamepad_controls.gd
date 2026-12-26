extends Node
## Gamepad input is additive: four private axes per stick and buttons on the actual
## gameplay actions. Never remove the player's chosen keyboard or mouse bindings.
## Ignore stick drift and release events when deciding who last aimed.
const DEADZONE := 0.22
const MOVE := [&"pad_move_left", &"pad_move_right", &"pad_move_up", &"pad_move_down"]
const AIM := [&"pad_aim_left", &"pad_aim_right", &"pad_aim_up", &"pad_aim_down"]
const BUTTONS := {
	&"interact": JOY_BUTTON_A, &"dash": JOY_BUTTON_B, &"attack": JOY_BUTTON_RIGHT_SHOULDER,
	&"ritual_cast": JOY_BUTTON_LEFT_SHOULDER, &"spectral_leash": JOY_BUTTON_X,
	&"spectral_decoy": JOY_BUTTON_Y, &"pause": JOY_BUTTON_START,
}
signal device_changed
var pad_active := false:
	set(value):
		if pad_active == value: return
		pad_active = value
		device_changed.emit()
# Terminal recap intentionally leaves the victory choreography running. Its
# visible card still owns both sticks; it does not pause or disable the player.
var _live_menu: WeakRef
var _move_needs_release := false
var _aim_needs_release := false
var _last_pad_device := -1

func _enter_tree() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_register_stick(MOVE, JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y)
	_register_stick(AIM, JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y)
	for action in BUTTONS:
		var e := InputEventJoypadButton.new()
		e.device = -1
		e.button_index = BUTTONS[action]
		if not InputMap.action_has_event(action, e): InputMap.action_add_event(action, e)
	Input.joy_connection_changed.connect(_connection_changed)

func _register_stick(actions: Array, x_axis: JoyAxis, y_axis: JoyAxis) -> void:
	for i in 4:
		var id: StringName = actions[i]
		if not InputMap.has_action(id): InputMap.add_action(id, DEADZONE)
		var e := InputEventJoypadMotion.new()
		e.device = -1
		e.axis = x_axis if i < 2 else y_axis
		e.axis_value = -1.0 if i % 2 == 0 else 1.0
		if not InputMap.action_has_event(id, e): InputMap.action_add_event(id, e)

func _connection_changed(device: int, connected: bool) -> void:
	if connected: return
	_menu_axes.erase(Vector2i(device, JOY_AXIS_LEFT_X))
	_menu_axes.erase(Vector2i(device, JOY_AXIS_LEFT_Y))
	if device != _last_pad_device: return
	_last_pad_device = -1
	# These actions are gamepad-only. Clear their cached strengths; do not
	# release a shared attack/interact action which a keyboard might still hold.
	for id in MOVE: Input.action_release(id)
	for id in AIM: Input.action_release(id)
	_move_needs_release = false
	_aim_needs_release = false
	pad_active = false

func live_menu(page: Control, opened: bool) -> void:
	if opened:
		_live_menu = weakref(page)
	elif _live_menu != null and _live_menu.get_ref() == page:
		_live_menu = null
		_move_needs_release = _stick(MOVE) != Vector2.ZERO
		suspend_aim()

func _menu_visible() -> bool:
	var page: Control = _live_menu.get_ref() if _live_menu != null else null
	return is_instance_valid(page) and page.is_visible_in_tree()

func suspend_aim() -> void:
	_aim_needs_release = _stick(AIM) != Vector2.ZERO

# Per-device, per-axis hysteresis. One deliberate tilt advances one control;
# holding a stick while a page changes never scrolls or commits the new page.
var _menu_axes := {}
func menu_axis_edge(e: InputEventJoypadMotion) -> int:
	if e.axis not in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y]: return 0
	var key := Vector2i(e.device, e.axis)
	var old := int(_menu_axes.get(key, 0))
	if absf(e.axis_value) < 0.35:
		_menu_axes.erase(key)
		return 0
	var s := -1 if e.axis_value < 0 else 1
	if absf(e.axis_value) < 0.62 or s == old: return 0
	_menu_axes[key] = s
	return s

func _input(e: InputEvent) -> void:
	note_device(e)
	if e is InputEventJoypadMotion: menu_axis_edge(e)

func note_device(e: InputEvent) -> void:
	if e is InputEventJoypadButton and e.pressed:
		_last_pad_device = e.device
		pad_active = true
	elif e is InputEventJoypadMotion and e.axis in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y, JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y]:
		# Raw single-axis threshold alone would incorrectly ignore diagonal input.
		var right: bool = e.axis in [JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y]
		var v := _stick(AIM if right else MOVE)
		if v == Vector2.ZERO:
			if right: _aim_needs_release = false
			else: _move_needs_release = false
		if absf(e.axis_value) > 0.001 and v != Vector2.ZERO:
			_last_pad_device = e.device
			pad_active = true
	elif (e is InputEventKey or e is InputEventMouseButton) and e.is_pressed():
		if pad_active: suspend_aim()
		pad_active = false
	elif e is InputEventMouseMotion and e.relative.length_squared() > 0.0:
		if pad_active: suspend_aim()
		pad_active = false

func _stick(ids: Array) -> Vector2:
	# Godot applies one radial deadzone and caps diagonal magnitude at one.
	return Input.get_vector(ids[0], ids[1], ids[2], ids[3], DEADZONE)

func movement() -> Vector2:
	return _stick(MOVE) if pad_active and not _move_needs_release and not _menu_visible() else Vector2.ZERO

func aim(camera_yaw: float) -> Vector3:
	if not pad_active or _aim_needs_release or _menu_visible(): return Vector3.ZERO
	var v := _stick(AIM)
	return Vector3(v.x, 0.0, v.y).rotated(Vector3.UP, camera_yaw).normalized()
