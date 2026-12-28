extends CharacterBody3D
## A cat. Which cat is data: a CatDefinition (species) and a CatPersonality (temperament),
## both chosen before it enters the world; with neither given it is the current mode's
## Common Cat.
##
## IDLE -> WANDER -> ALERT -> FLEE / APPROACH -> TIRED ... (CAPTURED) -> CARRIED -> THROWN
##
## The behaviour is the 2D build's (src/cats/CatAI.ts) on this state machine: detection
## from a base radius times the personality's multiplier; flight that is hardest when the
## player is close; sprints that tire it (longer for harder species); a chance, while
## nervous, to walk TOWARD the player instead; idle and wander rhythms per personality.
## SLICE's Common Cat has the SLICE_DEFAULT personality, which is the slice exactly as it
## always behaved.
##
## Whatever a species can do beyond that (blink, phase, ...) is an ability module from its
## definition, run through CatAbility's hooks. This script never asks which species it is.

enum State { IDLE, WANDER, ALERT, FLEE, TIRED, APPROACH, CAPTURED, CARRIED, THROWN, GONE, STOLEN, LEASHED }
enum Ownership { FREE, PLAYER, DEMON, LEASH, CONSUMED }

## Set before the cat enters the tree (the spawner does); null means the mode's default.
var definition: CatDefinition
var personality_id: StringName = &""
## Its place in the run's order of cats (RunState.next_serial; the spawner sets it). Its
## random numbers — temperament, behaviour, abilities — follow from it alone, so what one
## cat does never changes what another one rolls.
var serial: int = -1
## Whoever is holding it when it is STOLEN (a Tiny Demon); null otherwise. One holder at a
## time: a stolen cat is not available, so neither the player nor another demon can take
## it, and the pit never sees it (only THROWN cats score).
var holder: Node3D = null

@export var detection_radius: float = 4.3
@export var wander_speed: float = 1.56
@export var flee_speed: float = 6.6
## Energy this cat is worth when sacrificed, before the player's energy-gain stat.
@export var energy_value: int = 10

@onready var model_root: Node3D = $ModelRoot

var state: State = State.IDLE
var personality: CatPersonality
var abilities: Array[CatAbility] = []
var _timer: float = 0.0
## Patient Pilgrim's single natural-alert opening belongs to this cat, not a
## capture, throw, ownership transition, pilgrimage, or the player's position.
var _patient_notice_used := false
var _decide: float = 0.0
var _jitter_angle: float = 0.0
var _wander_dir := Vector3.FORWARD
var _stamina_ms: float = 0.0
var _stamina_full_ms: float = 0.0
var _tired_ms: float = 0.0
## A successfully rescued cat is still catchable, but not immediately stealable.
var _rescue_ms := 0.0
var _player: Node3D
var _player_health: Health
var _view: CatPresentation
var _rng: RandomNumberGenerator
## Ballistic state while THROWN.
var _throw_velocity := Vector3.ZERO
var _throw_run := -1
var _spin: float = 0.0
## Set the instant this cat is counted by the pit, so it can never score twice.
var _scored: bool = false
var _leash_token: Dictionary = {}
var _leash_controller: WeakRef
var _leash_layer: int = 0
var _leash_mask: int = 0

