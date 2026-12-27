extends RefCounted
## Deferred, local-only multi-file transaction. Preview/plan is read-only.
## Confirm prepares verified before/after bytes; next boot (before every
## profile consumer) either installs all validated copies or rolls back. An
## interrupted committing journal always restores originals, never resumes
## an ambiguous partial import. No path in the bundle/journal is executable.
const Schema := preload("res://scripts/profile_transfer/bundle_schema.gd")
const SafeFile := preload("res://scripts/core/safe_profile_file.gd")
const DIR := "user://.purritual_profile_import"
const MANIFEST := DIR+"/manifest.json"
const MANIFEST_NEXT := DIR+"/manifest.next"
const MANIFEST_CAP := 65536
const MAX_ITEMS := 84
const PREPARED := "prepared"
const COMMITTING := "committing"
const COMMITTED := "committed"
const ROLLED_BACK := "rolled_back"

static func _fail(error: Error, id: String = "") -> Dictionary:return {"error":error,"id":id}

static func _entry(id: String,suffix: String,old: Dictionary,new_bytes: PackedByteArray,kind: String) -> Dictionary:
	return {"id":id,"suffix":suffix,"kind":kind,"old":String(old.sha),"new":Schema.sha(new_bytes) if kind=="write" else "", "old_bytes":old.get("bytes",PackedByteArray()),"new_bytes":new_bytes}

## Build only fixed actions from valid primary text and current saved bytes.
## Missing destination with *any* recovery candidate is ambiguous; don't
## erase a recoverable old profile. Omitted logical IDs are never scanned or
## changed, except read-only validation of the paired offline acknowledgments.
static func plan(entries: Dictionary) -> Dictionary:
	if entries.is_empty() or entries.size()>Schema.IDS.size():return _fail(ERR_INVALID_DATA)
	for id in entries:
		if not Schema.FILES.has(id) or not entries[id] is String or entries[id].to_utf8_buffer().size()>int(Schema.FILES[id].cap) or Schema.decode(id,entries[id]).state!=SafeFile.VALID:return _fail(ERR_INVALID_DATA,String(id))
	if not Schema.valid_offline_pair(entries):return _fail(ERR_INVALID_DATA,"outbox")
	var actions:Array[Dictionary]=[]
	var changed:=PackedStringArray()
	for id in Schema.IDS:
		if not entries.has(id):continue
		var copies:Dictionary={}
		for suffix in Schema.MUTABLE_SUFFIXES:
			var saved:=Schema.inspect_profile(id,suffix)
			if saved.state not in [SafeFile.VALID,SafeFile.MISSING]:return _fail(ERR_UNAVAILABLE,id)
			copies[suffix]=saved
		for suffix in Schema.PROTECTED_SUFFIXES:
			if Schema.inspect_profile(id,suffix).state in [SafeFile.FUTURE,SafeFile.BLOCKED]:return _fail(ERR_UNAVAILABLE,id)
		var current:Dictionary=copies[""]
		if current.state==SafeFile.MISSING:
			for suffix in Schema.MUTABLE_SUFFIXES.slice(1):
				if copies[suffix].state!=SafeFile.MISSING:return _fail(ERR_UNAVAILABLE,id)
		var incoming:PackedByteArray=entries[id].to_utf8_buffer()
		if current.state==SafeFile.VALID and Schema.sha(incoming)==current.sha:continue
		changed.append(id)
		actions.append(_entry(id,"",current,incoming,"write"))
		# Retain the previous committed primary as this component's good
		# backup. Existing prior staging is retired only by this confirmed
		# replacement; it's captured in the rollback snapshot first.
		if current.state==SafeFile.VALID:actions.append(_entry(id,".bak",copies[".bak"],current.bytes,"write"))
		for suffix in Schema.MUTABLE_SUFFIXES.slice(2):
			if copies[suffix].state==SafeFile.VALID:actions.append(_entry(id,suffix,copies[suffix],PackedByteArray(),"remove"))
	return {"error":OK,"actions":actions,"changed":changed,"included":PackedStringArray(entries.keys())}

static func _sha_ok(value: Variant) -> bool:
	if not value is String:return false
	if value.is_empty():return true
	if value.length()!=64:return false
	for c in value:
		if not c in "0123456789abcdef":return false
	return true

