extends Node
## Fixtures are written only to a disposable named test archive. V1 facts,
## V2 derivation and independent region sidecar are validated independently.
const Profile := preload("res://scripts/bestiary/profile.gd")
const Catalog := preload("res://scripts/bestiary/catalog.gd")
const V2 := preload("res://scripts/bestiary/achievement_catalog_v2.gd")
const Regions := preload("res://scripts/bestiary/achievement_regions.gd")
const BASE := "user://bestiary_test_077_achievement_unit.json"
const SIDE := BASE+Regions.SUFFIX
const OLD := ["FIELD_ARCHIVIST_V1","FIELD_FIVE_OFFERINGS_V1","FIELD_FOUR_ADVERSARIES_V1","FIELD_GODFALL_V1"]
var checks:=0
var failures:=0
func check(label:String,ok:bool)->void:
	checks+=1
	if not ok:failures+=1
	print("[%s] %s"%["PASS" if ok else "FAIL",label])
func _write(path:String,bytes:String)->void:
	var f:=FileAccess.open(path,FileAccess.WRITE)
	if not f:return
	f.store_string(bytes);f.flush();f.close()
func _clean(path:String)->void:
	for ext in ["",".tmp",".bak",".next",".corrupt"]:
		if FileAccess.file_exists(path+ext):DirAccess.remove_absolute(path+ext)
