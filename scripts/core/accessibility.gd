extends Node
## Only presentation reads these values. Never scale gameplay, health or hit-stop here.
signal changed
const FILE := "user://accessibility_v1.json"
const MAX_BYTES := 16384
# Nonessential local glows only. Outlines, danger zones and the HUD stay visible.
const QUIET_GLOW := 0.18
var reduced := false
var last_save_error := OK
var _fields: Dictionary = {}
var _read_only := false

func _ready() -> void:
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
	if _fields.get("reduced") is bool: reduced = _fields["reduced"]

func choose_reduced(value: bool) -> Error:
	# A player can always opt out for this session, even on a read-only profile.
	reduced = value
	last_save_error = _save_option("reduced", value)
	changed.emit()
	return last_save_error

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
