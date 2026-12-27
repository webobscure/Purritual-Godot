extends RefCounted
## Small, bounded local-profile transaction. A supplied decoder validates the
## entire format before bytes can be installed. The original correct file stays
## in place until the replacement and its previous-good backup are closed and
## verified. Newer/unreadable copies are never overwritten or downgraded.
const VALID := &"valid"
const FUTURE := &"future"
const CORRUPT := &"corrupt"
const BLOCKED := &"blocked"
const MISSING := &"missing"
const SUFFIXES := ["", ".bak", ".tmp", ".new", ".next", ".repair", ".bak.new"]
const FALLBACKS := [".bak", ".tmp", ".new", ".next", ".repair", ".bak.new"]

static func integer(value: Variant) -> bool:
	return value is int or (value is float and is_finite(value) and value==floor(value))

static func decode_json(text: String, version: int = 1) -> Dictionary:
	var parser := JSON.new()
	if parser.parse(text)!=OK or not parser.data is Dictionary:return {"state":CORRUPT}
	var data:Dictionary=parser.data
	var v:Variant=data.get("version")
	if not integer(v):return {"state":BLOCKED} if data.has("version") else {"state":CORRUPT}
	if v>version:return {"state":FUTURE}
	if v!=version:return {"state":BLOCKED}
	return {"state":VALID,"data":data}

## Existing language/guide files had no version section. Parse their original
## values/unknown sections, add metadata on the next actual preference change.
static func decode_config(text: String, version: int = 1) -> Dictionary:
	var cfg := ConfigFile.new()
	if cfg.parse(text)!=OK:return {"state":CORRUPT}
	if cfg.has_section_key("profile","version"):
		var v:Variant=cfg.get_value("profile","version")
		if not integer(v):return {"state":BLOCKED}
		if v>version:return {"state":FUTURE}
		if v!=version:return {"state":BLOCKED}
	return {"state":VALID,"data":cfg}

static func _sha(bytes: PackedByteArray) -> String:
	var context := HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	if not bytes.is_empty(): context.update(bytes)
	return context.finish().hex_encode()

## Reject malformed UTF-8 before Godot's decoder can log or substitute bytes.
## A bounded corrupt copy can still be quarantined byte for byte.
static func _utf8(bytes: PackedByteArray) -> bool:
	var i:=0
	while i<bytes.size():
		var first:=int(bytes[i])
		if first<0x80:
			i+=1
			continue
		var n:=2 if first>=0xc2 and first<=0xdf else (3 if first>=0xe0 and first<=0xef else (4 if first>=0xf0 and first<=0xf4 else 0))
		if n==0 or i+n>bytes.size():return false
		var second:=int(bytes[i+1])
		if (first==0xe0 and second<0xa0) or (first==0xed and second>=0xa0) or (first==0xf0 and second<0x90) or (first==0xf4 and second>=0x90):return false
		for j in range(1,n):
			if bytes[i+j]<0x80 or bytes[i+j]>0xbf:return false
		i+=n
	return true

static func inspect(path: String, cap: int, decode: Callable) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"state":BLOCKED,"path":path,"sha":""} if DirAccess.dir_exists_absolute(path) else {"state":MISSING,"path":path,"sha":""}
	var f:=FileAccess.open(path,FileAccess.READ)
	if not f:return {"state":BLOCKED,"path":path,"sha":""}
	var length:=f.get_length()
	if length>cap:
		f.close()
		return {"state":BLOCKED,"path":path,"sha":""}
	var bytes:=f.get_buffer(length)
	f.close()
	if bytes.size()!=length:return {"state":BLOCKED,"path":path,"sha":""}
	var result:Dictionary={"state":CORRUPT}
	if _utf8(bytes):result=decode.call(bytes.get_string_from_utf8().trim_prefix("\ufeff"))
	result.path=path
	result.sha=_sha(bytes)
	result.bytes=bytes
	return result

static func _scan(path: String, cap: int, decode: Callable) -> Dictionary:
	var out:={}
	for suffix: String in SUFFIXES:out[suffix]=inspect(path+suffix,cap,decode)
	return out

static func _protected(copies: Dictionary) -> bool:
	for candidate: Dictionary in copies.values():
		if candidate.state in [FUTURE,BLOCKED]:return true
	return false

## Read a supported primary, or restore a verified good committed backup if
## the primary is corrupt/missing. The fallback order is explicit so a new
## history checkpoint can prefer its validated stage over an older backup.
static func load_file(path: String, cap: int, decode: Callable, repair := true, fallback_order: Array = FALLBACKS, fallback_rank: Callable = Callable()) -> Dictionary:
	var copies:=_scan(path,cap,decode)
	var primary:Dictionary=copies[""]
	var protected:=_protected(copies)
	var result:Dictionary={"data":null,"sha":primary.sha,"read_only":protected,"error":ERR_UNAVAILABLE if protected else OK,"recovered":false}
	if primary.state==VALID:
		result.data=primary.data
		return result
	# Never interpret a newer/oversized/unreadable primary as a legacy file or
	# replace it with an older copy, even if a good backup is present.
	if primary.state in [FUTURE,BLOCKED]:return result
	var donor:Dictionary={}
	var best_rank:int=-1
	for suffix: String in fallback_order:
		var possible:Dictionary=copies.get(suffix,{})
		if possible.get("state")!=VALID:continue
		if not fallback_rank.is_valid():
			donor=possible
			break
		# Histories with monotone ordinals can discriminate a genuinely newer
		# good copy from an old stage left by an interrupted earlier repair.
		var rank:int=fallback_rank.call(possible.data)
		if donor.is_empty() or rank>best_rank:
			donor=possible
			best_rank=rank
	if donor.is_empty():
		# Corruption without a valid recovery copy is left intact. A truly
		# new profile (all candidates missing) may be created on user action.
		if copies.values().any(func(c:Dictionary)->bool:return c.state!=MISSING):
			result.read_only=true
			if not protected:result.error=ERR_FILE_CORRUPT
		return result
	result.data=donor.data
	if protected or not repair:
		result.read_only=true
		return result
	var error:=_restore(path,primary,donor,cap,decode)
	if error!=OK:
		result.read_only=true
		result.error=error
		return result
	result.sha=donor.sha
	result.recovered=true
	return result

