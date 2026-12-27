class_name HistoryRecoveryJourneyTree
extends "res://tests/run_history_journey.gd"
## Real ordinary history writer plus 074 recovery. Only deliberate file
## corruption/future fixtures are synthetic; every record is an accepted
## terminal LevelFlow snapshot from a real actor's Health wound.
const RECOVERY_PATH := "user://run_history_test_recovery_074.json"

func _overwrite(path: String, raw: String) -> void:
	var file:=FileAccess.open(path,FileAccess.WRITE)
	file.store_string(raw)
	file.flush()
	file.close()

func _journey() -> void:
	if not expect(_isolated(),"real ordinary F5 recovery isolated profile"):return
	requested_language="en"
	language=root.get_node("Language")
	language.choose(requested_language)
	run_state=root.get_node("RunState")
	access=root.get_node("Accessibility")
	world=root.get_node("World")
	events=root.get_node("Events")
	profile_type=load("res://scripts/history/run_history_profile.gd")
	snapshot_type=load("res://scripts/level/run_recap_snapshot.gd")
	catreg=load("res://scripts/cat/cat_registry.gd")
	enemyreg=load("res://scripts/enemy/enemy_registry.gd")
	root.size=Vector2i(850,480)
	if not await _start(RECOVERY_PATH):return
	await _quiet()
	if not await _terminal_death():return
	var rows:Array=recorder.profile.rows()
	if not expect(recorder.saved==1 and rows.size()==1 and _equal_row(rows[0],game.flow.terminal_snapshot(),1),"first real completed run writes exact V1 history row"):return
	var first:Dictionary=rows[0].duplicate(true)
	var first_bytes:=FileAccess.get_file_as_string(RECOVERY_PATH)
	if not await _reopen(RECOVERY_PATH):return
	await _quiet()
	if not await _terminal_death():return
	rows=recorder.profile.rows()
	if not expect(recorder.saved==1 and rows.size()==2 and _equal_row(rows[0],game.flow.terminal_snapshot(),2) and rows[1]==first and FileAccess.get_file_as_string(RECOVERY_PATH+".bak")==first_bytes,"second actual completion stores distinct row and exact previous good history backup"):return
	var damaged:="{ interrupted history checkpoint"
	_overwrite(RECOVERY_PATH,damaged)
	if not await _reopen(RECOVERY_PATH):return
	if not expect(recorder.saved==0 and recorder.profile.rows()==[first] and not recorder.profile.read_only and FileAccess.get_file_as_string(RECOVERY_PATH)==first_bytes and FileAccess.get_file_as_string(RECOVERY_PATH+".bak")==first_bytes and FileAccess.get_file_as_string(RECOVERY_PATH+".corrupt")==damaged,"real R/new F5 scene restores exactly actual previous committed row, quarantines corruption, never resubmits lost terminal"):return
	var page:=await _open_page()
	if page==null:return
	var digest:=FileAccess.get_sha256(RECOVERY_PATH)
	if not expect(page.displayed_records()==[first] and page.selected_record()==first and page.next.disabled,"open actual history shows only recovered genuine record"):return
	if not await _close_page():return
	if not expect(FileAccess.get_file_as_string(RECOVERY_PATH)==first_bytes and FileAccess.get_sha256(RECOVERY_PATH)==digest,"browsing recovered current creates no further writes"):return
	await _quiet()
	if not await _terminal_death():return
	rows=recorder.profile.rows()
	if not expect(recorder.saved==1 and rows.size()==2 and _equal_row(rows[0],game.flow.terminal_snapshot(),2) and rows[1]==first and FileAccess.get_file_as_string(RECOVERY_PATH+".bak")==first_bytes,"next actual completion after recovery resumes prior ordinal, no synthetic or duplicated run"):return
	var new_row:Dictionary=rows[0].duplicate(true)
	var new_bytes:=FileAccess.get_file_as_string(RECOVERY_PATH)
	if not await _reopen(RECOVERY_PATH):return
	if not expect(recorder.saved==0 and recorder.profile.rows()==[new_row,first] and FileAccess.get_file_as_string(RECOVERY_PATH)==new_bytes,"actual R reload preserves both recovered and newly accepted rows without re-submit"):return
	var future:='{"version":99,"opaque":{"future":true},"results":["new format"]}'
	var good_backup:=FileAccess.get_file_as_string(RECOVERY_PATH+".bak")
	_overwrite(RECOVERY_PATH,future)
	if not await _reopen(RECOVERY_PATH):return
	if not expect(recorder.profile.read_only and recorder.profile.rows().is_empty(),"unknown future primary remains opaque instead of downgrading previous history"):return
	await _quiet()
	if not await _terminal_death():return
	if not expect(recorder.saved==0 and recorder.profile.rows().is_empty() and FileAccess.get_file_as_string(RECOVERY_PATH)==future and FileAccess.get_file_as_string(RECOVERY_PATH+".bak")==good_backup and not FileAccess.file_exists("user://run_history.json"),"even actual accepted terminal cannot overwrite future history or its prior good backup"):return
	print("checks: %d    failures: 0\nRESULT: ALL PASS (history-recovery)"%checks)
	quit(0)
