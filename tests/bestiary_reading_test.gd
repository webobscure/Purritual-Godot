extends Node
## Sidecar-only migration, validation, durability and V1 frozen facts. All paths
## are named disposable test archives, never the player's archive or settings.
const Profile := preload("res://scripts/bestiary/profile.gd")
const Catalog := preload("res://scripts/bestiary/catalog.gd")
const Reading := preload("res://scripts/bestiary/reading_state.gd")
const BASE := "user://bestiary_test_071_reading_unit.json"
const READ := BASE + Reading.SUFFIX
const NORMAL := "cat/normal_cat"
const FAT := "cat/fat_cat"
const FERAL := "enemy/shadow_creature"
const SEALED := "cat/orange_cat"
var checks:=0
var failures:=0

func check(label:String,ok:bool) -> void:
	checks+=1
	if not ok:failures+=1
	print("[%s] %s"%["PASS" if ok else "FAIL",label])

func _write(path:String,bytes:String) -> void:
	var f:=FileAccess.open(path,FileAccess.WRITE)
	if not f: return
	f.store_string(bytes);f.flush();f.close()

func _clean(path:String) -> void:
	for ext in ["",".tmp",".bak",".next",".corrupt"]:
		if FileAccess.file_exists(path+ext):DirAccess.remove_absolute(path+ext)

