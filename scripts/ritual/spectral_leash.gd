class_name SpectralLeash
extends Node3D
## One controller for targeting (~10 Hz), binding and all physics-driven deliveries.
## The ordinary launch API permits one flight. Tests may reserve cats and exercise the
## internal flight path concurrently without increasing the gameplay limit.
var player: CharacterBody3D
var pit: Node3D
var modals: ModalDirector
var state: SpectralLeashState
var selected: Node3D
var target: Node3D
var windup_left := 0.0
var windup_total := 0.0
var flights: Array[Dictionary] = []
var refusal := ""
var _refusal_left := 0.0
var _search_left := 0.0
var _phase := "INTRO"
var _nonce := 0
var _needs_release := false
var _mouse_active := false
var _views: Array[SpectralLeashView] = []
var _binding_view: SpectralLeashView

func _ready() -> void:
	add_to_group("spectral_leash")
	state = RunState.leash
	Events.offering_made.connect(_on_offering)
	Events.blessing_taken.connect(_on_blessing)
	Events.level_state_changed.connect(_on_phase)
	Events.player_died.connect(cancel_all)
	Pause.changed.connect(_on_pause)
	RunState.run_started.connect(_on_run)
	# Bounded reusable geometry: one preparation/selection view and four stress slots.
	for i in 5:
		var view := SpectralLeashView.new()
		add_child(view)
		view.visible = false
		_views.append(view)
	_binding_view = _views[0]

func bind(p: CharacterBody3D, ritual_pit: Node3D, director: ModalDirector) -> void:
	player = p
	pit = ritual_pit
	modals = director
	player.interaction_interrupted.connect(_on_interrupted)
	pit.tree_exiting.connect(cancel_all)

func _exit_tree() -> void:
	cancel_all()

func _on_run() -> void:
	cancel_all()
	state = RunState.leash
	_nonce = 0
	selected = null
	refusal = ""
	_refusal_left = 0.0
	_search_left = 0.0
	windup_total = 0.0
	_needs_release = true

func _on_phase(s: String) -> void:
	_phase = s
	if s != "HUNT":
		cancel_all()

func _on_pause(on: bool) -> void:
	if on:
		cancel_binding()
		_needs_release = true

func _on_interrupted(_reason: String) -> void:
	cancel_binding()
	_needs_release = true

func _on_offering(o: Dictionary) -> void:
	var was := state.unlocked
	state.on_offering(o)
	if not was and state.unlocked:
		AudioManager.play("leash_unlock")

func _on_blessing(_id: StringName, _level: int) -> void:
	if state.refresh_unlock():
		AudioManager.play("leash_unlock")

func gameplay_reason() -> String:
	if RunState.is_slice() or not state.unlocked:
		return "Leash is locked"
	if _phase != "HUNT" or player == null or not is_instance_valid(player) or not player.health.is_alive():
		return "Ritual unavailable"
	if get_tree().paused or (modals != null and modals.any_open()) or not player.control_enabled:
		return "Gameplay paused"
	if pit == null or not is_instance_valid(pit) or pit.is_queued_for_deletion() or not pit.is_accepting():
		return "Pit is closed"
	if player._catch_windup > 0.0:
		return "Already catching"
	return ""

func target_reason(cat: Node3D, resources: bool = true) -> String:
	var unavailable := gameplay_reason()
	if unavailable != "":
		return unavailable
	if cat == null or not is_instance_valid(cat) or not cat.is_inside_tree() or cat.is_queued_for_deletion() or cat.has_scored():
		return "No target"
	var id: StringName = cat.definition.id
	if id == CatRegistry.GOLDEN:
		return "Golden must be carried"
	var cost := state.config.cost(id)
	if cost <= 0 or state.config.flight_speed(id) <= 0.0:
		return "Species unavailable"
	if cat.ownership() != cat.Ownership.FREE:
		return "Cat already held"
	if not cat.is_tired():
		return "Cat not tired"
	if not cat.can_be_caught():
		return "Ghost is ethereal"
	if not World.is_inside(cat.global_position, 0.35):
		return "Outside the world"
	if player.global_position.distance_squared_to(cat.global_position) > pow(state.config.target_range(id), 2):
		return "Out of range"
	if not World.segment_clear(player.global_position, cat.global_position, 0.1):
		return "Line is blocked"
	if resources:
		if not flights.is_empty(): return "Delivery in flight"
		if state.cooldown > 0.0: return "Leash cooling down"
		if state.charges < cost: return "Need %d charge%s" % [cost, "s" if cost > 1 else ""]
	return ""

