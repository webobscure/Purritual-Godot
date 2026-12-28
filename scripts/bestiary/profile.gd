extends RefCounted
## Device-local, append-only facts, independent of the run and its RNG. Archive only; never
## changes gameplay. A future adapter can reconcile the stable API names returned by milestones().
## Delivered only after a changed checkpoint is durable; retries or duplicate stamps do not fire it.
signal checkpoint_saved(earned_api_names: PackedStringArray)
## Independent durable V2 additions. The original V1 signal stays intact.
signal v2_checkpoint_saved(earned_api_names: PackedStringArray)

const Catalog := preload("res://scripts/bestiary/catalog.gd")
const Reading := preload("res://scripts/bestiary/reading_state.gd")
const V2 := preload("res://scripts/bestiary/achievement_catalog_v2.gd")
const Regions := preload("res://scripts/bestiary/achievement_regions.gd")
const PATH := "user://field_bestiary.json"
const VERSION := 1
const CAP := 262144
# All known historical/current recovery names potentially associated with these facts.
const ROTATION_SUFFIXES := ["", ".tmp", ".bak", ".next", ".corrupt", ".new", ".repair", ".bak.new"]
const ARCHIVIST_V1 := ["cat/normal_cat", "cat/fat_cat", "cat/black_cat", "cat/ghost_cat", "cat/golden_cat",
	"enemy/shadow_creature", "enemy/fast_shadow", "enemy/skeleton_cultist", "enemy/tiny_demon", Catalog.GOD]
var catalog := Catalog.new()
var _path: String
var reading: Reading
var regions: Regions
var _durable_facts: Dictionary = {}
var _notified_v2 := PackedStringArray()
var _reading_ready := false
var _facts: Dictionary = {}
var _dirty := false
var read_only := false
var last_error: Error = OK

func _init(path: String = PATH) -> void:
	_path = path
	reading = Reading.new(path + Reading.SUFFIX)
	regions = Regions.new(path + Regions.SUFFIX)

func _read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path): return {}
	var f := FileAccess.open(path, FileAccess.READ)
	if not f: return {"unreadable": true}
	if f.get_length() > CAP:
		f.close()
		return {"unreadable": true}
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

## Future/unreadable facts in any possible rotation destination must not be
## discarded even if the primary is an older readable V1. Corrupt copies remain
## eligible for the existing verified recovery/quarantine path; an I/O directory
## obstruction still causes its ordinary transient write error, not data loss.
func _protected_archive_present() -> bool:
	for suffix: String in ROTATION_SUFFIXES:
		var data:=_read(_path+suffix)
		if data.has("future") or data.has("unreadable"):return true
	return false

func _archive_write_guard() -> bool:
	if read_only:return false
	if _protected_archive_present():
		read_only=true
		last_error=ERR_UNAVAILABLE
		return false
	return true

func load_local() -> void:
	reading.load_local()
	regions.load_local()
	_reading_ready = true
	_durable_facts = {}
	_notified_v2 = PackedStringArray()
	_facts = {}
	read_only = false
	_dirty = false
	last_error = OK
	# A supported, readable primary still supplies its original display facts
	# under protection. Never downgrade a protected primary or select an older
	# fallback in its presence; no durable grants, sidecar writes or notifications.
	if _protected_archive_present():
		read_only=true
		last_error=ERR_UNAVAILABLE
		var primary:=_read(_path)
		if primary.has("stamps"):_facts=primary.stamps
		return
	for path in [_path, _path + ".tmp", _path + ".bak"]:
		var data := _read(path)
		if data.has("future") or data.has("unreadable"):
			read_only = true
			last_error=ERR_UNAVAILABLE
			return
		if data.has("stamps"):
			_facts = data.stamps
			_durable_facts = _facts.duplicate()
			_notified_v2 = milestones_v2()
			return
	_notified_v2 = milestones_v2()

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
	return _archive_write_guard()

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
	if not _archive_write_guard():return false # only new facts need a disk protection check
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

## V2 derives only previously persisted boss facts and independently durable
## visits. No old profile is credited with a region inferred from an omen,
## a defeated god or a cat's species. Opaque facts remain preserved but never
## broaden this cohort.
func v2_available() -> bool:
	return regions.loaded and not read_only

