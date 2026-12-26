extends Node
## Only presentation reads these values. Never scale gameplay, health or hit-stop here.
const CursorAppearance := preload("res://scripts/ui/ritual_cursor.gd")
signal changed
signal cursor_changed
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

func _ready() -> void:
	_load_saved()
	CursorAppearance.set_large_cursor(large_cursor)
	CursorAppearance.prepare_regular_cursor()
	get_window().dpi_changed.connect(CursorAppearance.refresh_scale)

func _load_saved() -> void:
	if not FileAccess.file_exists(FILE): return
	var f := FileAccess.open(FILE, FileAccess.READ)
	if not f or f.get_length() > MAX_BYTES:
		_read_only = true
		return
	var parser := JSON.new()
	if parser.parse(f.get_as_text()) != OK or not parser.data is Dictionary:
		_read_only = true
		return
	var d: Dictionary = parser.data
	var version: Variant = d.get("version")
	if not (version is int or version is float) or version != 1:
		_read_only = true
		return
	_fields = d
	if _fields.get("large_cursor") is bool: large_cursor = _fields["large_cursor"]
	if _fields.get("large_text") is bool: large_text = _fields["large_text"]
	if _fields.get("reduced") is bool: reduced = _fields["reduced"]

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
	# Preserve unrecognized v1 options; a future/corrupt/unreadable file is never downgraded.
	if _read_only: return ERR_UNAVAILABLE
	var next := _fields.duplicate()
	next["version"] = 1
	next[key] = value
	var raw := JSON.stringify(next)
	if raw.to_utf8_buffer().size() > MAX_BYTES: return ERR_OUT_OF_MEMORY
	var f := FileAccess.open(FILE + ".new", FileAccess.WRITE)
	if not f: return FileAccess.get_open_error()
	var ok := f.store_string(raw)
	f.flush()
	var error := f.get_error()
	f.close()
	if not ok and error == OK: error = ERR_FILE_CANT_WRITE
	if error == OK: error = DirAccess.rename_absolute(FILE + ".new", FILE)
	if error != OK:
		DirAccess.remove_absolute(FILE + ".new")
		return error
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