## No RNG. Mouse preference is local screen-space assist; keyboard uses the last movement
## direction, independently of the model's autoattack facing. Invalid nearby cats can be
## previewed for feedback, but never substituted into a binding.
func select_target(mouse: Vector2 = Vector2.INF, direction: Vector3 = Vector3.ZERO) -> Node3D:
	if player == null:
		return null
	var camera := get_viewport().get_camera_3d()
	var normal_facing: Vector3 = player.pad_attack_direction() if GamepadControls.pad_active else player.last_move_direction
	var facing: Vector3 = normal_facing if direction == Vector3.ZERO else direction.normalized()
	var candidates: Array[Dictionary] = []
	var broad_range := 2.0
	for r in state.config.ranges.values():
		broad_range = maxf(broad_range, float(r) + 2.0)
	for c in get_tree().get_nodes_in_group("cats"):
		if not is_instance_valid(c) or c.is_queued_for_deletion() or c.has_scored() or c.ownership() != c.Ownership.FREE:
			continue
		var to: Vector3 = c.global_position - player.global_position
		to.y = 0.0
		var d := to.length()
		if d > broad_range:
			continue
		var score: float
		if mouse != Vector2.INF and camera != null:
			if camera.is_position_behind(c.global_position): continue
			score = camera.unproject_position(c.global_position + Vector3.UP * 0.3).distance_to(mouse)
			if score > 80.0: continue
		else:
			var alignment := to.normalized().dot(facing) if d > 0.001 else 1.0
			if alignment < 0.35: continue
			score = d + (1.0 - alignment) * 6.0
			# Cheap validity filters before the one LOS query used by the selected candidate.
			if not c.is_tired() or not c.can_be_caught() or state.config.cost(c.definition.id) <= 0:
				score += 100.0
		candidates.append({"cat": c, "score": score})
	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a["cat"].serial < b["cat"].serial if is_equal_approx(a["score"], b["score"]) else a["score"] < b["score"])
	for candidate in candidates:
		if target_reason(candidate["cat"], false) == "":
			return candidate["cat"]
	# With no eligible candidate, preview the local reason instead of a silent refusal.
	return candidates[0]["cat"] if not candidates.is_empty() else null

func begin_binding(cat: Node3D = null) -> bool:
	if target != null or _needs_release or not Input.is_action_pressed("spectral_leash"):
		return false
	var candidate := cat if cat != null else selected
	var reason := target_reason(candidate)
	if reason != "":
		_deny(reason)
		_needs_release = true
		return false
	target = candidate
	windup_total = state.config.windup_seconds + player.catch_windup_ms(target) / 1000.0
	windup_left = windup_total
	refusal = ""
	AudioManager.play("leash_windup")
	return true

func cancel_binding() -> void:
	if target != null:
		state.cancelled_windups += 1
	target = null
	windup_left = 0.0
	if _binding_view != null:
		_binding_view.visible = false

func _deny(reason: String) -> void:
	refusal = reason
	_refusal_left = 1.4
	AudioManager.play("leash_refuse")

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_mouse_active = true
	for action in ["move_left", "move_right", "move_up", "move_down"]:
		if event.is_action_pressed(action): _mouse_active = false
	if event.is_action_pressed("spectral_leash") and not event.is_echo():
		if not state.unlocked: return
		if target == null:
			selected = select_target(get_viewport().get_mouse_position() if _mouse_active and not GamepadControls.pad_active else Vector2.INF)
			begin_binding()

func _physics_process(delta: float) -> void:
	if _phase != "HUNT":
		return
	state.tick(delta)
	if not Input.is_action_pressed("spectral_leash"):
		_needs_release = false
		cancel_binding()
	if _refusal_left > 0.0:
		_refusal_left -= delta
		if _refusal_left <= 0.0: refusal = ""
	_tick_flights(delta)
	if not state.unlocked:
		return
	_search_left -= delta
	if target == null and flights.is_empty() and _search_left <= 0.0:
		_search_left = 0.1
		selected = select_target(get_viewport().get_mouse_position() if _mouse_active and not GamepadControls.pad_active else Vector2.INF)
	if target != null:
		var reason := target_reason(target)
		if reason != "":
			cancel_binding()
			_needs_release = true
			_deny(reason)
		else:
			windup_left -= delta
			if windup_left <= 0.0:
				_launch()
	if target != null:
		_binding_view.draw_binding(target.global_position, 1.0 - windup_left / maxf(windup_total, 0.001), true)
	elif flights.is_empty() and selected != null and is_instance_valid(selected) and not selected.is_queued_for_deletion() and gameplay_reason() == "":
		_binding_view.draw_binding(selected.global_position, 0.12, target_reason(selected) == "")
	else:
		_binding_view.visible = false