static func _manifest_decode(text: String) -> Dictionary:
	var parsed:=SafeFile.decode_json(text,1)
	if parsed.state!=SafeFile.VALID:return parsed
	if not Schema.unique_json_keys(text):return {"state":SafeFile.CORRUPT}
	var data:Dictionary=parsed.data
	if data.size()!=3 or not data.get("state") in [PREPARED,COMMITTING,COMMITTED,ROLLED_BACK] or not data.get("items") is Array or data.items.is_empty() or data.items.size()>MAX_ITEMS:return {"state":SafeFile.CORRUPT}
	var indexed:Dictionary={}
	var primary:Dictionary={}
	for item in data.items:
		if not item is Dictionary or item.size()!=5 or not item.get("id") is String or not Schema.FILES.has(item.id) or not item.get("suffix") is String or not item.suffix in Schema.MUTABLE_SUFFIXES or not item.get("kind") in ["write","remove"] or not _sha_ok(item.get("old")) or not _sha_ok(item.get("new")):return {"state":SafeFile.CORRUPT}
		var key: String=item.id+"|"+item.suffix
		if indexed.has(key):return {"state":SafeFile.CORRUPT}
		indexed[key]=item
		if item.kind=="write" and item.new.is_empty():return {"state":SafeFile.CORRUPT}
		if item.kind=="remove" and (item.old.is_empty() or not item.new.is_empty()):return {"state":SafeFile.CORRUPT}
		if item.suffix=="":
			if item.kind!="write" or item.old==item.new:return {"state":SafeFile.CORRUPT}
			primary[item.id]=item
		elif item.suffix==".bak":
			if item.kind!="write":return {"state":SafeFile.CORRUPT}
		elif item.kind!="remove":return {"state":SafeFile.CORRUPT}
	for id in primary:
		var original:Dictionary=primary[id]
		var backup:Dictionary=indexed.get(String(id)+"|.bak",{})
		if original.old.is_empty():
			if not backup.is_empty():return {"state":SafeFile.CORRUPT}
		elif backup.is_empty() or backup.new!=original.old:return {"state":SafeFile.CORRUPT}
	for item in data.items:
		if not primary.has(item.id):return {"state":SafeFile.CORRUPT}
	return parsed

static func _snapshot_name(prefix: String,index: int) -> String:return "%s/%s_%d.bin"%[DIR,prefix,index]

static func _write(path: String,bytes: PackedByteArray,allow_existing := false) -> Error:
	if Schema.linked(path) or (not allow_existing and FileAccess.file_exists(path)):return ERR_UNAVAILABLE
	# If a directory occupies this exact native file path, FileAccess.open
	# genuinely fails; no fake failure mode or production test switch.
	var f:=FileAccess.open(path,FileAccess.WRITE)
	if not f:return FileAccess.get_open_error()
	var ok:=f.store_buffer(bytes)
	f.flush()
	var e:=f.get_error()
	f.close()
	if not ok and e==OK:e=ERR_FILE_CANT_WRITE
	if e==OK and FileAccess.get_sha256(path)!=Schema.sha(bytes):e=ERR_FILE_CORRUPT
	return e

static func _manifest_write(data: Dictionary) -> Error:
	var raw:=JSON.stringify(data)+"\n"
	if raw.to_utf8_buffer().size()>MANIFEST_CAP or _manifest_decode(raw).state!=SafeFile.VALID:return ERR_INVALID_DATA
	if Schema.linked(MANIFEST) or Schema.linked(MANIFEST_NEXT):return ERR_UNAVAILABLE
	var prior:=SafeFile.inspect(MANIFEST,MANIFEST_CAP,_manifest_decode)
	if prior.state==SafeFile.MISSING:
		if data.state!=PREPARED:return ERR_BUSY
	elif prior.state==SafeFile.VALID:
		if prior.data.items!=data.items:return ERR_BUSY
		var transitions:Dictionary={PREPARED:[COMMITTING,ROLLED_BACK],COMMITTING:[COMMITTED,ROLLED_BACK]}
		if not data.state in transitions.get(prior.data.state,[]):return ERR_BUSY
	else:return ERR_UNAVAILABLE
	if FileAccess.file_exists(MANIFEST_NEXT):
		var old:=SafeFile.inspect(MANIFEST_NEXT,MANIFEST_CAP,_manifest_decode)
		if old.state!=SafeFile.VALID or old.data.items!=data.items:return ERR_UNAVAILABLE
	var e:=_write(MANIFEST_NEXT,raw.to_utf8_buffer(),true)
	if e!=OK:return e
	var checked:=SafeFile.inspect(MANIFEST_NEXT,MANIFEST_CAP,_manifest_decode)
	if checked.state!=SafeFile.VALID or checked.data.state!=data.state or checked.data.items!=data.items:return ERR_FILE_CORRUPT
	var current:=SafeFile.inspect(MANIFEST,MANIFEST_CAP,_manifest_decode)
	if current.state!=prior.state or current.sha!=prior.sha:return ERR_BUSY
	return DirAccess.rename_absolute(MANIFEST_NEXT,MANIFEST)

