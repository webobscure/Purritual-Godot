extends CharacterBody3D
## 062 staged encounter. LevelFlow, BossModel and Health have the same seams
## as the other gods. The player-centred landing plan becomes immutable
## BEFORE the ground tell appears. A physical obstruction can cancel it,
## never re-target it. Only the single grounded touchdown may attempt damage.
signal hp_changed(hp: int, max_hp: int)
signal phase_changed(index: int, name: String)
signal state_changed(state_name: String)
signal defeated

const TellScript := preload("res://scripts/bosses/bengal_jump_tell.gd")
const ID := &"bengal_huntress"
const WOUND := &"pounce"
const COUNTER_WOUND := &"counter_pounce"
const CLEARANCE := 0.055
const GROUND_SKIN := 0.035
const CLIP_STEP := 0.15
const ARC_SEGMENTS := 16
const LAND_EPS := 0.018
@onready var model_root: Node3D = $ModelRoot
@onready var health: Health = $Health
var body_radius := Balance.BENGAL_RADIUS
var phase_index := 0
var _model: BossModel
var _tell: TellScript
var _clearance_shape := CylinderShape3D.new()
var _target: Node3D
var _fight_active := false
var _spawn_run := -1
var _state := "idle"
var _left := 0.0
var _attack_wait := 0.0
var _face_dir := Vector3.FORWARD
# A complete per-attack snapshot. Phase changes may tint the boss aura, but
# never alter an active mark, trajectory, wound or this combo decision.
var _jump_from := Vector3.ZERO
var _landing := Vector3.ZERO
var _jump_elapsed := 0.0
var _windup_total := 0.0
var _flight_total := 0.0
var _peak := 0.0
var _recovery_total := 0.0
var _impact_radius := 0.0
var _last_ground := Vector3.ZERO
var _impact_done := true
var _jump_kind := WOUND
var _mark_pattern := TellScript.Pattern.PRIMARY
## Only a primary committed while phase II is already active owes a follow-up.
## Cleared on interruption, no viable target/landing, death or next counter.
var _counter_owed := false
var jump_commits := 0
var jump_releases := 0
var jump_landings := 0
var jump_attempts := 0
var jump_accepted_hits := 0
var jump_cancellations := 0

func _ready() -> void:
	add_to_group("boss")
	_spawn_run = RunState.run_number
	health.max_hp = Balance.BENGAL_HP
	health.hp = health.max_hp
	health.default_impact.connect(AudioManager.play_boss_impact)
	health.damaged.connect(_on_damaged)
	health.died.connect(_on_died)
	RunState.run_started.connect(_on_run_started)
	for child in model_root.get_children():
		if child is BossModel:
			_model = child
			break
	_tell = TellScript.new()
	_tell.name = "LandingTell"
	add_child(_tell)
	_clearance_shape.height = Balance.BENGAL_HEIGHT
	_apply_phase(0)
	_play(BossModel.STATE_IDLE)
	state_changed.emit(_state)
	hp_changed.emit(health.hp, health.max_hp)

func _exit_tree() -> void:
	# Restart may detach the old scene before the next RunState.run_started.
	# Nothing outside the tree may resume a physical commit or query its world.
	_fight_active = false
	_impact_done = true
	_counter_owed = false
	if RunState.run_started.is_connected(_on_run_started):
		RunState.run_started.disconnect(_on_run_started)

func weapon_impulse(_at: Vector3) -> Vector3:
	# The counter cuts back across the primary slash.
	var side := -1. if _jump_kind == COUNTER_WOUND else 1.
	return _face_dir.cross(Vector3.UP) * side * Balance.KATANA_PUSH

func boss_id() -> StringName: return ID
func boss_marker_height() -> float: return Balance.BENGAL_HEIGHT + 0.3
## Read-only phase clock for presentation. Each committed phase spans one unit.
func attack_progress() -> float:
	match _state:
		"jump_windup": return 1. - _left / _windup_total
		"jump_air": return 1. + _jump_elapsed / _flight_total
		"recovery": return 3. - _left / _recovery_total
	return -1.

func counter_jump() -> bool:
	return _jump_kind == COUNTER_WOUND