func _ready() -> void:
	add_to_group("cats")
	if serial < 0:
		serial = RunState.next_serial(&"cat")
	_rng = RunState.make_rng(RunState.STREAM_CATS_BEHAVIOR, serial)
	var traits := RunState.make_rng(RunState.STREAM_CATS_PERSONALITY, serial)
	if definition == null:
		definition = CatRegistry.default_for_mode()
	if personality_id == &"":
		personality_id = CatRegistry.roll_personality(definition, traits)
	personality = CatPersonality.of(personality_id)
	var variance := 1.0 if RunState.is_slice() else traits.randf_range(Balance.CAT_SPEED_VARIANCE.x, Balance.CAT_SPEED_VARIANCE.y)
	detection_radius = Balance.cat_detection() * personality.detection_multiplier
	wander_speed = definition.wander_speed() * personality.wander_speed_multiplier * variance
	flee_speed = definition.flee_speed() * variance
	energy_value = definition.ritual_energy
	_stamina_full_ms = Balance.CAT_FLEE_STAMINA_MS
	if not RunState.is_slice():
		_stamina_full_ms += definition.catch_difficulty * Balance.CAT_FLEE_STAMINA_PER_DIFFICULTY_MS
	_stamina_ms = _stamina_full_ms
	_view = CatPresentation.new()
	_view.name = "Presentation"
	_view.look = definition.look
	_view.look_id = definition.id
	_view.temperament_id = personality_id
	model_root.add_child(_view)
	for spec in definition.abilities:
		var ability := CatAbility.create(spec, self,
			RunState.make_rng(StringName("%s:%s" % [RunState.STREAM_CAT_ABILITIES, spec.get("id", &"")]), serial))
		if ability != null:
			abilities.append(ability)
	_pick_wander()

# --- public API used by the player and the pit -------------------------------------------

func is_available() -> bool:
	return not _scored and not is_queued_for_deletion() and state in [State.IDLE, State.WANDER, State.ALERT, State.FLEE, State.TIRED, State.APPROACH]

## Ownership is derived from state, never a second mutable authority. A manual projectile
## remains PLAYER-owned until it lands or scores; a demon claim owns nothing.
func ownership() -> Ownership:
	match state:
		State.CAPTURED, State.CARRIED, State.THROWN: return Ownership.PLAYER
		State.STOLEN: return Ownership.DEMON
		State.LEASHED: return Ownership.LEASH
		State.GONE: return Ownership.CONSUMED
	return Ownership.CONSUMED if _scored else Ownership.FREE

func reserve_leash(token: Dictionary) -> bool:
	var controller := get_tree().get_first_node_in_group("spectral_leash") if is_inside_tree() else null
	if state != State.TIRED or not can_be_caught() or ownership() != Ownership.FREE \
			or controller == null or token.get("run", -1) != RunState.run_number or token.get("serial", -1) != serial or not token.has("nonce"):
		return false
	_leash_token = token.duplicate()
	_leash_controller = weakref(controller)
	_leash_layer = collision_layer
	_leash_mask = collision_mask
	_rescue_ms = 0.0 # The player secured this cat; no protection after a cancelled leash.
	state = State.LEASHED
	if is_instance_valid(_view):_view.clear_temperament()
	holder = null
	velocity = Vector3.ZERO
	for a in abilities:
		a.on_captured()
	collision_layer = 0
	collision_mask = 0
	return true

func matches_leash(token: Dictionary) -> bool:
	return state == State.LEASHED and not _scored and not is_queued_for_deletion() \
		and token == _leash_token and token.get("run", -1) == RunState.run_number

func abort_leash(by: Node, launch_at: Vector3) -> void:
	if _leash_controller != null and _leash_controller.get_ref() == by:
		cancel_leash(_leash_token.duplicate(), launch_at)

## Abort at the launch site, never at the pit. Scene teardown only clears the token;
## it must not reparent or resurrect nodes being destroyed.
func cancel_leash(token: Dictionary, launch_at: Vector3) -> void:
	if state != State.LEASHED or token != _leash_token:
		return
	_leash_token.clear()
	_leash_controller = null
	if not is_inside_tree() or is_queued_for_deletion() or get_parent().is_queued_for_deletion():
		return
	var spot := World.contain(Vector3(launch_at.x, 0, launch_at.z), 1.0)
	if not World.is_free(spot, 0.35):
		spot = _free_spot_near(spot)
	global_position = spot
	rotation = Vector3.ZERO
	model_root.rotation = Vector3.ZERO
	velocity = Vector3.ZERO
	collision_layer = _leash_layer
	collision_mask = _leash_mask
	state = State.IDLE
	_timer = personality.idle_duration(_rng.randf())
	for a in abilities:
		a.on_landed()

