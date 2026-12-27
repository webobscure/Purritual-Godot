extends RefCounted
## Bridge from the genuine scene's already persisted archive. Signal payloads
## are not the authority: the profile's durable snapshot is read instead.
## Ordinary play uses only the local simulator. No platform SDK is loaded.
const Outbox := preload("res://scripts/achievements/delivery_queue.gd")
const LocalPreview := preload("res://scripts/achievements/local_preview_adapter.gd")
const Adapter := preload("res://scripts/achievements/delivery_adapter.gd")
const RETRY_SECONDS := 8.0
var queue: Outbox
var adapter: Adapter
var _source: WeakRef
var _valid_scene: Callable
var _next_retry := 0.0
var _last_earned := PackedStringArray()
var _synced := false

func _init(queue_path: String = Outbox.PATH, sink_path: String = LocalPreview.PATH, backend: Adapter = null) -> void:
	adapter = backend if backend != null else LocalPreview.new(sink_path)
	queue = Outbox.new(queue_path, adapter.backend_id())

func attach(profile: RefCounted, genuine: Callable) -> bool:
	if _source != null or profile == null or not genuine.is_valid() or not bool(genuine.call()) \
			or not profile.has_method("durable_milestones") or not profile.has_signal("checkpoint_saved") \
			or not profile.has_signal("v2_checkpoint_saved"):
		return false
	_source = weakref(profile)
	_valid_scene = genuine
	profile.connect("checkpoint_saved",_checkpoint)
	profile.connect("v2_checkpoint_saved",_checkpoint)
	queue.load_local()
	_enqueue()
	return true

func detach() -> void:
	var profile: Object = _source.get_ref() if _source != null else null
	if profile != null:
		profile.disconnect("checkpoint_saved",_checkpoint)
		profile.disconnect("v2_checkpoint_saved",_checkpoint)
	_source = null
	_valid_scene = Callable()

func _eligible() -> bool:
	return _source != null and _source.get_ref() != null and _valid_scene.is_valid() and bool(_valid_scene.call())

func _checkpoint(_names: PackedStringArray) -> void:
	# Ignore forged/replayed payloads. Queue writes only the profile's confirmed
	# durable facts; do not make frequent adapter attempts for every stamp.
	_enqueue()

func _enqueue() -> bool:
	if not _eligible(): return false
	var profile: RefCounted = _source.get_ref()
	if profile.read_only: return false
	var earned: PackedStringArray = profile.call("durable_milestones")
	# Durable query rechecks external future archive copies before new deliveries.
	if profile.read_only: return false
	if _synced and _last_earned == earned: return true
	var error := queue.reconcile(earned)
	_synced = error == OK
	if _synced: _last_earned = earned.duplicate()
	return _synced

## Pausable scene time only. A durable failure stays on disk and is retried at
## a bounded cadence or next normal scene; no blocking network/polling ever.
func tick(delta: float) -> void:
	if not _eligible(): return
	_next_retry -= delta
	if _next_retry > 0.0: return
	_next_retry = RETRY_SECONDS
	if _synced and queue.pending().is_empty(): return
	queue.load_local()
	_synced = false
	if _enqueue(): queue.retry(adapter)
