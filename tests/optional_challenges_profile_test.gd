extends Node
const Profile:=preload("res://scripts/challenges/optional_challenge_profile.gd")
const SafeFile:=preload("res://scripts/core/safe_profile_file.gd")
var checks:=0
var failures:=0
func check(label:String,ok:bool)->void:
	checks+=1
	if not ok:failures+=1
	print("[PASS] " if ok else "[FAIL] ",label)
func _write(file:String,text:String)->void:
	var f:=FileAccess.open(file,FileAccess.WRITE);f.store_string(text);f.close()
func _ready()->void:
	var path:="user://personal_trials_test_unit_%d.json"%OS.get_process_id()
	var p:=Profile.new(path);p.load_local()
	check("all off, no previous result, no default file written",p.selected().values().all(func(v):return not v) and p.last_result().is_empty() and not FileAccess.file_exists(path))
	check("explicit toggle persists only changed known ID",p.choose(Profile.NO_DASH,true) and not p.choose("unreleased_id",true) and FileAccess.file_exists(path))
	var other:=Profile.new(path);other.load_local()
	check("new reader has saved preference and defaults for other two",other.selected()=={Profile.NO_DASH:true,Profile.THREE_HANDS:false,Profile.NO_WOUNDS:false})
	var copy:=other.selected();copy[Profile.NO_DASH]=false
	check("copy only choice, mutation does not change original",other.selected()[Profile.NO_DASH])
	check("invalid synthetic terminal outcomes rejected",not other.record_terminal("HUNT",{Profile.NO_DASH:"completed"}) and not other.record_terminal("DEFEAT",{Profile.NO_DASH:"completed"}) and not other.record_terminal("VICTORY",{}))
	check("valid terminal value serialization fixture",other.record_terminal("DEFEAT",{Profile.NO_DASH:"failed",Profile.THREE_HANDS:"completed"}))
	var before:=FileAccess.get_sha256(path)
	check("same terminal value is idempotent on disk",other.record_terminal("DEFEAT",{Profile.NO_DASH:"failed",Profile.THREE_HANDS:"completed"}) and FileAccess.get_sha256(path)==before)
	check("later preference choice preserves previous result",other.choose(Profile.NO_WOUNDS,true) and other.last_result().results[Profile.THREE_HANDS]=="completed")
	var last_before:=other.last_result();var c:=other.last_result();c.results[Profile.THREE_HANDS]="failed"
	check("last result readout copy-only",other.last_result()==last_before)
	var stale:=Profile.new(path);stale.load_local()
	check("first concurrent writer may update",other.choose(Profile.THREE_HANDS,true))
	before=FileAccess.get_sha256(path)
	check("stale writer cannot overwrite latest choice",not stale.choose(Profile.NO_DASH,false) and FileAccess.get_sha256(path)==before)
	# Valid earlier backup may restore corrupted primary, with unknown bytes kept.
	_write(path,"bad profile bytes")
	var recovered:=Profile.new(path);recovered.load_local()
	check("verified good earlier backup restored; prior valid result remains",not recovered.read_only and recovered.last_result()==last_before and FileAccess.file_exists(path+".corrupt"))
	var future:="user://personal_trials_test_future_%d.json"%OS.get_process_id()
	_write(future,'{"version":2,"selected":{},"last":{},"new_feature":true}')
	var future_hash:=FileAccess.get_sha256(future);var guard:=Profile.new(future);guard.load_local()
	check("future profile is read-only and never downgraded",guard.read_only and not guard.choose(Profile.NO_DASH,true) and not guard.record_terminal("VICTORY",{Profile.NO_DASH:"completed"}) and FileAccess.get_sha256(future)==future_hash)
	var invalid:="user://personal_trials_test_invalid_%d.json"%OS.get_process_id()
	_write(invalid,'{"version":1,"selected":{"no_dash":"true","three_hand_offerings":false,"no_wounds":false},"last":{}}')
	var invalid_hash:=FileAccess.get_sha256(invalid);var blocked:=Profile.new(invalid);blocked.load_local()
	check("malformed known schema not reinterpreted as preference, bytes kept",blocked.read_only and not blocked.choose(Profile.NO_DASH,true) and FileAccess.get_sha256(invalid)==invalid_hash)
	for file in [path,future,invalid]:
		for suffix in SafeFile.SUFFIXES+[".corrupt"]:
			if FileAccess.file_exists(file+suffix):DirAccess.remove_absolute(file+suffix)
	print("checks: %d    failures: %d"%[checks,failures]);print("RESULT: ","ALL PASS" if failures==0 else "FAILURES PRESENT")
	TestExit.quit(get_tree(),0 if failures==0 else 1)
