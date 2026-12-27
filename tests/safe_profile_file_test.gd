extends Node
## Deterministic local file transaction checks on test-only paths. Runtime
## settings and history owners exercise the same helper separately in F5.
const SafeFile := preload("res://scripts/core/safe_profile_file.gd")
const PATH := "user://profile_safe_test_074.json"
const CFG := "user://profile_safe_test_074.cfg"
const CAP := 2048
var checks:=0
var failures:=0

func check(label: String, yes: bool, detail := "") -> void:
	checks+=1
	if not yes:failures+=1
	print("[%s] %s%s"%["PASS" if yes else "FAIL",label,"   "+detail if not detail.is_empty() else ""])
func _json(text: String)->Dictionary:return SafeFile.decode_json(text,1)
func _cfg(text: String)->Dictionary:return SafeFile.decode_config(text,1)
func _clear(path: String)->void:
	for suffix in SafeFile.SUFFIXES+[".corrupt",".corrupt.1",".corrupt.2",".bak.corrupt"]:
		if FileAccess.file_exists(path+suffix):DirAccess.remove_absolute(path+suffix)
		if DirAccess.dir_exists_absolute(path+suffix):DirAccess.remove_absolute(path+suffix)
func _write(path: String,text: String)->void:
	var f:=FileAccess.open(path,FileAccess.WRITE)
	f.store_string(text);f.flush();f.close()
func _bytes(path: String,raw: PackedByteArray)->void:
	var f:=FileAccess.open(path,FileAccess.WRITE)
	f.store_buffer(raw);f.flush();f.close()

