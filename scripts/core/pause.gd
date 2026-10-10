extends Node
## The one place that pauses the game. Systems ask for a pause by naming a reason and let
## go of that same reason; the game is paused while any reason is held, so one system
## cannot unpause another's pause by accident. Asking twice for one reason is asking once.
##
## Paused means the scene tree is paused: physics, the player, cats, enemies, the level's
## timers, Health's i-frames, RunState's timed modifiers and every tween bound to a node
## stop. What must keep running is marked PROCESS_MODE_ALWAYS: this node, HitStop,
## ViewModes, the debug overlay (so R restarts a paused game) and, later, the screens
## that ask the player something.
##
## A new run starts unpaused: RunState.begin_run() clears every reason. That covers R and
## scene reloads, which would otherwise carry a paused tree into the new scene.

signal changed(paused: bool)

var _reasons: Dictionary = {}

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS

func request(reason: StringName) -> void:
	_reasons[reason] = true
	_apply()

func release(reason: StringName) -> void:
	_reasons.erase(reason)
	_apply()

func is_paused() -> bool:
	return not _reasons.is_empty()

func holds(reason: StringName) -> bool:
	return _reasons.has(reason)

func reasons() -> Array:
	return _reasons.keys()

func clear_all() -> void:
	_reasons.clear()
	_apply()

func _apply() -> void:
	var want := not _reasons.is_empty()
	if get_tree() == null:
		return
	if get_tree().paused != want:
		get_tree().paused = want
		changed.emit(want)
