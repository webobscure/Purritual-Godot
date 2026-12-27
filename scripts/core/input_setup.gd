extends Node
## Registers the prototype's input actions in code.
##
## Doing it here rather than in project.godot keeps the project file small and readable,
## and means the action set is reviewable as ordinary source. Actions are only added if
## missing, so a human editing them in the editor is never overridden.

const ACTIONS := {
	"move_left":  [KEY_A, KEY_LEFT],
	"move_right": [KEY_D, KEY_RIGHT],
	"move_up":    [KEY_W, KEY_UP],
	"move_down":  [KEY_S, KEY_DOWN],
	"attack":     [KEY_SPACE],
	"ritual_cast": [KEY_C],
	"dash":       [KEY_SHIFT],
	"interact":   [KEY_E],
	"spectral_leash": [KEY_Q],
	"spectral_decoy": [KEY_F],
	"toggle_debug": [KEY_F1],
	"restart":    [KEY_R],
	"pause":      [KEY_ESCAPE],
	"debug_energy": [KEY_F2],
	"debug_summon": [KEY_F3],
	"debug_damage_boss": [KEY_F4],
	"view_simplified": [KEY_F5],
	"view_lighting": [KEY_F6],
	"view_props": [KEY_F7],
	"view_particles": [KEY_F8],
	"view_cat_rig": [KEY_F9],
	"toggle_mode": [KEY_F10],
	# Enemies, debug only, and only while the debug overlay (F1) is open.
	"debug_enemy_spawn": [KEY_N],
	"debug_enemy_group": [KEY_J],
	"debug_enemy_clear": [KEY_K],
}

## Only the primary physical key and the two aimed mouse buttons are editable.
## Secondary arrows and Escape stay available; pad and editor-added events are never erased.
signal bindings_changed
const FILE := "user://controls_v1.json"
const MAX_BYTES := 8192
const SafeFile := preload("res://scripts/core/safe_profile_file.gd")
const KEY_ACTIONS := [&"move_up", &"move_down", &"move_left", &"move_right", &"interact",
	&"attack", &"ritual_cast", &"dash", &"spectral_leash", &"spectral_decoy", &"pause"]
const MOUSE_DEFAULT := {&"attack": MOUSE_BUTTON_LEFT, &"ritual_cast": MOUSE_BUTTON_RIGHT}
var _keys: Dictionary = {}
var _mouse: Dictionary = {}
var _read_only := false
var _saved_sha := ""
var _profile_fields: Dictionary = {}

func _enter_tree() -> void:
	for action_name in ACTIONS:
		if not InputMap.has_action(action_name):
			InputMap.add_action(action_name)
		for keycode in ACTIONS[action_name]:
			if not _has_key(action_name, keycode):
				var event := InputEventKey.new()
				event.physical_keycode = keycode
				InputMap.action_add_event(action_name, event)
	# Left mouse also attacks, as the brief asks.
	if not _has_mouse("attack", MOUSE_BUTTON_LEFT):
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		InputMap.action_add_event("attack", click)
	# A distinct manual magic action: right mouse aims, C uses the facing.
	if not _has_mouse("ritual_cast", MOUSE_BUTTON_RIGHT):
		var cast_click := InputEventMouseButton.new()
		cast_click.button_index = MOUSE_BUTTON_RIGHT
		InputMap.action_add_event("ritual_cast", cast_click)
	_keys = _defaults()
	_mouse = MOUSE_DEFAULT.duplicate()
	_read_profile()

func _has_mouse(action_name: String, button: int) -> bool:
	for event in InputMap.action_get_events(action_name):
		if event is InputEventMouseButton and event.button_index == button:
			return true
	return false

func _has_key(action_name: String, keycode: int) -> bool:
	for event in InputMap.action_get_events(action_name):
		if event is InputEventKey and event.physical_keycode == keycode:
			return true
	return false

func _defaults() -> Dictionary:
	var out := {}
	for action: StringName in KEY_ACTIONS:
		out[action] = ACTIONS[action][0]
	return out

func key_name(action: StringName) -> String:
	if not _keys.has(action): return ""
	var code: Key = _keys[action]
	var display: Key = code
	# The headless display exposes no physical→layout lookup (and logs an error).
	if DisplayServer.get_name() != "headless":
		display = DisplayServer.keyboard_get_keycode_from_physical(code)
	if display == KEY_NONE: display = code
	return "Esc" if display == KEY_ESCAPE else OS.get_keycode_string(display)

func mouse_name(action: StringName) -> String:
	match int(_mouse.get(action, 0)):
		MOUSE_BUTTON_LEFT: return "LMB"
		MOUSE_BUTTON_RIGHT: return "RMB"
		MOUSE_BUTTON_MIDDLE: return "MMB"
		MOUSE_BUTTON_XBUTTON1: return "MB4"
		MOUSE_BUTTON_XBUTTON2: return "MB5"
	return ""

func rebind_key(action: StringName, code: int) -> Error:
	if not _keys.has(action): return ERR_INVALID_PARAMETER
	var next := _keys.duplicate()
	next[action] = code
	return _commit(next, _mouse)

func rebind_mouse(action: StringName, button: int) -> Error:
	if not _mouse.has(action): return ERR_INVALID_PARAMETER
	var next := _mouse.duplicate()
	next[action] = button
	return _commit(_keys, next)

