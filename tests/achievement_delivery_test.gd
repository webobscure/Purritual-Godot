extends Node
## Deterministic isolated storage, retry, crash-window and compatibility proof.
## No SDK/network calls or writes to player files. Archive fixture separately
## tests the durability boundary, while real F5 proves gameplay authority.
const Outbox := preload("res://scripts/achievements/delivery_queue.gd")
const Preview := preload("res://scripts/achievements/local_preview_adapter.gd")
const Adapter := preload("res://scripts/achievements/delivery_adapter.gd")
const Ids := preload("res://scripts/achievements/achievement_ids.gd")
const SafeFile := preload("res://scripts/core/safe_profile_file.gd")
const Observer := preload("res://scripts/achievements/delivery_observer.gd")
const Profile := preload("res://scripts/bestiary/profile.gd")
const Catalog := preload("res://scripts/bestiary/catalog.gd")
const BASE := "user://achievement_delivery_test_078"
var Q := BASE + "_%d.queue.json" % OS.get_process_id()
var S := BASE + "_%d.sink.json" % OS.get_process_id()
var allow := true
const A := "FIELD_ARCHIVIST_V1"
const B := "FIELD_GODFALL_V1"
const C := "FIELD_PANTHEON_SEEN_V2"
const D := "FIELD_PANTHEON_DEFEATED_V2"
const E := "FIELD_FOUR_DISTRICTS_VISITED_V2"
var checks:=0
var failures:=0

class FaultPreview extends Preview:
	var attempts := PackedStringArray()
	var fail := 0
	var obstruct_ack_path := ""
	func deliver(name: String) -> Error:
		attempts.append(name)
		if fail>0:
			fail-=1
			return ERR_UNAVAILABLE
		var e:=super.deliver(name)
		if e==OK and not obstruct_ack_path.is_empty():
			DirAccess.make_dir_absolute(obstruct_ack_path)
			obstruct_ack_path=""
		return e

func check(label: String, ok: bool) -> void:
	checks+=1
	if not ok:failures+=1
	print("[PASS] " if ok else "[FAIL] ",label)

func _clear(path: String) -> void:
	for suffix in SafeFile.SUFFIXES + [".corrupt",".bak.corrupt",".corrupt.1"]:
		if FileAccess.file_exists(path+suffix) or DirAccess.dir_exists_absolute(path+suffix):
			DirAccess.remove_absolute(path+suffix)
func _write(path: String,text: String) -> void:
	var f:=FileAccess.open(path,FileAccess.WRITE);f.store_string(text);f.flush();f.close()
func _read(path: String) -> String:
	return FileAccess.get_file_as_string(path) if FileAccess.file_exists(path) else ""
func _reopen() -> Outbox:
	var q:=Outbox.new(Q);q.load_local();return q

func _genuine_fixture() -> bool:
	return allow

