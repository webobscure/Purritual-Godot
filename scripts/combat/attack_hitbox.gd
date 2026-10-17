class_name AttackHitbox
extends Area3D
## A damage volume that is closed by default and opened for an explicit window.
##
## The 2D build's rule is kept exactly: gameplay decides when damage happens, the
## animation only illustrates it. Nothing here reads an animation's progress, and the
## animation never calls into damage. Open it, it hurts; close it, it does not.

signal hit_landed(target: Node, amount: int)

@export var damage: int = 1
## Each target may be hit at most once per open window.
var _already_hit: Array[int] = []
var _open: bool = false
## True while this area's own body/area signal is being handled. Godot refuses to change
## `monitoring` then, so close() defers that one step (Stage D10-FIX-01: a swipe that kills
## the player ends the fight from inside the paw's own signal).
var _in_signal: bool = false

func _ready() -> void:
	monitoring = false
	monitorable = false
	body_entered.connect(_on_body_entered)
	area_entered.connect(_on_area_entered)

func is_open() -> bool:
	return _open

func open() -> void:
	_already_hit.clear()
	_open = true
	monitoring = true
	# Anything already overlapping when the window opens must still be hit, otherwise a
	# target standing inside the paw takes nothing.
	for body in get_overlapping_bodies():
		_try_hit(body)
	for area in get_overlapping_areas():
		_try_hit(area)

func close() -> void:
	_open = false
	_already_hit.clear()
	if _in_signal:
		_stop_monitoring_if_closed.call_deferred()
	else:
		monitoring = false

func _stop_monitoring_if_closed() -> void:
	if not _open:
		monitoring = false

func _on_body_entered(body: Node) -> void:
	_in_signal = true
	_try_hit(body)
	_in_signal = false

func _on_area_entered(area: Node) -> void:
	_in_signal = true
	_try_hit(area)
	_in_signal = false

func _try_hit(node: Node) -> void:
	if not _open or node == null:
		return
	var id := node.get_instance_id()
	if _already_hit.has(id):
		return
	var health := _find_health(node)
	if health == null:
		return
	_already_hit.append(id)
	if health.apply_damage(damage, owner):
		hit_landed.emit(node, damage)

func _find_health(node: Node) -> Health:
	var probe: Node = node
	while probe != null:
		var found := probe.get_node_or_null("Health")
		if found is Health:
			return found
		probe = probe.get_parent()
	return null
