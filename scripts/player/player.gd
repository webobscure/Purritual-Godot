extends CharacterBody3D
## The cultist.
##
## Movement is the 2D build's feel in three dimensions: top speed 300 px/s (6 m/s),
## normalised diagonals, short acceleration ramp, facing follows movement. Dash, carrying
## and throwing are new to the slice.
##
## Gameplay timing is never read from an animation. The lean and the carry bob are
## presentation and nothing depends on them.
##
## Attacking. In RUN the basic attack is automatic: while the player has control, the
## moment the attack is off cooldown and something hostile is in reach — the nearest enemy
## in the hunt, THE GREAT ONE in the boss fight; never a cat — the existing swing starts,
## turned toward it. It is the same swing in every other respect: wind-up, active window,
## AttackArea, damage, cooldown from attack speed, one hit per target per window. With
## nothing in reach it does not swing at the air. SPACE swings by hand toward the current
## facing, and LMB aims at the cursor on the ground, both on the same cooldown. SLICE
## keeps the hand-swung attack only. In RUN, a blocked click near an auto target can
## claim the next ready swing within half a second, without making attacks faster.
##
## The swing's direction is locked when it starts (attack_yaw) and the body holds that
## facing until the swing is over, so a swing aimed at a target goes where it was aimed
## even if the player is running the other way.
##
## The numbers an upgrade could change — speed, attack, dash, catch, carry, max HP — are
## read from RunState's StatBlock where they are used, so a modifier applies on the next
## frame; the two that live in other nodes (Health's max_hp, the attack area's damage and
## shape) are pushed when their stat changes.

signal hp_changed(hp: int, max_hp: int)
signal died
signal interaction_interrupted(reason: String)
## Actual accepted dash after its state/cooldown commit; no event for a rejected press.
signal dash_committed(run_number: int, sequence: int)
## The catch, for its presentation (Stage D5-A). Nothing in gameplay listens: these only
## report what the catch code below already decided.
signal catch_started(target: Node3D, windup_ms: float)
## `outcome` is one of the CATCH_* names below.
signal catch_resolved(target: Node3D, outcome: StringName)

## How a catch attempt ended. Each is a branch the catch code already had.
const CATCH_CAUGHT := &"caught"
const CATCH_NO_TARGET := &"no_target"          # nothing catchable in reach when pressed
const CATCH_ESCAPED := &"escaped"              # it slipped away during the wind-up (a Ghost phasing)
const CATCH_OUT_OF_RANGE := &"out_of_range"    # it got out of reach during the wind-up
const CATCH_LOST := &"lost"                    # gone or taken by something else meanwhile
const CATCH_INTERRUPTED := &"interrupted"      # the player died during the wind-up

@export var acceleration: float = 55.0
@export var deceleration: float = 70.0
@export var turn_speed: float = 16.0
@export var knockback_speed: float = 7.0
## Visual only: how far the body leans into acceleration.
@export var lean_strength: float = 0.16

const ATTACK_WINDUP_MS := 70.0                 # [2D] attackWindupMs
const ATTACK_ACTIVE_MS := 90.0                 # [SLICE]
## RUN's auto-attack would otherwise take every newly ready tick. Give a fresh LMB
## click one short chance to choose that next swing, never an additional swing.
const MANUAL_AIM_BUFFER_S := 0.5
# Explicit dependencies: a checkout may have a class cache from before D15.
const AshKatana := preload("res://scripts/weapons/ash_katana.gd")
var katana: AshKatana
const DaggerSweepScript := preload("res://scripts/presentation/dagger_sweep.gd")
const DashTrailScript := preload("res://scripts/presentation/dash_trail_view.gd")
const OfferingAimScript := preload("res://scripts/presentation/offering_aim_view.gd")
const RitualCastScript := preload("res://scripts/combat/ritual_cast.gd")
const RitualCastViewScript := preload("res://scripts/presentation/ritual_cast_view.gd")

@onready var model_root: Node3D = $ModelRoot
@onready var health: Health = $Health
@onready var attack_area: AttackHitbox = $AttackArea
@onready var carry_anchor: Node3D = $ModelRoot/CarryAnchor

var _knockback := Vector3.ZERO
var _last_reported_hp := -1
var _attack_cooldown: float = 0.0
var _attack_windup: float = 0.0
var _attack_active: float = 0.0
var _manual_aim_left: float = 0.0
var _manual_aim_yaw: float = 0.0
var _last_attack_was_auto: bool = false
var _dash_left: float = 0.0
var _accepted_dash_sequence: int = 0
var _dash_cooldown: float = 0.0
## Observational HUD denominator: an upgrade cannot rewrite the already spent cooldown.
var _dash_total_ms: float = 0.0
var _dash_published_remaining: float = -1.0
var _dash_published_total: float = -1.0
var _dash_published_available: bool = false
var _dash_published_carrying: bool = false
var _dash_dir := Vector3.ZERO
var _carried_cat: Node3D = null
var _catch_windup: float = 0.0
var _catch_target: Node3D = null
var _dash_trail: DashTrailScript
var _offering_aim: OfferingAimScript
var _catch_feedback: CatchFeedback
var _view: PlayerView
## Presentation only, kept outside the leaning/animated model.
var _dagger_sweep: DaggerSweepScript
## Independent manual ritual magic. The controller owns its clocks and damage.
var ritual_cast: RitualCastScript
var _camera_yaw: float = 0.0
var last_move_direction := Vector3.FORWARD
## Set false during the summon cinematic.
var control_enabled: bool = true:
	set(value):
		control_enabled = value
		if not value:
			_clear_manual_aim()
			if is_instance_valid(_dash_trail):
				_dash_trail.cancel()
		if is_instance_valid(ritual_cast):
			ritual_cast.context_changed()
		if is_instance_valid(weapons):
			weapons.context_changed()
		if is_instance_valid(_view):_view.refresh_field_context()
		_publish_dash()
		_refresh_offering_aim()
		_refresh_catch_context()
