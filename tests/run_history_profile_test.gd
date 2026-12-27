extends Node
## Deterministic isolated storage proof. No actual player history file or
## bestiary profile is read or modified, no synthetic terminal event.
const Profile := preload("res://scripts/history/run_history_profile.gd")
const Snapshot := preload("res://scripts/level/run_recap_snapshot.gd")
const Bestiary := preload("res://scripts/bestiary/profile.gd")
const Catalog := preload("res://scripts/bestiary/catalog.gd")
const PATH := "user://run_history_test_profile_073.json"
const ARCHIVE := "user://bestiary_test_history_073.json"
var checks:=0
var failures:=0

func check(label:String,ok:bool,detail:Variant="") -> void:
	checks+=1
	if not ok:failures+=1
	print("[PASS] " if ok else "[FAIL] ",label," ",detail)

func sample(i: int) -> Snapshot:
	var s:=Snapshot.new()
	s.outcome=&"VICTORY" if i%2==0 else &"DEFEAT"
	s.elapsed_ms=i*1203
	s.district_id=&"swamp" if i%2==0 else &"forest"
	s.offerings=i;s.manual_deliveries=i-1
	s.boss_id=&"lunar_guardian" if i%2==0 else &""
	# Explicit supplied seed beyond binary64 integer precision, repeated on
	# two separate runs. Store exact decimal, never dedupe by route seed.
	s.run_seed=9007199254740993 if i in [3,4] else 42
	s.run_mode=RunState.Mode.RUN
	s.last_attacker=&"lunar_guardian" if i%2==0 else &"shadow_creature"
	s.last_wound=&"lunar_arc" if i%2==0 else &"melee"
	s.report_line="PURRITUAL version=source-unversioned seed=%d mode=RUN district=%s phase=%s"%[s.run_seed,s.district_id,s.outcome]
	return s

func _clear(path: String) -> void:
	for suffix in ["",".tmp",".next",".new",".repair",".bak.new",".bak",".corrupt",".corrupt.1"]:
		if FileAccess.file_exists(path+suffix):DirAccess.remove_absolute(path+suffix)
func _write(path: String,s: String) -> void:
	var f:=FileAccess.open(path,FileAccess.WRITE);f.store_string(s);f.flush();f.close()