static func pending() -> bool:return DirAccess.dir_exists_absolute(DIR) or FileAccess.file_exists(DIR) or Schema.linked(DIR)

## Check the current target universe, including sidecars that weren't part
## of the explicit plan (new external temp files must not be retired silently).
static func _preflight(items: Array) -> Error:
	var ids:Dictionary={}
	var indexed:Dictionary={}
	for item in items:
		ids[item.id]=true
		indexed[item.id+"|"+item.suffix]=item
	for id in ids:
		for suffix in Schema.MUTABLE_SUFFIXES:
			var actual:=Schema.inspect_profile(id,suffix)
			if actual.state not in [SafeFile.MISSING,SafeFile.VALID]:return ERR_UNAVAILABLE
			var action:Dictionary=indexed.get(String(id)+"|"+suffix,{})
			if action.is_empty():
				if actual.state!=SafeFile.MISSING:return ERR_BUSY
			elif actual.sha!=action.old:return ERR_BUSY
		for suffix in Schema.PROTECTED_SUFFIXES:
			if Schema.inspect_profile(id,suffix).state in [SafeFile.FUTURE,SafeFile.BLOCKED]:return ERR_UNAVAILABLE
	return OK

static func _read_copy(item: Dictionary,prefix: String,index: int) -> Dictionary:
	var expected:String=item.old if prefix=="old" else item.new
	if expected.is_empty():return {"state":SafeFile.MISSING,"bytes":PackedByteArray(),"sha":""}
	var path:=_snapshot_name(prefix,index)
	if Schema.linked(path):return {"state":SafeFile.BLOCKED}
	var saved:=SafeFile.inspect(path,Schema.FILES[item.id].cap,func(text:String)->Dictionary:return Schema.decode(item.id,text))
	if saved.state!=SafeFile.VALID or saved.sha!=expected:return {"state":SafeFile.CORRUPT}
	return saved

static func _copies_valid(items: Array,check_pair: bool,old_only := false) -> Error:
	var imported:={}
	for i in items.size():
		var item:Dictionary=items[i]
		for prefix in (["old"] if old_only else ["old","new"]):
			var expected:String=item.old if prefix=="old" else item.new
			if expected.is_empty():continue
			var copy:=_read_copy(item,prefix,i)
			if copy.state!=SafeFile.VALID:return ERR_FILE_CORRUPT
			if prefix=="new" and item.suffix=="":imported[item.id]=copy.bytes.get_string_from_utf8()
	if check_pair and not Schema.valid_offline_pair(imported):return ERR_INVALID_DATA
	return OK