## RUN attacks by itself; SLICE does not (set at each run's start).
var auto_attack: bool = true
## The direction of the swing under way.
var attack_yaw: float = 0.0
var _level_state: String = ""
## The extra weapons upgrades give (Stage C1).
var weapons: WeaponLoadout

signal attack_started(yaw: float, target: Node3D)

func _ready() -> void:
	add_to_group("player")
	acceleration = Balance.PLAYER_ACCEL
	deceleration = Balance.PLAYER_DECEL
	turn_speed = Balance.PLAYER_TURN_SPEED
	health.max_hp = _max_hp_stat()
	health.invulnerable_ms = Balance.PLAYER_IFRAMES_MS
	health.hp = health.max_hp
	health.wound_accepted.connect(AudioManager.play_weapon_contact)
	health.damaged.connect(_on_damaged)
	health.healed.connect(_on_healed)
	health.died.connect(_on_died)
	_view = PlayerView.new()
	_view.name = "PlayerView"
	model_root.add_child(_view)
	_dagger_sweep = DaggerSweepScript.new()
	_dagger_sweep.name = "DaggerSweep"
	_dagger_sweep.configure(RunState.value(RunState.ATTACK_RANGE), false)
	add_child(_dagger_sweep)
	_dash_trail = DashTrailScript.new()
	_dash_trail.name = "DashTrail"
	add_child(_dash_trail)
	_offering_aim = OfferingAimScript.new()
	_offering_aim.name = "OfferingAim"
	add_child(_offering_aim)
	var cast_view := RitualCastViewScript.new()
	cast_view.name = "RitualCastView"
	cast_view.muzzle_source = spell_muzzle_position
	add_child(cast_view)
	# The staff socket is placed on the final skeleton update, after the idle
	# process. Copy its final visual transform before that same frame is drawn.
	_view.skeleton.skeleton_updated.connect(cast_view.refresh_windup_muzzle)
	ritual_cast = RitualCastScript.new()
	ritual_cast.name = "RitualCast"
	ritual_cast.player = self
	ritual_cast.view = cast_view
	ritual_cast.gesture_windup.connect(_view.begin_ritual_gesture)
	ritual_cast.gesture_release.connect(_view.release_ritual_gesture)
	ritual_cast.gesture_cancelled.connect(_view.cancel_ritual_gesture)
	# Presentation-only: the staff follows the true accepted cast, independently
	# of a hit/offer interrupting the existing arm gesture. No gameplay reads it.
	ritual_cast.gesture_windup.connect(func(windup_s: float) -> void: _view.begin_staff_cast(windup_s, ritual_cast.direction))
	ritual_cast.gesture_release.connect(_view.release_staff_cast)
	# Update only the frozen visual socket after the staff has read the actual release.
	ritual_cast.gesture_release.connect(cast_view.refresh_release_muzzle)
	ritual_cast.gesture_cancelled.connect(_view.cancel_staff_cast)
	add_child(ritual_cast)
	_catch_feedback = CatchFeedback.new()
	_catch_feedback.name = "CatchFeedback"
	_catch_feedback.player = self
	add_child(_catch_feedback)
	weapons = WeaponLoadout.new()
	weapons.player = self
	add_child(weapons)
	_view.bind_field_armaments(weapons)
	katana = AshKatana.new()
	katana.name = "KatanaRelic"
	katana.player = self
	add_child(katana)
	_apply_attack_stats()
	RunState.stat_changed.connect(_on_stat_changed)
	RunState.run_started.connect(_on_run_started)
	Events.level_state_changed.connect(_on_level_state_changed)
	Events.player_carry_changed.connect(_on_dash_carry_changed)
	Pause.changed.connect(_on_dash_pause_changed)
	auto_attack = not RunState.is_slice()
	_publish_hp(health.hp)
	_publish_dash(true)
	_refresh_offering_aim()

func is_carrying() -> bool:
	return _carried_cat != null

## Visual socket shared by the two kinds of magic; never used to select or hit a target.
## While both arms are busy, conjure the sign just outside the sleeve instead of
## inventing a staff, projecting from the cat, or placing it on the hood axis.
func spell_muzzle_position() -> Vector3:
	if not is_inside_tree() or not is_instance_valid(model_root) or not model_root.is_inside_tree():
		return Vector3.INF
	if is_instance_valid(_view) and _view.is_inside_tree():
		var staff := _view.ritual_staff
		if is_instance_valid(staff) and staff.mode == staff.Mode.HELD and staff.is_visible_in_tree():
			return staff.tip_position()
		if is_instance_valid(_view.skeleton) and _view.skeleton.is_inside_tree():
			var cuff := model_root.to_local(_view.staff_hand_position())
			# The staff arm is on +X in ModelRoot space, the hood/cat along the middle.
			cuff.x = maxf(0.50, cuff.x + 0.12)
			cuff.y = clampf(cuff.y, 0.55, 1.0)
			return model_root.to_global(cuff)
	return model_root.to_global(Vector3(0.50, 0.78, -0.10))

