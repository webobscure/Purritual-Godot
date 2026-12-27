extends Node
const Profile:=preload("res://scripts/ui/grimoire_cover_profile.gd")
const SafeFile:=preload("res://scripts/core/safe_profile_file.gd")
const HAND:="three_hand_offerings"
var checks:=0
var failures:=0
func check(label:String,ok:bool)->void:
	checks+=1
	if not ok:failures+=1
	print("[PASS] " if ok else "[FAIL] ",label)
func write_file(path:String,bytes:String)->void:
	var f:=FileAccess.open(path,FileAccess.WRITE);f.store_string(bytes);f.close()
func clean(path:String)->void:
	for suffix in SafeFile.SUFFIXES+[".corrupt"]:
		if FileAccess.file_exists(path+suffix):DirAccess.remove_absolute(path+suffix)
func _ready()->void:
	var path:="user://grimoire_cover_test_unit_%d.json"%OS.get_process_id()
	clean(path)
	var cover:=Profile.new(path)
	check("unloaded model cannot persist any selection or eligibility",not cover.choose(Profile.ORIGINAL) and not cover.unlock_from_last({}))
	cover.load_local()
	check("existing player with no new profile has original cover, no sidecar created",cover.loaded and not cover.read_only and not cover.is_unlocked() and cover.selected()==Profile.ORIGINAL and not FileAccess.file_exists(path))
	check("locked or unknown style rejected, original no-op without write",not cover.choose(Profile.MOONBOUND) and not cover.choose("other") and cover.choose(Profile.ORIGINAL) and not FileAccess.file_exists(path))
	for invalid in [{},{"outcome":"HUNT","results":{HAND:"completed"}},{"outcome":"DEFEAT","results":{HAND:"failed"}},{"outcome":"DEFEAT","results":{HAND:"completed","no_dash":"completed"}},{"outcome":"VICTORY","results":{"no_dash":"completed"}},{"outcome":"VICTORY","results":{HAND:true}},{"outcome":"VICTORY","results":{HAND:"completed","unreleased":"completed"}},{"outcome":"VICTORY","results":{HAND:"completed"},"injected":true}]:
		check("invalid, active, unrelated or failed terminal value cannot unlock",not cover.unlock_from_last(invalid) and not FileAccess.file_exists(path))
	var terminal:={"outcome":"DEFEAT","results":{HAND:"completed","no_wounds":"failed"}}
	check("validated terminal value fixture unlocks permanently but does not select",cover.unlock_from_last(terminal) and cover.is_unlocked() and cover.selected()==Profile.ORIGINAL and FileAccess.file_exists(path))
	var before:=FileAccess.get_file_as_string(path)
	check("admissible victory and defeat proof shape, live state never enough",Profile.completed_hand_trial({"outcome":"VICTORY","results":{HAND:"completed","no_dash":"completed"}}) and not Profile.completed_hand_trial({"outcome":"HUNT","results":{HAND:"completed"}}))
	check("duplicate proof and later failed result cannot mutate unlocked bytes",cover.unlock_from_last(terminal) and cover.unlock_from_last({"outcome":"DEFEAT","results":{HAND:"failed"}}) and FileAccess.get_file_as_string(path)==before)
	check("only explicit selected style changes a cosmetic preference",cover.choose(Profile.MOONBOUND) and cover.selected()==Profile.MOONBOUND and FileAccess.get_file_as_string(path+".bak")==before)
	var fresh:=Profile.new(path);fresh.load_local()
	check("fresh load retains unlocked selected cosmetic independent of last result",fresh.is_unlocked() and fresh.selected()==Profile.MOONBOUND)
	check("toggle off preserves permanent eligibility",fresh.choose(Profile.ORIGINAL) and fresh.is_unlocked() and fresh.selected()==Profile.ORIGINAL)
	var switched:=Profile.new(path);switched.load_local()
	check("restart after explicit off stays original and eligible",switched.is_unlocked() and switched.selected()==Profile.ORIGINAL)
	var known:={"version":1,"unlocked":true,"selected":"original","extra":{"keep":"seven"}}
	clean(path);write_file(path,JSON.stringify(known))
	var opaque:=Profile.new(path);opaque.load_local()
	check("same-version unknown field survives choice",opaque.choose(Profile.MOONBOUND) and JSON.parse_string(FileAccess.get_file_as_string(path)).extra==known.extra)
	var valid_original:=FileAccess.get_file_as_string(path+".bak")
	write_file(path,"corrupt primary")
	var repaired:=Profile.new(path);repaired.load_local()
	check("valid previous backup restores original chosen style, unknown fields and unlock",repaired.is_unlocked() and repaired.selected()==Profile.ORIGINAL and FileAccess.get_file_as_string(path)==valid_original and FileAccess.get_file_as_string(path+".corrupt")=="corrupt primary")
	for bad in [{"version":1,"unlocked":false,"selected":"moonbound"},{"version":1,"unlocked":"true","selected":"original"},{"version":1,"unlocked":true,"selected":"unreleased"},{"version":1,"selected":"original"}]:
		clean(path);var bytes:=JSON.stringify(bad);write_file(path,bytes)
		var invalid_profile:=Profile.new(path);invalid_profile.load_local()
		check("malformed known schema fails closed and never grants or replaces",invalid_profile.read_only and not invalid_profile.is_unlocked() and invalid_profile.selected()==Profile.ORIGINAL and not invalid_profile.unlock_from_last(terminal) and not invalid_profile.choose(Profile.MOONBOUND) and FileAccess.get_file_as_string(path)==bytes)
	var future:='{"version":2,"unlocked":true,"selected":"other","new_field":true}'
	for suffix in SafeFile.SUFFIXES:
		clean(path)
		if suffix!="":write_file(path,valid_original)
		write_file(path+suffix,future)
		var guard:=Profile.new(path);guard.load_local()
		check("future file %s protected, original presentation and no eligibility write"%suffix,guard.read_only and not guard.is_unlocked() and guard.selected()==Profile.ORIGINAL and not guard.choose(Profile.MOONBOUND) and not guard.unlock_from_last(terminal) and FileAccess.get_file_as_string(path+suffix)==future)
	clean(path);write_file(path,"a".repeat(Profile.CAP+1))
	var oversized:=Profile.new(path);oversized.load_local()
	check("oversized profile protected from silent replacement",oversized.read_only and not oversized.unlock_from_last(terminal) and FileAccess.get_file_as_string(path).length()==Profile.CAP+1)
	clean(path);write_file(path,valid_original)
	var stale:=Profile.new(path);stale.load_local()
	write_file(path,future)
	check("external future replacement between load and choice remains byte intact",not stale.choose(Profile.MOONBOUND) and FileAccess.get_file_as_string(path)==future and stale.selected()==Profile.ORIGINAL)
	clean(path)
	print("checks: %d    failures: %d"%[checks,failures]);print("RESULT: ","ALL PASS" if failures==0 else "FAILURES PRESENT")
	TestExit.quit(get_tree(),0 if failures==0 else 1)
