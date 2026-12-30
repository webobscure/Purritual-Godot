extends RefCounted
## Presentation-only prewarm. The real LevelFlow boss selection stays
## authoritative. No time extension, state, RNG, floor or combat decisions.
const BENGAL:=&"bengal_huntress"
const SCENE="res://scenes/entities/bosses/bengal_huntress.tscn"
const SKIN="res://assets/models/great_one/bengal/standing/bengal_standing_pilot.glb"
const CACHE="res://scripts/bosses/bengal_native_support_cache.res"
const LEGACY_LIBRARY="res://assets/models/great_one/export/boss_feline_anatomy.res"
const LEGACY_COAT="res://assets/models/great_one/bengal/bengal_coat.png"
# Do NOT thread-load the actor PackedScene or scripts: actual repeated
# isolated engine tests found RefCounted leaks on this pinned engine.
# Only the independently clean binary mesh/texture/data/skin resources.
const PATHS:=[LEGACY_LIBRARY,LEGACY_COAT,SKIN,CACHE]
# Resolve only the tiny Resource data declaration on the main thread. No
# heavy assets are preloaded at boot.
const CacheData=preload("bengal_native_cache.gd")
# Retain a cancelled request until it can be drained without blocking, but
# never have two competing sets of the same paths across restarts.
static var inflight:Array[RefCounted]=[]
var _tree:SceneTree
var _run:=-1
var _wanted:=false
var _pending:Dictionary={}
var _queue:Array[String]=[]
var _held:Dictionary={}
var report:Dictionary={}
var _start_us:=0

func begin(tree:SceneTree,run_number:int)->bool:
	if tree==null or not inflight.is_empty():return false
	_tree=tree;_run=run_number;_wanted=true;_start_us=Time.get_ticks_usec()
	report={"run":_run,"predicted":String(BENGAL),"requested":[],"ready":[],"failed":[],"held_at_spawn":[]}
	inflight.append(self)
	_queue.assign(PATHS)
	_start_next()
	if _pending.is_empty():cancel();return false
	_tree.process_frame.connect(poll_ready)
	return true

func _start_next()->void:
	# One background load at a time. Avoid duplicate script/dependency
	# decoding across parallel loader subtasks; it also bounds CPU bursts.
	if not _wanted or not _pending.is_empty():return
	while not _queue.is_empty():
		var path:String=_queue.pop_front()
		if not ResourceLoader.exists(path):report.failed.append(path);continue
		var hint:="PackedScene" if path==SKIN else "Resource"
		var code:=ResourceLoader.load_threaded_request(path,hint,false,ResourceLoader.CACHE_MODE_REUSE)
		if code==OK:_pending[path]=true;report.requested.append(path);return
		report.failed.append(path)

func poll_ready()->void:
	for path:String in _pending.keys():
		var status:=ResourceLoader.load_threaded_get_status(path)
		if status==ResourceLoader.THREAD_LOAD_IN_PROGRESS:continue
		_pending.erase(path)
		if status==ResourceLoader.THREAD_LOAD_LOADED:
			# Explicitly only after LOADED. Holding the exact cache resource
			# guarantees the original synchronous load(path) can reuse it.
			var item:=ResourceLoader.load_threaded_get(path)
			if item!=null and item.resource_path==path and (path==CACHE or (path==SKIN and item is PackedScene) or (path==LEGACY_LIBRARY and item is MeshLibrary) or (path==LEGACY_COAT and item is Texture2D)):
				if _wanted:_held[path]=item;report.ready.append(path)
			else:report.failed.append(path)
		else:report.failed.append(path)
	if _pending.is_empty():
		if _wanted:_start_next()
		else:_dispose()

func match_actual(run_number:int,id:StringName,scene:PackedScene)->bool:
	poll_ready()
	var matching:=_wanted and run_number==_run and id==BENGAL and scene!=null and scene.resource_path==SCENE
	report["match"]=matching;report["hold_elapsed_us"]=Time.get_ticks_usec()-_start_us
	if matching:report["held_at_spawn"]=_held.keys().duplicate()
	else:cancel()
	return matching

func finish_after_spawn()->Dictionary:
	var result:=report.duplicate(true);cancel();return result

func cancel()->void:
	_wanted=false;_held.clear();_queue.clear()
	# If resources are not yet finished, retain a small callback instead of
	# waiting. A run reset/title transition will not leak completed loads.
	if _pending.is_empty():_dispose()

func _dispose()->void:
	var _keep_alive:RefCounted=self
	if is_instance_valid(_tree) and _tree.process_frame.is_connected(poll_ready):_tree.process_frame.disconnect(poll_ready)
	inflight.erase(self);_tree=null
