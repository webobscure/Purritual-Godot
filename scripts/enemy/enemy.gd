class_name Enemy
extends CharacterBody3D
## A hostile. Which kind is an EnemyDefinition, set before it enters the world.
##
## SPAWNING -> NOTICE -> CHASE -> WINDUP -> RECOVER -> CHASE ...      any -> DEAD
##            RETREAT  (a breather: drifting away from the player, no strikes)
##            PULLED   (the ritual completed: drawn into the pit, then gone; no reward)
##
## The rules are the 2D build's (src/enemies/EnemyAI.ts): a beat of noticing before it
## commits (DETECT, 320 ms), a chase at chaseSpeed, and a strike that is a wind-up, then a
## single blow, then a cooldown. The blow is one check at the end of the wind-up against
## where the strike was aimed when it began, so it lands at most once and can be stepped
## out of. There is no damage on touch.
##
## Movement is the enemy's, getting hurt and dying are Health's, the reward is the death
## event's (Events.enemy_died), and how it looks is EnemyView's. Nothing here reads an
## animation, and the view never decides anything.
##
## Bodies: an enemy collides with the world only — not with other enemies (they keep apart
## by steering, which is a fraction of the physics cost: tests/enemy_test.gd measures it),
## not with the player (a crowd must not shove the player about), not with cats.

enum State { SPAWNING, IDLE, NOTICE, CHASE, WINDUP, RECOVER, RETREAT, PULLED, DEAD }

const SPAWN_MS := 380.0
const NOTICE_MS := 320.0                  # [2D] DETECT_DURATION_MS
const KNOCKBACK_PX := 420.0               # [2D] the player's swing shoves at 420 px/s
const KNOCKBACK_DECAY := 0.86             # [2D] combat.knockbackDecay, per 60 Hz frame
const CROWD_CELL := 1.0                   # about the spacing kept (2.2 body radii)
const ACCEL := 30.0

## Set before the enemy enters the tree; null means a Shadow Creature.
var definition: EnemyDefinition
## Its place in the run's order of enemies (RunState.next_serial); its random numbers
## follow from it, so one enemy's luck is not another's.
var serial: int = -1
## False holds it where it is: no movement, no strikes (the run is lost).
var active: bool = true
## False sends it off in a breather (WaveDirector): it backs away and does not strike
## until it is engaged again.
var engaged: bool = true

@onready var health: Health = $Health
@onready var model_root: Node3D = $ModelRoot

var state: State = State.SPAWNING
var _timer: float = 0.0
var _cooldown: float = 0.0
var _rng: RandomNumberGenerator
var _player: Node3D
var _player_health: Health
var _steer_dir := Vector3.ZERO
var _strike_dir := Vector3.FORWARD
var _knockback := Vector3.ZERO
var _view: EnemyView
var _died: bool = false
var _strikes: int = 0
## How the last strike ended: "hit", "blocked" (i-frames), "out_of_reach", "out_of_arc",
## "no_target". For tests and the debug view; nothing reads it to decide anything.
var last_strike: String = ""
var _push := Vector3.ZERO
var _push_frame: int = -1

## Cell -> indices into _crowd_pos / _crowd_ids.
static var _crowd: Dictionary = {}
static var _crowd_pos := PackedVector2Array()
static var _crowd_ids := PackedInt32Array()
static var _crowd_frame: int = -1

func _ready() -> void:
	add_to_group("enemies")
	if definition == null:
		definition = EnemyRegistry.get_enemy(EnemyRegistry.SHADOW_CREATURE)
	if serial < 0:
		serial = RunState.next_serial(&"enemy")
	_rng = RunState.make_rng(RunState.STREAM_ENEMIES, serial)
	health.max_hp = definition.max_hp
	health.hp = definition.max_hp
	health.invulnerable_ms = 0.0
	health.damaged.connect(_on_damaged)
	health.died.connect(_on_died)
	_view = EnemyView.new()
	_view.name = "View"
	_view.look = definition.look
	model_root.add_child(_view)
	_timer = SPAWN_MS
	# A little individuality in the pursuit, so a pack does not move as one block.
	_cooldown = _rng.randf_range(0.0, definition.attack_cooldown_ms * 0.5)

# --- public ---------------------------------------------------------------------------------

