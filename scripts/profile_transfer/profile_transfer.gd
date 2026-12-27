extends Node
## First autoload: finish a confirmed local profile import before any setting,
## archive, history, cosmetics, challenge or offline adapter owner loads.
const Schema := preload("res://scripts/profile_transfer/bundle_schema.gd")
const Transaction := preload("res://scripts/profile_transfer/profile_transaction.gd")
const SafeFile := preload("res://scripts/core/safe_profile_file.gd")
var startup_status: Dictionary={}
var _preview: Dictionary={}

func _enter_tree() -> void:
	startup_status=Transaction.recover_pending()

func _failure(error: Error,id: String="",state: StringName=&"") -> Dictionary:
	return {"error":error,"id":id,"state":state}

## The only external file is the explicitly selected destination. A native
## save dialog confirms replacement; additionally refuse unrelated files.
func export_to(path: String) -> Dictionary:
	if Transaction.pending() or not Schema.allowed_selection(path,true):return _failure(ERR_UNAVAILABLE)
	var existing:=Schema.inspect_bundle(path)
	if existing.state not in [SafeFile.VALID,SafeFile.MISSING]:return _failure(ERR_UNAVAILABLE,"",existing.state)
	var bundle:=Schema.collect()
	if bundle.state!=SafeFile.VALID:return _failure(ERR_FILE_CORRUPT,bundle.get("id",""),bundle.state)
	var bytes:PackedByteArray=bundle.raw.to_utf8_buffer()
	var stage:=path+".purritual-export-%d-%d.tmp"%[OS.get_process_id(),Time.get_ticks_usec()]
	if Schema.linked(stage) or FileAccess.file_exists(stage) or DirAccess.dir_exists_absolute(stage):return _failure(ERR_BUSY)
	var e:=Transaction._write(stage,bytes)
	if e!=OK:
		if e!=ERR_UNAVAILABLE and not Schema.linked(stage) and FileAccess.file_exists(stage):DirAccess.remove_absolute(stage)
		return _failure(e)
	var verify:=SafeFile.inspect(stage,Schema.CAP,Schema.decode_bundle)
	var current:=Schema.inspect_bundle(path)
	if verify.state==SafeFile.VALID and verify.sha==Schema.sha(bytes) and current.state in [SafeFile.VALID,SafeFile.MISSING] and current.sha==existing.sha and Schema.allowed_selection(path,true):
		e=DirAccess.rename_absolute(stage,path)
	else:e=ERR_BUSY
	if e!=OK:
		if not Schema.linked(stage) and FileAccess.file_exists(stage) and FileAccess.get_sha256(stage)==Schema.sha(bytes):DirAccess.remove_absolute(stage)
		return _failure(e)
	return {"error":OK,"count":bundle.data.size()}

## Preview contains no file writes, game changes or newly earned marks.
func preview_from(path: String) -> Dictionary:
	cancel_preview()
	if Transaction.pending():return _failure(ERR_ALREADY_IN_USE)
	var bundle:=Schema.inspect_bundle(path)
	if bundle.state!=SafeFile.VALID:return _failure(ERR_INVALID_DATA,bundle.get("id",""),bundle.state)
	var plan:=Transaction.plan(bundle.data)
	if plan.error!=OK:return _failure(plan.error,plan.get("id",""))
	_preview={"path":path,"sha":bundle.sha,"plan":plan}
	var counts: Dictionary={"settings":0,"archive":0,"archive_stamps":0,"archive_read":0,"districts":0,"history":0,"extra":0,"offline":0}
	for id in bundle.data:
		if id in Schema.SETTINGS_IDS:counts.settings+=1
		elif id in Schema.ARCHIVE_IDS:counts.archive+=1
		elif id=="history":counts.history=bundle.details.history.results.size()
		elif id in Schema.OFFLINE_IDS:counts.offline+=1
		else:counts.extra+=1
	if bundle.details.has("archive"):
		for bits in bundle.details.archive.stamps.values():
			if int(bits)!=0:counts.archive_stamps+=1
	if bundle.details.has("reading"):counts.archive_read=bundle.details.reading.read.size()
	if bundle.details.has("regions"):counts.districts=bundle.details.regions.visited.size()
	return {"error":OK,"included":plan.included.duplicate(),"changed":plan.changed.duplicate(),"counts":counts}

func cancel_preview() -> void:
	_preview.clear()

func has_preview() -> bool:return not _preview.is_empty()

## Only the explicit preview confirmation button calls this. Revalidate
## selected artifact and destination snapshots rather than trust stale UI.
## Caller closes game on success; imports are never applied to live caches.
func stage_import() -> Error:
	if not has_preview():return ERR_INVALID_DATA
	var bundle:=Schema.inspect_bundle(_preview.path)
	if bundle.state!=SafeFile.VALID or bundle.sha!=_preview.sha:
		cancel_preview();return ERR_BUSY
	var plan:=Transaction.plan(bundle.data)
	if plan.error!=OK:
		cancel_preview();return plan.error
	if plan.actions!=_preview.plan.actions or plan.included!=_preview.plan.included:
		cancel_preview();return ERR_BUSY
	var e:=Transaction.prepare(plan.actions)
	cancel_preview()
	return e
