extends RefCounted
## Explicit game-profile whitelist. The portable envelope contains logical IDs
## and exact supported UTF-8 primary text, never an arbitrary path, credential,
## logs, machine data, or Temp/backup/quarantine copies. Pure schema readers.
const SafeFile := preload("res://scripts/core/safe_profile_file.gd")
const Reading := preload("res://scripts/bestiary/reading_state.gd")
const History := preload("res://scripts/history/run_history_profile.gd")
const FORMAT := "purritual-local-profile"
const VERSION := 1
const CAP := 4194304
const IDS := ["accessibility","controls","language","guide","archive","reading","regions","history","trials","cover","outbox","local_sink"]
const FILES := {
	"accessibility": {"path":"user://accessibility_v1.json","cap":16384,"name":"Display and audio settings"},
	"controls": {"path":"user://controls_v1.json","cap":8192,"name":"Controls"},
	"language": {"path":"user://language.cfg","cap":16384,"name":"Language"},
	"guide": {"path":"user://first_run_guide.cfg","cap":16384,"name":"First-run guide"},
	"archive": {"path":"user://field_bestiary.json","cap":262144,"name":"Field archive"},
	"reading": {"path":"user://field_bestiary.json.reading.json","cap":65536,"name":"Read folios"},
	"regions": {"path":"user://field_bestiary.json.regions.json","cap":65536,"name":"Visited districts"},
	"history": {"path":"user://run_history.json","cap":65536,"name":"Run history"},
	"trials": {"path":"user://personal_trials.json","cap":8192,"name":"Personal trials"},
	"cover": {"path":"user://grimoire_cover.json","cap":8192,"name":"Grimoire cover"},
	"outbox": {"path":"user://achievement_delivery.json","cap":8192,"name":"Offline delivery queue"},
	"local_sink": {"path":"user://achievement_local_sink.json","cap":8192,"name":"Local acceptance receipts"},
}
const MUTABLE_SUFFIXES := ["", ".bak", ".tmp", ".new", ".next", ".repair", ".bak.new"]
const PROTECTED_SUFFIXES := [".corrupt"]
# Data-only released archive identities for early boot validation: the live
# Catalog depends on Scale/RunState, which are not initialized yet. Exact
# parity with Catalog.pages/allowed is checked in the real F5 fixture.
const CAT_STAMP_IDS := ["cat/normal_cat","cat/orange_cat","cat/fat_cat","cat/black_cat","cat/mushroom_cat","cat/ghost_cat","cat/golden_cat"]
const OTHER_STAMP_IDS := ["enemy/shadow_creature","enemy/fast_shadow","enemy/skeleton_cultist","enemy/tiny_demon","enemy/forest_rootsnarer","enemy/graveyard_bellringer","enemy/marsh_lantern","enemy/ruins_sentinel","boss/great_one","boss/veiled_oracle","boss/briar_regent","boss/bengal_huntress","boss/lunar_guardian"]
static func archive_allowed(id: String) -> int:
	if id in CAT_STAMP_IDS:return 7
	if id in OTHER_STAMP_IDS:return 9
	return 0
const SETTINGS_IDS := ["accessibility","controls","language","guide"]
const ARCHIVE_IDS := ["archive","reading","regions"]
const OFFLINE_IDS := ["outbox","local_sink"]

static func path_for(id: String, suffix: String = "") -> String:
	if not FILES.has(id) or not suffix in MUTABLE_SUFFIXES + PROTECTED_SUFFIXES:return ""
	return String(FILES[id].path)+suffix

static func linked(path: String) -> bool:
	var absolute:=ProjectSettings.globalize_path(path).simplify_path()
	var dir:=DirAccess.open(absolute.get_base_dir())
	return dir!=null and dir.is_link(absolute.get_file())