func _physics_process(delta: float) -> void:
	_tick_timers(delta)

	var input := Vector2.ZERO
	if control_enabled and health.is_alive():
		input = Vector2(
			Input.get_action_strength("move_right") - Input.get_action_strength("move_left"),
			Input.get_action_strength("move_down") - Input.get_action_strength("move_up")
		)
		input += GamepadControls.movement()
		if input.length() > 1.0:
			input = input.normalized()

	# Movement is relative to the camera's yaw, so "up" is always away from the viewer even
	# if the rig is rotated later. The rig does not rotate today, but wiring it now means
	# changing the camera angle never inverts the controls.
	var wish_dir := (Vector3(input.x, 0.0, input.y)).rotated(Vector3.UP, _camera_yaw)
	if wish_dir.length_squared() > 0.01:
		last_move_direction = wish_dir.normalized()
	# The mud is an actual ground rectangle, not a retained stat/perk or
	# an Area enter/exit event. Walking and dashing both use the same local
	# traction; your ordinary carrying slowdown and dash timers still apply.
	var terrain_factor := World.layout.swamp_speed_factor(global_position)
	var top_speed := move_speed() * (_carry_factor() if is_carrying() else 1.0) * terrain_factor
	var wish := wish_dir * top_speed

	if _dash_left > 0.0:
		velocity.x = _dash_dir.x * _dash_speed() * terrain_factor
		velocity.z = _dash_dir.z * _dash_speed() * terrain_factor
	else:
		var rate := acceleration if wish.length_squared() > 0.001 else deceleration
		velocity.x = move_toward(velocity.x, wish.x + _knockback.x, rate * delta)
		velocity.z = move_toward(velocity.z, wish.z + _knockback.z, rate * delta)
	velocity.y = 0.0

	# Censer measures only this real voluntary walk, after collision resolution.
	var censer: Node = weapons.weapon(&"pilgrim_censer") if is_instance_valid(weapons) else null
	var walk_from := global_position if is_instance_valid(censer) else Vector3.ZERO
	var voluntary := control_enabled and health.is_alive() and _dash_left <= 0.0 \
		and _knockback.length_squared() <= 0.000001 and wish.length_squared() > 0.001
	_knockback = _knockback.move_toward(Vector3.ZERO, 22.0 * delta)
	# Timers already ran at the top of this tick. Record ONLY the movement
	# that actually uses the existing dash velocity, never its nominal range.
	var tracing := _dash_left > 0.0 and is_instance_valid(_dash_trail) and _dash_trail.recording
	# Grave Seal independently observes the same real movement; gameplay never
	# reads a cosmetic trail's geometry or recording state to decide a hit.
	var sealing := _dash_left > 0.0 and is_instance_valid(weapons) and weapons.seal_tracking()
	var observing := tracing or sealing
	var dash_from := global_position if observing else Vector3.ZERO
	var dash_limit := Vector2(velocity.x, velocity.z).length() * delta if observing else 0.0
	# V2 archive observes only actual resolved displacement across a real
	# boundary, not a seal choice, teleport, random spawn or nominal input.
	var region_from := global_position
	move_and_slide()
	if control_enabled and health.is_alive() and RunState.mode == RunState.Mode.RUN and World.layout.expanded_run \
			and region_from.distance_squared_to(global_position) > 0.000001 \
			and World.zone_at(region_from) != World.zone_at(global_position):
		Events.player_district_crossed.emit(self, region_from, global_position, RunState.run_number)
	if is_instance_valid(censer):
		censer.observe_walk(walk_from, global_position, wish, delta, voluntary)
	if observing and control_enabled and health.is_alive():
		var blocked := false
		for i in get_slide_collision_count():
			if absf(get_slide_collision(i).get_normal().y) < 0.7:
				blocked = true
				break
		if tracing:
			_dash_trail.record_segment(dash_from, global_position, dash_limit, blocked)
		if sealing:
			weapons.observe_seal_dash(dash_from, global_position, dash_limit, blocked)
	elif _dash_left <= 0.0 and is_instance_valid(_dash_trail) and _dash_trail.recording:
		_dash_trail.end_dash()

	var stick_aim := GamepadControls.aim(_camera_yaw) if control_enabled and health.is_alive() else Vector3.ZERO
	if is_swinging():
		model_root.rotation.y = attack_yaw
	elif stick_aim != Vector3.ZERO:
		# Strafe without changing the offered arc. Its dots and the throw both read
		# this same model-facing; a committed dagger keeps its existing yaw lock.
		model_root.rotation.y = atan2(-stick_aim.x, -stick_aim.z)
	elif wish.length_squared() > 0.01:
		var target_yaw := atan2(-wish.x, -wish.z)
		model_root.rotation.y = lerp_angle(model_root.rotation.y, target_yaw, turn_speed * delta)

	_apply_lean(wish, delta)
	# Display only: the censer uses the free hand while voluntary resolved
	# walking is actually happening, not on dash/knockback or wall-push.
	var field_walk := is_instance_valid(censer) and voluntary and global_position.distance_squared_to(walk_from)>0.000001
	if is_instance_valid(_view):_view.sync_field_walk(field_walk)
	_update_view()
	attack_area.rotation.y = attack_yaw if is_swinging() else model_root.rotation.y
	if control_enabled and health.is_alive():
		# The buffered mouse direction claims this ready tick before auto-targeting.
		_consume_manual_aim()
		if auto_attack:
			_auto_attack()
	if _carried_cat != null and _carried_cat.has_method("carried_animate"):
		_carried_cat.carried_animate(delta)
	# Read the actual launch anchor and current model-facing after auto/manual
	# turns and lean, rather than the movement vector or mouse cursor.
	_refresh_offering_aim()

