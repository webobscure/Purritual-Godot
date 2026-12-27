extends RefCounted
## Device-local last ten *completed* RUN recap values. Not a gameplay service,
## no global RNG, counters, achievements, or translated strings. V1 is a
## separate file from the field bestiary and its reading sidecar.
const Snapshot := preload("res://scripts/level/run_recap_snapshot.gd")
const SafeFile := preload("res://scripts/core/safe_profile_file.gd")
const PATH := "user://run_history.json"
const VERSION := 1
const CAP := 65536
const LIMIT := 10
const SAFE_INT := 9007199254740991 # JSON numbers exactly represent these
const RECORD_KEYS := ["ordinal","outcome","elapsed_ms","district_id","offerings","manual_deliveries","boss_id","run_seed","run_mode","last_attacker","last_wound","report_line"]
var _path: String
var _results: Array[Dictionary] = [] # canonical disk order: oldest first
var _next_ordinal := 1
var _dirty := false
var _primary_digest := ""
var read_only := false
var last_error: Error = OK

func _init(path: String = PATH) -> void:
	_path = path

func _integer(v: Variant, lo: int = 0, hi: int = SAFE_INT) -> bool:
	return (v is int or (v is float and is_finite(v) and v==floor(v))) and v>=lo and v<=hi

func _id(v: Variant) -> bool:
	if not v is String or v.length()>64:return false
	for c: String in v:
		if not (c in "abcdefghijklmnopqrstuvwxyz0123456789_"):return false
	return true

func _valid(row: Dictionary) -> bool:
	if row.size()!=RECORD_KEYS.size() or not RECORD_KEYS.all(func(k: String) -> bool: return row.has(k)):return false
	if not _integer(row.ordinal,1,SAFE_INT-1) or not row.outcome in ["VICTORY","DEFEAT"] \
			or not _integer(row.elapsed_ms) or not _integer(row.offerings) or not _integer(row.manual_deliveries,0,int(row.offerings)) \
			or not _integer(row.run_mode,1,1):return false
	# The seed is a decimal string, never a JSON float: explicitly supplied
	# seeds may exceed 2^53 and must round-trip without changing the route.
	if not row.run_seed is String or not row.run_seed.is_valid_int() or row.run_seed.to_int()<0 \
			or str(row.run_seed.to_int())!=row.run_seed:return false
	for key in ["district_id","boss_id","last_attacker","last_wound"]:
		if not _id(row[key]):return false
	if row.last_wound.is_empty() and not row.last_attacker.is_empty():return false
	return row.report_line is String and row.report_line.length()<=512 and row.report_line.begins_with("PURRITUAL version=")

func _decode(text: String) -> Dictionary:
	var parsed:=SafeFile.decode_json(text,VERSION)
	if parsed.state!=SafeFile.VALID:return parsed
	var obj:Dictionary=parsed.data
	# Unknown structural extras may belong to a newer schema; never strip
	# them. Supported V1 records still require the whole original contract.
	if obj.size()>3:return {"state":SafeFile.BLOCKED}
	if obj.size()!=3 or not obj.get("results") is Array or obj.results.size()>LIMIT or not _integer(obj.get("next_ordinal"),1,SAFE_INT):return {"state":SafeFile.CORRUPT}
	var rows:Array[Dictionary]=[];var prev:=0
	for entry in obj.results:
		if entry is Dictionary and entry.size()>RECORD_KEYS.size():return {"state":SafeFile.BLOCKED}
		if not entry is Dictionary or not _valid(entry) or int(entry.ordinal)<=prev or int(entry.ordinal)>=int(obj.next_ordinal):return {"state":SafeFile.CORRUPT}
		var row:Dictionary=entry.duplicate(true)
		for k in ["ordinal","elapsed_ms","offerings","manual_deliveries","run_mode"]:row[k]=int(row[k])
		prev=int(row.ordinal);rows.append(row)
	return {"state":SafeFile.VALID,"data":{"results":rows,"next_ordinal":int(obj.next_ordinal)}}

func _adopt(data: Dictionary) -> void:
	_results.assign(data.results)
	_next_ordinal=int(data.next_ordinal)

func load_local() -> void:
	_results.clear();_next_ordinal=1;_dirty=false;read_only=false;last_error=OK
	# 073's validated stage may hold a later completed run than its backup.
	# Rank supported fallback copies by exact next ordinal (stage wins a
	# tie); keep any damaged primary in quarantine, and
	# never overwrite a protected future/unreadable journal or sidecar.
	var loaded:=SafeFile.load_file(_path,CAP,_decode,true,[".tmp",".next",".new",".repair",".bak",".bak.new"],func(data:Dictionary)->int:return int(data.next_ordinal))
	_primary_digest=loaded.sha
	read_only=loaded.read_only
	last_error=loaded.error
	if loaded.data is Dictionary:_adopt(loaded.data)

## Copy-only newest-first. A caller may change a row or array, without
## modifying or revealing a reference to internal storage.
func rows() -> Array[Dictionary]:
	var out:Array[Dictionary]=[]
	for i in range(_results.size()-1,-1,-1):out.append(_results[i].duplicate(true))
	return out

func append_snapshot(s: Snapshot) -> bool:
	if read_only or s==null or _next_ordinal>=SAFE_INT:return false
	var row:Dictionary={"ordinal":_next_ordinal,"outcome":String(s.outcome),"elapsed_ms":s.elapsed_ms,
		"district_id":String(s.district_id),"offerings":s.offerings,"manual_deliveries":s.manual_deliveries,
		"boss_id":String(s.boss_id),"run_seed":str(s.run_seed),"run_mode":s.run_mode,
		"last_attacker":String(s.last_attacker),"last_wound":String(s.last_wound),"report_line":s.report_line}
	if not _valid(row):return false
	_next_ordinal+=1
	_results.append(row)
	while _results.size()>LIMIT:_results.pop_front()
	_dirty=true
	return true

func flush() -> Error:
	if read_only:return ERR_UNAVAILABLE
	if not _dirty:return OK
	var raw:=JSON.stringify({"version":VERSION,"next_ordinal":_next_ordinal,"results":_results})+"\n"
	# Validate/copy the previous good current before atomically installing
	# the replacement. The expected digest guards a concurrent writer.
	var saved:=SafeFile.commit(_path,raw,CAP,_decode,_primary_digest)
	var error:Error=saved.error
	if error!=OK:
		if error in [ERR_UNAVAILABLE,ERR_BUSY,ERR_FILE_CORRUPT]:read_only=true
		return _fail(error)
	_primary_digest=saved.sha;_dirty=false;last_error=OK
	return OK

func _fail(error: Error) -> Error:
	last_error=error;return error
