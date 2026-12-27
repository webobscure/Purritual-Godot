class_name ProfileCompatibilityJourneyTree
extends "res://tests/newcomer_journey.gd"
## Real F5 from contract-derived old saves, explicit native profile migration
## then a separate boot. This fixture is not a recorded historical player run.
const Schema:=preload("res://scripts/profile_transfer/bundle_schema.gd")
const Tx:=preload("res://scripts/profile_transfer/profile_transaction.gd")
const SafeFile:=preload("res://scripts/core/safe_profile_file.gd")
var Archive:Script
var Catalog:Script
const Trials:=preload("res://scripts/challenges/optional_challenge_profile.gd")
const Cover:=preload("res://scripts/ui/grimoire_cover_profile.gd")
const History:=preload("res://scripts/history/run_history_profile.gd")
const V1:=["FIELD_ARCHIVIST_V1","FIELD_FIVE_OFFERINGS_V1","FIELD_FOUR_ADVERSARIES_V1","FIELD_GODFALL_V1"]
const TEST_ARCHIVE:="user://bestiary_test_080_compat.json"
var phase:String
var scenario:String
var transfer:Node
var port:String

func snapshot()->Dictionary:
	var result:Dictionary={}
	for id in Schema.IDS:
		for suffix in Schema.MUTABLE_SUFFIXES+Schema.PROTECTED_SUFFIXES:
			var p:=Schema.path_for(id,suffix)
			if FileAccess.file_exists(p):result[p]=FileAccess.get_sha256(p)
	return result

