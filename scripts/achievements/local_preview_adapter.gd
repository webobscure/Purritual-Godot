extends "res://scripts/achievements/delivery_adapter.gd"
## Offline fake Steam sink. This is a separate, local acceptance receipt, NOT
## a real Steam unlock. The separate backend ID prevents a later real backend
## from treating these acknowledgements as delivered to an external platform.
const SafeFile := preload("res://scripts/core/safe_profile_file.gd")
const Ids := preload("res://scripts/achievements/achievement_ids.gd")
const BACKEND := "local_preview_v1"
const PATH := "user://achievement_local_sink.json"
const VERSION := 1
const CAP := 8192
var _path: String
var _accepted := PackedStringArray()
var _sha := ""
var read_only := false
var last_error: Error = OK

func _init(path: String = PATH) -> void:
	_path = path

func backend_id() -> String:
	return BACKEND

func load_local() -> void:
	var result := SafeFile.load_file(_path, CAP, _decode)
	read_only = result.read_only
	last_error = result.error
	_sha = result.sha
	_accepted = PackedStringArray(result.data.accepted) if result.data != null else PackedStringArray()

func accepted() -> PackedStringArray:
	return _accepted.duplicate()

func deliver(api_name: String) -> Error:
	if not Ids.allowed(api_name): return ERR_INVALID_PARAMETER
	# Reload even for a duplicate: only a valid durable receipt counts as OK.
	# A future/blocked copy is never rewritten or treated as an acknowledgement.
	load_local()
	if read_only: return ERR_UNAVAILABLE
	if api_name in _accepted: return OK
	var next := _accepted.duplicate()
	next.append(api_name)
	var raw := JSON.stringify({"version":VERSION,"backend":BACKEND,"accepted":Array(next)}) + "\n"
	var result := SafeFile.commit(_path, raw, CAP, _decode, _sha)
	last_error = result.error
	if last_error != OK: return last_error
	_sha = result.sha
	_accepted = next
	return OK

func _decode(text: String) -> Dictionary:
	var result := SafeFile.decode_json(text, VERSION)
	if result.state != SafeFile.VALID: return result
	var obj: Dictionary = result.data
	if obj.get("backend") != BACKEND or obj.size() != 3: return {"state":SafeFile.BLOCKED}
	if not Ids.valid_list(obj.get("accepted")): return {"state":SafeFile.BLOCKED}
	return result