static func _bad() -> Dictionary:return {"state":SafeFile.CORRUPT}
static func _blocked() -> Dictionary:return {"state":SafeFile.BLOCKED}
# Godot's parser resolves duplicate object keys to one value. A portable
# backup must not hide a future version or replace a logical id that way.
# Parse first for syntax; this bounded scanner then rejects duplicate decoded
# object keys (including unicode-escaped equivalents), not repeated values.
static func unique_json_keys(text: String) -> bool:
	var stack: Array=[]
	var i:=0
	while i<text.length():
		var c:=text[i]
		if c=="{" or c=="[":
			stack.append({} if c=="{" else null)
		elif c=="}" or c=="]":
			if stack.is_empty():return false
			stack.pop_back()
		elif c=='"':
			var start:=i
			i+=1
			while i<text.length() and text[i]!='"':
				if text[i]=="\\":i+=1
				i+=1
			if i>=text.length():return false
			var after:=i+1
			while after<text.length() and text[after] in [" ","\t","\r","\n"]:after+=1
			if after<text.length() and text[after]==":" and not stack.is_empty() and stack[-1] is Dictionary:
				var key:Variant=JSON.parse_string(text.substr(start,i-start+1))
				if not key is String or stack[-1].has(key):return false
				stack[-1][key]=true
		i+=1
	return stack.is_empty()

static func _v1(text: String) -> Dictionary:
	var raw:=text.trim_prefix("\ufeff")
	var parsed:=SafeFile.decode_json(raw,VERSION)
	if parsed.state==SafeFile.VALID and not unique_json_keys(raw):return _bad()
	return parsed

static func _optional_owner(id: String, text: String) -> Dictionary:
	# The validators are memory-only. Constructors do not call load_local,
	# reconcile, mark, or deliver; no gameplay or achievement side effects.
	var script_path: String = {"trials":"res://scripts/challenges/optional_challenge_profile.gd", "cover":"res://scripts/ui/grimoire_cover_profile.gd", "outbox":"res://scripts/achievements/delivery_queue.gd", "local_sink":"res://scripts/achievements/local_preview_adapter.gd"}.get(id,"")
	if script_path.is_empty() or not ResourceLoader.exists(script_path):return _blocked()
	var owner:=load(script_path) as Script
	if owner==null:return _blocked()
	if id in ["trials","cover"]:return owner.decode(text)
	return owner.new()._decode(text)

static func _id_list(data: Dictionary, key: String, count: int) -> bool:
	var values:Variant=data.get(key)
	if not values is Array or values.size()>count:return false
	var seen:={}
	for id in values:
		if not Reading._valid_id(id) or seen.has(id):return false
		seen[id]=true
	return true

# Detect a repeated decisive ConfigFile key before Godot resolves it to the
# last value. Old files have no metadata section; generated versioned cfgs
# use ordinary section/key lines. Other opaque config values remain raw.
static func unique_config_keys(text: String) -> bool:
	var section:=""
	var decisive:={}
	for raw_line in text.split("\n"):
		var line:=raw_line.strip_edges()
		if line.is_empty() or line.begins_with(";") or line.begins_with("#"):continue
		if line.begins_with("[") and line.find("]")>0:
			section=line.substr(1,line.find("]")-1).strip_edges()
			continue
		var separator:=line.find("=")
		if separator<=0:continue
		var key:=line.substr(0,separator).strip_edges().trim_prefix('"').trim_suffix('"')
		var qualified:=section+"/"+key
		if qualified not in ["profile/version","interface/language","guide/seen"]:continue
		if decisive.has(qualified):return false
		decisive[qualified]=true
	return true