func current_state_name() -> String: return _state
func phase_name() -> String: return String(Balance.BENGAL_PHASES[phase_index]["name"])
func preferred_range() -> float: return Balance.BENGAL_PREFERRED
func phase_speed() -> float: return phase_value("speed")
func phase_value(key: String) -> float: return float(Balance.BENGAL_PHASES[phase_index].get(key, 0.0))
func get_target() -> Node3D: return _target if is_instance_valid(_target) and not _target.is_queued_for_deletion() else null

func _play(state: String, seconds: float = 0.0) -> void:
	if is_instance_valid(_model):
		_model.play_state(state, seconds * 1000.0)

func _set_state(next: String) -> void:
	if _state == next: return
	_state = next
	state_changed.emit(next)

func _can_fight() -> bool:
	return _fight_active and health.is_alive() and _spawn_run == RunState.run_number and not get_tree().paused

func _is_committed() -> bool:
	return _state in ["jump_windup", "jump_air"] and not _impact_done

func _on_run_started() -> void:
	if RunState.run_number != _spawn_run:
		set_fight_active(false)

func set_fight_active(on: bool) -> void:
	if _state == "defeat" or not is_inside_tree(): return
	# LevelFlow calls false both before the cinematic rise and at defeat. Do
	# not move a buried dormant actor; only a genuinely committed jump settles.
	if _is_committed(): _discard_commit()
	_counter_owed = false
	_fight_active = on and health.is_alive() and _spawn_run == RunState.run_number
	velocity = Vector3.ZERO
	show_telegraph(false)
	_left = 0.0
	_attack_wait = phase_value("interval")
	_set_state("idle")
	_play(BossModel.STATE_IDLE)

func show_telegraph(on: bool) -> void:
	if not on and is_instance_valid(_tell):
		_tell.hide_tell()

func _physics_process(delta: float) -> void:
	if not _can_fight(): return
	if get_target() == null:
		_target = get_tree().get_first_node_in_group("player") as Node3D
	var target := get_target()
	if target == null:
		set_fight_active(false)
		return
	var h := target.get_node_or_null("Health") as Health
	if h == null or not h.is_alive():
		set_fight_active(false)
		return
	match _state:
		"idle", "chase":
			_tick_approach(target, delta)
		"jump_windup":
			if not _tell.owns_commit(_landing, _impact_radius, _mark_pattern):
				_cancel_jump()
				return
			_left = maxf(0.0, _left - delta)
			_tell.set_progress(1.0 - _left / maxf(_windup_total, 0.001))
			if _left <= 0.0: _lift()
		"jump_air":
			_step_air(delta)
		"recovery":
			_left = maxf(0.0, _left - delta)
			if _left <= 0.0:
				# The old landing mark has been hidden for its ENTIRE recovery.
				# A fresh independent legal plan may now be offered once; a player
				# who outran the range or an obstruction simply breaks the chain.
				if _counter_owed:
					var distance := Vector2(target.global_position.x - global_position.x, target.global_position.z - global_position.z).length()
					if distance <= Balance.BENGAL_MAX_JUMP and _begin_jump(target, true): return
					_counter_owed = false
				_attack_wait = phase_value("interval")
				_set_state("idle")
				_play(BossModel.STATE_IDLE)

func _tick_approach(target: Node3D, delta: float) -> void:
	var to := target.global_position - global_position
	to.y = 0.0
	var distance := to.length()
	if distance > 0.001:
		_face_dir = to / distance
		if is_instance_valid(_model):
			_model.set_facing(atan2(-to.x, -to.z), delta)
	_attack_wait = maxf(0.0, _attack_wait - delta)
	if _attack_wait <= 0.0 and distance <= Balance.BENGAL_MAX_JUMP:
		if _begin_jump(target): return
		# No viable landing: keep approaching; don't flood preflight queries.
		_attack_wait = 0.28
	var chase := distance > Balance.BENGAL_CHASE_AT or (_state == "chase" and distance > preferred_range())
	if chase:
		if _state != "chase":
			_set_state("chase")
			_play(BossModel.STATE_CHASE)
		var heading := World.steer(global_position, to, body_radius, 2.8)
		var wish := heading * phase_speed()
		velocity.x = move_toward(velocity.x, wish.x, 14.0 * delta)
		velocity.z = move_toward(velocity.z, wish.z, 14.0 * delta)
		velocity.y = 0.0
		move_and_slide()
		return
	velocity = Vector3.ZERO
	if _state != "idle":
		_set_state("idle")
		_play(BossModel.STATE_IDLE)

