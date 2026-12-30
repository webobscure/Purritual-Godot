class_name AttackHitbox
extends Area3D
## A damage volume that is closed by default and opened for an explicit window.
##
## The 2D build's rule is kept exactly: gameplay decides when damage happens, the
## animation only illustrates it. Nothing here reads an animation's progress, and the
## animation never calls into damage. Open it, it hurts; close it, it does not.

signal hit_landed(target: Node, amount: int)
## Value-only observation of the same accepted hit. Keeps the contact at its
## pre-callback position even if Health damage synchronously moves or kills the body.
signal hit_contact_landed(at: Vector3, away: Vector3, amount: int, run_number: int)

const ImpactContactScript := preload("res://scripts/presentation/impact_contact.gd")

@export var damage: int = 1
var attacker_id: StringName = &""
var wound_kind: StringName = &"unattributed"
var attack_run := -1
## Optional per-dagger swing augmentation; non-dagger and legacy volumes leave null.
var dagger_bonus_provider: Node
## Each target may be hit at most once per open window.
var _already_hit: Array[int] = []
var _open: bool = false
var _impact_sent := false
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
	_impact_sent = false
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
	var observe_contact := hit_contact_landed.has_connections()
	var contact := Transform3D(Basis.IDENTITY, Vector3.INF)
	var pending := Callable()
	var contact_run := RunState.run_number
	var source_body := owner as Node3D
	var at := source_body.global_position if is_instance_valid(source_body) else global_position
	# A charged Bell also needs the same snapshot if no base marker listens.
	if observe_contact or is_instance_valid(dagger_bonus_provider):
		var target_body := health.get_parent() as Node3D
		if target_body == null:
			target_body = node as Node3D
		contact = ImpactContactScript.snapshot(target_body, at, -global_transform.basis.z)
		pending = ImpactContactScript.capture_surface(target_body, contact)
	# The bonus shares this Health transaction, including target-side mitigation,
	# invulnerability and the original actual-amount feedback. Reserve before
	# invoking any synchronous damage/death listeners; a rejected hit restores it.
	var provider := dagger_bonus_provider
	var extra: int = provider.reserve_dagger_bonus(health) if damage > 0 and is_instance_valid(provider) else 0
	var actual := health.apply_described_damage_amount(damage + extra, owner, attacker_id, wound_kind, attack_run, at, not _impact_sent)
	if actual > 0:
		_impact_sent = true
	if actual > 0 and contact_run == RunState.run_number and (observe_contact or extra > 0):
		contact = ImpactContactScript.accepted(contact, pending)
	if extra > 0 and is_instance_valid(provider):
		provider.finish_dagger_bonus(actual, contact_run, contact.origin)
	if actual > 0:
		hit_landed.emit(node, actual)
		if observe_contact and contact.origin.is_finite() and RunState.run_number == contact_run:
			hit_contact_landed.emit(contact.origin, -contact.basis.z, actual, contact_run)

func _find_health(node: Node) -> Health:
	var probe: Node = node
	while probe != null:
		var found := probe.get_node_or_null("Health")
		if found is Health:
			return found
		probe = probe.get_parent()
	return null