## The only preparation writes happen after explicit user confirmation. No
## live primary or recovery file has changed when this method returns.
static func prepare(actions: Array) -> Error:
	if actions.is_empty():return ERR_INVALID_PARAMETER
	if pending():return ERR_ALREADY_IN_USE
	var items:Array[Dictionary]=[]
	for action in actions:
		items.append({"id":action.id,"suffix":action.suffix,"kind":action.kind,"old":action.old,"new":action.new})
	var manifest:Dictionary={"version":1,"state":PREPARED,"items":items}
	if _manifest_decode(JSON.stringify(manifest)).state!=SafeFile.VALID:return ERR_INVALID_DATA
	var e:=_preflight(items)
	if e!=OK:return e
	for i in items.size():
		var action:Dictionary=actions[i]
		for prefix in ["old","new"]:
			var expected:String=action.old if prefix=="old" else action.new
			var bytes:PackedByteArray=action.old_bytes if prefix=="old" else action.new_bytes
			if expected.is_empty():continue
			if Schema.sha(bytes)!=expected or Schema.decode(action.id,bytes.get_string_from_utf8()).state!=SafeFile.VALID:return ERR_INVALID_DATA
	e=DirAccess.make_dir_absolute(DIR)
	if e!=OK:return e
	for i in items.size():
		var action:Dictionary=actions[i]
		for prefix in ["old","new"]:
			var expected:String=action.old if prefix=="old" else action.new
			if expected.is_empty():continue
			var bytes:PackedByteArray=action.old_bytes if prefix=="old" else action.new_bytes
			e=_write(_snapshot_name(prefix,i),bytes)
			if e!=OK:_cleanup(items.size());return e
	e=_copies_valid(items,true)
	if e==OK:e=_preflight(items)
	if e==OK:e=_manifest_write(manifest)
	if e!=OK:_cleanup(items.size())
	return e

static func _apply(item: Dictionary,index: int,rollback := false) -> Error:
	var actual:=Schema.inspect_profile(item.id,item.suffix)
	if actual.state not in [SafeFile.VALID,SafeFile.MISSING]:return ERR_UNAVAILABLE
	var wanted:String=item.old if rollback else item.new
	var previous:String=item.new if rollback else item.old
	if actual.sha==wanted:return OK
	# Do not overwrite an external/future replacement or unknown current
	# value. During rollback a current value may be either exact snapshot.
	if actual.sha!=previous:return ERR_BUSY
	var path:=Schema.path_for(item.id,item.suffix)
	if wanted.is_empty():return DirAccess.remove_absolute(path)
	var copy:=_read_copy(item,"old" if rollback else "new",index)
	if copy.state!=SafeFile.VALID:return ERR_FILE_CORRUPT
	var stage:=_snapshot_name("rollback" if rollback else "apply",index)
	# A previous interrupted rollback may have left its verified temporary
	# copy. Re-use only that exact data; otherwise do not touch it.
	if rollback and FileAccess.file_exists(stage):
		if Schema.linked(stage) or FileAccess.get_sha256(stage)!=wanted:return ERR_UNAVAILABLE
	else:
		var e:=_write(stage,copy.bytes)
		if e!=OK:return e
	if Schema.inspect_profile(item.id,item.suffix).sha!=previous:return ERR_BUSY
	if Schema.linked(stage) or FileAccess.get_sha256(stage)!=wanted:return ERR_FILE_CORRUPT
	return DirAccess.rename_absolute(stage,path)

static func _verify(items: Array,old: bool) -> bool:
	for item in items:
		var actual:=Schema.inspect_profile(item.id,item.suffix)
		if actual.state not in [SafeFile.VALID,SafeFile.MISSING] or actual.sha!=(item.old if old else item.new):return false
	return true

static func _rollback(data: Dictionary) -> Dictionary:
	var items:Array=data.items
	# Validate all input snapshots before altering anything. Roll back each
	# reachable target independently; no unknown external file is touched.
	if _copies_valid(items,false,true)!=OK:return {"status":&"blocked","error":ERR_FILE_CORRUPT}
	var e:Error=OK
	for i in range(items.size()-1,-1,-1):
		var result:=_apply(items[i],i,true)
		if result!=OK:e=result
	if e!=OK or not _verify(items,true):return {"status":&"blocked","error":e if e!=OK else ERR_FILE_CORRUPT}
	data.state=ROLLED_BACK
	if _manifest_write(data)!=OK:return {"status":&"blocked","error":ERR_FILE_CANT_WRITE}
	_cleanup(items.size())
	return {"status":&"rolled_back","error":OK}

