extends Node
## Only presentation reads these values. Never scale gameplay, health or hit-stop here.
const CursorAppearance := preload("res://scripts/ui/ritual_cursor.gd")
const SafeFile := preload("res://scripts/core/safe_profile_file.gd")
signal changed
signal cursor_changed
signal boss_marks_changed
## A visible warning is the safe default for both new and pre-marker profiles.
## A stored explicit opt-out is always respected.
var boss_marks := true
var boss_marks_save_error := OK
## Independent render workload preferences; never a motion/accessibility signal.
signal graphics_changed
const GRAPHICS_KEYS := [&"graphics_background_particles", &"graphics_shadows", &"graphics_dense_decor"]
var _graphics: Dictionary = {&"graphics_background_particles": true, &"graphics_shadows": true, &"graphics_dense_decor": true}
var graphics_save_error: Error = OK
const FILE := "user://accessibility_v1.json"
const MAX_BYTES := 16384
# Nonessential local glows only. Outlines, danger zones and the HUD stay visible.
const QUIET_GLOW := 0.18
# Separate signal: changing text never clears an effect already in flight.
signal text_size_changed
const LARGE_TYPE := 1.28
var large_text := false
var text_save_error := OK
var cursor_save_error := OK
var large_cursor := false
var reduced := false
var last_save_error := OK
var _fields: Dictionary = {}
var _read_only := false
var _saved_sha := ""

func _ready() -> void:
	_load_saved()
	CursorAppearance.set_large_cursor(large_cursor)
	CursorAppearance.prepare_regular_cursor()
	get_window().dpi_changed.connect(CursorAppearance.refresh_scale)

func _decode(text: String) -> Dictionary:
	var parsed:=SafeFile.decode_json(text,1)
	if parsed.state==SafeFile.VALID:
		for id in GRAPHICS_KEYS:
			if parsed.data.has(String(id)) and not parsed.data[String(id)] is bool:return {"state":SafeFile.BLOCKED}
	return parsed

func _load_saved() -> void:
	var loaded := SafeFile.load_file(FILE,MAX_BYTES,_decode)
	_read_only = loaded.read_only
	_saved_sha = loaded.sha
	_fields = loaded.data if loaded.data is Dictionary else {}
	boss_marks = _fields["boss_marks"] if _fields.get("boss_marks") is bool else true
	if _fields.get("large_cursor") is bool: large_cursor = _fields["large_cursor"]
	if _fields.get("large_text") is bool: large_text = _fields["large_text"]
	if _fields.get("reduced") is bool: reduced = _fields["reduced"]
	for id in GRAPHICS_KEYS:
		_graphics[id] = _fields.get(String(id),true) # old V1 has full-detail defaults

func graphics_enabled(id: StringName) -> bool:
	return bool(_graphics.get(id,true))

func choose_graphics(id: StringName, enabled: bool) -> Error:
	if not id in GRAPHICS_KEYS:return ERR_INVALID_PARAMETER
	if _graphics[id] == enabled:return graphics_save_error
	_graphics[id] = enabled
	# Persist the complete three-switch snapshot together. A later successful
	# write also saves any earlier session-only quality change after a transient
	# failure, so the single notice never falsely claims another switch saved.
	var values:Dictionary={}
	for key in GRAPHICS_KEYS:values[String(key)]=_graphics[key]
	graphics_save_error = _save_fields(values)
	graphics_changed.emit()
	return graphics_save_error

func choose_large_text(value: bool) -> Error:
	large_text = value
	text_save_error = _save_option("large_text", value)
	text_size_changed.emit()
	return text_save_error

## Compose from authored logical points on each real layout, never scale the GUI
## viewport: 3D projection, pointer coordinates, hit areas and input stay intact.
func type_px(base: float) -> int:
	return int(base * LARGE_TYPE) if large_text else int(base)

## Container-based panels have fixed authored text sizes and arrange themselves.
## Reapply from the unmodified value (also for dynamically created rows).
func fit_static_text(root: Node) -> void:
	if not is_instance_valid(root): return
	if root is Label or root is BaseButton or root is LineEdit:
		var c := root as Control
		if not c.has_meta(&"normal_type_px"):
			c.set_meta(&"normal_type_px", c.get_theme_font_size("font_size"))
			c.set_meta(&"authored_type", c.has_theme_font_size_override("font_size"))
		if large_text or c.get_meta(&"authored_type"):
			c.add_theme_font_size_override("font_size", type_px(c.get_meta(&"normal_type_px")))
		elif c.has_theme_font_size_override("font_size"):
			c.remove_theme_font_size_override("font_size")
	for child in root.get_children(): fit_static_text(child)

func choose_boss_marks(value: bool) -> Error:
	boss_marks = value
	boss_marks_save_error = _save_option("boss_marks", value)
	boss_marks_changed.emit()
	return boss_marks_save_error

func choose_reduced(value: bool) -> Error:
	# A player can always opt out for this session, even on a read-only profile.
	reduced = value
	last_save_error = _save_option("reduced", value)
	changed.emit()
	return last_save_error

func choose_large_cursor(value: bool) -> Error:
	large_cursor = value
	CursorAppearance.set_large_cursor(value)
	cursor_save_error = _save_option("large_cursor", value)
	cursor_changed.emit()
	return cursor_save_error

func flash_gain() -> float:
	return QUIET_GLOW if reduced else 1.0

func _save_option(key: String, value: Variant) -> Error:
	return _save_fields({key:value})

func _save_fields(values:Dictionary)->Error:
	# Unknown supported-version fields survive. A future/corrupt/no-backup
	# profile remains untouched; the requested setting still applies in memory.
	if _read_only: return ERR_UNAVAILABLE
	var next := _fields.duplicate(true)
	next["version"] = 1
	for key in values:next[key]=values[key]
	var saved := SafeFile.commit(FILE,JSON.stringify(next),MAX_BYTES,_decode,_saved_sha)
	var error:Error = saved.error
	if error == ERR_UNAVAILABLE: _read_only = true
	if error != OK: return error
	_saved_sha = saved.sha
	_fields = next
	return OK

## Sound groups share the versioned preferences file, but changing a bus should
## not re-layout HUD text, interrupt a camera impulse or change the motion note.
func stored_volume(id: StringName) -> int:
	var v: Variant = _fields.get("volume_" + String(id), 100)
	if (v is int or v is float) and is_finite(float(v)) and float(v) == floorf(v) and v >= 0 and v <= 100:
		return int(v)
	return 100

func store_volume(id: StringName, percentage: int) -> Error:
	return _save_option("volume_" + String(id), percentage)

func _exit_tree() -> void:
	CursorAppearance.release_window()