## Value-only trajectory: ground centre at each endpoint, exact apex at u=.5.
static func arc_point(from: Vector3, to: Vector3, peak: float, u: float) -> Vector3:
	var t := clampf(u, 0.0, 1.0)
	return from.lerp(to, t) + Vector3.UP * (4.0 * peak * t * (1.0 - t))

## Single actual horizontal capsule overlap at touchdown. Merely moving into
## the footprint after the actor has landed cannot cause a second wound.
static func overlaps_landing(at: Vector3, player_radius: float, centre: Vector3, radius: float) -> bool:
	if not at.is_finite() or not centre.is_finite() or not is_finite(radius) or not is_finite(player_radius) or radius <= 0.0 or player_radius < 0.0:
		return false
	var flat := Vector2(at.x - centre.x, at.z - centre.z)
	var reach := radius + player_radius
	return flat.length_squared() <= reach * reach + 0.000001

## Real physics clearance of the complete warning disc (rather than a point
## ray), plus registered World circles and arena margin. The tiny skin means
## a floor under the cylinder is not mistaken for a wall.
func _ground_clear(at: Vector3, footprint: float) -> bool:
	var reach := maxf(body_radius, footprint) + CLEARANCE
	if not is_inside_tree() or get_world_3d() == null or not at.is_finite() or not World.is_free(at, reach): return false
	_clearance_shape.radius = reach
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _clearance_shape
	query.transform = Transform3D(Basis.IDENTITY, Vector3(at.x, Balance.BENGAL_HEIGHT * 0.5 + GROUND_SKIN, at.z))
	query.collision_mask = 1
	query.collide_with_bodies = true
	query.collide_with_areas = false
	return get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()

## Predict with the same actual CharacterBody cylinder used at runtime.
## Ground sweep conservatively stops before solid obstacles (no cheating over
## tall walls). Sampling swept segments also rejects a low overhead obstacle.
func _clear_ground_distance(from: Vector3, direction: Vector3, limit: float) -> float:
	var pose := global_transform
	pose.origin = from + Vector3.UP * GROUND_SKIN
	var collision := KinematicCollision3D.new()
	if test_move(pose, direction * limit, collision, 0.002, false):
		return clampf(collision.get_travel().dot(direction) - CLEARANCE, 0.0, limit)
	return limit

func _arc_clear(from: Vector3, to: Vector3, peak: float) -> bool:
	var pose := global_transform
	pose.origin = from + Vector3.UP * GROUND_SKIN
	for i in range(1, ARC_SEGMENTS + 1):
		var next := arc_point(from, to, peak, float(i) / ARC_SEGMENTS) + Vector3.UP * GROUND_SKIN
		if test_move(pose, next - pose.origin, null, 0.002, false):
			return false
		pose.origin = next
	return true

## In an open field the result is the actual player's ground centre. If a
## full footprint would cross a world edge or a solid, select the last clear
## point on the fixed approach line BEFORE publishing the tell. Bound the
## number of samples; no randomness, no seeking, no teleport around a wall.
func _plan_landing(from: Vector3, aimed: Vector3, footprint: float, peak: float) -> Vector3:
	if not from.is_finite() or not aimed.is_finite(): return Vector3.INF
	var goal := World.contain(Vector3(aimed.x, 0.0, aimed.z), maxf(body_radius, footprint) + CLEARANCE)
	var diff := goal - from
	diff.y = 0.0
	var direction := diff.normalized() if diff.length_squared() > 0.000001 else _face_dir
	var limit := _clear_ground_distance(from, direction, minf(diff.length(), Balance.BENGAL_MAX_JUMP))
	var samples := ceili(limit / CLIP_STEP) + 1
	for i in samples:
		var candidate := from + direction * maxf(0.0, limit - i * CLIP_STEP)
		if _ground_clear(candidate, footprint) and World.segment_clear(from, candidate, body_radius + CLEARANCE) \
				and _arc_clear(from, candidate, peak):
			return candidate
	return Vector3.INF