func v2_progress() -> Dictionary:
	return V2.progress(_durable_facts if not read_only else {}, regions.durable_ids(), v2_available() and regions.available())

## The campaign reads the same frozen, durable cohort as V2. A sighting, a
## pending write, a trial or an opaque expansion folio cannot free a guardian.
func guardian_freed(id: String) -> bool:
	var required := Catalog.SEEN | Catalog.DEFEATED
	return v2_available() and id in V2.PANTHEON and (int(_durable_facts.get(id, 0)) & required) == required

func milestones_v2() -> PackedStringArray:
	if read_only:return PackedStringArray()
	return V2.earned(_durable_facts, regions.durable_ids(), v2_available() and regions.available())

## The offline adapter reconciles against persisted snapshots, not the public
## V1 in-memory milestones() result or a mutable event payload.
func durable_milestones() -> PackedStringArray:
	var out:=PackedStringArray()
	if not _archive_write_guard():return out
	var all_seen:=true
	var all_cats:=true
	var all_enemies:=true
	for id in ARCHIVIST_V1:
		var durable:=int(_durable_facts.get(id,0))
		if not durable & Catalog.SEEN:all_seen=false
		if id.begins_with("cat/") and not durable & Catalog.OFFERED:all_cats=false
		if id.begins_with("enemy/") and not durable & Catalog.DEFEATED:all_enemies=false
	if all_seen:out.append("FIELD_ARCHIVIST_V1")
	if all_cats:out.append("FIELD_FIVE_OFFERINGS_V1")
	if all_enemies:out.append("FIELD_FOUR_ADVERSARIES_V1")
	if int(_durable_facts.get(Catalog.GOD,0)) & Catalog.DEFEATED:out.append("FIELD_GODFALL_V1")
	out.append_array(milestones_v2())
	return out

func all_milestones() -> PackedStringArray:
	return durable_milestones()

func _notify_v2() -> void:
	var earned:=milestones_v2()
	var changed:=false
	for id in earned:
		if not id in _notified_v2:
			_notified_v2.append(id)
			changed=true
	if changed:v2_checkpoint_saved.emit(earned)

## Only the genuine recorder's witnessed physical crossing calls this.
func mark_region_visited(zone:StringName) -> bool:
	if not v2_available() or not regions.available():return false
	if not _archive_write_guard():return false
	var id:=V2.region_id(zone)
	return not id.is_empty() and regions.mark(id)

func flush_v2() -> Error:
	if not regions.pending() or not v2_available():return OK
	if not _archive_write_guard():return ERR_UNAVAILABLE
	var error:=regions.flush()
	if error==OK:_notify_v2()
	return error

func flush() -> Error:
	if not _dirty or read_only: return OK
	if not _archive_write_guard():return _fail(ERR_UNAVAILABLE)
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
	if not _archive_write_guard():return _fail(ERR_UNAVAILABLE)
	var e := _move(tmp, staged)
	if e != OK: return _fail(e)
	if FileAccess.file_exists(_path):
		var primary := _read(_path)
		if primary.has("future") or primary.has("unreadable") or not _archive_write_guard():
			read_only = true
			return _fail(ERR_UNAVAILABLE)
		e = _move(_path, _path + (".bak" if primary.has("stamps") else ".corrupt"))
		if e != OK: return _fail(e)
	if not _archive_write_guard():return _fail(ERR_UNAVAILABLE)
	e = DirAccess.rename_absolute(staged, _path)
	if e != OK: return _fail(e)
	_dirty = false
	last_error = OK
	_durable_facts = _facts.duplicate()
	checkpoint_saved.emit(milestones())
	_notify_v2()
	return OK

func _move(from: String, to: String) -> Error:
	if FileAccess.file_exists(to):
		var protected:=_read(to)
		if protected.has("future") or protected.has("unreadable"):
			read_only=true
			return ERR_UNAVAILABLE
		var e := DirAccess.remove_absolute(to)
		if e != OK: return e
	return DirAccess.rename_absolute(from, to)

func _fail(e: Error) -> Error:
	last_error = e
	return e