func is_carried() -> bool:
	return state == State.CARRIED

func is_thrown() -> bool:
	return state == State.THROWN

func is_stolen() -> bool:
	return state == State.STOLEN

## Taken by an enemy (Stage C2): off the ground and onto `anchor`, out of everyone else's
## reach. False (and nothing changes) unless it could be caught right now.
func steal_by(by: Node3D, anchor: Node3D) -> bool:
	if is_rescue_protected() or not can_be_caught():
		return false
	var refuge:=get_tree().get_first_node_in_group("cat_refuge")
	if is_instance_valid(refuge) and not refuge.catch_clear(by.global_position,global_position):return false
	state = State.STOLEN
	if is_instance_valid(_view):_view.clear_temperament()
	holder = by
	velocity = Vector3.ZERO
	set_collision_layer_value(3, false)
	for a in abilities:
		a.on_captured()
	var parent := get_parent()
	if parent != null:
		parent.remove_child(self)
	anchor.add_child(self)
	position = Vector3.ZERO
	rotation = Vector3.ZERO
	Events.cat_stolen.emit(self, by)
	return true

## Let go by whoever held it: back on safe ground, winded (TIRED) for a moment so the player
## who freed it can catch it. Worth nothing until it is caught and thrown in.
func release_from_holder(at: Vector3, rescued := false) -> void:
	if state != State.STOLEN:
		return
	var by := holder
	holder = null
	var world := get_tree().current_scene
	var parent := get_parent()
	if parent != null:
		parent.remove_child(self)
	world.add_child(self)
	var spot := World.contain(Vector3(at.x, 0.0, at.z), 1.0)
	if not World.is_free(spot, 0.35):
		# The preferred place ahead may be across a solid wall.
		var fallback := World.contain(by.global_position, 1.0) if is_instance_valid(by) and by.is_inside_tree() else spot
		spot = fallback if World.is_free(fallback, 0.35) else _free_spot_near(spot)
	global_position = Vector3(spot.x, 0.0, spot.z)
	rotation = Vector3.ZERO
	model_root.rotation = Vector3.ZERO
	velocity = Vector3.ZERO
	set_collision_layer_value(3, true)
	state = State.TIRED
	_tired_ms = BlessingRules.tired_ms()     # PURRING SNARE II lengthens it
	_rescue_ms = _tired_ms if rescued else 0.0
	for a in abilities:
		a.on_landed()
	Events.cat_freed.emit(self, by)

func _free_spot_near(p: Vector3) -> Vector3:
	for ring in [0.8, 1.6, 2.4]:
		for k in 8:
			var q := World.contain(p + Vector3(cos(k * TAU / 8.0) * ring, 0.0, sin(k * TAU / 8.0) * ring), 1.0)
			if World.is_free(q, 0.35):
				return q
	return p

func is_rescue_protected() -> bool:
	return _rescue_ms > 0.0 and is_available()

func is_tired() -> bool:
	return state == State.TIRED

func is_alarmed() -> bool:
	return state in [State.ALERT, State.FLEE, State.TIRED, State.APPROACH]

func has_scored() -> bool:
	return _scored

## Whether a catch finishing now can close on it — every ability must agree.
func can_be_caught() -> bool:
	if not is_available():
		return false
	for a in abilities:
		if not a.can_be_caught():
			return false
	return true

## How much longer than an ordinary cat it takes to grab: the 2D rule in RUN
## (0.5 + difficulty * 2.2), an even 1 in SLICE.
func catch_windup_factor() -> float:
	if RunState.is_slice():
		return 1.0
	return Balance.CATCH_WINDUP_BASE_SHARE + definition.catch_difficulty * Balance.CATCH_WINDUP_PER_DIFFICULTY

