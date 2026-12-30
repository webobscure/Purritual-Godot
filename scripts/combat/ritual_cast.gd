class_name RitualCast
extends Node
## A manually committed ritual fan. One release after a game-time wind-up:
## damage and cooldown live here, presentation only receives begin/release/cancel.
## No collision area, animation callback, extra weapon, or upgrade can change its timing.
##
## The origin and horizontal direction are locked at the press. Targets are sampled
## at release against the filled fan and their horizontal body circles, so movement
## during wind-up matters without making the spell follow the player or the mouse.

const EPSILON := 0.00001
const RitualCastViewScript := preload("res://scripts/presentation/ritual_cast_view.gd")
const ImpactContactScript := preload("res://scripts/presentation/impact_contact.gd")
const HALF_ANGLE := deg_to_rad(Balance.RITUAL_CAST_HALF_ANGLE_DEG)

## Observational events for the separate character gesture. A listener cannot decide
## when the weapon hits: these are emitted at the existing gameplay transitions.
signal gesture_windup(windup_s: float)
signal gesture_release
signal gesture_cancelled
## Once per real release, the first surviving accepted target in the same
## deterministic damage order; used by Oathfang, not an additional hit.
signal markable_hit(target: Node3D, cast_run: int)

## An isolated practice scene may bind one inert receiver, never an Enemy or boss.
## Ordinary runs leave this unset; no new group or candidate search is needed.
var _practice_health: Health
var _practice_radius := 0.0

var player: Node3D
var view: RitualCastViewScript
## All clocks in gameplay seconds. Cooldown begins at acceptance, even on a miss.
var remaining: float = 0.0
var windup_left: float = 0.0
var pending: bool = false
var origin := Vector3.ZERO
var direction := Vector3.FORWARD
var last_hit_count: int = 0

var _cast_phase: String = ""
var _cast_run: int = -1
var _published_remaining: float = -1.0
var _published_available: bool = false

func set_practice_receiver(h: Health, radius: float) -> void:
	if RunState.mode != RunState.Mode.PRACTICE or not is_instance_valid(h) \
			or not h.is_inside_tree() or not is_finite(radius) or radius <= 0.0:
		return
	_practice_health = h
	_practice_radius = radius

func _ready() -> void:
	Pause.changed.connect(_on_pause_changed)
	_publish(true)

func is_available() -> bool:
	return remaining <= 0.0 and not pending and _can_cast()

func try_cast(aim: Vector3) -> bool:
	if not is_available() or not aim.is_finite():
		return false
	aim.y = 0.0
	if aim.length_squared() <= EPSILON * EPSILON:
		return false
	origin = player.global_position
	direction = aim.normalized()
	_cast_phase = player._level_state
	_cast_run = RunState.run_number
	remaining = Balance.RITUAL_CAST_COOLDOWN_S
	windup_left = Balance.RITUAL_CAST_WINDUP_S
	pending = true
	last_hit_count = 0
	if is_instance_valid(view):
		view.begin_windup(origin, direction, Balance.RITUAL_CAST_REACH_M, HALF_ANGLE, windup_left)
	gesture_windup.emit(windup_left)
	_publish(true)
	return true

## Called once per player physics tick, with Engine.time_scale already reflected in delta.
## A pause stops both clocks; a control or combat-state lock interrupts an unspent cast.
func tick(delta: float) -> void:
	if pending and not _commitment_valid():
		cancel()
	if _temporarily_paused() or not is_finite(delta) or delta <= 0.0:
		_publish()
		return
	remaining = maxf(0.0, remaining - delta)
	if remaining <= EPSILON:
		remaining = 0.0
	if pending:
		windup_left = maxf(0.0, windup_left - delta)
		if windup_left <= EPSILON:
			windup_left = 0.0
			_release()
	_publish()

## The player's control lock, combat phase or death changed. A regular pause is NOT an
## interruption: the accepted cast simply waits until its game-time clock moves again.
func context_changed() -> void:
	if not _can_cast(true) or (pending and not _commitment_valid()):
		cancel()
	else:
		_publish()

func _clear_commitment() -> void:
	var had_commitment := pending or _cast_run >= 0
	pending = false
	windup_left = 0.0
	_cast_phase = ""
	_cast_run = -1
	if is_instance_valid(view):
		view.cancel()
	if had_commitment:
		gesture_cancelled.emit()

func cancel() -> void:
	var was_pending := pending
	_clear_commitment()
	# A canceled accepted cast still spent its cooldown. Only a new run resets it.
	_publish(was_pending)

func reset() -> void:
	_practice_health = null
	_practice_radius = 0.0
	_clear_commitment()
	remaining = 0.0
	last_hit_count = 0
	origin = Vector3.ZERO
	direction = Vector3.FORWARD
	_publish(true)

