extends RefCounted
## Persistent offline outbox. Enqueue before attempting delivery, then write
## the acknowledgement only after the backend's durable OK. A crash in that
## gap replays the *same* API name, which the backend must accept idempotently.
## This journal never records Steam unlocks: its backend namespace is explicit.
const SafeFile := preload("res://scripts/core/safe_profile_file.gd")
const Adapter := preload("res://scripts/achievements/delivery_adapter.gd")
const Ids := preload("res://scripts/achievements/achievement_ids.gd")
const LocalPreview := preload("res://scripts/achievements/local_preview_adapter.gd")
const PATH := "user://achievement_delivery.json"
const VERSION := 1
const CAP := 8192
var _path: String
var _backend: String
var _pending := PackedStringArray()
var _ack := PackedStringArray()
var _sha := ""
var _loaded := false
var read_only := false
var last_error: Error = OK

func _init(path: String = PATH, backend: String = LocalPreview.BACKEND) -> void:
	_path = path
	_backend = backend

func load_local() -> void:
	var result := SafeFile.load_file(_path, CAP, _decode)
	read_only = result.read_only
	last_error = result.error
	_sha = result.sha
	_pending = PackedStringArray(result.data.pending) if result.data != null else PackedStringArray()
	_ack = PackedStringArray(result.data.acknowledged) if result.data != null else PackedStringArray()
	_loaded = true

func pending() -> PackedStringArray:
	return _pending.duplicate()

func acknowledged() -> PackedStringArray:
	return _ack.duplicate()

## Only the archive observer supplies previously persisted achievement facts.
## Unknown names do not enter the queue; an identical earned set is a no-op.
func reconcile(earned: PackedStringArray) -> Error:
	if not _loaded: load_local()
	if read_only: return _fail(ERR_UNAVAILABLE)
	for name in earned:
		if not Ids.allowed(name): return _fail(ERR_INVALID_PARAMETER)
	var next := _pending.duplicate()
	for name in earned:
		if not name in next and not name in _ack: next.append(name)
	if next == _pending: return _fail(OK)
	return _commit(next, _ack)

## One bounded attempt per pending name, ordered by when it was queued.
## Stop on failure; no lost name, unbounded loop, or ack before confirmed OK.
func retry(adapter: Adapter) -> Error:
	if not _loaded: load_local()
	if read_only: return _fail(ERR_UNAVAILABLE)
	if adapter == null or adapter.backend_id() != _backend: return _fail(ERR_INVALID_PARAMETER)
	if _pending.is_empty(): return _fail(OK)
	# Do not call even a local adapter for a queue changed/replaced since load.
	# Reconciliation/retry on the next tick may reload its valid new state.
	for name: String in _pending.duplicate():
		var verified := SafeFile.load_file(_path,CAP,_decode,false)
		if verified.read_only or verified.data == null: return _fail(ERR_UNAVAILABLE)
		if verified.sha != _sha: return _fail(ERR_BUSY)
		var delivery := adapter.deliver(name)
		if delivery != OK: return _fail(delivery)
		var next_pending := _pending.duplicate()
		next_pending.remove_at(0)
		var next_ack := _ack.duplicate()
		next_ack.append(name)
		var e := _commit(next_pending,next_ack)
		if e != OK: return e
	return _fail(OK)

func _commit(next_pending: PackedStringArray,next_ack: PackedStringArray) -> Error:
	var raw := JSON.stringify({"version":VERSION,"backend":_backend,"pending":Array(next_pending),"acknowledged":Array(next_ack)})+"\n"
	var result := SafeFile.commit(_path,raw,CAP,_decode,_sha)
	var error: Error = result.error
	if error != OK: return _fail(error)
	_sha = result.sha
	_pending = next_pending.duplicate()
	_ack = next_ack.duplicate()
	return _fail(OK)

func _fail(e: Error) -> Error:
	last_error = e
	return e

func _decode(text: String) -> Dictionary:
	var result := SafeFile.decode_json(text, VERSION)
	if result.state != SafeFile.VALID: return result
	var obj: Dictionary = result.data
	if obj.get("backend") != _backend or obj.size() != 4: return {"state":SafeFile.BLOCKED}
	if not Ids.valid_list(obj.get("pending")) or not Ids.valid_list(obj.get("acknowledged")): return {"state":SafeFile.BLOCKED}
	for name in obj.pending:
		if name in obj.acknowledged: return {"state":SafeFile.BLOCKED}
	return result