func carry_speed_multiplier() -> float:
	return definition.carry_speed_multiplier

func presentation() -> CatPresentation:
	return _view

## Called by the player when a catch attempt succeeds.
func capture() -> bool:
	if not can_be_caught():
		return false
	_rescue_ms = 0.0 # A later throw/drop is a new pursuit.
	state = State.CAPTURED
	if is_instance_valid(_view):_view.clear_temperament()
	velocity = Vector3.ZERO
	set_collision_layer_value(3, false)   # stop colliding while held
	for a in abilities:
		a.on_captured()
	Events.cat_captured.emit(self)
	var threats := get_tree().get_first_node_in_group("cat_threats") as CatThreats
	if threats != null: threats.release_cat_claim(self)
	return true

func attach_to(anchor: Node3D) -> bool:
	if state != State.CAPTURED or anchor == null or not is_instance_valid(anchor):
		return false
	state = State.CARRIED
	var parent := get_parent()
	if parent != null:
		parent.remove_child(self)
	anchor.add_child(self)
	position = Vector3.ZERO
	rotation = Vector3.ZERO
	return true

## Released from the player's hands into a ballistic arc. A heavy cat flies shorter.
func throw_from(world_transform: Transform3D, direction: Vector3) -> void:
	if state != State.CARRIED:
		return
	var world := get_tree().current_scene
	var parent := get_parent()
	if parent != null:
		parent.remove_child(self)
	world.add_child(self)
	global_position = world_transform.origin
	var flat := Vector3(direction.x, 0.0, direction.z).normalized()
	_throw_velocity = flat * Balance.THROW_SPEED * definition.throw_multiplier + Vector3.UP * Balance.THROW_ARC_UP
	_spin = Balance.THROW_SPIN
	_throw_run = RunState.run_number
	state = State.THROWN
	Events.cat_thrown.emit(self)

## The pit consumes the cat. Guarded so the same cat can never be counted twice.
func consume() -> bool:
	if _scored or state == State.GONE:
		return false
	_scored = true
	state = State.GONE
	if is_instance_valid(_view):_view.clear_temperament()
	_leash_token.clear()
	_leash_controller = null
	set_physics_process(false)
	visible = false
	return true

## Out of the hands of a player who has died: it lands on the ground beside them as an
## ordinary loose cat — not thrown, so the pit never sees it and it is worth nothing until
## it is caught again.
func drop_at(at: Vector3) -> void:
	if state != State.CARRIED and state != State.CAPTURED:
		return
	var world := get_tree().current_scene
	var parent := get_parent()
	if parent != null:
		parent.remove_child(self)
	world.add_child(self)
	global_position = World.contain(Vector3(at.x, 0.0, at.z), 1.0)
	rotation = Vector3.ZERO
	model_root.rotation = Vector3.ZERO
	velocity = Vector3.ZERO
	set_collision_layer_value(3, true)
	state = State.IDLE
	_timer = personality.idle_duration(_rng.randf())
	for a in abilities:
		a.on_landed()

## Moves a cat at once with its identity/state intact (ability blink, or the
## expanded-map spawner's confirmed quiet offscreen migration).
func teleport_to(at: Vector3) -> void:
	global_position = Vector3(at.x, 0.0, at.z)
	velocity = Vector3.ZERO

## Species modules may enter the same existing tired state with a short
## recovery interval. Preserve a longer natural or rescued tired interval and
## keep Purring Snare's ordinary extension proportional. This never changes
## ownership, grants a reward, or marks a cat rescue-protected.
func begin_ability_rest(seconds: float) -> bool:
	if not is_available() or not is_finite(seconds) or seconds <= 0.0:
		return false
	var ms := seconds * 1000.0 * BlessingRules.tired_ms() / Balance.CAT_TIRED_MS
	_tired_ms = maxf(_tired_ms, ms) if state == State.TIRED else ms
	state = State.TIRED
	velocity = Vector3.ZERO
	return true

