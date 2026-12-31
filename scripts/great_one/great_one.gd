extends CharacterBody3D
## THE GREAT ONE controller.
##
## Owns shared data and the physical body; owns no behaviour. States drive what it does,
## and the model under ModelRoot decides only how it looks. Numbers come from Balance,
## which copies them from the Phaser build.

signal hp_changed(hp: int, max_hp: int)
signal phase_changed(index: int, name: String)
signal state_changed(state_name: String)
signal defeated

const SwipeState := preload("states/paw_swipe_state.gd")
const PawTellScript := preload("res://scripts/presentation/boss_paw_tell.gd")

@onready var model_root: Node3D = $ModelRoot
@onready var health: Health = $Health
@onready var hitbox: AttackHitbox = $PawAttackArea
@onready var telegraph: MeshInstance3D = $TelegraphDecal
@onready var state_machine: Node = $StateMachine

var body_radius: float
var phase_index: int = 0
## The direction of the current PawSwipe, as a yaw in the same convention set_facing
## uses. Gameplay owns it: it is fixed when a swipe begins and held until the swipe ends,
## and the hitbox, the telegraph and the model's facing are all set from it. Nothing
## reads it back from a model or an animation.
##
## Before this existed the model turned to the player while the hitbox and telegraph,
## children of a body that never rotates, stayed on the body's -Z: the swipe only ever
## landed on a player who happened to stand there.
var attack_yaw: float = 0.0
var _telegraph_offset := Vector3.ZERO
var _paw_tell: PawTellScript
var _model: BossModel
var _target: Node3D
var _states: Dictionary = {}
var _fight_active: bool = true
var _current_name: String = ""
var _current: GreatOneState

func _ready() -> void:
	add_to_group("boss")
	body_radius = Balance.boss_body_radius()
	health.max_hp = Balance.BOSS_MAX_HP
	health.hp = health.max_hp
	health.default_impact.connect(AudioManager.play_boss_impact)
	health.damaged.connect(_on_damaged)
	health.died.connect(_on_died)

	_model = _find_model()
	hitbox.damage = Balance.BOSS_CONTACT_DAMAGE
	hitbox.attacker_id = &"great_one"
	hitbox.wound_kind = &"paw"
	hitbox.attack_run = RunState.run_number
	_configure_hitbox()
	_collect_states()
	_apply_phase(0)
	_enter("idle")
	hp_changed.emit(health.hp, health.max_hp)

func _physics_process(delta: float) -> void:
	if _target == null:
		_target = get_tree().get_first_node_in_group("player") as Node3D
	if _fight_active and _current != null:
		_current.physics_update(delta)
	move_and_slide()

# --- model seam -----------------------------------------------------------------------
## Everything visual goes through these four methods. Gameplay never touches a mesh.

func _find_model() -> BossModel:
	for child in model_root.get_children():
		if child is BossModel:
			return child
	push_warning("GreatOne: no BossModel under ModelRoot — running without visuals.")
	return null

func model_play(state: String, duration_ms: float = 0.0) -> void:
	if _model != null:
		_model.play_state(state, duration_ms)

func model_flash() -> void:
	if _model != null:
		_model.flash_hit()

# --- shared data for states -------------------------------------------------------------

func get_target() -> Node3D:
	return _target

func phase_value(key: String) -> float:
	return float(Balance.PHASES[phase_index][key])

func phase_speed() -> float:
	return Balance.phase_speed(phase_index)

## Distance the boss wants to hold, matching Boss.ts (bodyRadius + 90 px).
func preferred_range() -> float:
	return Balance.boss_preferred_range()

## While false the boss holds still and cannot attack — used during the summon rise.
func set_fight_active(on: bool) -> void:
	_fight_active = on
	if on:
		_enter("idle")
	else:
		close_hitbox()
		model_play(BossModel.STATE_IDLE)

func face_target(delta: float, rate: float = 1.0) -> void:
	if _target == null or _model == null:
		return
	var to_target := _target.global_position - global_position
	to_target.y = 0.0
	if to_target.length_squared() < 0.0001:
		return
	_model.set_facing(atan2(-to_target.x, -to_target.z), delta * rate)