func _begin_jump(target: Node3D, counter := false) -> bool:
	if not _can_fight() or target != get_target(): return false
	if counter:
		if _state != "recovery" or _left > 0.0 or not _impact_done or not _counter_owed: return false
		if Vector2(target.global_position.x - global_position.x, target.global_position.z - global_position.z).length() > Balance.BENGAL_MAX_JUMP: return false
	elif _state not in ["idle", "chase"]:
		return false
	var plan: Dictionary = Balance.BENGAL_COUNTER if counter else Balance.BENGAL_PHASES[phase_index]
	var from := Vector3(global_position.x, 0.0, global_position.z)
	var footprint := float(plan["radius"]) if counter else Balance.BENGAL_LANDING_RADIUS
	var peak := float(plan["peak"])
	var landing := _plan_landing(from, target.global_position, footprint, peak)
	if not landing.is_finite(): return false
	velocity = Vector3.ZERO
	_jump_from = from
	_landing = landing
	_last_ground = from
	_impact_radius = footprint
	_peak = peak
	_windup_total = float(plan["windup"])
	_flight_total = float(plan["flight"])
	_recovery_total = float(plan["recovery"])
	_jump_kind = COUNTER_WOUND if counter else WOUND
	_mark_pattern = TellScript.Pattern.COUNTER if counter else TellScript.Pattern.PRIMARY
	_counter_owed = not counter and bool(plan.get("counter", false))
	_jump_elapsed = 0.0
	_left = _windup_total
	_impact_done = false
	var forward := _landing - _jump_from
	if forward.length_squared() > 0.000001: _face_dir = forward.normalized()
	if is_instance_valid(_model):
		_model.set_facing(atan2(-_face_dir.x, -_face_dir.z), 1.0)
	# Primary colour remains the original amber even in phase II. The
	# secondary mark's uniquely cold colour and chevrons belong to its own plan.
	var ink: Color = plan["aura"] if counter else Balance.BENGAL_PHASES[0]["aura"]
	_tell.begin(_landing, _impact_radius, ink, _mark_pattern)
	jump_commits += 1
	_set_state("jump_windup")
	if _can_fight() and _state == "jump_windup":
		_play(BossModel.STATE_WINDUP, _windup_total)
		if _tell.owns_commit(_landing,_impact_radius,_mark_pattern): AudioManager.play_warning("warn_counter" if counter else "warn_leap",self)
	return true

func _lift() -> void:
	if not _can_fight() or _state != "jump_windup" or _impact_done: return
	# A dynamic obstacle or hidden warning during windup invalidates the plan.
	# Do not choose a new spot after the player has already seen the circle.
	if not _tell.owns_commit(_landing, _impact_radius, _mark_pattern) or not _ground_clear(_landing, _impact_radius) \
			or not _arc_clear(_jump_from, _landing, _peak):
		_cancel_jump()
		return
	_jump_elapsed = 0.0
	_tell.mark_airborne()
	_set_state("jump_air")
	if not _can_fight() or _state != "jump_air": return
	jump_releases += 1
	_play(BossModel.STATE_RELEASE, _flight_total)

func _step_air(delta: float) -> void:
	if _impact_done or not _tell.owns_commit(_landing, _impact_radius, _mark_pattern):
		_cancel_jump()
		return
	AudioManager.weapon_windup("katana_swing", _flight_total - _jump_elapsed, delta)
	_jump_elapsed = minf(_flight_total, _jump_elapsed + delta)
	var u := clampf(_jump_elapsed / maxf(_flight_total, 0.001), 0.0, 1.0)
	var intended := arc_point(_jump_from, _landing, _peak, u)
	var collision := move_and_collide(intended - global_position, false, 0.001)
	if collision != null:
		# Descending onto the actual floor at the final centimetre is the
		# intended contact; any horizontal wall or premature block cancels.
		if u < 1.0 or collision.get_normal().y < 0.7 or global_position.distance_to(_landing) > LAND_EPS:
			_cancel_jump()
			return
	if global_position.distance_to(intended) > LAND_EPS:
		_cancel_jump()
		return
	var grounded := Vector3(global_position.x, 0.0, global_position.z)
	if _ground_clear(grounded, body_radius):
		_last_ground = grounded
	if u >= 1.0:
		# The whole footprint must still be free; no hit through a wall that
		# appeared late. Snap only the final floor skin, never untravelled X/Z.
		if not _ground_clear(_landing, _impact_radius):
			_cancel_jump()
			return
		global_position = _landing
		_touchdown()