func _journey()->void:
	if not expect(_isolated(),"disposable 080 historical contract fixture"):return
	phase=OS.get_environment("PURRITUAL_COMPAT_PHASE");scenario=OS.get_environment("PURRITUAL_COMPAT_CASE");port=OS.get_environment("PURRITUAL_COMPAT_PORT")
	transfer=root.get_node("ProfileTransfer");run_state=root.get_node("RunState");language=root.get_node("Language")
	var access:=root.get_node("Accessibility");var inputs:=root.get_node("InputSetup")
	var applied:=phase=="boot" and scenario in ["d23","v1"]
	var expected_status:="none" if phase=="prepare" else ("imported" if applied else "rolled_back")
	if not expect(String(transfer.startup_status.status)==expected_status,"real first autoload transaction status "+str(transfer.startup_status)):return
	root.size=Vector2i(850,480)
	if not expect(language.current==("en" if applied else "ru"),"actual saved unversioned D23 locale honored before F5"):return
	var legacy_settings:=scenario!="d23" or applied
	if not expect(inputs.key_name(&"move_up")==("I" if legacy_settings else "W") and inputs.mouse_name(&"attack")==("MMB" if legacy_settings else "LMB") and InputMap.action_has_event(&"move_up",_physical(KEY_I if legacy_settings else KEY_W)),"native InputMap retains old V1 primary remap or original D23 default"):return
	if not expect(access.large_text==(legacy_settings and not applied) and access.reduced==(legacy_settings and not applied) and access.stored_volume(&"master")== (72 if applied else (39 if legacy_settings else 100)),"actual initial accessibility/audio values, no invented D23 preferences"):return
	Archive=load("res://scripts/bestiary/profile.gd");Catalog=load("res://scripts/bestiary/catalog.gd")
	var p=Archive.new();p.load_local()
	if scenario=="future":
		var protected:=snapshot()
		if not expect(p.read_only and p.bits(Catalog.GOD)==9 and p.durable_milestones().is_empty() and not p.stamp("boss/briar_regent",Catalog.SEEN),"future D23/V1 backup protects visible old facts but grants nothing new"):return
		var old_collect:=Schema.collect()
		if not expect(old_collect.state==SafeFile.BLOCKED and old_collect.id=="archive" and transfer.preview_from(port+"/incoming.json").error!=OK and not transfer.has_preview() and not Tx.pending() and snapshot()==protected,"079 export and import refuse protected future archive, all bytes unchanged"):return
		var old_game:=await arrival(MAIN)
		if old_game==null or not await hunt(old_game):return
		var old_recorder:Node=old_game.get_node("BestiaryRecorder")
		if not expect(old_recorder.use_test_profile(TEST_ARCHIVE) and old_recorder.prepare() and old_recorder.profile.read_only,"real F5 copied protected archive recognized as read-only"):return
		old_recorder._hunt_complete=true;await ticks(6)
		if not expect(old_recorder._delivery.queue.pending().is_empty() and not FileAccess.file_exists(TEST_ARCHIVE+".sink.json") and not FileAccess.file_exists(TEST_ARCHIVE+".delivery.json") and snapshot()==protected,"no queue or sink from protected historic checkpoint on actual F5"):return
		print("checks: %d    failures: 0\nRESULT: ALL PASS"%checks);quit(0);return
	if not expect(p.durable_milestones()==PackedStringArray(V1) and p.bits("future/opaque")==1 and p.bits("boss/briar_regent")== (Catalog.SEEN if applied else 0),"D23 opaque facts preserved and exact old four milestones, no V2 grant"):return
	var modern:=scenario in ["recovery","force","interrupted"]
	if not expect(p.regions.durable_ids().size()==(2 if modern else 0) and p.is_read("cat/normal_cat")==modern and ("cat/normal_cat" in p.unread_ids())!=modern and not "future/opaque" in p.unread_ids(),"no inferred reads/district visits from old archive; modern sidecars kept separate"):return
	var history:=History.new();history.load_local();var trials:=Trials.new();trials.load_local();var cover:=Cover.new();cover.load_local()
	if not expect(history.rows().size()==(1 if modern else 0) and (not modern or history.rows()[0].run_seed=="9007199254740993") and trials.last_result().is_empty() and not trials.selected().values().has(true) and not cover.is_unlocked() and cover.selected()=="original","no false challenge reward/history from old D23 achievements; modern exact 64-bit seed retained"):return
	var before:=snapshot()
	var game:=await arrival(MAIN)
	if game==null:return
	await ticks(4)
	var guide:=get_first_node_in_group("first_run_guide")
	if not expect(is_instance_valid(guide) and guide.has_seen_guide() and not guide.is_open(),"actual F5 honors old guide seen=true, no repeated tutorial"):return
	if not await hunt(game):return
	var recorder:Node=game.get_node("BestiaryRecorder")
	if not expect(recorder._delivery==null and not recorder._genuine(),"ordinary unattended headless cannot touch default archive delivery"):return
	# The old bytes were copied under an expressly disposable recorder name by
	# the fixture before boot. No artificial combat, stamps or event emission.
	if not expect(recorder.use_test_profile(TEST_ARCHIVE) and recorder.prepare(),"genuine F5 recorder attaches to the copied historical archive only"):return
	recorder._hunt_complete=true
	await ticks(6)
	var q=recorder._delivery.queue
	if not expect(q.pending().is_empty() and q.acknowledged()==PackedStringArray(V1) and recorder.profile.durable_milestones()==PackedStringArray(V1),"real ordinary recorder reconciles and locally acknowledges exactly four historic facts"):return
	var sink:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(TEST_ARCHIVE+".sink.json"))
	if not expect(sink.backend=="local_preview_v1" and sink.accepted==V1 and snapshot()==before,"only local preview adapter; actual managed old bytes unchanged through F5"):return
	var collection:=Schema.collect()
	var count:=12 if modern else (5 if legacy_settings else 3)
	if not expect(collection.state==SafeFile.VALID and collection.data.size()==count,"portable collection accepts historical formats and contains only present managed files"):return
	if not expect(collection.data.archive==FileAccess.get_file_as_string(Schema.path_for("archive")) and collection.data.guide==FileAccess.get_file_as_string(Schema.path_for("guide")) and collection.data.language==FileAccess.get_file_as_string(Schema.path_for("language")),"D23 original UTF8 bytes, opaque facts and cfg sections unchanged in export"):return
	if scenario=="recovery":
		if not expect(FileAccess.get_file_as_bytes(Schema.path_for("accessibility"))==FileAccess.get_file_as_bytes(Schema.path_for("accessibility",".new")) and FileAccess.get_file_as_bytes(Schema.path_for("controls"))==FileAccess.get_file_as_bytes(Schema.path_for("controls",".bak")) and FileAccess.get_file_as_string(Schema.path_for("controls",".corrupt"))=='{"interrupted":' and FileAccess.get_file_as_bytes(Schema.path_for("history"))==FileAccess.get_file_as_bytes(Schema.path_for("history",".new")) and not Tx.pending(),"native owners restore validated staged/backup bytes and keep damaged original + old history backup"):return
		print("checks: %d    failures: 0\nRESULT: ALL PASS"%checks);quit(0);return
	if phase=="prepare":
		var result:Dictionary=transfer.preview_from(port+"/incoming.json")
		if not expect(result.error==OK and transfer.has_preview() and not Tx.pending() and snapshot()==before,"actual explicit preview validates aged/new mixed files without writes"):return
		transfer.cancel_preview()
		if not expect(not transfer.has_preview() and snapshot()==before and not Tx.pending(),"cancel leaves every historical byte unchanged"):return
		if not expect(transfer.preview_from(port+"/incoming.json").error==OK and transfer.stage_import()==OK and Tx.pending() and snapshot()==before,"explicit stage only; real managed old bytes unchanged until next native boot"):return
	else:
		if not expect(not Tx.pending() and snapshot()==before,"confirmed import or rollback completed before profile owners loaded"):return
	print("checks: %d    failures: 0\nRESULT: ALL PASS"%checks);quit(0)

func _physical(code:Key)->InputEventKey:
	var e:=InputEventKey.new();e.physical_keycode=code;return e