func is_dead() -> bool:
	return _died

## 0..1 through the wind-up, for the telegraph; 0 otherwise.
func windup_progress() -> float:
	if state != State.WINDUP:
		return 0.0
	return clampf(1.0 - _timer / definition.attack_windup_ms, 0.0, 1.0)

## Strikes released so far (tests).
func strike_count() -> int:
	return _strikes

func set_active(on: bool) -> void:
	active = on
	if not on:
		velocity = Vector3.ZERO
		if state == State.WINDUP:
			state = State.RECOVER
			_timer = definition.recovery_ms

func state_name() -> String:
	return State.keys()[state]

func set_engaged(on: bool) -> void:
	if on == engaged:
		return
	engaged = on
	if _died or state == State.PULLED:
		return
	if not on and state in [State.IDLE, State.NOTICE, State.CHASE]:
		state = State.RETREAT
	elif on and state == State.RETREAT:
		state = State.NOTICE
		_timer = NOTICE_MS

## Whether the WaveDirector may move or remove it now: not mid-strike, not dying, not
## being drawn into the pit, not still rising out of the ground.
func may_be_moved() -> bool:
	return not _died and state in [State.IDLE, State.NOTICE, State.CHASE, State.RETREAT]

## Elsewhere at once (the WaveDirector moving a straggler somewhere the camera cannot see).
func teleport_to(at: Vector3) -> void:
	global_position = Vector3(at.x, 0.0, at.z)
	velocity = Vector3.ZERO
	_knockback = Vector3.ZERO
	_steer_dir = Vector3.ZERO
	if state != State.RETREAT:
		state = State.NOTICE
		_timer = NOTICE_MS

## The ritual is complete: no more chasing or striking; it is drawn along an arc into the
## pit over `seconds`, shrinking, and gone. Not a death — no Events.enemy_died.
func pull_into(at: Vector3, seconds: float) -> void:
	if _died or state == State.PULLED:
		return
	state = State.PULLED
	velocity = Vector3.ZERO
	_knockback = Vector3.ZERO
	collision_layer = 0
	collision_mask = 0
	remove_from_group("enemies")
	add_to_group("enemies_leaving")
	_view.calm()
	var from := global_position
	var spin := 1.0 if serial % 2 == 0 else -1.0
	var tween := create_tween()
	tween.tween_method(func(u: float) -> void:
		var e := u * u                                    # slow to start, then sucked in
		var flat := from.lerp(at, e)
		var side := (at - from).cross(Vector3.UP).normalized() * sin(u * PI) * 1.2 * spin
		global_position = flat + side + Vector3.UP * (sin(u * PI) * 1.4 - u * 1.0)
		model_root.rotation.y += 0.35 * spin
		model_root.scale = Vector3.ONE * lerpf(1.0, 0.15, e), 0.0, 1.0, seconds)
	tween.tween_callback(queue_free)

func is_leaving() -> bool:
	return state == State.PULLED

## What it is after right now. Only the player today; the other EnemyDefinition.Target
## kinds (the cat in the player's arms, a loose cat, the route to the pit) slot in here
## with the 2D targeting's weighted pick when an enemy that wants them exists.
func current_target() -> EnemyDefinition.Target:
	return EnemyDefinition.Target.PLAYER

