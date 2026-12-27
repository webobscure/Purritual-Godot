extends RefCounted
## Genuine visited-region facts for V2 only. Independent versioned sidecar;
## no modification of the original VERSION=1 field archive. Opaque valid
## ids and optional unknown JSON fields survive a known-version roundtrip.
const VERSION := 1
const SUFFIX := ".regions.json"
const CAP := 65536
const MAX_IDS := 256
const MAX_ID_LENGTH := 128
var _path: String
var _ids: Dictionary = {}
var _durable: Dictionary = {}
var _extras: Dictionary = {}
var _dirty := false
var read_only := false
var last_error: Error = OK
var loaded := false

func _init(path: String) -> void:
	_path=path

func _integer(value:Variant)->bool:
	return value is int or (value is float and is_finite(value) and value==floor(value))

static func _valid_id(id: Variant)->bool:
	if not id is String or id.length()<3 or id.length()>MAX_ID_LENGTH:return false
	var terms:PackedStringArray=id.split("/",false)
	if terms.size()!=2 or id.count("/")!=1:return false
	for c in id:
		var code:int=c.unicode_at(0)
		if not ((code>=97 and code<=122) or (code>=48 and code<=57) or c in ["_","-","/"]):return false
	return true

func _read(path:String)->Dictionary:
	if not FileAccess.file_exists(path):return {}
	var f:=FileAccess.open(path,FileAccess.READ)
	if not f or f.get_length()>CAP:return {"unreadable":true}
	var j:=JSON.new()
	if j.parse(f.get_as_text())!=OK or not j.data is Dictionary:return {}
	var obj:Dictionary=j.data
	if not _integer(obj.get("version")):return {}
	if int(obj.version)>VERSION:return {"future":true}
	if int(obj.version)!=VERSION or not obj.get("visited") is Array or obj.visited.size()>MAX_IDS:return {}
	var out:Dictionary={}
	for id in obj.visited:
		if not _valid_id(id) or out.has(id):return {}
		out[id]=true
	var extras:=obj.duplicate(true)
	extras.erase("version")
	extras.erase("visited")
	return {"ids":out,"extras":extras}

## Never clobber future/unreadable data in any location this rotation uses.
func _protected_present()->bool:
	for path in [_path,_path+".tmp",_path+".bak",_path+".next",_path+".corrupt"]:
		var d:=_read(path)
		if d.has("future") or d.has("unreadable"):return true
	return false

func load_local()->void:
	_ids.clear()
	_durable.clear()
	_extras.clear()
	_dirty=false
	read_only=false
	last_error=OK
	loaded=true
	if _protected_present():
		read_only=true
		return
	for path in [_path,_path+".tmp",_path+".bak"]:
		var d:=_read(path)
		if d.has("ids"):
			_ids=d.ids.duplicate()
			_durable=_ids.duplicate()
			_extras=d.extras.duplicate(true)
			return

func available()->bool:return loaded and not read_only

func _sorted(ids:Dictionary)->Array[String]:
	var out:Array[String]=[]
	for id in ids:out.append(id)
	out.sort()
	return out

func durable_ids()->Array[String]:
	if not available():return []
	return _sorted(_durable)

func mark(id:String)->bool:
	if not available() or not _valid_id(id) or _ids.has(id) or _ids.size()>=MAX_IDS:return false
	if _protected_present():
		read_only=true
		return false
	_ids[id]=true
	_dirty=true
	return true

func pending()->bool:return available() and _dirty

func flush()->Error:
	if not pending():return OK
	if _protected_present():
		read_only=true
		return _fail(ERR_UNAVAILABLE)
	var proposed:=_path+".next"
	var staged:=_path+".tmp"
	var payload:=_extras.duplicate(true)
	payload["version"]=VERSION
	payload["visited"]=_sorted(_ids)
	var content:=JSON.stringify(payload)+"\n"
	if content.to_utf8_buffer().size()>CAP:return _fail(ERR_OUT_OF_MEMORY)
	var f:=FileAccess.open(proposed,FileAccess.WRITE)
	if not f:return _fail(FileAccess.get_open_error())
	f.store_string(content);f.flush();f.close()
	var checked:=_read(proposed)
	if checked.get("ids")!=_ids or checked.get("extras")!=_extras:return _fail(ERR_FILE_CORRUPT)
	if _protected_present():
		read_only=true
		return _fail(ERR_UNAVAILABLE)
	var e:=_move(proposed,staged)
	if e!=OK:return _fail(e)
	if FileAccess.file_exists(_path):
		var prior:=_read(_path)
		if prior.has("future") or prior.has("unreadable"):
			read_only=true
			return _fail(ERR_UNAVAILABLE)
		e=_move(_path,_path+(".bak" if prior.has("ids") else ".corrupt"))
		if e!=OK:return _fail(e)
	e=DirAccess.rename_absolute(staged,_path)
	if e!=OK:return _fail(e)
	_durable=_ids.duplicate()
	_dirty=false
	last_error=OK
	return OK

func _move(from:String,to:String)->Error:
	if FileAccess.file_exists(to):
		var d:=_read(to)
		if d.has("future") or d.has("unreadable"):return ERR_UNAVAILABLE
		var e:=DirAccess.remove_absolute(to)
		if e!=OK:return e
	return DirAccess.rename_absolute(from,to)

func _fail(e:Error)->Error:
	last_error=e
	return e