func _ready()->void:
	_clean(BASE);_clean(SIDE)
	var stamps:Dictionary={}
	for id in Profile.ARCHIVIST_V1:stamps[id]=5 if id.begins_with("cat/") else 9
	stamps["boss/future_god"]=9
	var old:=JSON.stringify({"version":1,"stamps":stamps})+"\n"
	_write(BASE,old)
	var a:=Profile.new(BASE)
	check("unloaded profile cannot manufacture visits",not a.v2_available() and not a.mark_region_visited(&"forest") and a.durable_milestones().is_empty())
	a.load_local()
	var v1:=PackedStringArray(OLD)
	check("old four V1 API IDs exactly preserved; no V2 victory or visit fabricated",a.milestones()==v1 and a.durable_milestones()==v1 and a.milestones_v2().is_empty() and a.v2_progress().seen==1 and a.v2_progress().defeated==1 and a.v2_progress().districts==0 and FileAccess.get_file_as_string(BASE)==old and not FileAccess.file_exists(SIDE))
	check("fixed cohort stable five IDs / four district IDs, future is not included",V2.PANTHEON==[Catalog.GOD,Catalog.ORACLE,Catalog.REGENT,Catalog.BENGAL,Catalog.LUNAR] and V2.DISTRICTS==[&"forest",&"swamp",&"graveyard",&"ruins"] and V2.region_id(&"clearing")=="" and V2.region_id(&"future_zone")=="")
	check("campaign credits historical durable cats only, never opaque, unseen or unknown bosses", a.guardian_freed(Catalog.GOD) and not a.guardian_freed(Catalog.ORACLE) and not a.guardian_freed("boss/future_god") and not a.guardian_freed("cat/normal_cat"))
	var seen_events:Array=[]
	var v1_events:Array=[]
	a.v2_checkpoint_saved.connect(func(keys:PackedStringArray):seen_events.append(keys))
	a.checkpoint_saved.connect(func(keys:PackedStringArray):v1_events.append(keys))
	for id in V2.PANTHEON:
		if id!=Catalog.GOD:a.stamp(id,Catalog.SEEN)
	check("unpersisted sightings do not grant any V2 or durable ID",a.v2_progress().seen==1 and a.milestones_v2().is_empty() and seen_events.is_empty() and a.durable_milestones()==v1)
	check("successful old archive checkpoint awards pantheon seen only, original signal unchanged",a.flush()==OK and a.milestones_v2()==PackedStringArray([V2.PANTHEON_SEEN]) and a.v2_progress().seen==5 and a.v2_progress().defeated==1 and seen_events==[PackedStringArray([V2.PANTHEON_SEEN])] and v1_events==[v1] and a.milestones()==v1)
	for id in V2.PANTHEON:
		if id!=Catalog.GOD:a.stamp(id,Catalog.DEFEATED)
	check("pending defeat facts do not count as durable wins",a.v2_progress().defeated==1 and a.milestones_v2().size()==1)
	check("unwritten frees never leak a rescue story",not a.guardian_freed(Catalog.ORACLE))
	var boss_ids:=PackedStringArray([V2.PANTHEON_SEEN,V2.PANTHEON_DEFEATED])
	check("all five actually recorded defeated adds only second V2 ID",a.flush()==OK and a.milestones_v2()==boss_ids and a.v2_progress().defeated==5 and seen_events.size()==2 and seen_events[-1]==boss_ids and v1_events.size()==2 and v1_events[-1]==v1)
	check("all and only five rescued guardian pages survive the durable checkpoint",V2.PANTHEON.all(func(id):return a.guardian_freed(id)))
	check("repeat stamp/flush emits neither duplicate checkpoint nor re-award",not a.stamp(Catalog.LUNAR,Catalog.DEFEATED) and a.flush()==OK and a.flush_v2()==OK and v1_events.size()==2 and seen_events.size()==2)
	var file_before:=FileAccess.get_file_as_string(BASE)
	var a2:=Profile.new(BASE);a2.load_local()
	check("restart derives historical genuine expanded boss bits, not any region",a2.milestones_v2()==boss_ids and a2.v2_progress().districts==0 and a2.milestones()==v1 and not FileAccess.file_exists(SIDE))
	check("unknown / clearing zones are not visit achievements",not a.mark_region_visited(&"clearing") and not a.mark_region_visited(&"future_zone") and a.regions.durable_ids().is_empty())
	for i in V2.DISTRICTS.size():
		var zone:=V2.DISTRICTS[i]
		check("visit %s pending does not grant durable progress"%zone,a.mark_region_visited(zone) and a.v2_progress().districts==i and not a.mark_region_visited(zone))
		check("visit %s commits alone; unchanged V1 bytes and signal"%zone,a.flush_v2()==OK and a.v2_progress().districts==i+1 and FileAccess.get_file_as_string(BASE)==file_before and v1_events.size()==2)
		if i<3:check("subset never grants all four visits",a.milestones_v2()==boss_ids and seen_events.size()==2)
	var all:=boss_ids.duplicate();all.append(V2.FOUR_DISTRICTS)
	var union:=v1.duplicate();union.append_array(all)
	check("all four real facts award stable third V2 ID exactly once",a.milestones_v2()==all and a.durable_milestones()==union and a.all_milestones()==union and a.milestones()==v1 and seen_events.size()==3 and seen_events[-1]==all)
	a2.load_local()
	check("restart sees independent visit sidecar and exact stable union",a2.durable_milestones()==union and a2.regions.durable_ids()==["region/forest","region/graveyard","region/ruins","region/swamp"])
	var valid_side:=FileAccess.get_file_as_string(SIDE)
	_write(SIDE,"corrupt region primary")
	a2.load_local()
	check("corrupt primary recovers previous valid backup, does not claim missing fourth visit",a2.v2_progress().districts==3 and a2.milestones_v2()==boss_ids)
	check("repair retains malformed original and prior valid backup",a2.mark_region_visited(&"ruins") and a2.flush_v2()==OK and a2.durable_milestones()==union and FileAccess.get_file_as_string(SIDE+".corrupt")=="corrupt region primary")
	_clean(SIDE)
	_write(SIDE,JSON.stringify({"version":1,"visited":["region/forest","region/future_zone","expansion/opaque-id"],"future_extra":{"marker":[1,"keep"]}}))
	a2.load_local()
	check("opaque compatible IDs do not inflate fixed region progress",a2.v2_progress().districts==1 and a2.regions.durable_ids().size()==3 and a2.milestones_v2()==boss_ids)
	check("known-version extra fields and opaque IDs survive new visit",a2.mark_region_visited(&"swamp") and a2.flush_v2()==OK)
	var extra:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(SIDE))
	check("opaque fields preserved, stable sorted IDs",extra.visited==["expansion/opaque-id","region/forest","region/future_zone","region/swamp"] and extra.future_extra.marker.size()==2 and extra.future_extra.marker[0]==1 and extra.future_extra.marker[1]=="keep")
	var future:='{"version":2,"visited":["region/ruins"],"opaque":"preserve"}'
	for ext in ["",".tmp",".bak",".next",".corrupt"]:
		_clean(SIDE)
		if ext!="":_write(SIDE,valid_side)
		_write(SIDE+ext,future);a2.load_local()
		check("future sidecar %s protected, region unavailable, no loss of durable boss facts"%ext,not a2.regions.available() and not a2.v2_progress().regions_available and a2.milestones_v2()==boss_ids and not a2.mark_region_visited(&"swamp") and a2.flush_v2()==OK and FileAccess.get_file_as_string(SIDE+ext)==future)
	for bad in [["region/forest","region/forest"],["region/forest",3],["region/forest","../bad"],["REGION/forest"],["region/"],["region/"+"a".repeat(130)]]:
		_clean(SIDE);_write(SIDE,JSON.stringify({"version":1,"visited":bad}));a2.load_local()
		check("invalid sidecar whole list rejected",a2.v2_progress().districts==0 and a2.regions.durable_ids().is_empty() and a2.milestones_v2()==boss_ids)
	_clean(SIDE);var oversized:="x".repeat(Regions.CAP+1);_write(SIDE,oversized);a2.load_local()
	check("oversize unknown payload cannot be overwritten",not a2.regions.available() and not a2.mark_region_visited(&"ruins") and FileAccess.get_file_as_string(SIDE)==oversized)
	_clean(SIDE);_write(SIDE,valid_side)
	var main_future:='{"version":2,"stamps":{"boss/great_one":9}}'
	_write(BASE,main_future);a2.load_local()
	check("future main archive disables all V2 guarantees and region writes",a2.read_only and not a2.v2_available() and a2.durable_milestones().is_empty() and not a2.mark_region_visited(&"forest") and FileAccess.get_file_as_string(BASE)==main_future and FileAccess.get_file_as_string(SIDE)==valid_side)
	check("future archive does not reveal a rescue or dawn", not a2.guardian_freed(Catalog.GOD))
	_write(BASE,file_before);_clean(SIDE);a2.load_local()
	check("pending visits initially unavailable to bridge",a2.mark_region_visited(&"swamp") and a2.v2_progress().districts==0)
	_write(BASE,main_future)
	check("external future main introduced before flush is untouched",a2.flush_v2()!=OK and a2.read_only and not FileAccess.file_exists(SIDE) and FileAccess.get_file_as_string(BASE)==main_future)
	# File failure: no durable grant until same pending fact succeeds.
	var missing:=BASE+".dir";var needy_path:=missing+"/regions.json"
	_clean(needy_path);DirAccess.remove_absolute(missing)
	var needy:=Regions.new(needy_path);needy.load_local()
	check("missing directory error preserves pending fact but no durable visit",needy.mark("region/forest") and needy.flush()!=OK and needy.pending() and needy.durable_ids().is_empty())
	DirAccess.make_dir_absolute(missing)
	check("retry saves the same pending fact once after storage becomes available",needy.flush()==OK and needy.durable_ids()==["region/forest"] and not needy.pending() and not needy.mark("region/forest"))
	_clean(needy_path);DirAccess.remove_absolute(missing)
	_clean(BASE);_clean(SIDE)
	print("checks: %d    failures: %d\nRESULT: %s"%[checks,failures,"ALL PASS" if failures==0 else "FAILURES PRESENT"])
	TestExit.quit(get_tree(),0 if failures==0 else 1)
