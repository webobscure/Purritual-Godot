extends RefCounted
## One wind-up ticket and one live existing echo per Bellringer. No independent
## timer, global registry, reward resource, or extra combat/spawn RNG.
var _serial := 0
var pending := -1
var _director: WeakRef
var _echo: WeakRef

func live_echo() -> Node3D:
	var e := _echo.get_ref() as Node3D if _echo != null else null
	return e if is_instance_valid(e) and e.is_in_group("enemies") and not e.is_queued_for_deletion() else null

func start(owner: Node3D) -> bool:
	if pending >= 0 or live_echo() != null: return false
	var director := owner.get_tree().get_first_node_in_group("wave_director")
	if not is_instance_valid(director) or not director.has_method("reserve_bell_slot"): return false
	_serial += 1
	if not director.reserve_bell_slot(owner,_serial): return false
	_director = weakref(director)
	pending = _serial
	return true

func cancel(owner: Node3D) -> void:
	var ticket := pending
	pending = -1
	var d := _director.get_ref() as Node if _director != null else null
	if ticket >= 0 and is_instance_valid(d):
		d.cancel_bell_slot(owner,ticket)

func release(owner: Node3D) -> bool:
	var ticket := pending
	pending = -1
	var d := _director.get_ref() as Node if _director != null else null
	if ticket < 0 or not is_instance_valid(d): return false
	var e: Node3D = d.release_bell_slot(owner,ticket)
	if is_instance_valid(e):
		_echo = weakref(e)
		return true
	return false