func _ready() -> void:
	_clear(Q);_clear(S)
	var had_default_queue:=FileAccess.file_exists(Outbox.PATH);var had_default_sink:=FileAccess.file_exists(Preview.PATH)
	var default_queue:=FileAccess.get_sha256(Outbox.PATH) if had_default_queue else ""
	var default_sink:=FileAccess.get_sha256(Preview.PATH) if had_default_sink else ""
	var q:=_reopen();var sink:=FaultPreview.new(S);sink.load_local()
	check("empty local outbox and preview load without making any file",q.pending().is_empty() and q.acknowledged().is_empty() and sink.accepted().is_empty() and not FileAccess.file_exists(Q) and not FileAccess.file_exists(S))
	check("base interface is unavailable, unknown achievement does not enqueue or unlock",Adapter.new().deliver(A)!=OK and q.reconcile(PackedStringArray(["STEAM_NOT_A_REAL_MILESTONE"]))==ERR_INVALID_PARAMETER and Preview.new(S).deliver("UNKNOWN")==ERR_INVALID_PARAMETER and not FileAccess.file_exists(Q) and not FileAccess.file_exists(S))
	check("reconcile duplicate earned inputs durably queues two stable keys once",q.reconcile(PackedStringArray([A,B,A]))==OK and q.pending()==PackedStringArray([A,B]) and q.acknowledged().is_empty())
	var bytes:=_read(Q)
	var stored:Dictionary=JSON.parse_string(bytes)
	check("queued receipt on disk before any adapter call and explicit local namespace",stored.backend==Preview.BACKEND and stored.pending==[A,B] and stored.acknowledged.is_empty() and sink.attempts.is_empty() and not FileAccess.file_exists(S))
	var exposed:=q.pending();exposed.clear()
	check("detached pending array and repeated reconciliation cannot mutate or rewrite",q.pending()==PackedStringArray([A,B]) and q.reconcile(PackedStringArray([A,B]))==OK and _read(Q)==bytes)
	check("wrong adapter namespace rejected without reading as Steam delivery",q.retry(Adapter.new())==ERR_INVALID_PARAMETER and _read(Q)==bytes and not FileAccess.file_exists(S))
	sink.fail=1
	check("transient offline error holds first and later pending IDs, no fake receipt",q.retry(sink)==ERR_UNAVAILABLE and sink.attempts==PackedStringArray([A]) and q.pending()==PackedStringArray([A,B]) and q.acknowledged().is_empty() and _read(Q)==bytes and not FileAccess.file_exists(S))
	q=_reopen();sink=FaultPreview.new(S)
	check("new process objects resume previous pending work in stable order",q.pending()==PackedStringArray([A,B]) and q.retry(sink)==OK and sink.attempts==PackedStringArray([A,B]) and q.pending().is_empty() and q.acknowledged()==PackedStringArray([A,B]) and sink.accepted()==PackedStringArray([A,B]))
	var accepted_bytes:=_read(S);var ack_bytes:=_read(Q)
	check("already accepted local name is idempotent and repeated archive callbacks do not rewrite",sink.deliver(A)==OK and _read(S)==accepted_bytes and q.reconcile(PackedStringArray([A,B,A]))==OK and q.retry(sink)==OK and _read(Q)==ack_bytes and sink.accepted().size()==2)
	check("sink receipts are separate from explicit pending/ack journal",JSON.parse_string(accepted_bytes).accepted==[A,B] and JSON.parse_string(ack_bytes).acknowledged==[A,B])
	check("a newly earned V2 name appends without revoking V1",q.reconcile(PackedStringArray([A,B,C]))==OK and q.pending()==PackedStringArray([C]) and q.acknowledged()==PackedStringArray([A,B]))
	bytes=_read(Q)
	sink.obstruct_ack_path=Q+".new"
	check("real sink accept followed by blocked outbox ack models the crash window",q.retry(sink)!=OK and q.pending()==PackedStringArray([C]) and q.acknowledged()==PackedStringArray([A,B]) and _read(Q)==bytes and sink.accepted()==PackedStringArray([A,B,C]))
	accepted_bytes=_read(S)
	DirAccess.remove_absolute(Q+".new")
	q=_reopen();sink=FaultPreview.new(S)
	check("restart replays exactly the already accepted ID and commits ack without duplicate sink write",q.retry(sink)==OK and sink.attempts==PackedStringArray([C]) and q.pending().is_empty() and q.acknowledged()==PackedStringArray([A,B,C]) and sink.accepted().size()==3 and _read(S)==accepted_bytes)
	ack_bytes=_read(Q)
	DirAccess.make_dir_absolute(Q+".new")
	var before_calls:=sink.attempts.size()
	check("queue write failure never attempts an unwritten new achievement",q.reconcile(PackedStringArray([D]))!=OK and q.pending().is_empty() and q.retry(sink)==OK and sink.attempts.size()==before_calls and _read(Q)==ack_bytes and _read(S)==accepted_bytes)
	DirAccess.remove_absolute(Q+".new")
	check("same real earned input can retry queue persistence later",q.reconcile(PackedStringArray([D]))==OK and q.pending()==PackedStringArray([D]))
	bytes=_read(Q)
	var future:='{"version":99,"opaque":{"future":true}}'
	_write(Q,future)
	before_calls=sink.attempts.size()
	check("future queue installed after load blocks adapter before attempt",q.retry(sink)!=OK and sink.attempts.size()==before_calls and _read(Q)==future and _read(S)==accepted_bytes)
	q=_reopen()
	check("newer queue is read-only and old backup cannot downgrade",q.read_only and q.reconcile(PackedStringArray([D]))!=OK and q.retry(sink)!=OK and _read(Q)==future)
	_write(Q,bytes);q=_reopen()
	_write(Q+".new",future)
	check("future staged queue copy also blocks delivery and remains exact",q.retry(sink)!=OK and sink.attempts.size()==before_calls and _read(Q+".new")==future and _read(Q)==bytes)
	DirAccess.remove_absolute(Q+".new")
	_write(S,future)
	check("future simulator receipt never acknowledges pending delivery",q.retry(sink)!=OK and q.pending()==PackedStringArray([D]) and _read(S)==future and _read(Q)==bytes)
	_write(S,accepted_bytes)
	q=_reopen();sink=FaultPreview.new(S)
	check("after protected sink restored, interrupted V2 delivery succeeds without loss",q.retry(sink)==OK and q.acknowledged()==PackedStringArray([A,B,C,D]) and sink.accepted()==PackedStringArray([A,B,C,D]))
	var q2:=_reopen();q=_reopen()
	check("independent writer commits final V2 key",q.reconcile(PackedStringArray([E]))==OK and q.pending()==PackedStringArray([E]))
	bytes=_read(Q)
	check("stale concurrent writer cannot overwrite newer queue",q2.reconcile(PackedStringArray([E]))==ERR_BUSY and q2.pending().is_empty() and _read(Q)==bytes)
	q2=_reopen();q=_reopen()
	check("first concurrent drainer acknowledges exactly once",q.retry(sink)==OK and q.acknowledged()==PackedStringArray([A,B,C,D,E]))
	accepted_bytes=_read(S);ack_bytes=_read(Q);before_calls=sink.attempts.size()
	check("stale pending drainer detects new durable digest before adapter retry",q2.retry(sink)==ERR_BUSY and sink.attempts.size()==before_calls and _read(S)==accepted_bytes and _read(Q)==ack_bytes)
	q=_reopen()
	check("all V1 and V2 acknowledged after restart; arrays are detached",q.acknowledged()==PackedStringArray([A,B,C,D,E]) and q.pending().is_empty())
	exposed=q.acknowledged();exposed.remove_at(0)
	check("mutating returned acknowledgement array cannot change durable receipt",q.acknowledged().size()==5 and _read(Q)==ack_bytes)
	# Malformed known schema is blocked rather than silently dropping a name.
	var wrong:=JSON.stringify({"version":1,"backend":Preview.BACKEND,"pending":["FUTURE_ID"],"acknowledged":[A]})
	_write(Q,wrong);q=_reopen()
	check("unknown newer-cohort name preserved; older executable fails closed",q.read_only and q.reconcile(PackedStringArray([D]))!=OK and _read(Q)==wrong)
	var duplicate:=JSON.stringify({"version":1,"backend":Preview.BACKEND,"pending":[A,A],"acknowledged":[]})
	_write(Q,duplicate);q=_reopen()
	check("malformed duplicate names do not enter retry queue",q.read_only and q.retry(sink)!=OK and _read(Q)==duplicate)
	var overlap:=JSON.stringify({"version":1,"backend":Preview.BACKEND,"pending":[A],"acknowledged":[A]})
	_write(Q,overlap);q=_reopen()
	check("an ID cannot appear in both durable pending and acknowledged",q.read_only and _read(Q)==overlap)
	var wrong_backend:=JSON.stringify({"version":1,"backend":"real_steam","pending":[],"acknowledged":[A]})
	_write(Q,wrong_backend);q=_reopen()
	check("different backend semantics cannot be silently reinterpreted",q.read_only and _read(Q)==wrong_backend)
	_write(Q,ack_bytes)
	var broken:="{ malformed queue"
	var backup:=_read(Q+".bak")
	_write(Q,broken);q=_reopen()
	check("verified recovery quarantines damaged primary and restores exact prior committed queue",not q.read_only and _read(Q)==backup and _read(Q+".bak")==backup and _read(Q+".corrupt")==broken)
	sink=FaultPreview.new(S)
	check("recovered old queue reconciles true earned set and replay leaves exact sink bytes",q.reconcile(PackedStringArray([A,B,C,D,E]))==OK and q.retry(sink)==OK and q.acknowledged().size()==5 and _read(S)==accepted_bytes)
	# Fill remaining original IDs: all seven stable names coexist, no v1 credit lost.
	check("all seven stable original/new names delivered exactly once",q.reconcile(PackedStringArray(Ids.NAMES))==OK and q.retry(sink)==OK and q.acknowledged().size()==Ids.NAMES.size() and sink.accepted().size()==Ids.NAMES.size())
	# Real Profile durable boundary on separate fixture; the missing parent
	# writes nothing until I/O is restored. No gameplay authorization is claimed.
	var archive_dir:=BASE+"_%d.archive_dir"%OS.get_process_id()
	var archive_path:=archive_dir+"/bestiary_test_archive.json"
	var q_path:=Q+".bridge";var s_path:=S+".bridge"
	var archive:=Profile.new(archive_path);archive.load_local()
	var transient:=FaultPreview.new(s_path);transient.fail=1
	var observer:=Observer.new(q_path,s_path,transient)
	allow=false
	check("ineligible scene cannot attach or load/write delivery sidecars",not observer.attach(archive,_genuine_fixture) and not FileAccess.file_exists(q_path) and not FileAccess.file_exists(s_path))
	allow=true
	check("observer uses actual local archive persisted snapshot on attach",observer.attach(archive,_genuine_fixture) and observer.queue.pending().is_empty() and not FileAccess.file_exists(q_path))
	archive.stamp(Catalog.GOD,Catalog.DEFEATED)
	archive.checkpoint_saved.emit(PackedStringArray([B]));archive.v2_checkpoint_saved.emit(PackedStringArray([C,D,E]))
	check("unsaved real archive bits plus forged checkpoint payload never enqueue",B in archive.milestones() and not B in archive.durable_milestones() and observer.queue.pending().is_empty() and not FileAccess.file_exists(q_path))
	check("actual archive I/O failure emits no durable unlock or outbox",archive.flush()!=OK and observer.queue.pending().is_empty() and not FileAccess.file_exists(q_path))
	DirAccess.make_dir_absolute(archive_dir)
	check("same real archive flush now persists milestone and queues before adapter",archive.flush()==OK and B in archive.durable_milestones() and observer.queue.pending()==PackedStringArray([B]) and transient.attempts.is_empty() and FileAccess.file_exists(q_path))
	observer.tick(0.)
	check("observer first real offline failure leaves durable pending receipt",transient.attempts==PackedStringArray([B]) and observer.queue.pending()==PackedStringArray([B]) and not FileAccess.file_exists(s_path))
	observer.tick(7.9);allow=false;observer.tick(100.);allow=true
	check("retry cadence not advanced by ineligible scene time",transient.attempts.size()==1 and observer.queue.pending()==PackedStringArray([B]))
	observer.tick(.2)
	check("next allowed time retries same ID once and durably acknowledges",transient.attempts==PackedStringArray([B,B]) and observer.queue.acknowledged()==PackedStringArray([B]) and transient.accepted()==PackedStringArray([B]))
	observer.detach();var bridge_bytes:=_read(q_path)
	for id in Profile.ARCHIVIST_V1:archive.stamp(id,Catalog.OFFERED if id.begins_with("cat/") else Catalog.DEFEATED)
	check("detached old scene cannot queue later checkpoint; genuine restart reconciles instead",archive.flush()==OK and _read(q_path)==bridge_bytes and observer.queue.acknowledged()==PackedStringArray([B]))
	observer=Observer.new(q_path,s_path);observer.attach(archive,_genuine_fixture)
	check("new observer startup reconciles only missing old V1 IDs, no duplicate prior ack",observer.queue.pending().size()==3 and observer.queue.acknowledged()==PackedStringArray([B]));observer.detach()
	_clear(q_path);_clear(s_path);_clear(archive_path);_clear(archive_path+".regions.json");DirAccess.remove_absolute(archive_dir)
	check("default player files never rewritten by isolated unit test",FileAccess.file_exists(Outbox.PATH)==had_default_queue and FileAccess.file_exists(Preview.PATH)==had_default_sink and (not had_default_queue or FileAccess.get_sha256(Outbox.PATH)==default_queue) and (not had_default_sink or FileAccess.get_sha256(Preview.PATH)==default_sink))
	_clear(Q);_clear(S)
	print("checks: %d    failures: %d\nRESULT: %s"%[checks,failures,"ALL PASS" if failures==0 else "FAILURES PRESENT"])
	TestExit.quit(get_tree(),0 if failures==0 else 1)