func reset_bindings() -> Error:
	return _commit(_defaults(), MOUSE_DEFAULT.duplicate())

func _key_allowed(code: int, action: StringName) -> bool:
	# Leave UI navigation, number choices, OS accelerators and debug keys intact.
	if code == KEY_ESCAPE: return action == &"pause"
	if code == KEY_SPACE and action == &"pause": return false # ui_accept wins in focused menus.
	if code in [KEY_R, KEY_N, KEY_J, KEY_K]: return false
	return code in [KEY_SPACE, KEY_SHIFT] or (code >= KEY_A and code <= KEY_Z) or (code >= KEY_4 and code <= KEY_9)

func _validate(keys: Dictionary, mice: Dictionary) -> Error:
	var used := {}
	for action: StringName in KEY_ACTIONS:
		var code: int = keys[action]
		if not _key_allowed(code, action): return ERR_INVALID_PARAMETER
		if used.has(code): return ERR_ALREADY_IN_USE
		used[code] = true
	used.clear()
	for action: StringName in MOUSE_DEFAULT:
		var b: int = mice[action]
		if b not in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE, MOUSE_BUTTON_XBUTTON1, MOUSE_BUTTON_XBUTTON2]: return ERR_INVALID_PARAMETER
		if used.has(b): return ERR_ALREADY_IN_USE
		used[b] = true
	return OK

# Replace only the old editable slots. Apply removal for *all* old slots first,
# so a persisted mapping that permutes two default keys also restores correctly.
func _install(keys: Dictionary, mice: Dictionary) -> void:
	for a: StringName in KEY_ACTIONS:
		if keys[a] == _keys[a]: continue
		Input.action_release(a)
		for event in InputMap.action_get_events(a):
			if event is InputEventKey and event.physical_keycode == _keys[a] and event.physical_keycode != KEY_ESCAPE:
				InputMap.action_erase_event(a, event)
	for a: StringName in MOUSE_DEFAULT:
		if mice[a] == _mouse[a]: continue
		Input.action_release(a)
		for event in InputMap.action_get_events(a):
			if event is InputEventMouseButton and event.button_index == _mouse[a]:
				InputMap.action_erase_event(a, event)
	for a: StringName in KEY_ACTIONS:
		if not _has_key(a, keys[a]):
			var event := InputEventKey.new()
			event.physical_keycode = keys[a]
			InputMap.action_add_event(a, event)
	for a: StringName in MOUSE_DEFAULT:
		if not _has_mouse(a, mice[a]):
			var event := InputEventMouseButton.new()
			event.button_index = mice[a]
			InputMap.action_add_event(a, event)
	_keys = keys.duplicate()
	_mouse = mice.duplicate()
	bindings_changed.emit()

func _commit(keys: Dictionary, mice: Dictionary) -> Error:
	if _read_only: return ERR_UNAVAILABLE
	var validation := _validate(keys, mice)
	if validation != OK: return validation
	# Commit the *complete* validated mapping, preserving unknown top-level
	# V1 fields, before touching InputMap. Failure keeps live controls unchanged.
	var data := _profile_fields.duplicate(true)
	data["version"] = 1
	data["keys"] = keys
	data["mouse"] = mice
	var saved := SafeFile.commit(FILE,JSON.stringify(data),MAX_BYTES,_decode_profile,_saved_sha)
	var error:Error = saved.error
	if error == ERR_UNAVAILABLE: _read_only = true
	if error != OK: return error
	_saved_sha = saved.sha
	_profile_fields = data
	_install(keys, mice)
	return OK

func _decode_profile(text: String) -> Dictionary:
	var parsed := SafeFile.decode_json(text,1)
	if parsed.state != SafeFile.VALID:return parsed
	var data:Dictionary = parsed.data
	# Extra nested slots may be a newer binding schema; do not silently strip
	# them. The supported V1 slots must still be a complete valid transaction.
	var raw_keys:Variant=data.get("keys")
	var raw_mouse:Variant=data.get("mouse")
	if (raw_keys is Dictionary and raw_keys.size()>KEY_ACTIONS.size()) or (raw_mouse is Dictionary and raw_mouse.size()>MOUSE_DEFAULT.size()):
		return {"state":SafeFile.BLOCKED}
	var keys := _read_slots(raw_keys, _defaults())
	var mice := _read_slots(raw_mouse, MOUSE_DEFAULT)
	if keys.is_empty() or mice.is_empty() or _validate(keys, mice) != OK: return {"state":SafeFile.CORRUPT}
	return parsed

func _read_profile() -> void:
	var loaded := SafeFile.load_file(FILE,MAX_BYTES,_decode_profile)
	_read_only = loaded.read_only
	_saved_sha = loaded.sha
	if not loaded.data is Dictionary:return
	var data:Dictionary=loaded.data
	_profile_fields=data
	_install(_read_slots(data.get("keys"),_defaults()),_read_slots(data.get("mouse"),MOUSE_DEFAULT))

func _integer(v: Variant) -> bool:
	return v is int or (v is float and is_finite(v) and v == floor(v))

func _read_slots(raw: Variant, expected: Dictionary) -> Dictionary:
	if not raw is Dictionary or raw.size() != expected.size(): return {}
	var out := {}
	for a: StringName in expected:
		var v: Variant = raw.get(String(a))
		if not _integer(v) or v < 1 or v > 0x7fffffff: return {}
		out[a] = int(v)
	return out
