extends RefCounted
## Personal goals are preferences, not another progression or reward economy.
## Separate bounded local file, strictly validated with the 074 SafeFile helper.
## One last genuine terminal outcome is retained, no repeat/seed/count farming.
const SafeFile := preload("res://scripts/core/safe_profile_file.gd")
const PATH := "user://personal_trials.json"
const VERSION := 1
const CAP := 8192
const NO_DASH := "no_dash"
const THREE_HANDS := "three_hand_offerings"
const NO_WOUNDS := "no_wounds"
const IDS := [NO_DASH, THREE_HANDS, NO_WOUNDS]
const HAND_TARGET := 3
const TITLES := {NO_DASH: "Measured steps", THREE_HANDS: "Three hand offerings", NO_WOUNDS: "Unbroken circle"}
const DETAILS := {NO_DASH: "Win a run without using a dash.", THREE_HANDS: "Deliver three cats by hand. Spectral deliveries do not count.", NO_WOUNDS: "Win a run without taking any accepted wound."}
var _path: String
var _selected: Dictionary = _defaults()
var _last: Dictionary = {}
var _sha := ""
var read_only := false
var last_error: Error = OK

func _init(path: String = PATH) -> void:
	_path=path

static func _defaults() -> Dictionary:
	var values: Dictionary = {}
	for id in IDS:values[id]=false
	return values

static func _valid_last(last: Variant) -> bool:
	if not last is Dictionary:return false
	if last.is_empty():return true
	if last.size()!=2 or not last.get("outcome") in ["VICTORY","DEFEAT"] or not last.get("results") is Dictionary or last.results.is_empty():return false
	for id in last.results:
		if not id is String or not id in IDS or not last.results[id] in ["completed","failed"]:return false
		if last.outcome=="DEFEAT" and id!=THREE_HANDS and last.results[id]=="completed":return false
	return true

static func decode(text: String) -> Dictionary:
	var parsed:=SafeFile.decode_json(text,VERSION)
	if parsed.state!=SafeFile.VALID:return parsed
	var data:Dictionary=parsed.data
	# Unknown same-version fields are not silently erased, and a newer version
	# is returned untouched by SafeFile before this validation.
	if data.size()!=3 or not data.get("selected") is Dictionary or data.selected.size()!=IDS.size() or not _valid_last(data.get("last")):
		return {"state":SafeFile.BLOCKED}
	for id in IDS:
		if not data.selected.has(id) or not data.selected[id] is bool:return {"state":SafeFile.BLOCKED}
	return parsed

func load_local() -> void:
	_selected=_defaults();_last={};_sha="";read_only=false;last_error=OK
	var loaded:=SafeFile.load_file(_path,CAP,decode)
	read_only=loaded.read_only;last_error=loaded.error;_sha=loaded.sha
	if loaded.data is Dictionary:
		_selected=loaded.data.selected.duplicate(true);_last=loaded.data.last.duplicate(true)

func selected() -> Dictionary:return _selected.duplicate(true)
func last_result() -> Dictionary:return _last.duplicate(true)

func _write(preferences: Dictionary, result: Dictionary) -> bool:
	if read_only:return false
	var raw:=JSON.stringify({"version":VERSION,"selected":preferences,"last":result})+"\n"
	var saved:=SafeFile.commit(_path,raw,CAP,decode,_sha)
	last_error=saved.error
	if saved.error!=OK:
		if saved.error in [ERR_UNAVAILABLE,ERR_FILE_CORRUPT,ERR_BUSY]:read_only=true
		return false
	_sha=saved.sha;_selected=preferences.duplicate(true);_last=result.duplicate(true);return true

func choose(id: String, on: bool) -> bool:
	if read_only or not id in IDS:return false
	if _selected[id]==on:return true
	var next:=selected();next[id]=on
	return _write(next,_last)

## Called only by the scene-owned observer of a frozen LevelFlow result.
## An all-off/abandoned/trial run never replaces the previous real result.
func record_terminal(outcome: String, results: Dictionary) -> bool:
	var value:Dictionary={"outcome":outcome,"results":results.duplicate(true)}
	if read_only or not _valid_last(value):return false
	if value==_last:return true
	return _write(_selected,value)