func _on_pause_changed(_paused: bool) -> void:
	_publish()

func _temporarily_paused() -> bool:
	if not is_inside_tree() or get_tree().paused:
		return true
	var modal: ModalDirector = get_tree().get_first_node_in_group("modal_director") as ModalDirector
	return modal != null and modal.any_open()

## ignore_pause is used to distinguish a suspended clock from a canceled combat action.
func _can_cast(ignore_pause: bool = false) -> bool:
	if not is_instance_valid(player) or not player.is_inside_tree() or player.is_queued_for_deletion():
		return false
	var h := player.get_node_or_null("Health") as Health
	if h == null or not h.is_alive() or not player.control_enabled:
		return false
	if player._level_state not in ["HUNT", "BOSS_FIGHT"]:
		return false
	return ignore_pause or not _temporarily_paused()

func _commitment_valid() -> bool:
	return _can_cast(true) and player._level_state == _cast_phase and RunState.run_number == _cast_run

func _publish(force: bool = false) -> void:
	var available := is_available()
	if force or remaining != _published_remaining or available != _published_available:
		_published_remaining = remaining
		_published_available = available
		Events.ritual_cast_changed.emit(remaining, Balance.RITUAL_CAST_COOLDOWN_S, available)

func _release() -> void:
	# Set the one-shot state *before* damage emits any level/death/upgrade events.
	# Nothing in a Health callback can release the same cast a second time.
	if not pending or not _commitment_valid() or _temporarily_paused():
		cancel()
		return
	pending = false
	var cast_run := _cast_run
	var cast_phase := _cast_phase
	var cast_origin := origin
	var cast_direction := direction
	if is_instance_valid(view):
		view.release(cast_origin, cast_direction)
	gesture_release.emit()
	AudioManager.play("ritual_cast")
	if cast_phase == "BOSS_FIGHT":
		_strike_boss(cast_origin, cast_direction, cast_run)
	elif RunState.mode == RunState.Mode.PRACTICE and is_instance_valid(_practice_health):
		var body := _practice_health.get_parent() as Node3D
		if is_instance_valid(body) and body.is_inside_tree() and not body.is_queued_for_deletion():
			_strike_single(body, _practice_health, _practice_radius, cast_origin, cast_direction, cast_run, cast_phase)
	else:
		_strike_enemies(cast_origin, cast_direction, cast_run, cast_phase)

func _strike_enemies(at: Vector3, aim: Vector3, cast_run: int, cast_phase: String) -> void:
	var candidates: Array[Enemy] = []
	for n in get_tree().get_nodes_in_group("enemies"):
		var enemy := n as Enemy
		if _valid_enemy(enemy) and _overlaps(enemy.global_position, enemy.definition.body_radius(), at, aim):
			candidates.append(enemy)
	# Stable run serial order, with a scene path tie-breaker even in unusual test setups
	# with duplicate serials. The same Health can receive at most one hit from this fan.
	candidates.sort_custom(func(a: Enemy, b: Enemy) -> bool:
		return a.serial < b.serial if a.serial != b.serial else String(a.get_path()) < String(b.get_path()))
	var seen: Dictionary = {}
	var first_contact := Transform3D(Basis.IDENTITY, Vector3.INF)
	var markable: Array[Enemy] = []
	for enemy in candidates:
		# A synchronous Health callback may end or restart the fight. Never leak
		# the remaining old fan into that new context; regular hit-stop is fine.
		if RunState.run_number != cast_run or not _can_cast(true) or player._level_state != cast_phase:
			break
		if not _valid_enemy(enemy):
			continue
		var h := enemy.health
		var id := h.get_instance_id()
		if seen.has(id):
			continue
		seen[id] = true
		# The first accepted result in the existing stable order owns the mark.
		# Snapshot before synchronous Health callbacks can move/remove the actor.
		var contact := ImpactContactScript.snapshot(enemy, at, aim) if not first_contact.origin.is_finite() else first_contact
		if h.apply_damage(Balance.RITUAL_CAST_DAMAGE, player, at, false) and RunState.run_number == cast_run:
			last_hit_count += 1
			if not first_contact.origin.is_finite():
				first_contact = contact
			if markable_hit.has_connections() and is_instance_valid(enemy) and _valid_enemy(enemy):
				markable.append(enemy)
	if first_contact.origin.is_finite() and RunState.run_number == cast_run:
		Events.ritual_contact_landed.emit(first_contact.origin, -first_contact.basis.z, cast_run)
	if RunState.run_number == cast_run and _can_cast(true) and player._level_state == cast_phase:
		# A later victim's synchronous damage callback can invalidate the first
		# survivor. Choose the first accepted body that is STILL eligible now.
		for survivor in markable:
			if is_instance_valid(survivor) and _valid_enemy(survivor):
				markable_hit.emit(survivor, cast_run)
				break

