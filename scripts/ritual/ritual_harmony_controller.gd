class_name RitualHarmonyController
extends Node3D
## Owns input, bounded placement/search, and one reusable decoy. Never counts offerings.
var player: Node3D
var pit: Node3D
var modals: ModalDirector
var state: RitualHarmony
var decoy: SpectralDecoy
var targets: Array[Enemy] = []
var target_acquisitions := 0
var decoy_hits := 0
var refusal := ""
var placement := Vector3.INF
var _phase := "INTRO"
var _search_left := 0.0
var _refusal_left := 0.0
var _mouse_active := false
var _needs_release := true
var _was_pressed := false
var _preview: MeshInstance3D

func _ready() -> void:
	state = RunState.ledger.harmony
	decoy = SpectralDecoy.new()
	decoy.name = "SpectralDecoy"
	add_child(decoy)
	decoy.ended.connect(_on_decoy_ended)
	_preview = MeshInstance3D.new()
	_preview.mesh = Resources.torus(0.58, 0.62)
	_preview.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_preview.visible = false
	add_child(_preview)
	Events.level_state_changed.connect(_on_phase)
	Events.player_died.connect(_on_death)
	Pause.changed.connect(_on_pause)
	RunState.run_started.connect(_on_run)

func bind(p: Node3D, ritual_pit: Node3D, director: ModalDirector) -> void:
	player = p
	pit = ritual_pit
	modals = director
	pit.tree_exiting.connect(_on_pit_exiting)

func _exit_tree() -> void:
	clear()
	if state != null: state.close()
	Input.action_release("spectral_decoy")

func _on_pit_exiting() -> void:
	clear()
	state.close()

func _on_run() -> void:
	clear()
	state.close()
	state = RunState.ledger.harmony
	target_acquisitions = 0
	state.in_hunt = _phase == "HUNT"
	decoy_hits = 0
	_mouse_active = false
	_needs_release = true
	_was_pressed = false
	Input.action_release("spectral_decoy")
	refusal = ""
	_refusal_left = 0.0

func _on_phase(s: String) -> void:
	_phase = s
	state.in_hunt = s == "HUNT"
	if s != "HUNT": clear()
	if s in ["RITUAL_COMPLETE", "BOSS_SUMMON", "BOSS_FIGHT", "DEFEAT", "VICTORY"]: state.close()

func _on_death() -> void:
	clear()
	state.close()

func _on_pause(on: bool) -> void:
	if on:
		_needs_release = true
		_preview.visible = false

func clear() -> void:
	if is_instance_valid(decoy): decoy.finish()
	_release_targets()
	if is_instance_valid(_preview): _preview.visible = false
	placement = Vector3.INF
	_search_left = 0.0
	_needs_release = true

func _on_decoy_ended(reason: String) -> void:
	if reason == "hit": decoy_hits += 1
	_release_targets()

func _release_targets() -> void:
	for e in targets:
		if is_instance_valid(e): e.forget_decoy(decoy)
	targets.clear()

func gameplay_reason() -> String:
	if RunState.is_slice() or not state.unlocked or state.closed: return "Harmony is locked"
	if _phase != "HUNT" or not is_instance_valid(player) or not player.health.is_alive(): return "Ritual unavailable"
	if get_tree().paused or (modals != null and modals.any_open()) or not player.control_enabled: return "Gameplay paused"
	if not is_instance_valid(pit) or pit.is_queued_for_deletion() or not pit.is_accepting(): return "Pit is closed"
	if not state.ready: return "Offer 3 species, including 2 by hand"
	if decoy.is_active(): return "Decoy is active"
	if Vector2(player.global_position.x - pit.global_position.x, player.global_position.z - pit.global_position.z).length() > Balance.DECOY_PLAYER_RADIUS_M: return "Return within 4 m of the pit"
	return ""

func ground_point(mouse: Vector2) -> Vector3:
	var camera := get_viewport().get_camera_3d()
	if camera == null: return Vector3.INF
	var origin := camera.project_ray_origin(mouse)
	var ray := camera.project_ray_normal(mouse)
	if absf(ray.y) < 0.0001: return Vector3.INF
	var t := -origin.y / ray.y
	return origin + ray * t if t > 0.0 else Vector3.INF

func desired_point(mouse: Vector2 = Vector2.INF, direction: Vector3 = Vector3.ZERO) -> Vector3:
	if mouse != Vector2.INF: return ground_point(mouse)
	var normal_facing: Vector3 = player.pad_attack_direction() if GamepadControls.pad_active else player.last_move_direction
	var facing: Vector3 = normal_facing if direction == Vector3.ZERO else direction
	facing.y = 0.0
	if facing.length_squared() < 0.001: facing = Vector3.FORWARD
	facing = facing.normalized()
	var at: Vector3 = player.global_position + facing * 2.5
	at.y = 0.0
	if at.distance_to(pit.global_position) < pit.pit_radius + Balance.DECOY_BODY_RADIUS_M:
		at = pit.global_position + facing * (pit.pit_radius + Balance.DECOY_BODY_RADIUS_M + 0.25)
	return at