## The direction away from the player, on the ground.
func away_from_player() -> Vector3:
	return _away_from_player()

# --- simulation -------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	_rescue_ms = maxf(0.0, _rescue_ms - delta*1000.0)
	match state:
		State.CAPTURED, State.CARRIED, State.GONE:
			return
		State.STOLEN:
			if _view != null:
				_view.set_pose(CatPose.CARRIED)
			return
		State.LEASHED:
			return     # the single scene controller owns motion and presentation
		State.THROWN:
			_tick_thrown(delta)
			return
		_:
			_tick_ai(delta)

func _tick_thrown(delta: float) -> void:
	_throw_velocity.y -= Balance.THROW_GRAVITY * delta
	global_position += _throw_velocity * delta
	model_root.rotation.x += _spin * delta
	# Landing: the cat picks itself up and resumes ordinary life, fleeing from where it fell.
	if global_position.y <= 0.0:
		global_position.y = 0.0
		model_root.rotation = Vector3.ZERO
		_throw_velocity = Vector3.ZERO
		set_collision_layer_value(3, true)
		state = State.FLEE
		_stamina_ms = _stamina_full_ms * 0.5
		for a in abilities:
			a.on_landed()
		_contain()
		Events.cat_throw_missed.emit(_throw_run)
	# Without this the view was never told the cat had been thrown, and every cat flew
	# in its carried pose: _animate() was only ever called from the AI tick. Last, so
	# the landing frame already asks for the flee.
	_animate(delta)

func _tick_ai(delta: float) -> void:
	if _player == null:
		_player = get_tree().get_first_node_in_group("player") as Node3D
		_player_health = _player.get_node_or_null("Health") as Health if _player != null else null

	var dist := INF
	# A fallen cultist is no threat: once the player is dead the cats calm down and
	# go about their business.
	if _player != null and (_player_health == null or _player_health.is_alive()):
		dist = global_position.distance_to(_player.global_position)
	var notice := detection_radius * RunState.value(RunState.CAT_DETECTION)

	# One optional natural shelter. Only ordinary FLEE/TIRED cats may enter;
	# the site chooses a bounded velocity, never a new position or ownership.
	if definition.id == CatRegistry.NORMAL and state in [State.FLEE,State.TIRED] and World.layout.expanded_run:
		var refuge := get_tree().get_first_node_in_group("cat_refuge")
		if is_instance_valid(refuge) and refuge.advance(self,delta,dist,notice):
			_contain()
			move_and_slide()
			_face_motion(delta)
			_animate(delta)
			return

	match state:
		State.IDLE:
			_timer -= delta
			velocity = velocity.move_toward(Vector3.ZERO, 9.0 * delta)
			_recover(delta)
			if _timer <= 0.0:
				state = State.WANDER
				_pick_wander()
			if dist < notice:
				_alert(true)
		State.WANDER:
			_timer -= delta
			_steer(_wander_dir, wander_speed, delta)
			_recover(delta)
			if _timer <= 0.0:
				if personality.idle_chance >= 1.0 or _rng.randf() < personality.idle_chance:
					state = State.IDLE
					_timer = personality.idle_duration(_rng.randf())
				else:
					_pick_wander()
			if dist < notice:
				_alert(true)
		State.ALERT:
			# A beat of alarm before bolting — the tell that makes the chase readable.
			_timer -= delta
			velocity = velocity.move_toward(Vector3.ZERO, 14.0 * delta)
			if _timer <= 0.0:
				_choose_reaction(dist)
		State.FLEE:
			_stamina_ms -= delta * 1000.0
			_steer(_flee_heading(), _flee_speed_at(dist, notice), delta)
			_reconsider(delta, dist)
			if _stamina_ms <= 0.0:
				state = State.TIRED
				_tired_ms = BlessingRules.tired_ms()     # PURRING SNARE II lengthens it
			elif dist > notice * 2.2:
				_relax()
		State.APPROACH:
			# Curious, or bold: it comes to have a look. Easy to catch — if it stays.
			if dist > 1.6:
				var toward := -_away_from_player()
				_steer(toward, wander_speed * 1.1, delta)
			else:
				velocity = velocity.move_toward(Vector3.ZERO, 12.0 * delta)
			_reconsider(delta, dist)
			if dist > notice * 2.2:
				_relax()
		State.TIRED:
			_tired_ms -= delta * 1000.0
			_steer(_flee_heading(), flee_speed * Balance.CAT_TIRED_MULTIPLIER, delta)
			if _tired_ms <= 0.0:
				_stamina_ms = _stamina_full_ms
				if dist < notice:
					state = State.FLEE
				else:
					_relax()

	for a in abilities:
		a.physics(delta)
	_contain()
	# Even at the edge, a stationary ability recovery must not drift from
	# the containment steering kick. Other species use the original motion.
	for a in abilities:
		if a.stops_motion():
			velocity = Vector3.ZERO
			break
	move_and_slide()
	_face_motion(delta)
	_animate(delta)