func _unhandled_input(_event: InputEvent) -> void:
	if not control_enabled or not health.is_alive():
		return
	# Handle the actual cast press, not a held InputMap state on unrelated input.
	# This keeps holding RMB/C from casting whenever the cooldown becomes ready.
	if _event.is_action_pressed("ritual_cast") and not _event.is_echo():
		var aim := ritual_cast_facing()
		if _event is InputEventMouseButton:
			aim = cursor_aim_direction(_event.position)
		elif _event is InputEventJoypadButton:
			aim = pad_attack_direction()
		try_ritual_cast(aim)
		get_viewport().set_input_as_handled()
		return
	if _event.is_action_pressed("dash") and not _event.is_echo():
		# Dodge along a held movement stick independently of offensive aiming.
		var v := GamepadControls.movement() if _event is InputEventJoypadButton else Vector2.ZERO
		_try_dash(Vector3(v.x, 0.0, v.y).rotated(Vector3.UP, _camera_yaw))
	# A quick key release or unrelated input in the same frame is not another interaction.
	if _event.is_action_pressed("interact") and not _event.is_echo():
		if is_carrying():
			if _event is InputEventJoypadButton and not is_swinging():
				var aim := GamepadControls.aim(_camera_yaw)
				if aim != Vector3.ZERO: model_root.rotation.y = atan2(-aim.x, -aim.z)
			_throw_cat()
		elif katana.try_take():
			get_viewport().set_input_as_handled()
			return
		else:
			_try_catch()
	# A fresh attack press, not another event arriving while attack is held. Keyboard
	# (including synthetic InputEventAction) still swings in the existing facing.
	if _event.is_action_pressed("attack") and not _event.is_echo():
		if _event is InputEventMouseButton:
			var aim := cursor_aim_direction(_event.position)
			var yaw := atan2(-aim.x, -aim.z)
			_try_cursor_attack(yaw)
		elif _event is InputEventJoypadButton:
			var aim := pad_attack_direction()
			_try_cursor_attack(atan2(-aim.x, -aim.z))
		else:
			_try_attack()

func pad_attack_direction() -> Vector3:
	var stick := GamepadControls.aim(_camera_yaw)
	return stick if stick != Vector3.ZERO else ritual_cast_facing()

## Public seam used by the manual inputs and deterministic tests. No other attack
## timer, cat interaction, movement or animation state is changed by a cast.
func try_ritual_cast(direction: Vector3) -> bool:
	return ritual_cast != null and ritual_cast.try_cast(direction)

func ritual_cast_facing() -> Vector3:
	var facing: Vector3 = -model_root.global_transform.basis.z
	facing.y = 0.0
	if facing.length_squared() <= 0.0001:
		facing = last_move_direction
	facing.y = 0.0
	return facing.normalized() if facing.length_squared() > 0.0001 else Vector3.FORWARD

## Both manual attacks aim at the same projection. Keep the existing public ritual
## helper for tests and callers.
func ritual_cast_direction_at(mouse: Vector2) -> Vector3:
	return cursor_aim_direction(mouse)

## Project a viewport mouse event onto the horizontal plane at the player's feet.
## With no camera or an unusable ray, fall back to the current facing.
func cursor_aim_direction(mouse: Vector2) -> Vector3:
	var camera := get_viewport().get_camera_3d()
	if camera == null or not mouse.is_finite():
		return ritual_cast_facing()
	var from := camera.project_ray_origin(mouse)
	var ray := camera.project_ray_normal(mouse)
	if not from.is_finite() or not ray.is_finite() or absf(ray.y) <= 0.0001:
		return ritual_cast_facing()
	var t := (global_position.y - from.y) / ray.y
	if not is_finite(t) or t <= 0.0:
		return ritual_cast_facing()
	var to := from + ray * t - global_position
	to.y = 0.0
	return to.normalized() if to.is_finite() and to.length_squared() > 0.0001 else ritual_cast_facing()

func _on_level_state_changed(state: String) -> void:
	if state != _level_state:
		_clear_manual_aim()
		_last_attack_was_auto = false
		if is_instance_valid(_dash_trail):
			_dash_trail.cancel()
	_level_state = state
	if ritual_cast != null:
		ritual_cast.context_changed()
	_publish_dash()
	_refresh_offering_aim()
	_refresh_catch_context()

func set_camera_yaw(yaw: float) -> void:
	_camera_yaw = yaw

# --- timers ----------------------------------------------------------------------------

func _tick_timers(delta: float) -> void:
	var ms := delta * 1000.0
	if _snatch_grace_ms > 0.0: _snatch_grace_ms = maxf(0.0, _snatch_grace_ms - ms)
	if _attack_cooldown > 0.0: _attack_cooldown = maxf(0.0, _attack_cooldown - ms)
	_tick_manual_aim(delta)
	if _dash_cooldown > 0.0: _dash_cooldown = maxf(0.0, _dash_cooldown - ms)

	if _attack_windup > 0.0:
		_attack_windup -= ms
		if _attack_windup <= 0.0:
			attack_area.open()
			_attack_active = ATTACK_ACTIVE_MS
			# Release the visual only at the actual damage-window transition.
			# No target or accepted hit is required, and this never changes combat.
			# Control locks prevent new input, but do not cancel a committed swing.
			if _dagger_sweep != null and health.is_alive():
				_dagger_sweep.release()
	elif _attack_active > 0.0:
		_attack_active -= ms
		if _attack_active <= 0.0:
			attack_area.close()
			if is_instance_valid(katana): katana.apply_selection()

	if _dash_left > 0.0:
		_dash_left -= ms
		if _dash_left <= 0.0:
			_dash_left = 0.0
			if is_instance_valid(_dash_trail):
				_dash_trail.end_dash()
			if is_instance_valid(weapons):
				weapons.end_seal_dash()

	if _catch_windup > 0.0:
		_catch_windup -= ms
		if _catch_windup <= 0.0:
			_resolve_catch()

	if ritual_cast != null:
		ritual_cast.tick(delta)
	_publish_dash()

# --- stats ---------------------------------------------------------------------------------

func move_speed() -> float:
	return RunState.value(RunState.MOVE_SPEED)

## Carrying speed: the player's carry stat times how heavy this particular cat is, with
## the carry relief (STRONG ARMS) taking that share of the slow-down away.
func _carry_factor() -> float:
	var heavy := 1.0
	if _carried_cat != null and _carried_cat.has_method("carry_speed_multiplier"):
		heavy = _carried_cat.carry_speed_multiplier()
	var factor := RunState.value(RunState.CARRY_SPEED) * heavy
	var relief := clampf(RunState.value(RunState.CARRY_RELIEF), 0.0, 1.0)
	return 1.0 - (1.0 - factor) * (1.0 - relief)

func _max_hp_stat() -> int:
	return maxi(1, roundi(RunState.value(RunState.MAX_HP)))