static func decode(id: String, text: String) -> Dictionary:
	if not FILES.has(id):return _blocked()
	var raw:=text.trim_prefix("\ufeff")
	if id in ["language","guide"]:
		var parsed:=SafeFile.decode_config(raw,VERSION)
		if parsed.state!=SafeFile.VALID:return parsed
		if not unique_config_keys(raw):return _bad()
		var cfg:ConfigFile=parsed.data
		if id=="language":
			if not cfg.has_section_key("interface","language"):return _bad()
			if not cfg.get_value("interface","language") in ["en","ru"]:return _blocked()
		elif not cfg.has_section_key("guide","seen") or not cfg.get_value("guide","seen") is bool:return _bad()
		return parsed
	# Run the duplicate-key guard for every JSON owner, even those with
	# their own stricter pure validation methods.
	var general:=_v1(raw)
	if general.state!=SafeFile.VALID:return general
	if id=="controls":
		# Same validator as the real owner, instantiated without entering the
		# tree: no InputMap or save changes, and no autoload order dependence.
		var controls:=load("res://scripts/core/input_setup.gd").new() as Node
		var validated:Dictionary=controls._decode_profile(raw)
		controls.free()
		return validated
	if id=="history":return History.new()._decode(raw)
	if id in ["trials","cover","outbox","local_sink"]:return _optional_owner(id,raw)
	var result:=general
	var obj:Dictionary=result.data
	match id:
		"accessibility":
			for key in ["reduced","large_text","large_cursor"]:
				if obj.has(key) and not obj[key] is bool:return _bad()
			# Optional 089 workload switches: missing old V1 fields mean full detail.
			for key in ["graphics_background_particles","graphics_shadows","graphics_dense_decor"]:
				if obj.has(key) and not obj[key] is bool:return _blocked()
			for key in ["volume_master","volume_environment","volume_effects","volume_music"]:
				if obj.has(key) and (not SafeFile.integer(obj[key]) or obj[key]<0 or obj[key]>100):return _bad()
		"archive":
			if not obj.get("stamps") is Dictionary:return _bad()
			# Exactly the same stable known-page rules as the archive owner;
			# valid opaque unknown V1 keys are not silently erased.
			for key in obj.stamps:
				var value:Variant=obj.stamps[key]
				if not key is String or not SafeFile.integer(value) or value<0 or value>15:return _bad()
				var allowed:=archive_allowed(key)
				if allowed!=0:
					var bits:=int(value)
					if (bits & ~allowed)!=0 or (bits!=0 and not(bits & 1)):return _bad()
		"reading":
			if not _id_list(obj,"read",2048):return _bad()
		"regions":
			if not _id_list(obj,"visited",256):return _bad()
	return result

static func inspect_profile(id: String, suffix: String = "") -> Dictionary:
	var path:=path_for(id,suffix)
	if path.is_empty() or linked(path):return {"state":SafeFile.BLOCKED,"sha":"","path":path}
	return SafeFile.inspect(path,FILES[id].cap,func(text:String)->Dictionary:return decode(id,text))

static func sha(bytes: PackedByteArray) -> String:
	var hash_context:=HashingContext.new()
	hash_context.start(HashingContext.HASH_SHA256)
	if not bytes.is_empty():hash_context.update(bytes)
	return hash_context.finish().hex_encode()

static func decode_bundle(text: String) -> Dictionary:
	var parsed:=_v1(text)
	if parsed.state!=SafeFile.VALID:return parsed
	var data:Dictionary=parsed.data
	if data.size()!=3 or data.get("format")!=FORMAT or not data.get("files") is Array or data.files.is_empty() or data.files.size()>IDS.size():return _bad()
	var entries:={}
	var details:={}
	for item in data.files:
		if not item is Dictionary or item.size()!=2 or not item.get("id") is String or not FILES.has(item.id) or entries.has(item.id) or not item.get("text") is String:return _bad()
		if item.text.to_utf8_buffer().size()>int(FILES[item.id].cap):return _blocked()
		var validated:=decode(item.id,item.text)
		if validated.state!=SafeFile.VALID:return {"state":validated.state,"id":item.id}
		entries[item.id]=item.text
		details[item.id]=validated.data
	return {"state":SafeFile.VALID,"data":entries,"details":details}