func _valid_enemy(enemy: Enemy) -> bool:
	return is_instance_valid(enemy) and enemy.is_inside_tree() and not enemy.is_queued_for_deletion() \
		and enemy.active and not enemy.is_dead() and not enemy.is_leaving() \
		and not enemy.is_in_group("cats") and not enemy.is_in_group("player") \
		and enemy.definition != null and is_instance_valid(enemy.health) and enemy.health.is_alive()

func _strike_boss(at: Vector3, aim: Vector3, cast_run: int) -> void:
	# The real boss uses the same Health contract. The fight lock is checked even if
	# a debug/test scene has entered BOSS_FIGHT without waking the actor yet.
	for n in get_tree().get_nodes_in_group("boss"):
		var boss := n as Node3D
		if not is_instance_valid(boss) or not boss.is_inside_tree() or boss.is_queued_for_deletion() \
			or boss.is_in_group("player") or boss.is_in_group("cats") or boss is Enemy:
			continue
		if "_fight_active" in boss and not bool(boss.get("_fight_active")):
			continue
		var h := boss.get_node_or_null("Health") as Health
		if h == null or not h.is_alive():
			continue
		_strike_single(boss, h, Balance.boss_radius_for(boss), at, aim, cast_run, "BOSS_FIGHT")
		break # One boss in the fight, as in the other weapon target selectors.

## Single receivers (boss or practice effigy) share the exact same fan, Health gate,
## damage and accepted-hit publication. Neither the view nor the dummy simulates a cast.
func _strike_single(target: Node3D, h: Health, radius: float, at: Vector3, aim: Vector3,
		cast_run: int, phase: String) -> void:
	if not h.is_alive() or not _overlaps(target.global_position, radius, at, aim):
		return
	var contact := ImpactContactScript.snapshot(target, at, aim)
	var pending := ImpactContactScript.capture_surface(target, contact)
	if h.apply_damage(Balance.RITUAL_CAST_DAMAGE, player, at, false) and RunState.run_number == cast_run:
		contact = ImpactContactScript.accepted(contact, pending)
		last_hit_count += 1
		# A lethal accepted hit may already have changed phase/control;
		# only a different run invalidates its contact.
		if contact.origin.is_finite():
			Events.ritual_contact_landed.emit(contact.origin, -contact.basis.z, cast_run)
		if markable_hit.has_connections() and is_instance_valid(target) and is_instance_valid(h) \
				and h.is_alive() and RunState.run_number == cast_run and _can_cast(true) \
				and player._level_state == phase:
			markable_hit.emit(target, cast_run)

func _overlaps(center: Vector3, radius: float, at: Vector3, aim: Vector3) -> bool:
	return circle_overlaps_fan(center, radius, at, aim, Balance.RITUAL_CAST_REACH_M, HALF_ANGLE)

## Distance from a circle center to the filled circular sector, not just an angle-to-center
## test. Inside the angular span the nearest point is either the center or the outer arc.
## Outside it the nearest point is on one of the two finite radial edges. This includes
## the endpoints, exact boundary touches, and bodies crossing the fan near the caster.
static func circle_overlaps_fan(center: Vector3, body_radius: float, fan_origin: Vector3,
		fan_direction: Vector3, reach: float, half_angle: float) -> bool:
	if not center.is_finite() or not fan_origin.is_finite() or not fan_direction.is_finite() \
		or not is_finite(body_radius) or not is_finite(reach) or not is_finite(half_angle) \
		or body_radius < 0.0 or reach <= 0.0 or half_angle < 0.0 or half_angle > PI:
		return false
	var axis := Vector2(fan_direction.x, fan_direction.z)
	if axis.length_squared() <= EPSILON * EPSILON:
		return false
	axis = axis.normalized()
	var offset := Vector2(center.x - fan_origin.x, center.z - fan_origin.z)
	var dist := offset.length()
	var limit := body_radius + EPSILON
	if dist <= limit:
		return true
	if dist > reach + limit:
		return false
	if offset.dot(axis) >= dist * cos(half_angle) - EPSILON:
		return true # radial distance was already bounded by reach + body radius
	for side in [-1.0, 1.0]:
		var edge := axis.rotated(half_angle * side)
		var nearest := edge * clampf(offset.dot(edge), 0.0, reach)
		if offset.distance_squared_to(nearest) <= limit * limit:
			return true
	return false