## Fixes the attack direction on the target, as the 2D build does at wind-up ("locked in
## at wind-up, so it can be dodged"), and points the hitbox and telegraph along it. With
## no target the previous direction is kept.
func lock_attack_direction() -> void:
	if _target != null:
		var to_target := _target.global_position - global_position
		to_target.y = 0.0
		if to_target.length_squared() > 0.0001:
			attack_yaw = atan2(-to_target.x, -to_target.z)
	_aim_attack(attack_yaw)

## Presentation follows the locked direction; it never sets it.
func face_attack(delta: float, rate: float = 1.0) -> void:
	if _model != null:
		_model.set_facing(attack_yaw, delta * rate)

## Both volumes are built pointing along local -Z, so one yaw about the body's origin
## turns them together. The hitbox's Area3D sits on that origin, so rotating it is enough;
## the telegraph is offset from it, so its position turns with it.
func _aim_attack(yaw: float) -> void:
	hitbox.rotation.y = yaw
	telegraph.rotation.y = yaw
	telegraph.position = Basis(Vector3.UP, yaw) * _telegraph_offset

func drive(direction: Vector3, speed: float, delta: float) -> void:
	var wish := direction * speed
	velocity.x = move_toward(velocity.x, wish.x, 14.0 * delta)
	velocity.z = move_toward(velocity.z, wish.z, 14.0 * delta)
	velocity.y = 0.0

# --- attack hitbox ----------------------------------------------------------------------
## Sized from the 2D build's wedge: reach = bodyRadius + 210 px, PAW_SPREAD = 0.62 rad.
## A box is an approximation of a wedge; it is documented as such in MIGRATION_NOTES.

func _configure_hitbox() -> void:
	var reach := Balance.paw_reach()
	var half_width := reach * sin(Balance.PAW_SWIPE_SPREAD_RAD * 0.5)
	var shape := BoxShape3D.new()
	shape.size = Vector3(half_width * 2.0, 3.0, reach - body_radius)
	var collision := hitbox.get_node("CollisionShape3D") as CollisionShape3D
	collision.shape = shape
	collision.position = Vector3(0.0, 1.5, -(body_radius + shape.size.z * 0.5))
	_build_telegraph(half_width * 2.0, shape.size.z, collision.position)

func _build_telegraph(width: float, depth: float, centre: Vector3) -> void:
	var mesh := BoxMesh.new()
	mesh.size = Vector3(width, 0.04, depth)
	telegraph.mesh = mesh
	_telegraph_offset = Vector3(centre.x, 0.03, centre.z)
	telegraph.position = _telegraph_offset
	# Flared every windup and recoloured per phase, so it cannot be shared.
	var mat := Stylized.unique_emissive(Balance.PHASES[0]["aura"], 1.6)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color.a = 0.28
	telegraph.material_override = mat
	_paw_tell = PawTellScript.new()
	_paw_tell.name = "PawTell"
	telegraph.add_child(_paw_tell)
	_paw_tell.configure(width, depth)
	Accessibility.boss_marks_changed.connect(_sync_markings)
	_sync_markings()
	telegraph.visible = false

func open_hitbox() -> void:
	hitbox.open()
	# open() can synchronously kill an overlapping player and end the fight.
	# Observe the resulting real window; never bring a cancelled tell back.
	if hitbox.is_open() and _fight_active and telegraph.visible:
		_paw_tell.mark_active()

func close_hitbox() -> void:
	hitbox.close()
	# The rest of the release animation and recovery cannot hurt. Show no
	# danger there, rather than asking the player to dodge for another 600 ms.
	show_telegraph(false)

func _sync_markings() -> void:
	telegraph.layers = 1 if Accessibility.boss_marks else 0
	_paw_tell.layers = telegraph.layers

func show_telegraph(on: bool) -> void:
	# Presentation cannot reappear in an inactive or defeated fight.
	on = on and _fight_active and health.is_alive()
	telegraph.visible = on
	if on:
		_paw_tell.begin_windup()
		set_telegraph_intensity(0.0)
	else:
		_paw_tell.hide_tell()