func _on_stat_changed(stat: StringName) -> void:
	if stat == RunState.MAX_HP:
		_apply_max_hp()
	elif stat == RunState.ATTACK_DAMAGE or stat == RunState.ATTACK_RANGE:
		_apply_attack_stats()
	elif stat == RunState.DASH_COOLDOWN:
		_publish_dash()

## A new run while this player exists (tests do this): every pushed value back to default.
func _on_run_started() -> void:
	GamepadControls.suspend_aim()
	_clear_manual_aim()
	_last_attack_was_auto = false
	if ritual_cast != null:
		ritual_cast.reset()
	if _dagger_sweep != null:
		_dagger_sweep.cancel()
	if is_instance_valid(_dash_trail):
		_dash_trail.cancel()
	auto_attack = not RunState.is_slice()
	_apply_max_hp()
	_apply_attack_stats()
	# The legacy same-player reset keeps its remaining dash timers. Clear
	# presentation, but still report the real clock and committed denominator.
	_publish_dash(true)
	if is_instance_valid(_offering_aim):
		_offering_aim.reset(self)
	if is_instance_valid(_catch_feedback):
		_catch_feedback.reset()

## Raising max HP heals by the same amount, as the 2D build's THICK ROBES does; lowering
## it only trims current HP to fit.
func _apply_max_hp() -> void:
	var new_max := _max_hp_stat()
	var gained := new_max - health.max_hp
	health.max_hp = new_max
	health.hp = clampi(health.hp + maxi(gained, 0), 0, new_max) if health.is_alive() else 0
	_publish_hp(health.hp)

func _apply_attack_stats() -> void:
	attack_area.damage = maxi(0, roundi(RunState.value(RunState.ATTACK_DAMAGE) * (Balance.KATANA_DAMAGE_MULT if is_instance_valid(katana) and katana.equipped else 1.0)))
	_configure_attack_area(RunState.value(RunState.ATTACK_RANGE))

# --- attack ------------------------------------------------------------------------------

func _configure_attack_area(reach: float) -> void:
	# Range 96 px = 1.92 m by default, arc 110 degrees. A box approximates the arc.
	var shape := BoxShape3D.new()
	shape.size = Vector3(reach * 2.0 * sin(deg_to_rad(Balance.KATANA_ARC_DEG if is_instance_valid(katana) and katana.equipped else Balance.PLAYER_ATTACK_ARC_DEG) * 0.5), 2.0, reach)
	var collision := attack_area.get_node("CollisionShape3D") as CollisionShape3D
	collision.shape = shape
	collision.position = Vector3(0.0, 1.0, -reach * 0.5)

## A swing is winding up or its window is open.
func is_swinging() -> bool:
	return _attack_windup > 0.0 or _attack_active > 0.0

## The automatic attack: swing at the nearest hostile thing in reach, if the swing is ready.
func _auto_attack() -> void:
	if _attack_cooldown > 0.0 or is_swinging():
		return
	var target := auto_target()
	if target == null:
		return
	var to := target.global_position - global_position
	_try_attack(atan2(-to.x, -to.z), target)

## What the automatic attack would swing at now: THE GREAT ONE in the boss fight; otherwise
## the nearest living enemy whose body the swing would reach. Never a cat.
func auto_target() -> Node3D:
	var reach := RunState.value(RunState.ATTACK_RANGE)
	if _level_state == "BOSS_FIGHT":
		var boss := get_tree().get_first_node_in_group("boss") as Node3D
		var bh: Health = boss.get_node_or_null("Health") if boss != null else null
		if bh != null and bh.is_alive() and _flat_distance(boss) <= reach + Balance.boss_radius_for(boss):
			return boss
		return null
	var best: Node3D = null
	var best_d := INF
	for e in get_tree().get_nodes_in_group("enemies"):
		var en := e as Enemy
		if en == null or en.is_dead() or en.is_leaving():
			continue
		var d := _flat_distance(en)
		if d <= reach + en.definition.body_radius() * 0.75 and d < best_d:
			best_d = d
			best = en
	return best

func _flat_distance(n: Node3D) -> float:
	return Vector2(n.global_position.x - global_position.x, n.global_position.z - global_position.z).length()

## Manual cursor priority in RUN. Immediate ready attacks still use the same path as
## before. Only a blocked LMB near an actual auto attack may save one upcoming aim.
func _try_cursor_attack(yaw: float) -> void:
	if not control_enabled or not health.is_alive() or not is_finite(yaw) or _manual_aim_paused():
		return
	if _attack_cooldown <= 0.0:
		_try_attack(yaw)
		return
	if RunState.is_slice() or not auto_attack or not _manual_aim_context():
		return
	# Keep the latest explicit click, including when a previously reachable enemy
	# moved away while we were waiting for the same cooldown.
	if _manual_aim_left > 0.0 or (_last_attack_was_auto and is_swinging()) or auto_target() != null:
		_manual_aim_yaw = yaw
		_manual_aim_left = MANUAL_AIM_BUFFER_S

func _manual_aim_context() -> bool:
	return control_enabled and health.is_alive() and _level_state in ["HUNT", "BOSS_FIGHT"]

func _manual_aim_paused() -> bool:
	if get_tree().paused:
		return true
	var modal := get_tree().get_first_node_in_group("modal_director") as ModalDirector
	return modal != null and modal.any_open()

func _clear_manual_aim() -> void:
	_manual_aim_left = 0.0
	_manual_aim_yaw = 0.0

func _tick_manual_aim(delta: float) -> void:
	if _manual_aim_left <= 0.0:
		return
	if not _manual_aim_context():
		_clear_manual_aim()
	elif not _manual_aim_paused():
		_manual_aim_left = maxf(0.0, _manual_aim_left - delta)
		if _manual_aim_left <= 0.0:
			_clear_manual_aim()