## Only the two AI notice checks pass true. An explicit catch attempt may
## start an ordinary alarm, but never consumes the blessing or extends it.
func _alert(natural_notice := false) -> void:
	if is_alarmed():
		return
	state = State.ALERT
	_timer = BlessingRules.CAT_ALERT_S
	if natural_notice and not _patient_notice_used and BlessingRules.patient_alert_enabled():
		_patient_notice_used = true
		_timer = BlessingRules.PATIENT_ALERT_S

## After the alarm: run, or (sometimes, for some personalities) come closer.
func _choose_reaction(dist: float) -> void:
	_decide = personality.decision_interval * _rng.randf_range(0.7, 1.3)
	_jitter_angle = _rng.randf_range(-personality.jitter, personality.jitter) * 0.25
	if personality.approach_chance > 0.0 and dist > 1.8 and _rng.randf() < personality.approach_chance:
		state = State.APPROACH
	else:
		state = State.FLEE

## While nervous it reconsiders every so often, as the 2D brain does.
func _reconsider(delta: float, dist: float) -> void:
	if personality.approach_chance <= 0.0 and personality.jitter <= 0.0:
		return
	_decide -= delta
	if _decide <= 0.0:
		_choose_reaction(dist)

## 2D flight speed: panic grows as the player closes in, so a cornered cat sprints and a
## distant one trots. SLICE_DEFAULT runs flat out, as the slice always did.
func _flee_speed_at(dist: float, notice: float) -> float:
	if not personality.proximity_panic:
		return flee_speed
	var panic := maxf(0.35, 1.0 - dist / maxf(1.0, notice))
	return flee_speed * personality.flee_intensity * (0.55 + panic * 0.6)

func _flee_heading() -> Vector3:
	return _away_from_player().rotated(Vector3.UP, _jitter_angle)

## Out of breath recovers while it is not running (2D: twice as fast as it is spent).
func _recover(delta: float) -> void:
	if personality.proximity_panic:
		_stamina_ms = minf(_stamina_full_ms, _stamina_ms + delta * 2000.0)

func _relax() -> void:
	state = State.IDLE
	_timer = _rng.randf_range(0.6, 1.6) if personality.idle_time != Vector2.ZERO else personality.idle_duration(_rng.randf())

func _pick_wander() -> void:
	_timer = personality.wander_duration(_rng.randf())
	var angle := _rng.randf() * TAU
	_wander_dir = Vector3(cos(angle), 0.0, sin(angle))

func _away_from_player() -> Vector3:
	if _player == null:
		return _wander_dir
	var dir := global_position - _player.global_position
	dir.y = 0.0
	if dir.length_squared() < 0.0001:
		return _wander_dir
	return dir.normalized()