func _ready() -> void:
	_clean(BASE);_clean(READ)
	var stamps:Dictionary={}
	for id in Profile.ARCHIVIST_V1:stamps[id]=5 if id.begins_with("cat/") else 9
	stamps["enemy/future_kind"]=9
	var old:=JSON.stringify({"version":1,"stamps":stamps})+"\n"
	_write(BASE,old)
	var a:=Profile.new(BASE)
	check("unloaded profile cannot create read sidecar",not a.reading_available() and not a.mark_read(NORMAL) and not FileAccess.file_exists(READ))
	a.load_local()
	var earned:=a.milestones();var facts:=a.seen_count()
	var unread:=a.unread_ids()
	check("exact old V1 facts and four achievements preserved, seen entries initially unread",facts==10 and unread.size()==10 and earned.size()==4 and unread[0]==NORMAL and not unread.has(SEALED) and not unread.has("enemy/future_kind") and not FileAccess.file_exists(READ) and FileAccess.get_file_as_string(BASE)==old)
	var events:Array=[]
	a.checkpoint_saved.connect(func(keys:PackedStringArray):events.append(keys))
	check("explicit known seen read is durable and never edits V1 bytes or achievement facts",a.mark_read(NORMAL) and a.is_read(NORMAL) and a.unread_ids().size()==9 and FileAccess.file_exists(READ) and FileAccess.get_file_as_string(BASE)==old and a.milestones()==earned and events.is_empty())
	var first_bytes:=FileAccess.get_file_as_string(READ)
	check("duplicate, sealed, opaque, malformed ID cannot write or reveal",not a.mark_read(NORMAL) and not a.mark_read(SEALED) and not a.mark_read("enemy/future_kind") and not a.mark_read("../bogus") and FileAccess.get_file_as_string(READ)==first_bytes and a.bits(SEALED)==0)
	check("later actual fact on read ID never adds another unread page",a.stamp(NORMAL,Catalog.CAUGHT) and a.flush()==OK and a.bits(NORMAL)==7 and a.is_read(NORMAL) and a.unread_ids().size()==9 and a.milestones()==earned and events.size()==1 and FileAccess.get_file_as_string(READ)==first_bytes)
	var a2:=Profile.new(BASE);a2.load_local()
	check("fresh load/restart preserves read flag and original facts",a2.is_read(NORMAL) and a2.bits(NORMAL)==7 and a2.unread_ids()==a.unread_ids() and a2.milestones()==earned)
	check("second explicit read keeps previous valid sidecar backup",a2.mark_read(FAT) and a2.is_read(FAT) and FileAccess.get_file_as_string(READ+".bak")==first_bytes)
	_write(READ,"malformed sidecar")
	var recovered:=Profile.new(BASE);recovered.load_local()
	check("corrupt primary recovers last good reading backup without touching stamps",recovered.is_read(NORMAL) and not recovered.is_read(FAT) and recovered.seen_count()==facts and recovered.milestones()==earned)
	check("recovery quarantines corrupt original and preserves valid backup",recovered.mark_read(FERAL) and FileAccess.get_file_as_string(READ+".corrupt")=="malformed sidecar" and FileAccess.get_file_as_string(READ+".bak")==first_bytes)
	# Valid opaque future-entity reading IDs round-trip in known sidecar schema.
	_clean(READ)
	_write(READ,JSON.stringify({"version":1,"read":[NORMAL,"enemy/future_kind"]}))
	recovered.load_local()
	check("valid opaque ID retained but never shown as seen or read on live menu",recovered.reading.read_ids().has("enemy/future_kind") and not recovered.is_read("enemy/future_kind") and not recovered.unread_ids().has("enemy/future_kind") and recovered.mark_read(FAT) and recovered.reading.read_ids().has("enemy/future_kind"))
	var persisted:=JSON.parse_string(FileAccess.get_file_as_string(READ)) as Dictionary
	check("known sidecar schema has deterministically sorted stable IDs",persisted.version==1 and persisted.read==[FAT,NORMAL,"enemy/future_kind"])
	# Newer sidecar primary or any newer rotation destination must remain intact.
	for ext in ["",".bak",".tmp",".next",".corrupt"]:
		_clean(READ)
		if ext!="":_write(READ,first_bytes)
		var future:="{\"version\":2,\"read\":[\"cat/normal_cat\"],\"opaque\":\"keep\"}"
		_write(READ+ext,future)
		recovered.load_local()
		check("future reading edition at %s stays read-only and unmodified"%ext,recovered.reading.read_only and not recovered.reading_available() and not recovered.mark_read(FAT) and recovered.flush_reading()==OK and FileAccess.get_file_as_string(READ+ext)==future and recovered.milestones()==earned)
	# Invalid entries never create partial read marks, including duplicates.
	for bad in [[NORMAL,NORMAL],[NORMAL,3],[NORMAL,"../../bad"],[NORMAL,"CAT/normal"],[NORMAL,"x/"],[NORMAL,"enemy/"+"a".repeat(130)]]:
		_clean(READ);_write(READ,JSON.stringify({"version":1,"read":bad}));recovered.load_local()
		check("invalid sidecar list rejected wholly",recovered.reading_available() and recovered.reading.read_ids().is_empty() and recovered.unread_ids().size()==facts and recovered.milestones()==earned)
	_clean(READ);var oversized:="x".repeat(Reading.CAP+1);_write(READ,oversized);recovered.load_local()
	check("oversized unknown sidecar cannot be silently replaced",recovered.reading.read_only and not recovered.mark_read(FAT) and FileAccess.get_file_as_string(READ)==oversized)
	# Newer or replaced main archive never grants a writing session for reading.
	_clean(READ);_write(READ,first_bytes)
	var main_future:='{"version":2,"stamps":{"cat/normal_cat":1}}'
	_write(BASE,main_future);recovered.load_local()
	check("future V1 archive edition blocks reading mutations too",recovered.read_only and not recovered.reading_available() and not recovered.mark_read(FAT) and FileAccess.get_file_as_string(BASE)==main_future and FileAccess.get_file_as_string(READ)==first_bytes)
	_write(BASE,old);recovered.load_local();_write(BASE,main_future)
	check("future main introduced after opening never gets a sidecar mutation",not recovered.mark_read(FAT) and FileAccess.get_file_as_string(BASE)==main_future and FileAccess.get_file_as_string(READ)==first_bytes)
	# Same version I/O failure: read marker retained in memory, explicit retry
	# writes when storage becomes available; not a fact or achievement signal.
	var dir:=BASE+".missing_dir"
	var needy_path:=dir+"/read.json"
	_clean(needy_path);DirAccess.remove_absolute(dir)
	var needy:=Reading.new(needy_path);needy.load_local()
	check("missing-directory read save retains in-memory flag and I/O error",needy.mark(NORMAL) and needy.has_read(NORMAL) and needy.last_error!=OK and not FileAccess.file_exists(needy_path))
	DirAccess.make_dir_absolute(dir)
	check("retry validates and durably saves same in-memory read once",needy.flush()==OK and needy.last_error==OK and FileAccess.file_exists(needy_path) and not needy.mark(NORMAL))
	_clean(needy_path);DirAccess.remove_absolute(dir)
	# A pending read write cannot mutate a sidecar after the main archive
	# externally advances to an unknown future schema, even on storage retry.
	_clean(READ);_write(BASE,old)
	var pending:=Profile.new(BASE);pending.load_local()
	pending.reading._path=needy_path # deliberately unavailable test-only parent
	check("actual read can be dirty after failed sidecar write",pending.mark_read(NORMAL) and pending.reading.pending() and pending.reading.last_error!=OK)
	_write(BASE,main_future);DirAccess.make_dir_absolute(dir)
	check("retry refuses when main archive changes to future schema",pending.flush_reading()==OK and pending.read_only and not FileAccess.file_exists(needy_path) and FileAccess.get_file_as_string(BASE)==main_future)
	_clean(needy_path);DirAccess.remove_absolute(dir)
	_clean(BASE);_clean(READ)
	print("checks: %d    failures: %d\nRESULT: %s"%[checks,failures,"ALL PASS" if failures==0 else "FAILURES PRESENT"])
	TestExit.quit(get_tree(),0 if failures==0 else 1)