func _consume_manual_aim() -> void:
	if _manual_aim_left <= 0.0 or not _manual_aim_context() or _manual_aim_paused():
		return
	if _attack_cooldown <= 0.0 and not is_swinging():
		# _try_attack clears the pending aim only once it really accepts this swing.
		_try_attack(_manual_aim_yaw)

## Starts the swing toward the accepted `yaw`, or current facing for a keyboard press.
func _try_attack(yaw: float = NAN, target: Node3D = null) -> void:
	if _attack_cooldown > 0.0:
		return
	_clear_manual_aim()
	_last_attack_was_auto = target != null
	attack_yaw = model_root.rotation.y if is_nan(yaw) else yaw
	model_root.rotation.y = attack_yaw
	attack_area.rotation.y = attack_yaw
	attack_started.emit(attack_yaw, target)
	# 2D floors attack speed at 0.2/s so a debuff can never stop attacks altogether.
	_attack_cooldown = 1000.0 / maxf(0.2, RunState.value(RunState.ATTACK_SPEED))
	if is_instance_valid(katana) and katana.equipped:
		_attack_cooldown *= Balance.KATANA_COOLDOWN_MULT
		_attack_windup = Balance.KATANA_WINDUP_MS
	else:
		_attack_windup = ATTACK_WINDUP_MS
	if _dagger_sweep != null and health.is_alive():
		_dagger_sweep.configure(RunState.value(RunState.ATTACK_RANGE), is_carrying())
		_dagger_sweep.begin_windup(global_position, attack_yaw, self)
	if _view != null:
		_view.trigger_attack()
	AudioManager.play("player_attack")
	# A manual accepted swing can turn the actual E launch between physics
	# ticks; update its estimate now, not a cursor-derived alternate aim.
	if is_carrying():
		_refresh_offering_aim()

# --- dash ---------------------------------------------------------------------------------

func _dash_speed() -> float:
	var base := RunState.value(RunState.DASH_DISTANCE) / (Balance.DASH_DURATION_MS / 1000.0)
	return base * (Balance.DASH_CARRY_MULTIPLIER if is_carrying() else 1.0)

func _try_dash(travel := Vector3.ZERO) -> void:
	if _dash_cooldown > 0.0 or _dash_left > 0.0:
		return
	var facing := travel if travel != Vector3.ZERO else -model_root.global_transform.basis.z
	facing.y = 0.0
	if facing.length_squared() < 0.0001:
		return
	_dash_dir = facing.normalized()
	interaction_interrupted.emit("dash")
	_dash_left = Balance.DASH_DURATION_MS
	_dash_cooldown = RunState.value(RunState.DASH_COOLDOWN)
	_dash_total_ms = _dash_cooldown
	# Prototype i-frames: exposed as a parameter rather than hard-coded into the dash.
	health.grant_invulnerability(Balance.DASH_IFRAMES_MS)
	if is_instance_valid(_dash_trail) and _dash_input_context():
		_dash_trail.begin_dash()
	if is_instance_valid(weapons):
		weapons.begin_seal_dash(global_position)
	_publish_dash()
	_accepted_dash_sequence+=1
	dash_committed.emit(RunState.run_number,_accepted_dash_sequence)

func accepted_dash_sequence() -> int:return _accepted_dash_sequence

## Observer of the actual input gate (not an additional gameplay guard).
## Victory releases control later; a dash is legal again then, just as before.
func _dash_input_context() -> bool:
	return is_inside_tree() and is_instance_valid(health) and health.is_alive() \
		and control_enabled and _level_state not in ["INTRO", "RITUAL_COMPLETE", "BOSS_SUMMON", "DEFEAT"] \
		and not _manual_aim_paused()

func dash_available() -> bool:
	if _dash_cooldown > 0.0 or _dash_left > 0.0 or not _dash_input_context() or not is_instance_valid(model_root):
		return false
	var facing := -model_root.global_transform.basis.z
	facing.y = 0.0
	return facing.is_finite() and facing.length_squared() >= 0.0001

func _dash_total_seconds() -> float:
	if _dash_cooldown > 0.0:
		return maxf(_dash_cooldown, _dash_total_ms) / 1000.0
	return maxf(0.0, RunState.value(RunState.DASH_COOLDOWN)) / 1000.0

## Query for HUDs that bind after the initial notification. Nothing consumes
## the status to decide when gameplay actually accepts a dash.
func dash_status() -> Dictionary:
	return {"remaining": maxf(0.0, _dash_cooldown) / 1000.0, "total": _dash_total_seconds(),
		"available": dash_available(), "carrying": is_carrying()}

func _publish_dash(force: bool = false) -> void:
	# The control setter may be used before this player enters the tree.
	if not is_inside_tree() or not is_instance_valid(health):
		return
	var remaining := maxf(0.0, _dash_cooldown) / 1000.0
	var total := _dash_total_seconds()
	var available := dash_available()
	var carrying := is_carrying()
	if force or remaining != _dash_published_remaining or total != _dash_published_total \
			or available != _dash_published_available or carrying != _dash_published_carrying:
		_dash_published_remaining = remaining
		_dash_published_total = total
		_dash_published_available = available
		_dash_published_carrying = carrying
		Events.dash_changed.emit(remaining, total, available, carrying)

func _on_dash_carry_changed(_carrying: bool) -> void:
	if is_instance_valid(_view):
		_view.sync_staff_context(is_carrying(), health.is_alive())
	_publish_dash()
	_refresh_offering_aim()
	_refresh_catch_context()

func _on_dash_pause_changed(_paused: bool) -> void:
	GamepadControls.suspend_aim()
	_publish_dash()
	_refresh_offering_aim()
	_refresh_catch_context()

func _refresh_catch_context() -> void:
	if is_instance_valid(_catch_feedback):
		_catch_feedback.context_changed()

func _refresh_offering_aim() -> void:
	if is_instance_valid(_offering_aim):
		_offering_aim.refresh(self)