## Early autoload entry. No scene/profile owner, gameplay or achievement
## adapter is consulted. Existing future/unknown journal is never erased.
static func recover_pending() -> Dictionary:
	if not pending():return {"status":&"none","error":OK}
	if Schema.linked(DIR) or not DirAccess.dir_exists_absolute(DIR):return {"status":&"blocked","error":ERR_UNAVAILABLE}
	if Schema.linked(MANIFEST):return {"status":&"blocked","error":ERR_UNAVAILABLE}
	var manifest:=SafeFile.inspect(MANIFEST,MANIFEST_CAP,_manifest_decode)
	if manifest.state==SafeFile.MISSING:
		# A crash before any durable PREPARED manifest cannot have changed a
		# profile. Only clean known abandoned staging names; unknown files stay.
		if _cleanup(MAX_ITEMS):return {"status":&"rolled_back","error":OK}
		return {"status":&"blocked","error":ERR_FILE_CORRUPT}
	if manifest.state!=SafeFile.VALID:return {"status":&"blocked","error":ERR_UNAVAILABLE}
	var data:Dictionary=manifest.data
	var items:Array=data.items
	match String(data.state):
		COMMITTED:
			_cleanup(items.size())
			return {"status":&"imported","error":OK}
		ROLLED_BACK:
			_cleanup(items.size())
			return {"status":&"rolled_back","error":OK}
		COMMITTING:return _rollback(data)
	var error:=_copies_valid(items,true)
	if error==OK:error=_preflight(items)
	if error!=OK:
		# No live writes occurred; keep original profile and pending files
		# available if a supported but stale/invalid source changed externally.
		data.state=ROLLED_BACK
		if _manifest_write(data)==OK:_cleanup(items.size())
		return {"status":&"not_applied","error":error}
	data.state=COMMITTING
	error=_manifest_write(data)
	if error!=OK:return {"status":&"blocked","error":error}
	for i in items.size():
		error=_apply(items[i],i)
		if error!=OK:return _rollback(data)
	if not _verify(items,false):return _rollback(data)
	data.state=COMMITTED
	error=_manifest_write(data)
	if error!=OK:return _rollback(data)
	_cleanup(items.size())
	return {"status":&"imported","error":OK}

## No recursive deletion, arbitrary paths or following a link. Leave unknown
## files in an abandoned area intact and block another import if necessary.
static func _cleanup(count: int) -> bool:
	if Schema.linked(DIR) or not DirAccess.dir_exists_absolute(DIR):return false
	for path in [MANIFEST,MANIFEST_NEXT]:
		if Schema.linked(path):return false
	var primary:=SafeFile.inspect(MANIFEST,MANIFEST_CAP,_manifest_decode)
	var pending_marker:=SafeFile.inspect(MANIFEST_NEXT,MANIFEST_CAP,_manifest_decode)
	for marker in [primary,pending_marker]:
		if marker.state not in [SafeFile.MISSING,SafeFile.VALID]:return false
	# A lone later staged marker is ambiguous. A future/corrupt marker,
	# its snapshots and unknown directory entries are kept byte-for-byte.
	if primary.state==SafeFile.MISSING and pending_marker.state==SafeFile.VALID and pending_marker.data.state!=PREPARED:return false
	if primary.state==SafeFile.VALID and pending_marker.state==SafeFile.VALID and primary.data.items!=pending_marker.data.items:return false
	var known: PackedStringArray=["manifest.json","manifest.next"]
	for i in mini(count,MAX_ITEMS):
		for prefix in ["old","new","apply","rollback"]:known.append(_snapshot_name(prefix,i).get_file())
	var dir:=DirAccess.open(DIR)
	if dir==null:return false
	dir.include_hidden=true
	dir.list_dir_begin()
	var name:=dir.get_next()
	while not name.is_empty():
		if name not in [".",".."] and (not name in known or dir.is_link(name)):
			dir.list_dir_end();return false
		name=dir.get_next()
	dir.list_dir_end()
	var ok:=true
	for name_to_remove in known:
		if name_to_remove in ["manifest.json","manifest.next"]:continue
		var path:=DIR+"/"+name_to_remove
		if Schema.linked(path):
			ok=false;continue
		if FileAccess.file_exists(path) or DirAccess.dir_exists_absolute(path):
			ok=DirAccess.remove_absolute(path)==OK and ok
	if not ok:return false
	for path in [MANIFEST_NEXT,MANIFEST]:
		if Schema.linked(path):return false
		if FileAccess.file_exists(path):
			var copy:=SafeFile.inspect(path,MANIFEST_CAP,_manifest_decode)
			if copy.state!=SafeFile.VALID:return false
			if DirAccess.remove_absolute(path)!=OK:return false
	return DirAccess.remove_absolute(DIR)==OK