func _ready()->void:
	_clear(PATH);_clear(CFG)
	var initial:="{\"version\":1,\"choice\":37,\"opaque\":{\"keep\":[true,4]}}\n"
	var second:="{\"version\":1,\"choice\":52,\"opaque\":{\"keep\":[true,4]}}\n"
	var third:="{\"version\":1,\"choice\":64,\"opaque\":{\"keep\":[true,4]}}\n"
	var loaded:=SafeFile.load_file(PATH,CAP,_json)
	check("fresh path loads no data and performs no write",not loaded.read_only and loaded.data==null and not FileAccess.file_exists(PATH))
	var saved:=SafeFile.commit(PATH,initial,CAP,_json,loaded.sha)
	check("verified first commit creates current, no fictitious backup",saved.error==OK and FileAccess.get_file_as_string(PATH)==initial and not FileAccess.file_exists(PATH+".bak") and not FileAccess.file_exists(PATH+".new"),error_string(saved.error))
	loaded=SafeFile.load_file(PATH,CAP,_json)
	saved=SafeFile.commit(PATH,second,CAP,_json,loaded.sha)
	check("actual second commit keeps exact previous valid bytes as backup",saved.error==OK and FileAccess.get_file_as_string(PATH)==second and FileAccess.get_file_as_string(PATH+".bak")==initial and not FileAccess.file_exists(PATH+".bak.new"),error_string(saved.error))
	var damaged:=PackedByteArray([0xff,0x7b,0x2a,0x13])
	_bytes(PATH,damaged)
	loaded=SafeFile.load_file(PATH,CAP,_json)
	check("corrupt non-UTF8 primary restores exact good backup and quarantines original",loaded.recovered and not loaded.read_only and loaded.data.choice==37 and FileAccess.get_file_as_string(PATH)==initial and FileAccess.get_file_as_string(PATH+".bak")==initial and FileAccess.get_file_as_bytes(PATH+".corrupt")==damaged,error_string(loaded.error))
	saved=SafeFile.commit(PATH,third,CAP,_json,loaded.sha)
	check("restored profile remains writable; opaque data and good previous backup survive",saved.error==OK and JSON.parse_string(FileAccess.get_file_as_string(PATH)).opaque.keep==[true,4.] and FileAccess.get_file_as_string(PATH+".bak")==initial)
	_write(PATH,"{ bad next")
	loaded=SafeFile.load_file(PATH,CAP,_json)
	check("second recovery preserves earlier quarantine instead of overwriting",loaded.recovered and FileAccess.get_file_as_bytes(PATH+".corrupt")==damaged and FileAccess.get_file_as_string(PATH+".corrupt.1")=="{ bad next" and FileAccess.get_file_as_string(PATH)==initial)
	var future:="{\"version\":99,\"unknown\":[3,4]}\n"
	_write(PATH,future)
	loaded=SafeFile.load_file(PATH,CAP,_json)
	check("future primary never restored over supported old backup",loaded.read_only and loaded.data==null and FileAccess.get_file_as_string(PATH)==future and SafeFile.commit(PATH,third,CAP,_json,loaded.sha).error==ERR_UNAVAILABLE and FileAccess.get_file_as_string(PATH+".bak")==initial)
	_write(PATH,second);_write(PATH+".tmp",future)
	loaded=SafeFile.load_file(PATH,CAP,_json)
	check("future staging copy also stays protected, current readable but immutable",loaded.read_only and loaded.data.choice==52 and SafeFile.commit(PATH,third,CAP,_json,loaded.sha).error==ERR_UNAVAILABLE and FileAccess.get_file_as_string(PATH)==second and FileAccess.get_file_as_string(PATH+".tmp")==future)
	DirAccess.remove_absolute(PATH+".tmp")
	var oversized:="x".repeat(CAP+1)
	_write(PATH,oversized)
	loaded=SafeFile.load_file(PATH,CAP,_json)
	check("oversized primary never read, replaced or quarantined over backup",loaded.read_only and loaded.data==null and FileAccess.get_file_as_string(PATH)==oversized and FileAccess.get_file_as_string(PATH+".bak")==initial)
	_write(PATH,second);loaded=SafeFile.load_file(PATH,CAP,_json)
	_write(PATH,third)
	check("external writer digest conflict refuses stale save before modifying backup/current",SafeFile.commit(PATH,initial,CAP,_json,loaded.sha).error==ERR_BUSY and FileAccess.get_file_as_string(PATH)==third and FileAccess.get_file_as_string(PATH+".bak")==initial)
	DirAccess.remove_absolute(PATH)
	loaded=SafeFile.load_file(PATH,CAP,_json)
	check("missing current after interrupted commit restores exact known backup",loaded.recovered and not loaded.read_only and FileAccess.get_file_as_string(PATH)==initial and FileAccess.get_file_as_string(PATH+".bak")==initial)
	# History-like ordered staging preference: valid newer staged copy rather
	# than older backup, still don't overwrite the old valid backup.
	_write(PATH+".tmp",third);_write(PATH,"{corrupt again")
	loaded=SafeFile.load_file(PATH,CAP,_json,true,[".tmp",".bak"])
	check("explicit history fallback order restores verified stage, preserving old backup",loaded.recovered and loaded.data.choice==64 and FileAccess.get_file_as_string(PATH)==third and FileAccess.get_file_as_string(PATH+".bak")==initial and FileAccess.get_file_as_string(PATH+".corrupt.2")=="{corrupt again")
	_clear(PATH);_write(PATH,"{only copy is damaged")
	loaded=SafeFile.load_file(PATH,CAP,_json)
	check("corrupt only copy is read-only and not overwritten by defaults",loaded.read_only and loaded.data==null and SafeFile.commit(PATH,initial,CAP,_json,loaded.sha).error==ERR_FILE_CORRUPT and FileAccess.get_file_as_string(PATH)=="{only copy is damaged")
	_clear(PATH);DirAccess.make_dir_absolute(PATH+".new")
	loaded=SafeFile.load_file(PATH,CAP,_json)
	check("blocked staging name prevents writing new profile",loaded.read_only and SafeFile.commit(PATH,initial,CAP,_json,loaded.sha).error==ERR_UNAVAILABLE and not FileAccess.file_exists(PATH) and DirAccess.dir_exists_absolute(PATH+".new"))
	_clear(PATH)
	var legacy:="[interface]\nlanguage=\"ru\"\n[opaque]\nkeep=\"old section\"\n"
	_write(CFG,legacy)
	loaded=SafeFile.load_file(CFG,CAP,_cfg)
	check("unversioned legacy cfg reads without rewrite",not loaded.read_only and loaded.data.get_value("interface","language")=="ru" and FileAccess.get_file_as_string(CFG)==legacy)
	var cfg:ConfigFile=loaded.data
	cfg.set_value("profile","version",1);cfg.set_value("interface","language","en")
	saved=SafeFile.commit(CFG,cfg.encode_to_text(),CAP,_cfg,loaded.sha)
	loaded=SafeFile.load_file(CFG,CAP,_cfg)
	check("explicit cfg change adds V1, preserves old section and exact legacy backup",saved.error==OK and loaded.data.get_value("profile","version")==1 and loaded.data.get_value("interface","language")=="en" and loaded.data.get_value("opaque","keep")=="old section" and FileAccess.get_file_as_string(CFG+".bak")==legacy)
	_bytes(CFG,damaged);loaded=SafeFile.load_file(CFG,CAP,_cfg)
	check("corrupt migrated cfg restores exact unversioned backup without dropping sections",loaded.recovered and loaded.data.get_value("interface","language")=="ru" and FileAccess.get_file_as_string(CFG)==legacy and FileAccess.get_file_as_bytes(CFG+".corrupt")==damaged)
	var future_cfg:="[profile]\nversion=99\n[interface]\nlanguage=\"xx\"\n[opaque]\nkeep=true\n"
	_write(CFG,future_cfg);loaded=SafeFile.load_file(CFG,CAP,_cfg)
	check("unknown future cfg remains byte-identical despite supported backup",loaded.read_only and loaded.data==null and SafeFile.commit(CFG,cfg.encode_to_text(),CAP,_cfg,loaded.sha).error==ERR_UNAVAILABLE and FileAccess.get_file_as_string(CFG)==future_cfg)
	_clear(PATH);_clear(CFG)
	print("checks: %d    failures: %d\nRESULT: %s"%[checks,failures,"ALL PASS" if failures==0 else "FAILURES PRESENT"])
	TestExit.quit(get_tree(),0 if failures==0 else 1)