# --- catching and carrying --------------------------------------------------------------------

## The cat a catch would go for now, if it could be caught: exactly the target _try_catch
## would pick, and only when that cat can_be_caught(). Null while carrying or out of control.
## For the catch's presentation; the catch itself does not use it.
func catch_candidate() -> Node3D:
	if is_carrying() or not control_enabled or not health.is_alive():
		return null
	var target := _nearest_catchable()
	if target == null or (target.has_method("can_be_caught") and not target.can_be_caught()):
		return null
	return target

## The cat being wound up on, while a catch is under way.
func catch_target() -> Node3D:
	return _catch_target if _catch_windup > 0.0 else null

func _refuge_catch_clear(cat: Node3D) -> bool:
	var refuge:=get_tree().get_first_node_in_group("cat_refuge")
	return not is_instance_valid(refuge) or refuge.catch_clear(global_position,cat.global_position)

func _nearest_catchable() -> Node3D:
	var best: Node3D = null
	var best_dist := RunState.value(RunState.CATCH_RANGE)
	for cat in get_tree().get_nodes_in_group("cats"):
		if not (cat is Node3D) or not cat.has_method("is_available") or not cat.is_available():
			continue
		var d := global_position.distance_to((cat as Node3D).global_position)
		if d <= best_dist and _refuge_catch_clear(cat):
			best_dist = d
			best = cat as Node3D
	return best

func _try_catch() -> void:
	if _catch_windup > 0.0:
		return
	var target := _nearest_catchable()
	if target == null:
		catch_resolved.emit(null, CATCH_NO_TARGET)
		return
	interaction_interrupted.emit("catch")
	# A short window, not an instant grab — the cat gets a moment to bolt.
	_catch_target = target
	# PURRING SNARE (Stage D1): a tired cat is taken at once. Everything after the wind-up
	# still applies — a Ghost that has phased slips away as ever.
	if target.has_method("is_tired") and target.is_tired() and BlessingRules.level(BlessingRegistry.PURRING_SNARE) >= 1:
		catch_started.emit(target, 0.0)
		_resolve_catch()
		return
	# Harder species take longer to grab (2D: 0.5 + difficulty * 2.2 of the base).
	_catch_windup = catch_windup_ms(target)
	catch_started.emit(target, _catch_windup)
	if target.has_method("_alert"):
		target.call("_alert")

## Shared by ordinary catching and spectral binding; SNARE's instant catch is separate.
func catch_windup_ms(target: Node3D) -> float:
	var factor: float = target.catch_windup_factor() if target.has_method("catch_windup_factor") else 1.0
	return Balance.CATCH_WINDUP_MS * factor / maxf(0.1, RunState.value(RunState.CATCH_SPEED))

func _resolve_catch() -> void:
	var target := _catch_target
	_catch_target = null
	if target == null or not is_instance_valid(target):
		catch_resolved.emit(null, CATCH_LOST)
		return
	if not target.has_method("is_available") or not target.is_available():
		catch_resolved.emit(target, CATCH_LOST)
		return
	# It slipped away during the wind-up: a ghost turned ethereal, say.
	if target.has_method("can_be_caught") and not target.can_be_caught():
		Events.cat_escaped.emit(target)
		catch_resolved.emit(target, CATCH_ESCAPED)
		return
	# Still in range after the windup? For the slice this is the only failure condition.
	if global_position.distance_to(target.global_position) > RunState.value(RunState.CATCH_RANGE) * 1.35 or not _refuge_catch_clear(target):
		catch_resolved.emit(target, CATCH_OUT_OF_RANGE)
		return
	if not target.capture():
		catch_resolved.emit(target, CATCH_LOST)
		return
	if not target.attach_to(carry_anchor):
		catch_resolved.emit(target, CATCH_LOST)
		return
	_carried_cat = target
	Events.player_carry_changed.emit(true)
	catch_resolved.emit(target, CATCH_CAUGHT)

func _throw_cat() -> void:
	if _carried_cat == null:
		return
	var cat := _carried_cat
	_carried_cat = null
	var facing := -model_root.global_transform.basis.z
	var origin := carry_anchor.global_transform
	# Stop showing the held-cat estimate before the existing throw publishes
	# cat_thrown. The unchanged launch values have already been captured.
	_refresh_offering_aim()
	cat.throw_from(origin, facing)
	if _view != null:
		_view.offer()
	Events.player_carry_changed.emit(false)

## Used when the run restarts or the cat is consumed out from under the player.
func clear_carried(cat: Node3D) -> void:
	if _carried_cat == cat:
		_carried_cat = null
		Events.player_carry_changed.emit(false)

# --- damage and feedback -------------------------------------------------------------------------

## Dead: nothing already started may still land. A wind-up in flight would otherwise open
## the attack area a few frames after death, and a catch would still resolve. A cat in
## the player's arms falls to the ground beside them — loose, not thrown, so it scores
## nothing — and the hands are empty.
func _on_died() -> void:
	_clear_manual_aim()
	_last_attack_was_auto = false
	if ritual_cast != null:
		ritual_cast.cancel()
	if _dagger_sweep != null:
		_dagger_sweep.cancel()
	_attack_windup = 0.0
	_attack_active = 0.0
	attack_area.close()
	if is_instance_valid(_catch_feedback):
		_catch_feedback.clear()
	if _catch_windup > 0.0:
		catch_resolved.emit(_catch_target if is_instance_valid(_catch_target) else null, CATCH_INTERRUPTED)
	_catch_windup = 0.0
	_catch_target = null
	_dash_left = 0.0
	if is_instance_valid(_dash_trail):
		_dash_trail.cancel()
	if is_instance_valid(_offering_aim):
		_offering_aim.clear()
	if is_instance_valid(weapons):
		weapons.context_changed()
	_drop_carried()
	_publish_dash()
	if _view != null:
		_view.die()
	died.emit()
	Events.player_died.emit()