func valid_ground(at: Vector3) -> bool:
	if at == Vector3.INF or not at.is_finite(): return false
	var d := Vector2(at.x - pit.global_position.x, at.z - pit.global_position.z).length()
	return absf(at.y) < 0.01 and d >= pit.pit_radius + Balance.DECOY_BODY_RADIUS_M \
		and d <= Balance.DECOY_PLACEMENT_RADIUS_M and World.is_free(at, Balance.DECOY_BODY_RADIUS_M)

## Fixed concentric samples: nearest search ring first, stable angular order, no RNG/raycast.
func find_placement(wanted: Vector3) -> Vector3:
	if wanted == Vector3.INF or not wanted.is_finite(): return Vector3.INF
	wanted.y = 0.0
	if valid_ground(wanted): return wanted
	for ring in 8:
		var r := Balance.DECOY_FALLBACK_RADIUS_M * float(ring + 1) / 8.0
		for i in 32:
			var at := wanted + Vector3(cos(i * TAU / 32.0), 0, sin(i * TAU / 32.0)) * r
			if valid_ground(at): return at
	return Vector3.INF

func try_activate(mouse: Vector2 = Vector2.INF, direction: Vector3 = Vector3.ZERO) -> bool:
	var reason := gameplay_reason()
	if reason == "":
		placement = find_placement(desired_point(mouse, direction))
		if placement == Vector3.INF: reason = "No free ritual ground"
	if reason != "":
		refusal = reason
		_refusal_left = 1.5
		return false
	decoy.start(placement, player.model_root.rotation.y)
	if not state.spend():
		decoy.finish()
		return false
	refusal = ""
	_preview.visible = false
	_search_left = 0.0
	_search_targets()
	AudioManager.play("ritual_pulse")
	return true

func _search_targets() -> void:
	for i in range(targets.size() - 1, -1, -1):
		var e := targets[i]
		var drop := not is_instance_valid(e)
		if not drop:
			drop = not e.is_inside_tree() or e.is_dead() or not e.active or e.decoy_target() != decoy
			# A wave breather/relocation changes the next decision, never a committed strike.
			# Keep a live windup in its slot until release; do not acquire a third actor.
			if e.state != Enemy.State.WINDUP:
				drop = drop or not e.engaged or e.global_position.distance_to(pit.global_position) > Balance.DECOY_SEARCH_RADIUS_M
		if drop:
			if is_instance_valid(e): e.forget_decoy(decoy)
			targets.remove_at(i)
	if targets.size() >= Balance.DECOY_MAX_TARGETS: return
	var candidates: Array[Enemy] = []
	for e in get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(e) or targets.has(e) or e.is_queued_for_deletion() or not e.may_target_decoy(): continue
		if Vector2(e.global_position.x - pit.global_position.x, e.global_position.z - pit.global_position.z).length() <= Balance.DECOY_SEARCH_RADIUS_M:
			candidates.append(e)
	candidates.sort_custom(func(a: Enemy, b: Enemy) -> bool:
		var da := a.global_position.distance_squared_to(decoy.global_position)
		var db := b.global_position.distance_squared_to(decoy.global_position)
		return da < db if not is_equal_approx(da, db) else a.serial < b.serial)
	for e in candidates:
		if targets.size() >= Balance.DECOY_MAX_TARGETS: break
		if e.target_decoy(decoy):
			targets.append(e)
			target_acquisitions += 1

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion: _mouse_active = true
	for action in ["move_left", "move_right", "move_up", "move_down"]:
		if event.is_action_pressed(action): _mouse_active = false

func _physics_process(delta: float) -> void:
	if _phase != "HUNT": return
	state.tick(delta)
	decoy.tick(delta)
	var pressed := Input.is_action_pressed("spectral_decoy")
	if not pressed: _needs_release = false
	if pressed and not _was_pressed and not _needs_release:
		try_activate(get_viewport().get_mouse_position() if _mouse_active and not GamepadControls.pad_active else Vector2.INF)
	_was_pressed = pressed
	_refusal_left = maxf(0.0, _refusal_left - delta)
	if _refusal_left <= 0.0: refusal = ""
	_search_left -= delta
	if _search_left > 0.0: return
	_search_left = Balance.DECOY_SEARCH_INTERVAL_S
	if decoy.is_active(): _search_targets()
	_preview.visible = gameplay_reason() == ""
	if _preview.visible:
		var wanted := desired_point(get_viewport().get_mouse_position() if _mouse_active and not GamepadControls.pad_active else Vector2.INF)
		placement = find_placement(wanted)
		_preview.visible = wanted != Vector3.INF
		if _preview.visible:
			_preview.global_position = (placement if placement != Vector3.INF else wanted) + Vector3.UP * 0.12
			_preview.material_override = Resources.emissive_alpha(SpectralDecoy.BONE if placement != Vector3.INF else Color(0.65, 0.27, 0.20), 1.0, 0.6)