func _touchdown() -> void:
	if not _can_fight() or _state != "jump_air" or _impact_done \
			or global_position.distance_to(_landing) > LAND_EPS or not _tell.owns_commit(_landing, _impact_radius, _mark_pattern):
		return
	_impact_done = true
	jump_landings += 1
	velocity = Vector3.ZERO
	show_telegraph(false)
	_left = _recovery_total
	_set_state("recovery")
	if not _can_fight() or _state != "recovery": return
	_play(BossModel.STATE_RECOVERY, _recovery_total)
	AudioManager.play("katana_cut")
	Events.camera_shake.emit(0.38)
	var target := get_target()
	if target == null or not target.is_in_group("player"): return
	var h := target.get_node_or_null("Health") as Health
	if h == null or not h.is_alive(): return
	if not overlaps_landing(target.global_position, Balance.player_radius(), _landing, _impact_radius): return
	# Mark attempted even if Health's real i-frames reject this single contact.
	jump_attempts += 1
	if h.apply_described_damage(Balance.BENGAL_DAMAGE, self, ID, _jump_kind, _spawn_run, _landing) and RunState.run_number == _spawn_run:
		jump_accepted_hits += 1

func _discard_commit() -> void:
	_counter_owed = false
	if not _is_committed(): return
	# Cancel at the last known safe ground under the actual swept trajectory,
	# never complete the skipped landing or emit a wound. In the static world
	# this is within a single flight tick of the actor's current horizontal point.
	if _state == "jump_air" and is_inside_tree():
		# A dynamic obstacle could have appeared under the last sample too.
		# Search only BACK along the actually traversed ground line, never
		# invent a path beyond it. If even the takeoff is now blocked, stop
		# the fight rather than placing an actor inside a new solid.
		var ground := Vector3.INF
		var samples := ceili(_last_ground.distance_to(_jump_from) / CLIP_STEP) + 1
		for i in samples:
			var candidate := _last_ground.lerp(_jump_from, float(i) / maxf(1.0, samples-1))
			if _ground_clear(candidate, body_radius):
				ground = candidate
				break
		if ground.is_finite():
			global_position = ground
		else:
			_fight_active = false
	_impact_done = true
	jump_cancellations += 1
	velocity = Vector3.ZERO
	show_telegraph(false)

func _cancel_jump() -> void:
	_discard_commit()
	_left = 0.0
	_attack_wait = phase_value("interval")
	_set_state("idle")
	_play(BossModel.STATE_IDLE)

func _apply_phase(index: int) -> void:
	phase_index = index
	var aura: Color = Balance.BENGAL_PHASES[index]["aura"]
	if is_instance_valid(_model): _model.set_phase_aura(aura)
	# Existing fixed mark keeps its colour/shape through a phase transition.
	if is_instance_valid(_tell) and _tell.mode == TellScript.Mode.HIDDEN: _tell.set_aura(aura)
	phase_changed.emit(index, phase_name())

func _on_damaged(amount: int, remaining: int, _source: Node) -> void:
	hp_changed.emit(remaining, health.max_hp)
	Events.damage_number.emit(global_position + Vector3.UP * 2.9, amount, Palette.DAMAGE_BOSS)
	Events.camera_shake.emit(0.18)
	Events.hit_stop.emit(Balance.HIT_STOP_SMALL_MS)
	if remaining <= 0: return
	var wanted := 0
	for i in Balance.BENGAL_PHASES.size():
		if health.fraction() <= float(Balance.BENGAL_PHASES[i]["hp_fraction"]): wanted = i
	if wanted != phase_index:
		_apply_phase(wanted)
		_attack_wait = minf(_attack_wait, phase_value("interval"))
	if is_instance_valid(_model): _model.flash_hit()

func _on_died() -> void:
	if _state == "defeat": return
	_discard_commit()
	_fight_active = false
	velocity = Vector3.ZERO
	show_telegraph(false)
	hp_changed.emit(0, health.max_hp)
	_set_state("defeat")
	_play(BossModel.STATE_DEFEAT, Balance.BOSS_DEFEAT_COLLAPSE_MS / 1000.0)
	AudioManager.play("boss_defeat")
	Events.camera_shake.emit(0.9)
	defeated.emit()