## The one way a cat leaves the player's arms other than a throw: dying (above) or an
## enemy knocking it loose (knock_cat_loose). It lands beside the player, loose.
func _drop_carried(away_from: Vector3 = Vector3.INF) -> Node3D:
	var cat := _carried_cat
	_carried_cat = null
	if cat == null or not is_instance_valid(cat):
		return null
	var side := -model_root.global_transform.basis.z
	if away_from != Vector3.INF:
		side = global_position - away_from
		side.y = 0.0
		side = side.normalized() if side.length_squared() > 1e-4 else Vector3.RIGHT
	var beside := global_position + side * 0.9
	if cat.has_method("drop_at"):
		cat.drop_at(beside)
	Events.player_carry_changed.emit(false)
	return cat

## A Tiny Demon's swipe (the 2D build's snatchCarriedCat): the cat is knocked out of the
## player's arms — no damage, the cat is the cost — the player is shoved, gets a short
## grace from i-frames, and cannot be robbed again for SNATCH_GRACE_MS.
const SNATCH_GRACE_MS := 9000.0               # [2D] catThreat.dropGraceMs
const SNATCH_IFRAMES_MS := 900.0              # [2D] catThreat.dropInvulnerabilityMs
var _snatch_grace_ms: float = 0.0

func can_be_snatched() -> bool:
	return is_carrying() and _snatch_grace_ms <= 0.0 and health.is_alive() and not is_anchored()

## HEAVY DEVOTION (Stage D1): a Fat Cat in the arms cannot be knocked loose. Only that —
## the carrier still takes every hit, and still drops it on dying.
func is_anchored() -> bool:
	if _carried_cat == null or not is_instance_valid(_carried_cat) or BlessingRules.level(BlessingRegistry.HEAVY_DEVOTION) < 1:
		return false
	var d: CatDefinition = _carried_cat.get("definition")
	return d != null and d.id == CatRegistry.FAT

## Whether a catch is being wound up on `cat` right now (GHOST WHISPERER asks).
func is_grabbing(cat: Node3D) -> bool:
	return _catch_windup > 0.0 and _catch_target == cat

func knock_cat_loose(by: Node3D) -> bool:
	if not can_be_snatched():
		return false
	var cat := _drop_carried(by.global_position if by != null else Vector3.INF)
	if cat == null:
		return false
	_snatch_grace_ms = SNATCH_GRACE_MS
	health.grant_invulnerability(SNATCH_IFRAMES_MS)
	if by != null:
		apply_knockback(by.global_position, Scale.px(420.0))       # [2D] catThreat.dropKnockback
	Events.cat_snatched.emit(cat, by)
	Events.camera_shake.emit(0.3)
	return true

func apply_knockback(from: Vector3, strength: float = -1.0) -> void:
	var dir := global_position - from
	dir.y = 0.0
	if dir.length_squared() < 0.0001:
		dir = Vector3.FORWARD
	_knockback = dir.normalized() * (knockback_speed if strength < 0.0 else strength)

func _on_damaged(amount: int, remaining: int, source: Node) -> void:
	interaction_interrupted.emit("damage")
	_publish_hp(remaining)
	Events.damage_number.emit(global_position + Vector3.UP * 1.6, amount, Palette.DAMAGE_PLAYER)
	Events.camera_shake.emit(0.34)
	Events.hit_stop.emit(Balance.HIT_STOP_SMALL_MS)
	AudioManager.play("player_hit")
	# The damage feedback is the view's (a flash; the character stays visible). A lethal hit
	# shows none: `damaged` comes before `died`, and the death that follows is the feedback.
	if remaining > 0 and _view != null:
		_view.hurt()
	if is_instance_valid(source) and source.has_method("weapon_impulse"):
		_knockback = source.weapon_impulse(global_position)
	elif source is Node3D:
		apply_knockback((source as Node3D).global_position)

func _publish_hp(remaining: int) -> void:
	_last_reported_hp = remaining
	hp_changed.emit(remaining, health.max_hp)
	Events.player_hp_changed.emit(remaining, health.max_hp)

func _on_healed(_amount: int, remaining: int) -> void:
	# Health.healed also fires for a requested heal at full HP. Report only
	# a real change to the readout, using its actual remaining HP, not amount.
	if remaining != _last_reported_hp:
		_publish_hp(remaining)

## Tells the view what the player is doing. The view owns every visual consequence.
func _update_view() -> void:
	if _view == null:
		return
	var planar := Vector3(velocity.x, 0.0, velocity.z).length()
	var speed01: float = clampf(planar / maxf(move_speed(), 0.001), 0.0, 1.0)
	var pose: String = PlayerView.POSE_IDLE
	if _dash_left > 0.0:
		pose = PlayerView.POSE_DASH
	elif planar > 0.2:
		pose = PlayerView.POSE_MOVE
	_view.set_pose(pose, speed01, is_carrying())
	# The cat in the arms is drawn at the hands; it stays on the anchor (D12-B3.1).
	var held: Node3D = null
	if is_carrying() and is_instance_valid(_carried_cat) and _carried_cat.has_method("presentation"):
		held = _carried_cat.presentation()
	_view.hold(held)

func _apply_lean(wish: Vector3, delta: float) -> void:
	# Lean into acceleration. Presentation only.
	var local := model_root.global_transform.basis.inverse() * (wish - Vector3(velocity.x, 0, velocity.z))
	var target_pitch: float = clampf(-local.z * lean_strength * 0.12, -0.22, 0.22)
	var target_roll: float = clampf(local.x * lean_strength * 0.12, -0.22, 0.22)
	model_root.rotation.x = lerpf(model_root.rotation.x, target_pitch, 8.0 * delta)
	model_root.rotation.z = lerpf(model_root.rotation.z, target_roll, 8.0 * delta)

# --- placeholder model -----------------------------------------------------------------------------
