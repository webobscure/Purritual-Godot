extends RefCounted
## Device-local presentation only; never a fact, unlock, reward or achievement.
## Independent versioned sidecar preserves the original V1 field archive byte
## format. Sorted stable IDs, including valid opaque IDs for future catalogs.
const VERSION := 1
const CAP := 65536
const MAX_IDS := 2048
const MAX_ID_LENGTH := 128
const SUFFIX := ".reading.json"

var _path: String
var _ids: Dictionary = {}
var _dirty := false
var read_only := false
var last_error: Error = OK
var loaded := false

func _init(path: String) -> void:
	_path = path

func _integer(value: Variant) -> bool:
	return value is int or (value is float and is_finite(value) and value == floor(value))

static func _valid_id(id: Variant) -> bool:
	if not id is String or id.length() < 3 or id.length() > MAX_ID_LENGTH: return false
	var terms: PackedStringArray = id.split("/", false)
	if terms.size() != 2 or terms[0].is_empty() or terms[1].is_empty() or id.count("/") != 1: return false
	for c in id:
		var code: int = c.unicode_at(0)
		if not ((code >= 97 and code <= 122) or (code >= 48 and code <= 57) or c in ["_", "-", "/"]): return false
	return true

func _read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path): return {}
	var f := FileAccess.open(path, FileAccess.READ)
	if not f: return {"unreadable": true}
	if f.get_length() > CAP: return {"unreadable": true}
	var parser := JSON.new()
	if parser.parse(f.get_as_text()) != OK or not parser.data is Dictionary: return {}
	var obj: Dictionary = parser.data
	if not _integer(obj.get("version")): return {}
	if int(obj.version) > VERSION: return {"future": true}
	if int(obj.version) != VERSION or not obj.get("read") is Array or obj.read.size() > MAX_IDS: return {}
	var out := {}
	for id in obj.read:
		if not _valid_id(id) or out.has(id): return {}
		out[id] = true
	return {"ids": out}

## Never overwrite a future-version file in any path our rotation could touch,
## even if a known-version primary could otherwise be read successfully.
func _future_present() -> bool:
	for path in [_path, _path + ".tmp", _path + ".bak", _path + ".next", _path + ".corrupt"]:
		var data := _read(path)
		if data.has("future") or data.has("unreadable"): return true
	return false

func load_local() -> void:
	_ids.clear()
	_dirty = false
	read_only = false
	last_error = OK
	loaded = true
	if _future_present():
		read_only = true
		return
	for path in [_path, _path + ".tmp", _path + ".bak"]:
		var data := _read(path)
		if data.has("ids"):
			_ids = data.ids
			return

func has_read(id: String) -> bool:
	return loaded and not read_only and _ids.has(id)

func read_ids() -> Array[String]:
	var out: Array[String] = []
	if loaded and not read_only:
		for id in _ids: out.append(id)
	out.sort()
	return out

## Only Profile authorizes this against its actual seen facts; this lower-level
## module owns bounded presentation state and checked storage, not discovery.
func mark(id: String) -> bool:
	if not loaded or read_only or not _valid_id(id) or _ids.has(id) or _ids.size() >= MAX_IDS: return false
	if _future_present():
		read_only = true
		return false
	_ids[id] = true
	_dirty = true
	flush()
	return true

func pending() -> bool:
	return loaded and not read_only and _dirty

func flush() -> Error:
	if not loaded or not _dirty or read_only: return OK
	if _future_present():
		read_only = true
		return _fail(ERR_UNAVAILABLE)
	var staged := _path + ".tmp"
	var proposed := _path + ".next"
	var f := FileAccess.open(proposed, FileAccess.WRITE)
	if not f: return _fail(FileAccess.get_open_error())
	f.store_string(JSON.stringify({"version": VERSION, "read": read_ids()}) + "\n")
	f.flush()
	f.close()
	if _read(proposed).get("ids") != _ids: return _fail(ERR_FILE_CORRUPT)
	# Check versions again after validation; leave any future file untouched.
	if _future_present():
		read_only = true
		return _fail(ERR_UNAVAILABLE)
	var e := _move(proposed, staged)
	if e != OK: return _fail(e)
	if FileAccess.file_exists(_path):
		# Malformed primary is quarantined, never replaces the last good copy.
		var previous := _read(_path)
		if previous.has("future"):
			read_only = true
			return _fail(ERR_UNAVAILABLE)
		e = _move(_path, _path + (".bak" if previous.has("ids") else ".corrupt"))
		if e != OK: return _fail(e)
	e = DirAccess.rename_absolute(staged, _path)
	if e != OK: return _fail(e)
	_dirty = false
	last_error = OK
	return OK

func _move(from: String, to: String) -> Error:
	if FileAccess.file_exists(to):
		var data := _read(to)
		if data.has("future") or data.has("unreadable"): return ERR_UNAVAILABLE
		var e := DirAccess.remove_absolute(to)
		if e != OK: return e
	return DirAccess.rename_absolute(from, to)

func _fail(e: Error) -> Error:
	last_error = e
	return e
