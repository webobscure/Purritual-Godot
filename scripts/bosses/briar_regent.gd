extends CharacterBody3D
## An independent RUN boss behind the same LevelFlow/BossModel/Health seam
## as the Great One. Damage authority stays here; the floor lane only observes.
signal hp_changed(hp: int, max_hp: int)
signal phase_changed(index: int, name: String)
signal state_changed(state_name: String)
signal defeated

const TellScript := preload("res://scripts/bosses/briar_lane_tell.gd")
@onready var model_root: Node3D = $ModelRoot
@onready var health: Health = $Health
var body_radius := Balance.BRIAR_RADIUS
var phase_index := 0
var _model: BossModel
var _target: Node3D
var _tell: TellScript
var _fight_active := false
var _state := "idle"
var _spawn_run := -1
var _left := 0.0
var _attack_wait := 0.0
var _windup_total := 0.0
var _recovery_total := 0.0
var _charge_dir := Vector3.FORWARD
var _face_dir := Vector3.FORWARD
var _body_start := Vector3.ZERO
var _body_end := Vector3.ZERO
var _attack_origin := Vector3.ZERO
var _attack_end := Vector3.ZERO
var _charge_speed := 0.0
var _charge_attempted := false
var _previous_player := Vector3.ZERO
var charge_releases := 0
var charge_attempts := 0
var charge_accepted_hits := 0

func _ready() -> void:
	add_to_group("boss")
	_spawn_run = RunState.run_number
	health.max_hp = Balance.BRIAR_HP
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
	_tell.name = "ThornLane"
	add_child(_tell)
	_apply_phase(0)
	_play(BossModel.STATE_IDLE)
	state_changed.emit(_state)
	hp_changed.emit(health.hp, health.max_hp)

func weapon_impulse(_at: Vector3) -> Vector3:
	return _charge_dir * Balance.LANCE_PUSH

func boss_id() -> StringName:
	return &"briar_regent"

## World-space glyph sits just above the highest living Regent silhouette.
func boss_marker_height() -> float:
	return Balance.BRIAR_HEIGHT + 0.50

## Read-only phase clock for presentation. Each committed phase spans one unit.
func attack_progress() -> float:
	match _state:
		"charge_windup": return 1. - _left / _windup_total
		"charge_active": return 1. + global_position.distance_to(_body_start) / maxf(.001, _body_start.distance_to(_body_end))
		"recovery": return 3. - _left / _recovery_total
	return -1.

func current_state_name() -> String:
	return _state

func phase_name() -> String:
	return String(Balance.BRIAR_PHASES[phase_index]["name"])

func preferred_range() -> float:
	return Balance.BRIAR_PREFERRED

func phase_speed() -> float:
	return float(Balance.BRIAR_PHASES[phase_index]["speed"])

func phase_value(key: String) -> float:
	return float(Balance.BRIAR_PHASES[phase_index].get(key, 0.0))

func get_target() -> Node3D:
	return _target if is_instance_valid(_target) else null

func _play(state: String, seconds: float = 0.0) -> void:
	if is_instance_valid(_model):
		_model.play_state(state, seconds * 1000.0)

func _set_state(next: String) -> void:
	if _state == next:
		return
	_state = next
	state_changed.emit(next)

func set_fight_active(on: bool) -> void:
	if _state == "defeat":
		return
	_fight_active = on and health.is_alive() and _spawn_run == RunState.run_number
	velocity = Vector3.ZERO
	show_telegraph(false)
	_left = 0.0
	_attack_wait = phase_value("interval")
	_set_state("idle")
	_play(BossModel.STATE_IDLE)

## LevelFlow uses this on DEFEAT. Showing without a real commit is never allowed.
func show_telegraph(on: bool) -> void:
	if not on and is_instance_valid(_tell):
		_tell.hide_tell()

func _on_run_started() -> void:
	if RunState.run_number != _spawn_run:
		set_fight_active(false)

func _can_fight() -> bool:
	return _fight_active and health.is_alive() and _spawn_run == RunState.run_number and not get_tree().paused

