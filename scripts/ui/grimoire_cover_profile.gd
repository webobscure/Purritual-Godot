extends RefCounted
## Presentation-only, durable cover eligibility and the player's explicit
## cosmetic selection. No RunState, statistics, RNG or gameplay dependency.
const SafeFile := preload("res://scripts/core/safe_profile_file.gd")
const Trials := preload("res://scripts/challenges/optional_challenge_profile.gd")
const PATH := "user://grimoire_cover.json"
const VERSION := 1
const CAP := 8192
const ORIGINAL := "original"
const MOONBOUND := "moonbound"

var _path: String
var _data := _defaults()
var _sha := ""
var loaded := false
var read_only := false
var last_error: Error = OK

func _init(path: String = PATH) -> void:
	_path = path

static func _defaults() -> Dictionary:
	return {"version": VERSION, "unlocked": false, "selected": ORIGINAL}

static func decode(raw: String) -> Dictionary:
	var parsed := SafeFile.decode_json(raw, VERSION)
	if parsed.state != SafeFile.VALID: return parsed
	var data: Dictionary = parsed.data
	if not data.get("unlocked") is bool or not data.get("selected") is String or not data.selected in [ORIGINAL, MOONBOUND] \
			or (data.selected == MOONBOUND and not data.unlocked):
		return {"state": SafeFile.BLOCKED}
	# Preserve valid unknown same-version fields across an explicit selection.
	return parsed

func load_local() -> void:
	_data = _defaults()
	var result := SafeFile.load_file(_path, CAP, decode)
	loaded = true
	read_only = result.read_only
	last_error = result.error
	_sha = result.sha
	if result.data is Dictionary: _data = result.data.duplicate(true)

func is_unlocked() -> bool:
	return loaded and not read_only and bool(_data.unlocked)

func selected() -> String:
	return String(_data.selected) if is_unlocked() else ORIGINAL

## Consume only a durably saved, validated prior terminal result from the
## ordinary ChallengeTracker. Never infer eligibility from live progress. The
## tracker owns all actual participation, accepted receipts, outcome and save.
static func completed_hand_trial(last: Dictionary) -> bool:
	if last.size() != 2 or not last.get("outcome") in ["VICTORY", "DEFEAT"] or not last.get("results") is Dictionary:
		return false
	for id in last.results:
		if not id is String or not id in Trials.IDS or not last.results[id] in ["completed", "failed"]: return false
		if last.outcome == "DEFEAT" and id != Trials.THREE_HANDS and last.results[id] == "completed": return false
	return last.results.get(Trials.THREE_HANDS) == "completed"

## Monotone eligibility. Never auto-select the cover and never erase previous
## credit when a later last result is replaced by a failed/different goal.
func unlock_from_last(last: Dictionary) -> bool:
	if not loaded or read_only: return false
	if is_unlocked(): return true
	if not completed_hand_trial(last): return false
	var next := _data.duplicate(true)
	next.unlocked = true
	return _save(next)

func choose(style: String) -> bool:
	if not loaded or read_only or not style in [ORIGINAL, MOONBOUND]: return false
	if style == MOONBOUND and not is_unlocked(): return false
	if style == selected(): return true
	var next := _data.duplicate(true)
	next.selected = style
	return _save(next)

func _save(next: Dictionary) -> bool:
	var result := SafeFile.commit(_path, JSON.stringify(next) + "\n", CAP, decode, _sha)
	last_error = result.error
	if result.error != OK:
		if result.error in [ERR_UNAVAILABLE, ERR_FILE_CORRUPT, ERR_BUSY]: read_only = true
		return false
	_sha = result.sha
	_data = next.duplicate(true)
	return true