## 0 during the early windup, 1 in the final flare before release.
func set_telegraph_intensity(t: float, progress: float = 0.0) -> void:
	var mat := telegraph.material_override as StandardMaterial3D
	if mat == null:
		return
	var aura: Color = Balance.PHASES[phase_index]["aura"]
	mat.emission_energy_multiplier = 1.2 + t * 4.5 * Accessibility.flash_gain()
	# The readable outline carries the warning now; keep the interior wash
	# lighter so the player and ground aren't lost when the whole box flares.
	mat.albedo_color = Color(aura.r, aura.g, aura.b, 0.16 + t * 0.22)
	_paw_tell.set_progress(progress, t)

func on_swipe_released() -> void:
	Events.camera_shake.emit(0.55)
	AudioManager.play("hammer_slam")

func on_defeated() -> void:
	AudioManager.play("boss_defeat")
	Events.camera_shake.emit(0.9)
	defeated.emit()

# --- states -----------------------------------------------------------------------------

func _collect_states() -> void:
	for child in state_machine.get_children():
		if child is GreatOneState:
			var s := child as GreatOneState
			s.setup(self)
			s.transition_requested.connect(_enter)
			_states[child.name.to_snake_case()] = s

func _enter(next_state: String) -> void:
	# Defeat is terminal: nothing may transition out of it, including a queued attack.
	if _current_name == "defeat":
		return
	if not _states.has(next_state):
		push_warning("GreatOne: unknown state '%s'" % next_state)
		return
	var previous := _current_name
	if _current != null:
		_current.exit()
	_current_name = next_state
	_current = _states[next_state]
	_current.enter(previous)
	state_changed.emit(next_state)

func attack_progress() -> float:
	return _current.attack_progress() if _current is SwipeState else -1.

func current_state_name() -> String:
	return _current_name

func weapon_impulse(_at: Vector3) -> Vector3:
	# The flat of the hammer drives the victim down the committed strike.
	return Vector3.FORWARD.rotated(Vector3.UP, attack_yaw) * Balance.HAMMER_PUSH

func boss_id() -> StringName:
	return &"great_one"

func phase_name() -> String:
	return String(Balance.PHASES[phase_index]["name"])

# --- damage and phases --------------------------------------------------------------------

func _on_damaged(amount: int, remaining: int, _source: Node) -> void:
	hp_changed.emit(remaining, health.max_hp)
	Events.damage_number.emit(global_position + Vector3.UP * 4.2, amount, Palette.DAMAGE_BOSS)
	Events.camera_shake.emit(0.18)
	Events.hit_stop.emit(Balance.HIT_STOP_SMALL_MS)
	if remaining <= 0:
		return
	_check_phase()
	# The active state gets first refusal, so a swipe is not cancelled by chip damage.
	if _current != null and _current.on_damaged(amount):
		return
	_enter("hit")

func _on_died() -> void:
	hp_changed.emit(0, health.max_hp)
	_enter("defeat")

func _check_phase() -> void:
	var fraction := health.fraction()
	var wanted := 0
	for i in range(Balance.PHASES.size()):
		if fraction <= float(Balance.PHASES[i]["hp_fraction"]):
			wanted = i
	if wanted != phase_index:
		_apply_phase(wanted)

func _apply_phase(index: int) -> void:
	phase_index = clampi(index, 0, Balance.PHASES.size() - 1)
	var aura: Color = Balance.PHASES[phase_index]["aura"]
	if _model != null:
		_model.set_phase_aura(aura)
	if telegraph.material_override is StandardMaterial3D:
		var mat := telegraph.material_override as StandardMaterial3D
		# A phase change during a committed paw preserves its visual charge
		# and flare along with the already locked direction/timer.
		mat.albedo_color = Color(aura.r, aura.g, aura.b, mat.albedo_color.a)
		mat.emission = aura
	_paw_tell.set_aura(aura)
	phase_changed.emit(phase_index, String(Balance.PHASES[phase_index]["name"]))