func _physics_process(delta: float) -> void:
	if not _can_fight():
		return
	if not is_instance_valid(_target):
		_target = get_tree().get_first_node_in_group("player") as Node3D
	var target := get_target()
	if target == null or target.is_queued_for_deletion():
		velocity = Vector3.ZERO
		show_telegraph(false)
		_set_state("idle")
		_attack_wait = phase_value("interval")
		_play(BossModel.STATE_IDLE)
		return
	var h := target.get_node_or_null("Health") as Health
	if h == null or not h.is_alive():
		set_fight_active(false)
		return
	match _state:
		"idle", "chase":
			_tick_approach(target, delta)
		"charge_windup":
			AudioManager.weapon_windup("lance_swing", _left, delta)
			_left = maxf(0.0, _left - delta)
			_tell.set_progress(1.0 - _left / maxf(_windup_total, 0.001))
			if _left <= 0.0:
				_release()
		"charge_active":
			_step_charge(delta)
		"recovery":
			_left = maxf(0.0, _left - delta)
			if _left <= 0.0:
				_attack_wait = phase_value("interval")
				_set_state("idle")
				_play(BossModel.STATE_IDLE)

func _tick_approach(target: Node3D, delta: float) -> void:
	var flat := target.global_position - global_position
	flat.y = 0.0
	var distance := flat.length()
	if distance > 0.001:
		_face_dir = flat / distance
		if is_instance_valid(_model):
			_model.set_facing(atan2(-flat.x, -flat.z), delta)
	var chase := distance > Balance.BRIAR_CHASE_AT or (_state == "chase" and distance > preferred_range())
	if chase:
		if _state != "chase":
			_set_state("chase")
			_play(BossModel.STATE_CHASE)
		var dir := World.steer(global_position, flat, body_radius, 2.8)
		var wish := dir * phase_speed()
		velocity.x = move_toward(velocity.x, wish.x, 14.0 * delta)
		velocity.z = move_toward(velocity.z, wish.z, 14.0 * delta)
		velocity.y = 0.0
		move_and_slide()
		return
	if _state == "chase":
		velocity = Vector3.ZERO
		_set_state("idle")
		_play(BossModel.STATE_IDLE)
	velocity = Vector3.ZERO
	_attack_wait = maxf(0.0, _attack_wait - delta)
	if _attack_wait <= 0.0:
		_begin_charge()

func _begin_charge() -> void:
	if not _can_fight() or _state not in ["idle", "chase"]:
		return
	var target := get_target()
	if target == null or target.is_queued_for_deletion():
		return
	var flat := target.global_position - global_position
	flat.y = 0.0
	_charge_dir = flat.normalized() if flat.length_squared() > 0.000001 else _face_dir
	_face_dir = _charge_dir
	velocity = Vector3.ZERO
	_body_start = global_position
	_body_end = _body_start + _charge_dir * _clear_distance(_charge_dir, Balance.BRIAR_CHARGE_M)
	_attack_origin = _body_start + _charge_dir * Balance.BRIAR_PAW_OFFSET
	_attack_end = _body_end + _charge_dir * Balance.BRIAR_PAW_OFFSET
	_charge_attempted = false
	_charge_speed = phase_value("charge_speed")
	_windup_total = phase_value("windup")
	_recovery_total = phase_value("recovery")
	_left = _windup_total
	_set_state("charge_windup")
	if not _can_fight() or _state != "charge_windup":
		return
	if is_instance_valid(_model):
		_model.set_facing(atan2(-_charge_dir.x, -_charge_dir.z), 1.0)
	_play(BossModel.STATE_WINDUP, _left)
	_tell.begin(_attack_origin, _attack_end, _charge_dir, Balance.BRIAR_PHASES[phase_index]["aura"])
	if _tell.is_visible_in_tree(): AudioManager.play_warning("warn_charge",self)

## Predict on the real body rather than a centre ray. Lift above the floor skin;
## a glancing wall still clips the cylinder and therefore clips its warning.
func _clear_distance(dir: Vector3, limit: float) -> float:
	var from := global_transform
	from.origin.y += 0.025
	var hit := KinematicCollision3D.new()
	if test_move(from, dir * limit, hit, 0.002, false):
		return clampf(hit.get_travel().dot(dir) - 0.025, 0.0, limit)
	return limit

func _release() -> void:
	if not _can_fight() or _state != "charge_windup" or get_target() == null:
		return
	_previous_player = _target.global_position
	_set_state("charge_active")
	if not _can_fight() or _state != "charge_active":
		return
	charge_releases += 1
	_tell.mark_active()
	var duration := _body_start.distance_to(_body_end) / maxf(_charge_speed, 0.01)
	_play(BossModel.STATE_RELEASE, maxf(1.0 / Engine.physics_ticks_per_second, duration))
	AudioManager.play("lance_rush")
	Events.camera_shake.emit(0.33)
	_try_trample(_attack_origin, _attack_origin)