# --- simulation ----------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if _died or state == State.PULLED:
		return
	if not active:
		velocity = Vector3.ZERO
		_view.update(self, delta)
		return
	var ms := delta * 1000.0
	_cooldown = maxf(0.0, _cooldown - ms)
	_find_player()
	var to := Vector3.ZERO
	var dist := INF
	var hunting := _player != null and _player_health != null and _player_health.is_alive()
	if hunting:
		to = _player.global_position - global_position
		to.y = 0.0
		dist = to.length()

	var wish := Vector3.ZERO
	match state:
		State.SPAWNING:
			_timer -= ms
			if _timer <= 0.0:
				state = State.IDLE
		State.IDLE:
			if hunting and (definition.pursue_beyond_detection or dist <= definition.detection_radius()):
				state = State.NOTICE
				_timer = NOTICE_MS
		State.NOTICE:
			_timer -= ms
			if not hunting:
				state = State.IDLE
			elif _timer <= 0.0:
				state = State.CHASE
		State.CHASE:
			if not hunting or (not definition.pursue_beyond_detection and dist > definition.detection_radius() * 1.5):
				state = State.IDLE
			elif dist <= definition.attack_range() and _cooldown <= 0.0:
				state = State.WINDUP
				_timer = definition.attack_windup_ms
				_strike_dir = to.normalized() if dist > 0.01 else -model_root.global_transform.basis.z
			elif dist <= definition.attack_range() * 0.9:
				# In reach and cooling down: hold its ground rather than push into the
				# player, so a pack rings the player instead of piling onto one spot.
				wish = Vector3.ZERO
			else:
				wish = _pursue(to, delta) * definition.chase_speed()
		State.WINDUP:
			_timer -= ms
			if _timer <= 0.0:
				_strike()
				state = State.RECOVER
				_timer = definition.recovery_ms
				_cooldown = definition.attack_cooldown_ms
		State.RECOVER:
			_timer -= ms
			if _timer <= 0.0:
				if not engaged:
					state = State.RETREAT
				else:
					state = State.CHASE if hunting else State.IDLE
		State.RETREAT:
			# Backing off for a breather: away from the player, at its wandering pace.
			if hunting and dist > 0.01:
				wish = _pursue(-to, delta) * definition.move_speed() * 1.4

	# Kept apart by steering: the push from close neighbours, and when they are in the way
	# (the push runs against where it wants to go) it eases off, so the back of a pack
	# queues behind the front instead of squeezing through it.
	var sep := _separation()
	if wish.length_squared() > 1e-4:
		var against := clampf(-sep.dot(wish.normalized()), 0.0, 1.0)
		wish *= 1.0 - against
	wish += sep * definition.chase_speed() * 1.6
	velocity.x = move_toward(velocity.x, wish.x, ACCEL * delta) + _knockback.x
	velocity.z = move_toward(velocity.z, wish.z, ACCEL * delta) + _knockback.z
	velocity.y = 0.0
	move_and_slide()
	# The knockback rides on top of the steered velocity for the frame it was added.
	velocity.x -= _knockback.x
	velocity.z -= _knockback.z
	_knockback *= pow(KNOCKBACK_DECAY, delta * 60.0)
	if World.distance_to_edge(global_position) < 0.0:
		global_position = World.contain(global_position, 0.5)
	_face(to if state in [State.CHASE, State.NOTICE] else (-to if state == State.RETREAT else _strike_dir), delta)
	_view.update(self, delta)

func _find_player() -> void:
	if _player != null and is_instance_valid(_player):
		return
	_player = get_tree().get_first_node_in_group("player") as Node3D
	_player_health = _player.get_node_or_null("Health") as Health if _player != null else null

## Toward the player, round whatever is in the way. Re-planned every few frames, staggered
## by serial, which is most of what keeps a hundred of them cheap.
func _pursue(to: Vector3, _delta: float) -> Vector3:
	var every := maxi(1, definition.steer_every_frames)
	if _steer_dir == Vector3.ZERO or (Engine.get_physics_frames() + serial) % every == 0:
		_steer_dir = World.steer(global_position, to, definition.body_radius(), 1.8)
	return _steer_dir

## The blow: once, at the end of the wind-up, on a player still within reach and inside
## the arc it was aimed along. Health's i-frames decide whether it hurts.
func _strike() -> void:
	_strikes += 1
	if _player == null or _player_health == null or not _player_health.is_alive():
		last_strike = "no_target"
		return
	var to := _player.global_position - global_position
	to.y = 0.0
	var reach := definition.attack_range() * definition.strike_reach_share + Balance.player_radius()
	if to.length() > reach:
		last_strike = "out_of_reach"
		return
	if to.length() > 0.05 and _strike_dir.angle_to(to.normalized()) > deg_to_rad(definition.strike_arc_deg) * 0.5:
		last_strike = "out_of_arc"
		return
	last_strike = "hit" if _player_health.apply_damage(definition.damage, self) else "blocked"

