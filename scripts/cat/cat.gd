extends CharacterBody3D
## COMMON CAT.
##
## IDLE -> WANDER -> ALERT -> FLEE -> (CAPTURED) -> CARRIED -> THROWN -> sacrificed
##
## Behaviour numbers come from the 2D build (detection 215 px, stamina 3200 ms, tired
## multiplier 0.45). Carrying and throwing are new to the slice; the 2D game carries a cat
## as a held entity too, but its throw is not ballistic.
##
## Steering is hand-rolled rather than NavigationAgent3D: the arena is a flat disc with no
## obstacles to path around, so a bake step would add a failure mode for nothing.

enum State { IDLE, WANDER, ALERT, FLEE, TIRED, CAPTURED, CARRIED, THROWN, GONE }

@export var detection_radius: float = 4.3
@export var wander_speed: float = 1.56
@export var flee_speed: float = 6.6
## Energy this cat is worth when sacrificed.
@export var energy_value: int = 10

@onready var model_root: Node3D = $ModelRoot

var state: State = State.IDLE
var _timer: float = 0.0
var _wander_dir := Vector3.FORWARD
var _stamina_ms: float = 0.0
var _tired_ms: float = 0.0
var _player: Node3D
var _view: CatPresentation
## Ballistic state while THROWN.
var _throw_velocity := Vector3.ZERO
var _spin: float = 0.0
## Set the instant this cat is counted by the pit, so it can never score twice.
var _scored: bool = false

func _ready() -> void:
	add_to_group("cats")
	detection_radius = Balance.cat_detection()
	wander_speed = Balance.cat_wander_speed()
	flee_speed = Balance.cat_flee_speed()
	energy_value = Balance.ENERGY_PER_COMMON_CAT
	_stamina_ms = Balance.CAT_FLEE_STAMINA_MS
	_view = CatPresentation.new()
	_view.name = "Presentation"
	model_root.add_child(_view)
	_pick_wander()

# --- public API used by the player and the pit -------------------------------------------

func is_available() -> bool:
	return state in [State.IDLE, State.WANDER, State.ALERT, State.FLEE, State.TIRED]

func is_carried() -> bool:
	return state == State.CARRIED

func is_thrown() -> bool:
	return state == State.THROWN

func has_scored() -> bool:
	return _scored

## Called by the player when a catch attempt succeeds.
func capture() -> void:
	if not is_available():
		return
	state = State.CAPTURED
	velocity = Vector3.ZERO
	set_collision_layer_value(3, false)   # stop colliding while held
	Events.cat_captured.emit(self)

func attach_to(holder: Node3D) -> void:
	state = State.CARRIED
	var parent := get_parent()
	if parent != null:
		parent.remove_child(self)
	holder.add_child(self)
	position = Vector3.ZERO
	rotation = Vector3.ZERO

## Released from the player's hands into a ballistic arc.
func throw_from(world_transform: Transform3D, direction: Vector3) -> void:
	var world := get_tree().current_scene
	var parent := get_parent()
	if parent != null:
		parent.remove_child(self)
	world.add_child(self)
	global_position = world_transform.origin
	var flat := Vector3(direction.x, 0.0, direction.z).normalized()
	_throw_velocity = flat * Balance.THROW_SPEED + Vector3.UP * Balance.THROW_ARC_UP
	_spin = Balance.THROW_SPIN
	state = State.THROWN
	Events.cat_thrown.emit(self)

## The pit consumes the cat. Guarded so the same cat can never be counted twice.
func consume() -> bool:
	if _scored or state == State.GONE:
		return false
	_scored = true
	state = State.GONE
	set_physics_process(false)
	visible = false
	return true

# --- simulation -------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	match state:
		State.CAPTURED, State.CARRIED, State.GONE:
			return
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
		_stamina_ms = Balance.CAT_FLEE_STAMINA_MS * 0.5
		_contain()
	# Without this the view was never told the cat had been thrown, and every cat flew
	# in its carried pose: _animate() was only ever called from the AI tick. Last, so
	# the landing frame already asks for the flee.
	_animate(delta)

func _tick_ai(delta: float) -> void:
	if _player == null:
		_player = get_tree().get_first_node_in_group("player") as Node3D

	var dist := INF
	if _player != null:
		dist = global_position.distance_to(_player.global_position)

	match state:
		State.IDLE:
			_timer -= delta
			velocity = velocity.move_toward(Vector3.ZERO, 9.0 * delta)
			if _timer <= 0.0:
				state = State.WANDER
				_pick_wander()
			if dist < detection_radius:
				_alert()
		State.WANDER:
			_timer -= delta
			_steer(_wander_dir, wander_speed, delta)
			if _timer <= 0.0:
				state = State.IDLE
				_timer = randf_range(0.7, 2.1)
			if dist < detection_radius:
				_alert()
		State.ALERT:
			# A beat of alarm before bolting — the tell that makes the chase readable.
			_timer -= delta
			velocity = velocity.move_toward(Vector3.ZERO, 14.0 * delta)
			if _timer <= 0.0:
				state = State.FLEE
		State.FLEE:
			_stamina_ms -= delta * 1000.0
			_steer(_away_from_player(), flee_speed, delta)
			if _stamina_ms <= 0.0:
				state = State.TIRED
				_tired_ms = Balance.CAT_TIRED_MS
			elif dist > detection_radius * 2.2:
				_relax()
		State.TIRED:
			_tired_ms -= delta * 1000.0
			_steer(_away_from_player(), flee_speed * Balance.CAT_TIRED_MULTIPLIER, delta)
			if _tired_ms <= 0.0:
				_stamina_ms = Balance.CAT_FLEE_STAMINA_MS
				if dist < detection_radius:
					state = State.FLEE
				else:
					_relax()

	_contain()
	move_and_slide()
	_face_motion(delta)
	_animate(delta)

func _alert() -> void:
	if state in [State.ALERT, State.FLEE, State.TIRED]:
		return
	state = State.ALERT
	_timer = 0.18

func _relax() -> void:
	state = State.IDLE
	_timer = randf_range(0.6, 1.6)

func _pick_wander() -> void:
	_timer = randf_range(1.1, 2.8)
	var angle := randf() * TAU
	_wander_dir = Vector3(cos(angle), 0.0, sin(angle))

func _away_from_player() -> Vector3:
	if _player == null:
		return _wander_dir
	var dir := global_position - _player.global_position
	dir.y = 0.0
	if dir.length_squared() < 0.0001:
		return _wander_dir
	return dir.normalized()

func _steer(dir: Vector3, target_speed: float, delta: float) -> void:
	# Round trees, stones and graves rather than into them, and back from the world's edge.
	var wish := World.steer(global_position, dir, Balance.cat_radius()) * target_speed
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

## Called by the player every frame while carried.
func carried_animate(_delta: float) -> void:
	if _view != null:
		_view.set_pose(CatPose.CARRIED)