func _ignores_obstacles() -> bool:
	for a in abilities:
		if a.ignores_obstacles():
			return true
	return false

func _steer(dir: Vector3, target_speed: float, delta: float) -> void:
	# Round trees, stones and graves rather than into them, and back from the world's edge.
	var wish := World.steer(global_position, dir, Balance.cat_radius(), 2.4, _ignores_obstacles()) * target_speed
	velocity.x = move_toward(velocity.x, wish.x, 26.0 * delta)
	velocity.z = move_toward(velocity.z, wish.z, 26.0 * delta)
	velocity.y = 0.0

## Turns the cat away from the edge rather than clamping it — a cat sliding along an
## invisible wall looks broken; one that veers looks like a cat. The edge is the world's
## (World), not an arena radius of the cat's own.
func _contain() -> void:
	var edge := World.distance_to_edge(global_position)
	if edge < 1.2:
		var inward := -Vector3(global_position.x, 0.0, global_position.z).normalized()
		_wander_dir = inward
		velocity.x = lerpf(velocity.x, inward.x * wander_speed, 0.35)
		velocity.z = lerpf(velocity.z, inward.z * wander_speed, 0.35)
		if edge < 0.0:
			global_position = World.contain(global_position, 1.2)

func _face_motion(delta: float) -> void:
	var planar := Vector3(velocity.x, 0.0, velocity.z)
	if planar.length_squared() > 0.02:
		var yaw := atan2(-planar.x, -planar.z)
		model_root.rotation.y = lerp_angle(model_root.rotation.y, yaw, 12.0 * delta)

## Chooses a pose from the state machine's own state. The view does the animating; the
## state machine has no idea animations exist.
func _animate(_delta: float) -> void:
	if _view == null:
		return
	var planar := Vector3(velocity.x, 0.0, velocity.z).length()
	var real := get_real_velocity()
	_view.observe_floor_speed(Vector2(real.x, real.z).length())
	var speed01: float = clampf(planar / maxf(flee_speed, 0.001), 0.0, 1.0)
	match state:
		State.ALERT:
			_view.set_pose(CatPose.ALERT)
		State.FLEE:
			# Its own look — lower, ears back — at the speed this script already set.
			_view.set_pose(CatPose.FLEE, speed01)
		State.TIRED:
			_view.set_pose(CatPose.TIRED, speed01)
		State.THROWN:
			_view.set_pose(CatPose.THROWN)
		State.CARRIED, State.CAPTURED:
			_view.set_pose(CatPose.CARRIED)
		_:
			if planar < 0.15:
				_view.set_pose(CatPose.IDLE)
			elif speed01 > 0.45:
				_view.set_pose(CatPose.RUN, speed01)
			else:
				_view.set_pose(CatPose.WALK, speed01)

	# Only the pre-catch character layer is new. All personality odds, notice
	# radii, actual movement, stamina, and ownership state above are unmodified.
	if personality_id in [CatPersonality.CURIOUS,CatPersonality.COWARD,CatPersonality.LAZY]:
		var stage:=&""
		match state:
			State.IDLE:stage=&"idle"
			State.WANDER:stage=&"wander"
			State.ALERT:stage=&"alert"
			State.FLEE:stage=&"flee"
			State.APPROACH:stage=&"approach"
		if stage!=&"":
			var yaw:=0.0
			if state in [State.ALERT,State.APPROACH] and is_instance_valid(_player) and _player.is_inside_tree():
				var toward:=model_root.to_local(_player.global_position)
				# Game root faces -Z, imported native rig faces +Z after Facing.
				yaw=atan2(-toward.x,-toward.z)
			_view.observe_temperament(stage,yaw,_timer,_delta)

## Called by the player every frame while carried.
func carried_animate(_delta: float) -> void:
	if _view != null:
		_view.set_pose(CatPose.CARRIED)
