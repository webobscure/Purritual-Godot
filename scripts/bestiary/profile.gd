extends RefCounted
## Device-local, append-only facts, independent of the run and its RNG. Archive only; never
## changes gameplay. A future adapter can reconcile the stable API names returned by milestones().
## Delivered only after a changed checkpoint is durable; retries or duplicate stamps do not fire it.
signal checkpoint_saved(earned_api_names: PackedStringArray)

const Catalog := preload("res://scripts/bestiary/catalog.gd")
const Reading := preload("res://scripts/bestiary/reading_state.gd")
const PATH := "user://field_bestiary.json"
const VERSION := 1
const CAP := 262144
const ARCHIVIST_V1 := ["cat/normal_cat", "cat/fat_cat", "cat/black_cat", "cat/ghost_cat", "cat/golden_cat",
	"enemy/shadow_creature", "enemy/fast_shadow", "enemy/skeleton_cultist", "enemy/tiny_demon", Catalog.GOD]
var catalog := Catalog.new()
var _path: String
var reading: Reading
var _reading_ready := false
var _facts: Dictionary = {}
var _dirty := false
var read_only := false
var last_error: Error = OK

func _init(path: String = PATH) -> void:
	_path = path
	reading = Reading.new(path + Reading.SUFFIX)

func _read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path): return {}
	var f := FileAccess.open(path, FileAccess.READ)
	if not f or f.get_length() > CAP: return {}
	var json := JSON.new()
	if json.parse(f.get_as_text()) != OK or not json.data is Dictionary: return {}
	var obj: Dictionary = json.data
	if not _integer(obj.get("version")): return {}
	if int(obj.version) > VERSION: return {"future": true}
	if int(obj.version) != VERSION or not obj.get("stamps") is Dictionary: return {}
	var out := {}
	for key in obj.stamps:
		var value: Variant = obj.stamps[key]
		if not key is String or not _integer(value) or value < 0 or value > 15: return {}
		if catalog.pages.has(key):
			var bits := int(value)
			if (bits & ~catalog.allowed(key)) != 0 or (bits != 0 and not (bits & Catalog.SEEN)): return {}
		out[key] = int(value) # Preserve valid unknown keys through compatibility downgrades.
	return {"stamps": out}

func _integer(value: Variant) -> bool:
	return value is int or (value is float and is_finite(value) and value == floor(value))

func load_local() -> void:
	reading.load_local()
	_reading_ready = true
	_facts = {}
	read_only = false
	_dirty = false
	last_error = OK
	for path in [_path, _path + ".tmp", _path + ".bak"]:
		var data := _read(path)
		if data.has("future"):
			read_only = true
			return # Don't downgrade a newer journal.
		if data.has("stamps"):
			_facts = data.stamps
			return

func bits(id: String) -> int:
	return int(_facts.get(id, 0))

## The presentation journal has separate persistence and never changes fact
## bits, milestone cohorts, discovery ordering or checkpoint notifications.
func reading_available() -> bool:
	return _reading_ready and not read_only and not reading.read_only

func is_read(id: String) -> bool:
	return reading_available() and catalog.pages.has(id) and bool(bits(id) & Catalog.SEEN) and reading.has_read(id)

## Canonical shelf/folio order is independent of translated names or repeated
## encounter actions. A discovered old V1 page is initially unread (there was
## no earlier reading metadata); undiscovered/opaque entries are not revealed.
func unread_ids() -> Array[String]:
	var out: Array[String] = []
	if not reading_available(): return out
	for entries in catalog.shelves:
		for id: String in entries:
			if bits(id) & Catalog.SEEN and not reading.has_read(id): out.append(id)
	return out

func _reading_write_guard() -> bool:
	if not reading_available(): return false
	# The archive may have been replaced by a newer edition since it was opened.
	if _read(_path).has("future"):
		read_only = true
		_reading_ready = false
		return false
	return true

func mark_read(id: String) -> bool:
	if not catalog.pages.has(id) or not bits(id) & Catalog.SEEN or not _reading_write_guard(): return false
	return reading.mark(id)

func flush_reading() -> Error:
	return reading.flush() if reading.pending() and _reading_write_guard() else OK

func stamp(id: String, fact: int) -> bool:
	var allowed := catalog.allowed(id)
	if read_only or not fact in [Catalog.SEEN, Catalog.CAUGHT, Catalog.OFFERED, Catalog.DEFEATED] or not (allowed & fact): return false
	var before := bits(id)
	var after := before | fact | Catalog.SEEN
	if before == after: return false
	_facts[id] = after
	_dirty = true
	return true

func seen_count(shelf: int = -1) -> int:
	var n := 0
	for id in catalog.pages:
		if (shelf < 0 or catalog.pages[id].shelf == shelf) and bits(id) & Catalog.SEEN: n += 1
	return n

## Frozen v1 cohorts: adding a species later must not revoke an earned achievement.
func milestones() -> PackedStringArray:
	var out := PackedStringArray()
	var all_seen := true
	var all_cats := true
	var all_enemies := true
	for id in ARCHIVIST_V1:
		if not bits(id) & Catalog.SEEN: all_seen = false
		if id.begins_with("cat/") and not bits(id) & Catalog.OFFERED: all_cats = false
		if id.begins_with("enemy/") and not bits(id) & Catalog.DEFEATED: all_enemies = false
	if all_seen: out.append("FIELD_ARCHIVIST_V1")
	if all_cats: out.append("FIELD_FIVE_OFFERINGS_V1")
	if all_enemies: out.append("FIELD_FOUR_ADVERSARIES_V1")
	if bits(Catalog.GOD) & Catalog.DEFEATED: out.append("FIELD_GODFALL_V1")
	return out

func flush() -> Error:
	if not _dirty or read_only: return OK
	# Keep the previous good file until the new contents were closed and checked. A corrupt
	# primary never replaces a valid backup; keep it separately for manual recovery.
	var tmp := _path + ".next"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if not f: return _fail(FileAccess.get_open_error())
	f.store_string(JSON.stringify({"version": VERSION, "stamps": _facts}) + "\n")
	f.flush()
	f.close()
	if _read(tmp).get("stamps") != _facts: return _fail(ERR_FILE_CORRUPT)
	var staged := _path + ".tmp"
	var e := _move(tmp, staged)
	if e != OK: return _fail(e)
	if FileAccess.file_exists(_path):
		var primary := _read(_path)
		if primary.has("future"):
			read_only = true
			return _fail(ERR_UNAVAILABLE)
		e = _move(_path, _path + (".bak" if primary.has("stamps") else ".corrupt"))
		if e != OK: return _fail(e)
	e = DirAccess.rename_absolute(staged, _path)
	if e != OK: return _fail(e)
	_dirty = false
	last_error = OK
	checkpoint_saved.emit(milestones())
	return OK

func _move(from: String, to: String) -> Error:
	if FileAccess.file_exists(to):
		var e := DirAccess.remove_absolute(to)
		if e != OK: return e
	return DirAccess.rename_absolute(from, to)

func _fail(e: Error) -> Error:
	last_error = e
	return e