static func _write_bytes(path: String, bytes: PackedByteArray) -> Error:
	var f:=FileAccess.open(path,FileAccess.WRITE)
	if not f:return FileAccess.get_open_error()
	var written:=f.store_buffer(bytes)
	f.flush()
	var error:=f.get_error()
	f.close()
	if not written and error==OK:error=ERR_FILE_CANT_WRITE
	if error==OK and FileAccess.get_sha256(path)!=_sha(bytes):error=ERR_FILE_CORRUPT
	return error

## Preserve a bad primary exactly (never replace an earlier corrupt copy).
## The bounded source remains in place until the new primary is verified.
static func _quarantine(source: Dictionary) -> Error:
	for i in 64:
		var path:String=source.path+".corrupt"+(".%d"%i if i>0 else "")
		if FileAccess.file_exists(path) or DirAccess.dir_exists_absolute(path):continue
		return _write_bytes(path,source.bytes)
	return ERR_CANT_CREATE

static func _restore(path: String, primary: Dictionary, donor: Dictionary, cap: int, decode: Callable) -> Error:
	var repair_path:=path+".repair"
	# Never truncate a sole recovery source that happens to be the repair file.
	if donor.path!=repair_path:
		var write_error:=_write_bytes(repair_path,donor.bytes)
		if write_error!=OK:return write_error
	var verified:=inspect(repair_path,cap,decode)
	if verified.state!=VALID or verified.sha!=donor.sha:return ERR_FILE_CORRUPT
	if _protected(_scan(path,cap,decode)):return ERR_UNAVAILABLE
	var actual:=inspect(path,cap,decode)
	if actual.state!=primary.state or actual.sha!=primary.sha:return ERR_BUSY
	if primary.state==CORRUPT:
		var keep:=_quarantine(primary)
		if keep!=OK:return keep
	# Same-filesystem atomic replace. No previous good backup is moved or
	# overwritten by a malformed primary. Failure leaves the donor intact.
	if _protected(_scan(path,cap,decode)):return ERR_UNAVAILABLE
	if inspect(path,cap,decode).sha!=primary.sha or inspect(repair_path,cap,decode).sha!=donor.sha:return ERR_BUSY
	return DirAccess.rename_absolute(repair_path,path)

## Serialize and validate the *complete* supported candidate, then copy and
## verify the old good primary as backup before atomically installing it.
## The caller uses the returned digest for the next save; an external change
## after loading is never silently overwritten by this process.
static func commit(path: String, raw: String, cap: int, decode: Callable, expected_sha: String) -> Dictionary:
	var bytes:=raw.to_utf8_buffer()
	if bytes.size()>cap:return {"error":ERR_OUT_OF_MEMORY}
	if decode.call(raw).get("state")!=VALID:return {"error":ERR_INVALID_DATA}
	var copies:=_scan(path,cap,decode)
	var current:Dictionary=copies[""]
	if _protected(copies):return {"error":ERR_UNAVAILABLE}
	if current.sha!=expected_sha:return {"error":ERR_BUSY}
	if current.state not in [MISSING,VALID]:return {"error":ERR_FILE_CORRUPT}
	if current.state==VALID and _sha(bytes)==current.sha:return {"error":OK,"sha":current.sha}
	var staged:=path+".new"
	var error:=_write_bytes(staged,bytes)
	if error!=OK:return {"error":error}
	var ready:=inspect(staged,cap,decode)
	if ready.state!=VALID or ready.sha!=_sha(bytes):return {"error":ERR_FILE_CORRUPT}
	if _protected(_scan(path,cap,decode)):return {"error":ERR_UNAVAILABLE}
	if inspect(path,cap,decode).sha!=expected_sha:return {"error":ERR_BUSY}
	if current.state==VALID:
		var backup:=inspect(path+".bak",cap,decode)
		if backup.state in [FUTURE,BLOCKED]:return {"error":ERR_UNAVAILABLE}
		if backup.state==CORRUPT:
			error=_quarantine(backup)
			if error!=OK:return {"error":error}
		var backup_stage:=path+".bak.new"
		error=_write_bytes(backup_stage,current.bytes)
		if error!=OK:return {"error":error}
		var backup_ready:=inspect(backup_stage,cap,decode)
		if backup_ready.state!=VALID or backup_ready.sha!=current.sha:return {"error":ERR_FILE_CORRUPT}
		if _protected(_scan(path,cap,decode)):return {"error":ERR_UNAVAILABLE}
		if inspect(path,cap,decode).sha!=expected_sha:return {"error":ERR_BUSY}
		error=DirAccess.rename_absolute(backup_stage,path+".bak")
		if error!=OK:return {"error":error}
	if inspect(path,cap,decode).sha!=expected_sha:return {"error":ERR_BUSY}
	# Recheck all protected copies and stage in case another process changed
	# them while creating the previous-good backup.
	if _protected(_scan(path,cap,decode)):return {"error":ERR_UNAVAILABLE}
	if inspect(staged,cap,decode).sha!=ready.sha:return {"error":ERR_BUSY}
	error=DirAccess.rename_absolute(staged,path)
	return {"error":error,"sha":ready.sha if error==OK else expected_sha}