func _step_charge(delta: float) -> void:
	var old_paw := global_position + _charge_dir * Balance.BRIAR_PAW_OFFSET
	var remain := maxf(0.0, (_body_end - global_position).dot(_charge_dir))
	var travel := minf(_charge_speed * delta, remain)
	var collision: KinematicCollision3D
	if travel > 0.00001:
		collision = move_and_collide(_charge_dir * travel, false, 0.001)
	var new_paw := global_position + _charge_dir * Balance.BRIAR_PAW_OFFSET
	_try_trample(old_paw, new_paw)
	if not _can_fight() or _state != "charge_active" or get_target() == null:
		return
	_previous_player = _target.global_position
	if collision != null or remain <= travel + 0.0001:
		velocity = Vector3.ZERO
		show_telegraph(false)
		_left = _recovery_total
		_set_state("recovery")
		_play(BossModel.STATE_RECOVERY, _left)
	else:
		_tell.advance_front(new_paw)

## Compare the two paths at the SAME fraction of this physics step. Independent
## segment-to-segment distance would hit even if the player crossed earlier.
static func swept_paw_hit(from: Vector3, to: Vector3, old_target: Vector3, at: Vector3, radius: float) -> bool:
	if not from.is_finite() or not to.is_finite() or not old_target.is_finite() or not at.is_finite() or not is_finite(radius) or radius < 0.0:
		return false
	# Large discontinuity = relocation, not a walk through the entire arena.
	var old := at if old_target.distance_squared_to(at) > 4.0 else old_target
	var a := Vector2(from.x - old.x, from.z - old.z)
	var b := Vector2(to.x - at.x, to.z - at.z)
	var ab := b - a
	var u := clampf(-a.dot(ab) / ab.length_squared(), 0.0, 1.0) if ab.length_squared() > 0.00000001 else 0.0
	var reach := Balance.BRIAR_LANE_RADIUS + radius
	return (a + ab * u).length_squared() <= reach * reach + 0.000001

func _try_trample(from: Vector3, to: Vector3) -> void:
	if _charge_attempted or _state != "charge_active" or not _can_fight():
		return
	var target := get_target()
	if target == null or target.is_queued_for_deletion() or not target.is_in_group("player"):
		return
	var h := target.get_node_or_null("Health") as Health
	if h == null or not h.is_alive():
		return
	if not swept_paw_hit(from, to, _previous_player, target.global_position, Balance.player_radius()):
		return
	_charge_attempted = true
	charge_attempts += 1
	if h.apply_described_damage(Balance.BRIAR_DAMAGE, self, &"briar_regent", &"trample", _spawn_run) and RunState.run_number == _spawn_run:
		charge_accepted_hits += 1

func _apply_phase(index: int) -> void:
	phase_index = index
	var aura: Color = Balance.BRIAR_PHASES[index]["aura"]
	if is_instance_valid(_model):
		_model.set_phase_aura(aura)
	if is_instance_valid(_tell):
		_tell.set_aura(aura)
	phase_changed.emit(index, phase_name())

func _on_damaged(amount: int, remaining: int, _source: Node) -> void:
	hp_changed.emit(remaining, health.max_hp)
	Events.damage_number.emit(global_position + Vector3.UP * 4.0, amount, Palette.DAMAGE_BOSS)
	Events.camera_shake.emit(0.18)
	Events.hit_stop.emit(Balance.HIT_STOP_SMALL_MS)
	if remaining <= 0:
		return
	var fraction := health.fraction()
	var wanted := 0
	for i in Balance.BRIAR_PHASES.size():
		if fraction <= float(Balance.BRIAR_PHASES[i]["hp_fraction"]):
			wanted = i
	if wanted != phase_index:
		_apply_phase(wanted)
		# Speed the next wait at most; never rewrite a committed attack.
		_attack_wait = minf(_attack_wait, phase_value("interval"))
	if is_instance_valid(_model):
		_model.flash_hit()

func _on_died() -> void:
	if _state == "defeat":
		return
	_fight_active = false
	velocity = Vector3.ZERO
	show_telegraph(false)
	hp_changed.emit(0, health.max_hp)
	_set_state("defeat")
	_play(BossModel.STATE_DEFEAT, Balance.BOSS_DEFEAT_COLLAPSE_MS / 1000.0)
	AudioManager.play("boss_defeat")
	Events.camera_shake.emit(0.9)
	defeated.emit()
