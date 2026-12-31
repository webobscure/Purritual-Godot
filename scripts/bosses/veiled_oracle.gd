extends CharacterBody3D
## An independent RUN boss behind the same LevelFlow/BossModel/Health seam
## as the Great One. Damage authority stays here; the two floor seals only observe.
signal hp_changed(hp: int, max_hp: int)
signal phase_changed(index: int, name: String)
signal state_changed(state_name: String)
signal defeated

const TellScript := preload("res://scripts/bosses/oracle_ring_tell.gd")
@onready var model_root: Node3D = $ModelRoot
@onready var health: Health = $Health
var body_radius := Balance.ORACLE_RADIUS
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
var _next_annulus := false
var _committed_annulus := false
var _attack_origin := Vector3.ZERO
var _pulse_attempted := false
var pulse_releases := 0
var pulse_attempts := 0
var pulse_accepted_hits := 0
var last_pulse_kind: StringName = &""

func _ready() -> void:
	add_to_group("boss")
	_spawn_run = RunState.run_number
	health.max_hp = Balance.ORACLE_HP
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
	_tell.name = "OracleSeal"
	add_child(_tell)
	_apply_phase(0)
	_play(BossModel.STATE_IDLE)
	state_changed.emit(_state)
	hp_changed.emit(health.hp, health.max_hp)

func weapon_impulse(at: Vector3) -> Vector3:
	var radial := Vector3(at.x - _attack_origin.x, 0., at.z - _attack_origin.z)
	var force := -Balance.SCEPTRE_PULL if _committed_annulus else Balance.SCEPTRE_PUSH
	return radial.normalized() * force

func boss_id() -> StringName:
	return &"veiled_oracle"

## World-space glyph sits just above the highest living Oracle silhouette.
func boss_marker_height() -> float:
	return Balance.ORACLE_HEIGHT + 0.18

## Read-only phase clock for presentation. Each committed phase spans one unit.
func attack_progress() -> float:
	match _state:
		"pulse_windup": return 1. - _left / _windup_total
		"pulse_active": return 1. + 1. - _left / Balance.ORACLE_ACTIVE_S
		"recovery": return 3. - _left / _recovery_total
	return -1.

func current_state_name() -> String:
	return _state

func phase_name() -> String:
	return String(Balance.ORACLE_PHASES[phase_index]["name"])

func preferred_range() -> float:
	return Balance.ORACLE_PREFERRED

func phase_speed() -> float:
	return float(Balance.ORACLE_PHASES[phase_index]["speed"])

func phase_value(key: String) -> float:
	return float(Balance.ORACLE_PHASES[phase_index].get(key, 0.0))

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
		"pulse_windup":
			AudioManager.weapon_windup("staff_swing", _left, delta)
			_left = maxf(0.0, _left - delta)
			_tell.set_progress(1.0 - _left / maxf(_windup_total, 0.001))
			if _left <= 0.0:
				_release()
		"pulse_active":
			_try_pulse_hit()
			if not _can_fight():
				return
			_left = maxf(0.0, _left - delta)
			if _left <= 0.0:
				show_telegraph(false)
				_left = _recovery_total
				_set_state("recovery")
				_play(BossModel.STATE_RECOVERY, _left)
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
	if is_instance_valid(_model) and distance > 0.001:
		_model.set_facing(atan2(-flat.x, -flat.z), delta)
	var chase := distance > Balance.ORACLE_CHASE_AT or (_state == "chase" and distance > preferred_range())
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
		_begin_pulse()

func _begin_pulse() -> void:
	if not _can_fight() or _state not in ["idle", "chase"]:
		return
	# Freeze the committed center, pattern and timing at the actual windup.
	# Chip damage or phase crossing can recolour a warning, not change its radius or time.
	velocity = Vector3.ZERO
	_attack_origin = Vector3(global_position.x, 0.0, global_position.z)
	_committed_annulus = _next_annulus
	_next_annulus = not _next_annulus
	last_pulse_kind = &"outer" if _committed_annulus else &"inner"
	_pulse_attempted = false
	_windup_total = phase_value("outer_windup" if _committed_annulus else "inner_windup")
	_recovery_total = phase_value("recovery")
	_left = _windup_total
	_set_state("pulse_windup")
	if not _can_fight() or _state != "pulse_windup":
		return
	if is_instance_valid(_model) and _model.has_method("set_pulse_kind"):
		_model.call("set_pulse_kind", _committed_annulus)
	_play(BossModel.STATE_WINDUP, _windup_total)
	_tell.begin(_attack_origin, _committed_annulus, Balance.ORACLE_PHASES[phase_index]["aura"])
	if _tell.is_visible_in_tree(): AudioManager.play_warning("warn_ring" if _committed_annulus else "warn_disc",self)

func _release() -> void:
	if not _can_fight() or _state != "pulse_windup":
		return
	_left = Balance.ORACLE_ACTIVE_S
	_set_state("pulse_active")
	if not _can_fight() or _state != "pulse_active":
		return
	pulse_releases += 1
	_tell.mark_active()
	_play(BossModel.STATE_RELEASE, _left)
	AudioManager.play("staff_pull" if _committed_annulus else "staff_plant")
	Events.camera_shake.emit(0.42)
	# The initial active tick counts just like an AttackHitbox.open().
	# Lethal synchronous callbacks can close the fight here; never re-show after that.
	_try_pulse_hit()

## Actual overlap of the player's horizontal capsule against the committed
## marked disc/annulus. Radius touches count, consistent with Area3D overlap.
static func circle_overlaps_seal(at: Vector3, radius: float, centre: Vector3, inner: float, outer: float) -> bool:
	if not at.is_finite() or not centre.is_finite() or not is_finite(radius) or not is_finite(inner) \
			or not is_finite(outer) or radius < 0.0 or outer <= inner or inner < 0.0:
		return false
	var d := Vector2(at.x - centre.x, at.z - centre.z).length()
	return d - radius <= outer and d + radius >= inner

func _try_pulse_hit() -> void:
	if _pulse_attempted or _state != "pulse_active" or not _can_fight():
		return
	var target := get_target()
	if target == null or target.is_queued_for_deletion() or not target.is_in_group("player"):
		return
	var h := target.get_node_or_null("Health") as Health
	if h == null or not h.is_alive():
		return
	var inner := Balance.ORACLE_INNER_RADIUS if _committed_annulus else 0.0
	var outer := Balance.ORACLE_OUTER_RADIUS if _committed_annulus else Balance.ORACLE_INNER_RADIUS
	if not circle_overlaps_seal(target.global_position, Balance.player_radius(), _attack_origin, inner, outer):
		return
	# A target is attempted at most once per open window, even if its own i-frames
	# refuse the hit. It cannot be hit again if it leaves and re-enters that pulse.
	_pulse_attempted = true
	pulse_attempts += 1
	if h.apply_described_damage(Balance.ORACLE_DAMAGE, self, &"veiled_oracle", &"ring" if _committed_annulus else &"disc", _spawn_run) and RunState.run_number == _spawn_run:
		pulse_accepted_hits += 1

func _apply_phase(index: int) -> void:
	phase_index = index
	var aura: Color = Balance.ORACLE_PHASES[index]["aura"]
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
	for i in Balance.ORACLE_PHASES.size():
		if fraction <= float(Balance.ORACLE_PHASES[i]["hp_fraction"]):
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