static func allowed_selection(path: String, writing: bool) -> bool:
	if path.is_empty() or not path.is_absolute_path() or path.begins_with("user://") or path.begins_with("res://"):return false
	var normalized:=path.simplify_path()
	if normalized.get_extension().to_lower()!="json" or linked(normalized):return false
	# Even an explicitly chosen save dialog cannot clobber any managed live
	# profile or its recovery copies, and never write inside the pending dir.
	var user_dir:=ProjectSettings.globalize_path("user://").simplify_path().trim_suffix("/")
	var chosen:=normalized.to_lower() # safe on case-insensitive hosts, stricter on others
	if chosen.begins_with((user_dir+"/.purritual_profile_import").to_lower()) or "/.purritual_profile_import/" in chosen:return false
	for id in IDS:
		var managed:=ProjectSettings.globalize_path(path_for(id)).simplify_path().to_lower()
		if chosen==managed or chosen.begins_with(managed+".") or chosen.get_file()==managed.get_file() or chosen.get_file().begins_with(managed.get_file()+"."):return false
	return not writing or not DirAccess.dir_exists_absolute(normalized)

static func inspect_bundle(path: String) -> Dictionary:
	if not allowed_selection(path,false):return _blocked()
	return SafeFile.inspect(path,CAP,decode_bundle)

static func collect() -> Dictionary:
	var files:Array[Dictionary]=[]
	for id in IDS:
		var primary:=inspect_profile(id)
		if primary.state==SafeFile.MISSING:
			# Do not silently skip an interrupted save with a known recovery
			# candidate: this export would misleadingly omit a saved profile.
			for suffix in MUTABLE_SUFFIXES.slice(1):
				if inspect_profile(id,suffix).state!=SafeFile.MISSING:return {"state":SafeFile.BLOCKED,"id":id}
			for suffix in PROTECTED_SUFFIXES:
				if inspect_profile(id,suffix).state in [SafeFile.FUTURE,SafeFile.BLOCKED]:return {"state":SafeFile.BLOCKED,"id":id}
			continue
		if primary.state!=SafeFile.VALID:return {"state":primary.state,"id":id}
		for suffix in MUTABLE_SUFFIXES.slice(1)+PROTECTED_SUFFIXES:
			if inspect_profile(id,suffix).state in [SafeFile.FUTURE,SafeFile.BLOCKED]:return {"state":SafeFile.BLOCKED,"id":id}
		var saved_text:String=primary.bytes.get_string_from_utf8()
		if primary.bytes.size()>=3 and primary.bytes[0]==0xef and primary.bytes[1]==0xbb and primary.bytes[2]==0xbf and not saved_text.begins_with("\ufeff"):saved_text="\ufeff"+saved_text
		# Export promises exact UTF-8 bytes, not a silently recoded profile.
		if saved_text.to_utf8_buffer()!=primary.bytes:return {"state":SafeFile.BLOCKED,"id":id}
		files.append({"id":id,"text":saved_text})
	if files.is_empty():return {"state":SafeFile.MISSING}
	var raw:=JSON.stringify({"format":FORMAT,"version":VERSION,"files":files})+"\n"
	if raw.to_utf8_buffer().size()>CAP:return _blocked()
	var bundle:=decode_bundle(raw)
	if bundle.state!=SafeFile.VALID:return bundle
	if not valid_offline_pair(bundle.data):return _blocked()
	bundle.raw=raw
	return bundle

## Verify consistency for the offline idempotent local sink only when either
## member is selected; an omitted counterpart is evaluated locally, not
## overwritten or treated as a real-platform acknowledgement.
static func valid_offline_pair(entries: Dictionary) -> bool:
	if not (entries.has("outbox") or entries.has("local_sink")):return true
	var q:Dictionary={"acknowledged":[]}
	var sink:Dictionary={"accepted":[]}
	for id in OFFLINE_IDS:
		var state:=decode(id,entries[id]) if entries.has(id) else inspect_profile(id)
		if state.state==SafeFile.MISSING:continue
		if state.state!=SafeFile.VALID:return false
		if id=="outbox":q=state.data
		else:sink=state.data
	for name in q.acknowledged:
		if not name in sink.accepted:return false
	return true