func _launch() -> bool:
	var c := target
	if target_reason(c) != "":
		cancel_binding()
		return false
	_nonce += 1
	var token := {"run": RunState.run_number, "serial": c.serial, "nonce": _nonce}
	var origin: Vector3 = c.global_position
	if not c.reserve_leash(token):
		cancel_binding()
		return false
	# No await or event handoff between the final checks, reservation and spending.
	if not state.spend(state.config.cost(c.definition.id)):
		c.cancel_leash(token, origin)
		cancel_binding()
		return false
	var threats := get_tree().get_first_node_in_group("cat_threats") as CatThreats
	if threats != null: threats.release_cat_claim(c)
	target = null
	windup_left = 0.0
	selected = null
	_needs_release = true
	_binding_view.visible = false
	_start_flight(c, token)
	AudioManager.play("leash_bind")
	return true

func _start_flight(cat: Node3D, token: Dictionary) -> void:
	var view: SpectralLeashView = null
	for i in range(1, _views.size()):
		if not _views[i].visible:
			view = _views[i]
			view.visible = true
			break
	var at := cat.global_position
	var destination := pit.global_position + Vector3.UP * 0.4
	var distance := Vector2(at.x - destination.x, at.z - destination.z).length()
	var duration := 0.25 + distance / maxf(0.01, state.config.flight_speed(cat.definition.id))
	flights.append({"cat": cat, "token": token.duplicate(), "origin": at, "end": destination,
		"duration": duration, "elapsed": 0.0, "height": clampf(1.5 + distance * 0.04, 1.5, 3.0), "view": view})
	cat.carried_animate(0.0)
	if view != null: view.draw_flight(cat.global_position, destination, 0.0)

func owns_delivery(cat: Node3D, token: Dictionary) -> bool:
	for f in flights:
		if f["cat"] == cat and f["token"] == token and token.get("run", -1) == RunState.run_number:
			return true
	return false

func _tick_flights(delta: float) -> void:
	for f in flights.duplicate():
		if not flights.has(f): continue
		var c: Node3D = f["cat"]
		if not is_instance_valid(c) or not c.is_inside_tree() or c.is_queued_for_deletion() \
				or not c.matches_leash(f["token"]) or pit == null or not is_instance_valid(pit) or pit.is_queued_for_deletion() \
				or player == null or not is_instance_valid(player) or not player.health.is_alive() or _phase != "HUNT":
			_cancel_flight(f)
			continue
		f["elapsed"] += delta
		var t := minf(1.0, f["elapsed"] / f["duration"])
		c.global_position = (f["origin"] as Vector3).lerp(f["end"], t) + Vector3.UP * sin(t * PI) * f["height"]
		var view: SpectralLeashView = f["view"]
		if view != null: view.draw_flight(c.global_position, f["end"], t)
		if t >= 1.0:
			# Keep the entry during validation. consume() makes the completing cat GONE before
			# ritual_complete is emitted, so cancel_all cannot restore its completed offering.
			if pit.accept_spectral_delivery(c, f["token"]):
				_remove_flight(f)
			else:
				_cancel_flight(f)

func _remove_flight(f: Dictionary) -> void:
	var view: SpectralLeashView = f["view"]
	if view != null and is_instance_valid(view): view.visible = false
	flights.erase(f)

func _cancel_flight(f: Dictionary) -> void:
	var c: Node3D = f["cat"]
	if is_instance_valid(c) and not c.has_scored():
		state.cancelled_flights += 1
		c.abort_leash(self, f["origin"])
	_remove_flight(f)

func cancel_all() -> void:
	cancel_binding()
	selected = null
	_needs_release = true
	for f in flights.duplicate():
		_cancel_flight(f)
