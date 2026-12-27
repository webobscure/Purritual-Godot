extends Node
## 080 narrow regression: actual D23/V1 field archive owner, safe future
## rotation destinations, 077 durable facts and 078 actual local outbox bridge.
## Pure isolated storage fixtures, no real platform adapter or user files.
const Profile:=preload("res://scripts/bestiary/profile.gd")
const Catalog:=preload("res://scripts/bestiary/catalog.gd")
const Observer:=preload("res://scripts/achievements/delivery_observer.gd")
const Queue:=preload("res://scripts/achievements/delivery_queue.gd")
const Preview:=preload("res://scripts/achievements/local_preview_adapter.gd")
const V1:=["FIELD_ARCHIVIST_V1","FIELD_FIVE_OFFERINGS_V1","FIELD_FOUR_ADVERSARIES_V1","FIELD_GODFALL_V1"]
const FUTURE:='{"version":2,"opaque":{"future":"must never overwrite"},"stamps":{"cat/normal_cat":1}}'
var checks:=0
var failures:=0
var _base: String
func check(label:String,ok:bool,detail:Variant="")->void:
	checks+=1
	if not ok:failures+=1
	print("[PASS] " if ok else "[FAIL] ",label," ",str(detail))
func _write(file:String,text:String)->void:
	var f:=FileAccess.open(file,FileAccess.WRITE);f.store_string(text);f.close()
func _bytes(file:String)->String:return FileAccess.get_file_as_string(file)
func _stamp_data()->Dictionary:
	var stamps:Dictionary={"boss/veiled_oracle":9,"future/opaque":1}
	for id in Profile.ARCHIVIST_V1:stamps[id]=7 if id.begins_with("cat/") else 9
	return {"version":1,"stamps":stamps}
func _clear(path:String)->void:
	for root_path in [path,path+".reading.json",path+".regions.json"]:
		for suffix in Profile.ROTATION_SUFFIXES:
			if FileAccess.file_exists(root_path+suffix):DirAccess.remove_absolute(root_path+suffix)
func _ready()->void:
	_base="user://bestiary_test_080_archive_protection_%d.json"%OS.get_process_id()
	var old:=JSON.stringify(_stamp_data())+"\n"
	# Valid supported primary may be shown read-only. Protected future copies
	# must remain byte-identical across old writes, all eight rotation names.
	for suffix in Profile.ROTATION_SUFFIXES:
		_clear(_base);_write(_base,old);_write(_base+suffix,FUTURE)
		var p:=Profile.new(_base);p.load_local()
		var readable:=p.bits(Catalog.GOD)==9 if suffix!="" else p.bits(Catalog.GOD)==0
		check("protected future %s preserves bytes and supported primary display"%(suffix if suffix!="" else "primary"),p.read_only and readable and p.durable_milestones().is_empty() and not p.stamp("boss/briar_regent",Catalog.SEEN) and not p.mark_read(Catalog.GOD) and not p.mark_region_visited(&"forest") and _bytes(_base+suffix)==FUTURE and (suffix=="" or _bytes(_base)==old))
	_clear(_base);_write(_base,old);var giant:="x".repeat(Profile.CAP+1);_write(_base+".bak",giant)
	var p:=Profile.new(_base);p.load_local()
	check("oversized previous copy protected, supported primary retained only for display",p.read_only and p.bits(Catalog.GOD)==9 and p.durable_milestones().is_empty() and _bytes(_base+".bak")==giant and _bytes(_base)==old)
	_clear(_base);_write(_base,old);p=Profile.new(_base);p.load_local()
	check("unprotected D23 compatible V1 primary still earns exact four original durable IDs",not p.read_only and p.durable_milestones()==PackedStringArray(V1) and p.v2_progress().seen==2 and p.v2_progress().defeated==2 and p.v2_progress().districts==0 and p.bits("future/opaque")==1)
	check("valid new known fact persists normally and all original bytes/facts opaque IDs survive semantically",p.stamp("boss/briar_regent",Catalog.SEEN) and p.flush()==OK and p.bits("future/opaque")==1 and p.durable_milestones()==PackedStringArray(V1) and _bytes(_base+".bak")==old)
	var prior:=_bytes(_base)
	# Valid old interrupted rotation: original primary already moved to .bak;
	# verified .tmp contains the next actual historical snapshot.
	_clear(_base);_write(_base+".bak",old);_write(_base+".tmp",prior);p=Profile.new(_base);p.load_local()
	check("historical interrupted .tmp rotation loads latest valid staged facts, not old backup",p.bits("boss/briar_regent")==Catalog.SEEN and p.bits("future/opaque")==1 and p.durable_milestones()==PackedStringArray(V1))
	check("subsequent known fact commits primary and preserves earlier backup",p.stamp("boss/briar_regent",Catalog.DEFEATED) and p.flush()==OK and FileAccess.file_exists(_base) and _bytes(_base+".bak")==old and p.durable_milestones()==PackedStringArray(V1))
	# Future file installed after load and an in-memory stamp, but before flush.
	_clear(_base);_write(_base,old);p=Profile.new(_base);p.load_local();p.stamp("boss/briar_regent",Catalog.SEEN);_write(_base+".bak",FUTURE)
	check("external future backup introduced before flush is untouched, no durable grant",p.flush()!=OK and p.read_only and p.durable_milestones().is_empty() and _bytes(_base)==old and _bytes(_base+".bak")==FUTURE and not FileAccess.file_exists(_base+".next"))
	# Already pending genuine V1 names in local simulated delivery. Detect a
	# protected archive introduced after observer attach, before adapter retry.
	_clear(_base);_write(_base,old);p=Profile.new(_base);p.load_local()
	var queue_path:=_base+".queue";var sink_path:=_base+".sink"
	var bridge:=Observer.new(queue_path,sink_path)
	check("actual observer reconciles original durable V1 into pending local queue only",bridge.attach(p,func()->bool:return true) and bridge.queue.pending()==PackedStringArray(V1) and not FileAccess.file_exists(sink_path))
	var pending_bytes:=_bytes(queue_path);_write(_base+".bak",FUTURE)
	bridge.tick(0.)
	check("future backup installed after pending attach: no adapter acceptance or queue write",p.read_only and p.durable_milestones().is_empty() and _bytes(queue_path)==pending_bytes and bridge.queue.pending()==PackedStringArray(V1) and not FileAccess.file_exists(sink_path) and _bytes(_base+".bak")==FUTURE and _bytes(_base)==old)
	bridge.detach();DirAccess.remove_absolute(_base+".bak");p=Profile.new(_base);p.load_local();bridge=Observer.new(queue_path,sink_path)
	check("supported archive restored via fresh reload resumes exact same pending facts",bridge.attach(p,func()->bool:return true) and _bytes(queue_path)==pending_bytes and p.durable_milestones()==PackedStringArray(V1))
	bridge.tick(0.)
	var delivered:Dictionary=JSON.parse_string(_bytes(sink_path))
	check("actual idempotent LOCAL preview completes precisely old four, not new V2 or Steam",bridge.queue.pending().is_empty() and bridge.queue.acknowledged()==PackedStringArray(V1) and delivered.backend=="local_preview_v1" and delivered.accepted==V1 and _bytes(_base)==old)
	bridge.detach();_clear(queue_path);_clear(sink_path);_clear(_base)
	print("checks: %d    failures: %d"%[checks,failures]);print("RESULT: ","ALL PASS" if failures==0 else "FAILURES PRESENT")
	TestExit.quit(get_tree(),0 if failures==0 else 1)