## Keeps a pack from stacking into one body without the physics cost of real collisions:
## a coarse grid of everyone's ground position, built once per physics frame, and a push
## away from close neighbours. Positions are copied into the grid as plain numbers, so the
## inner loop never asks a node for its transform; each enemy recomputes its push every
## other frame (staggered by serial) and reuses it in between.
func _separation() -> Vector3:
	if (Engine.get_physics_frames() + serial) % 2 == 1 and _push_frame >= 0:
		return _push
	_push_frame = Engine.get_physics_frames()
	_build_crowd()
	var here := Vector2(global_position.x, global_position.z)
	var me := Vector2i(floori(here.x / CROWD_CELL), floori(here.y / CROWD_CELL))
	var push := Vector2.ZERO
	var spacing := definition.body_radius() * 2.2
	var spacing_sq := spacing * spacing
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var key := me + Vector2i(dx, dz)
			if not _crowd.has(key):
				continue
			for i: int in _crowd[key]:
				var other: int = _crowd_ids[i]
				if other == serial:
					continue
				var away := here - _crowd_pos[i]
				var d_sq := away.length_squared()
				if d_sq >= spacing_sq:
					continue
				var d := sqrt(d_sq)
				if d < 0.001:
					# Exactly on top of each other: split along one axis, chosen by the
					# lower serial, in opposite directions.
					var lo := mini(serial, other)
					away = Vector2.RIGHT.rotated(float(lo) * 2.4) * (1.0 if serial > other else -1.0)
					d = 0.001
				else:
					away /= d
				push += away * (1.0 - d / spacing)
	push = push.limit_length(1.0)
	_push = Vector3(push.x, 0.0, push.y)
	return _push

static func _build_crowd_from(tree: SceneTree) -> void:
	_crowd.clear()
	_crowd_pos.clear()
	_crowd_ids.clear()
	for e in tree.get_nodes_in_group("enemies"):
		var en := e as Enemy
		if en == null or en._died:
			continue
		var p := en.global_position
		var key := Vector2i(floori(p.x / CROWD_CELL), floori(p.z / CROWD_CELL))
		if not _crowd.has(key):
			_crowd[key] = []
		_crowd[key].append(_crowd_pos.size())
		_crowd_pos.append(Vector2(p.x, p.z))
		_crowd_ids.append(en.serial)

func _build_crowd() -> void:
	var frame := Engine.get_physics_frames()
	if frame != _crowd_frame:
		_crowd_frame = frame
		_build_crowd_from(get_tree())

func _face(dir: Vector3, delta: float) -> void:
	if dir.length_squared() < 1e-4:
		return
	var yaw := atan2(-dir.x, -dir.z)
	model_root.rotation.y = lerp_angle(model_root.rotation.y, yaw, 10.0 * delta)

# --- getting hurt -----------------------------------------------------------------------------

func _on_damaged(amount: int, _remaining: int, source: Node) -> void:
	Events.damage_number.emit(global_position + Vector3.UP * 1.4, amount, Palette.DAMAGE_BOSS)
	if Balance.HIT_STOP_ENEMY_HIT_MS > 0.0:
		Events.hit_stop_minor.emit(Balance.HIT_STOP_ENEMY_HIT_MS)
	if source is Node3D:
		var away := global_position - (source as Node3D).global_position
		away.y = 0.0
		if away.length_squared() > 1e-4:
			_knockback = away.normalized() * Scale.px(KNOCKBACK_PX) * (1.0 - definition.knockback_resistance)
	_view.flash()

## Dead the instant HP reaches 0: no more movement, strikes or collisions, and the reward
## announced exactly once. Only the view outlives this, for its fade.
func _on_died() -> void:
	if _died:
		return
	_died = true
	state = State.DEAD
	velocity = Vector3.ZERO
	_knockback = Vector3.ZERO
	collision_layer = 0
	collision_mask = 0
	remove_from_group("enemies")
	Events.hit_stop_minor.emit(Balance.HIT_STOP_ENEMY_KILL_MS)
	Events.enemy_died.emit(self, definition.xp_value)
	_view.die()
	var fx := get_tree().get_first_node_in_group("effects")
	if fx != null and fx.has_method("puff"):
		fx.puff(global_position + Vector3.UP * 0.5, definition.look.get("accent", Color.MEDIUM_PURPLE))
	var tween := create_tween()
	tween.tween_interval(EnemyView.DEATH_S)
	tween.tween_callback(queue_free)