func _ready() -> void:
	_clear(PATH);_clear(ARCHIVE)
	var archive:=Bestiary.new(ARCHIVE);archive.stamp("cat/normal_cat",Catalog.OFFERED)
	check("separate original V1 bestiary writes normal fact before history",archive.flush()==OK)
	var archive_digest:=FileAccess.get_sha256(ARCHIVE)
	var h:=Profile.new(PATH);h.load_local()
	check("fresh missing sidecar loads empty without writing",h.rows().is_empty() and not FileAccess.file_exists(PATH) and not h.read_only and h.flush()==OK and not FileAccess.file_exists(PATH))
	var first_bytes: String=""
	var all_ok:=true
	for i in range(1,12):
		var s:=sample(i)
		all_ok=all_ok and h.append_snapshot(s) and h.flush()==OK
		if i==1:first_bytes=FileAccess.get_file_as_string(PATH)
		if i==2:check("second durable commit keeps exact previous valid bytes as backup",FileAccess.get_file_as_string(PATH+".bak")==first_bytes)
		# Mutating the original RefCounted snapshot after the accepted append
		# cannot rewrite the actual stored/detached history row.
		s.offerings=999;s.run_seed=0;s.report_line="invalid"
		all_ok=all_ok and h.rows()[0].offerings==i and h.rows().size()==mini(i,10)
	check("11 deterministic committed results each persist and cap at ten",all_ok)
	var rows:=h.rows();var ordinals:Array=[]
	for row in rows:ordinals.append(row.ordinal)
	check("oldest exact ordinal evicted, newest first 11..2",ordinals==[11,10,9,8,7,6,5,4,3,2],ordinals)
	check("two separate equal-seed runs preserved and exact decimal >2^53",rows[7].ordinal==4 and rows[8].ordinal==3 and rows[7].run_seed=="9007199254740993" and rows[8].run_seed==rows[7].run_seed)
	check("actual recap scalars retained without translation",rows[0].outcome=="DEFEAT" and rows[0].elapsed_ms==13233 and rows[0].district_id=="forest" and rows[0].offerings==11 and rows[0].manual_deliveries==10 and rows[0].boss_id=="" and rows[0].run_mode==1 and rows[0].last_attacker=="shadow_creature" and rows[0].last_wound=="melee" and rows[0].report_line.ends_with("phase=DEFEAT"),rows[0])
	rows[0].outcome="VICTORY";rows[0].offerings=999;rows.clear()
	check("mutating returned array/row cannot modify profile",h.rows().size()==10 and h.rows()[0].outcome=="DEFEAT" and h.rows()[0].offerings==11)
	var bytes:=FileAccess.get_file_as_string(PATH);var backup_bytes:=FileAccess.get_file_as_string(PATH+".bak")
	var reopened:=Profile.new(PATH);reopened.load_local()
	check("exact V1 file reload preserves all ten and same stable order, no clean flush rewrite",reopened.rows()==h.rows() and reopened.flush()==OK and FileAccess.get_file_as_string(PATH)==bytes)
	var data=JSON.parse_string(bytes)
	check("disk has version1, next ordinal12, chronological 2..11 and string seed",data.version==1 and data.next_ordinal==12 and data.results[0].ordinal==2 and data.results[-1].ordinal==11 and data.results[1].run_seed is String)
	var bad:=sample(12);bad.run_mode=RunState.Mode.PRACTICE
	check("reject practice and malformed values, unchanged valid history",not reopened.append_snapshot(bad))
	bad=sample(12);bad.outcome=&"HUNT"
	check("reject nonterminal outcome",not reopened.append_snapshot(bad))
	bad=sample(12);bad.manual_deliveries=50
	check("reject impossible manual count",not reopened.append_snapshot(bad) and reopened.flush()==OK and FileAccess.get_file_as_string(PATH)==bytes)
	# 074 restores the exact known-good prior copy and retains every byte
	# of the corrupt current in a distinct quarantine. Future stays immutable.
	var damaged: String="{ broken journal"
	_write(PATH,damaged);reopened.load_local()
	check("corrupt primary restored from exact previous good history, both backup and original corrupt bytes preserved",not reopened.read_only and reopened.rows().size()==10 and reopened.rows()[0].ordinal==10 and FileAccess.get_file_as_string(PATH)==backup_bytes and FileAccess.get_file_as_string(PATH+".corrupt")==damaged and FileAccess.get_file_as_string(PATH+".bak")==backup_bytes)
	check("recovered history resumes from its actual prior ordinal, no fake lost row",reopened.append_snapshot(sample(12)) and reopened.flush()==OK and reopened.rows()[0].ordinal==11 and reopened.rows()[0].elapsed_ms==12*1203)
	var future: String='{"version":99,"results":["new schema"],"opaque":{"keep":true}}'
	_write(PATH,future);reopened.load_local()
	check("unknown future file is never downgraded or written",reopened.read_only and reopened.rows().is_empty() and not reopened.append_snapshot(sample(12)) and reopened.flush()==ERR_UNAVAILABLE and FileAccess.get_file_as_string(PATH)==future)
	# Restore the known validated bytes; then emulate two independent game
	# instances loading the same version before one finishes a new run.
	_write(PATH,bytes);reopened.load_local();var other:=Profile.new(PATH);other.load_local()
	check("next real local append continues ordinal after cap",other.append_snapshot(sample(12)) and other.flush()==OK and other.rows()[0].ordinal==12)
	var newer:=FileAccess.get_file_as_string(PATH)
	check("concurrent stale writer does not overwrite the other result",reopened.append_snapshot(sample(13)) and reopened.flush()==ERR_BUSY and reopened.read_only and FileAccess.get_file_as_string(PATH)==newer)
	# Missing current during an interrupted save: recover the prior exact
	# validated copy instead of treating defaults as the new archive.
	var previous_good:=FileAccess.get_file_as_string(PATH+".bak")
	DirAccess.remove_absolute(PATH);var recovery:=Profile.new(PATH);recovery.load_local()
	check("missing current restored from previous exact valid backup",not recovery.read_only and recovery.rows().size()==10 and recovery.rows()[0].ordinal==11 and FileAccess.get_file_as_string(PATH)==previous_good and FileAccess.get_file_as_string(PATH+".bak")==previous_good)
	_write(PATH+".tmp",newer);_write(PATH,"{second corrupt history")
	recovery.load_local()
	check("newest verified interrupted stage restored instead of older backup",not recovery.read_only and recovery.rows()[0].ordinal==12 and FileAccess.get_file_as_string(PATH)==newer and FileAccess.get_file_as_string(PATH+".bak")==previous_good and FileAccess.get_file_as_string(PATH+".corrupt.1")=="{second corrupt history")
	# After recovery and another real completion the previous stage may be
	# older than the new backup; choose the greatest validated ordinal.
	check("actual completion after recovered stage remains writable",recovery.append_snapshot(sample(13)) and recovery.flush()==OK and recovery.rows()[0].ordinal==13)
	var backup_newest:=FileAccess.get_file_as_string(PATH+".bak")
	_write(PATH+".tmp",previous_good);DirAccess.remove_absolute(PATH)
	recovery.load_local()
	check("stale valid stage cannot displace a higher-ordinal previous backup",not recovery.read_only and recovery.rows()[0].ordinal==12 and FileAccess.get_file_as_string(PATH)==backup_newest)
	_write(PATH+".tmp",future);recovery.load_local()
	check("future sidecar prevents any write while known current remains readable",recovery.read_only and recovery.rows()[0].ordinal==12 and not recovery.append_snapshot(sample(13)) and recovery.flush()==ERR_UNAVAILABLE and FileAccess.get_file_as_string(PATH+".tmp")==future and FileAccess.get_file_as_string(PATH)==backup_newest)
	check("separate bestiary V1 file stays untouched across every history operation",FileAccess.get_sha256(ARCHIVE)==archive_digest)
	_clear(PATH);_clear(ARCHIVE)
	print("checks: %d    failures: %d\nRESULT: %s"%[checks,failures,"ALL PASS" if failures==0 else "FAILURES PRESENT"])
	TestExit.quit(get_tree(),0 if failures==0 else 1)
