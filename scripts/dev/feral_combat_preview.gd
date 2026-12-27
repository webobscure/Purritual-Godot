extends Node3D
const StaticDecor := preload("res://scripts/presentation/static_decor_batch.gd")
## Isolated D13-C harness. Production player/enemy/world scripts are reused unchanged.
const MAIN = preload("res://scenes/world/ritual_clearing.tscn")
const PLAYER = preload("res://scenes/entities/player.tscn")
const ADAPTER = preload("res://scripts/dev/feral_combat_adapter.gd")
var player: CharacterBody3D
var camera_rig: Node3D
var spawner: EnemySpawner
var count := 1
var use_feral := true
var review_input := false
var duration := 0.0
var result_path := ""
var benchmark := false
var ready_for_combat := false
var elapsed := 0.0
var adapters: Array = []
var adapter_history: Array[Dictionary] = []
var adapter_stats: Array[Dictionary] = []
var _last_pose_us := 0
var combat_events: Array[Dictionary] = []
var _patches: Array[Vector4] = []
var _frame_rows: Array[Dictionary] = []
var _last_us := 0
var _move := Vector2.ZERO
var _finish := false
var _last_swing := -1
var _release_attack := false

func _enter_tree() -> void:
	RunState.requested_mode = RunState.Mode.RUN
	RunState.requested_seed = 2026
	RunState.begin_run()

func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--count="): count = int(arg.get_slice("=", 1))
		if arg == "--review-input": review_input = true
		if arg == "--benchmark": benchmark = true
		if arg.begins_with("--seconds="): duration = float(arg.get_slice("=", 1))
		if arg.begins_with("--result-out="): result_path = arg.trim_prefix("--result-out=")
	count = 6 if count == 6 else 1
	get_window().content_scale_size = get_window().size
	# Transfer the exact source nodes before they enter the tree. The main root,
	# flow, wave director, cats, boss and production UI are never instantiated in-world.
	var source := MAIN.instantiate()
	for named in ["WorldEnvironment", "Lighting", "World", "Arena", "RitualPit", "CameraRig", "Effects"]:
		var node := source.get_node(NodePath(named))
		source.remove_child(node)
		node.owner = null
		for child in node.find_children("*", "", true, false): child.owner = null
		add_child(node)
	source.free()
	for record in StaticDecor.records(get_node("Arena/Ground")):
		if record.mesh is CylinderMesh:
			var cylinder := record.mesh as CylinderMesh
			# Ground also contains grass cones: their tips are not floor surfaces.
			if absf(cylinder.top_radius-cylinder.bottom_radius) > .00001: continue
			var at:Vector3=record.transform.origin
			_patches.append(Vector4(at.x,at.z,cylinder.top_radius,at.y+cylinder.height*.5))
	player = PLAYER.instantiate()
	add_child(player)
	player.global_position = Vector3(-4, 0, 7)
	if benchmark or review_input: player.auto_attack = false
	camera_rig = $CameraRig
	camera_rig.set_target(player)
	camera_rig.bind_pit($RitualPit)
	spawner = EnemySpawner.new()
	add_child(spawner)
	add_child(PauseMenu.new())
	Events.level_state_changed.emit("HUNT")
	player.health.damaged.connect(func(amount: int, remaining: int, _source: Node) -> void:
		combat_events.append({"event":"player_damage", "t":elapsed, "frame":Engine.get_process_frames(), "amount":amount, "hp":remaining}))
	player.health.died.connect(func() -> void:
		combat_events.append({"event":"player_death", "t":elapsed, "frame":Engine.get_process_frames()})
		spawner.freeze_all())
	spawn_pack(count)
	# Harness supplies inputs before player physics. EnemyView.update samples AFTER
	# each enemy move_and_slide. No secondary animation process advances living poses.
	process_physics_priority = -100
	_last_us = Time.get_ticks_usec()
	if benchmark: RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	ready_for_combat = true
	print("FERAL_COMBAT_READY count=%d resolution=%s input=%s" % [count, get_viewport().get_visible_rect().size, "button-replay" if review_input else "manual"])

func floor_at(at: Vector3) -> float:
	var top := 0.0
	for patch in _patches:
		if Vector2(at.x-patch.x, at.z-patch.y).length() < patch.z: top = maxf(top, patch.w)
	return top

func support_floor_at(at: Vector3) -> float:
	# A paw has a footprint: its toe can overlap a raised 4cm ground patch even when
	# its bone pivot is outside the disc. Resolve the entire 10cm contact footprint.
	var top := 0.0
	for patch in _patches:
		if Vector2(at.x-patch.x, at.z-patch.y).length() < patch.z + .10: top = maxf(top, patch.w)
	return top

func spawn_pack(number: int) -> void:
	spawner.clear()
	for old in adapters:
		if is_instance_valid(old) and old.corpse: old.queue_free()
	adapters.clear()
	for i in number:
		var angle := TAU * i / number + .8
		var at := player.global_position + Vector3(cos(angle), 0, sin(angle)) * (3.4 if number == 1 else 4.1)
		if not World.is_free(at, .65): at = spawner._free_point(player.global_position, RunState.rng(RunState.STREAM_ENEMIES))
		var enemy := spawner.spawn(EnemyRegistry.get_enemy(EnemyRegistry.SHADOW_CREATURE), at)
		if use_feral: attach_feral(enemy)

func attach_feral(enemy: Enemy) -> Node3D:
	var original := enemy._view
	var adapter := ADAPTER.new()
	adapter.actor = enemy
	adapter.probe = support_floor_at
	adapter.name = "FeralCombatView"
	enemy.model_root.add_child(adapter)
	enemy._view = adapter
	original.free()
	adapters.append(adapter)
	adapter_history.append({"serial":enemy.serial,"events":adapter.traces})
	adapter_stats.append(adapter.stats)
	enemy.health.damaged.connect(func(amount: int, remaining: int, _source: Node) -> void:
		combat_events.append({"event":"enemy_damage", "t":elapsed, "frame":Engine.get_process_frames(), "serial":enemy.serial, "amount":amount, "hp":remaining, "game_state":enemy.state_name()}))
	enemy.health.died.connect(func() -> void:
		combat_events.append({"event":"enemy_death", "t":elapsed, "frame":Engine.get_process_frames(), "serial":enemy.serial}))
	return adapter

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_1: count = 1; spawn_pack(count)
		if event.physical_keycode == KEY_6: count = 6; spawn_pack(count)
		if event.physical_keycode == KEY_M: player.auto_attack = not player.auto_attack
		# D13-C2: the standard restart (RunState.restart() does not exist: R raised a script error).
		if event.physical_keycode == KEY_R: RunState.restart_run()

func _physics_process(delta: float) -> void:
	if not ready_for_combat or _finish: return
	elapsed += delta
	if review_input: _review_buttons()
	if duration > 0 and elapsed >= duration: _complete.call_deferred()

func _review_buttons() -> void:
	# Feedback-driven button input, no transforms or damage calls. Pause near enemies
	# to trade blows, then turn/retreat toward the existing edge obstacles.
	var t := fposmod(elapsed, 20.0)
	var desired := Vector2.ZERO
	if t > .9 and t < 2.1: desired = Vector2(-.42, -.28)
	elif t >= 2.1 and t < 3.0: desired = Vector2(.25, -.30)
	elif t >= 5.0 and t < 7.0: desired = Vector2(-.38, .15)
	elif t >= 7.0 and t < 8.2: desired = Vector2(.4, .25)
	elif t >= 10 and t < 12: desired = Vector2(-.30, -.28)
	elif t >= 12 and t < 14: desired = Vector2(.3, -.2)
	# Briefly aim by walking toward the nearest live opponent before a manual swing.
	# The player controller still owns turn speed, locked attack_yaw and collisions.
	if not benchmark and elapsed >= 4.2 and fposmod(elapsed-4.2,.7) < .2:
		var nearest: Enemy = null
		var distance := INF
		for enemy: Enemy in spawner.alive():
			var d := player.global_position.distance_to(enemy.global_position)
			if d < distance: nearest = enemy; distance = d
		if nearest != null:
			var toward := nearest.global_position-player.global_position
			desired = Vector2(toward.x,toward.z).normalized()*.3
	# Hold inside the existing world; collisions and steering remain authoritative.
	if player.global_position.x < -15: desired.x = .3
	if player.global_position.z < -2: desired.y = .3
	_move = desired
	Input.action_press("move_right", maxf(desired.x, 0))
	Input.action_press("move_left", maxf(-desired.x, 0))
	Input.action_press("move_down", maxf(desired.y, 0))
	Input.action_press("move_up", maxf(-desired.y, 0))

	if _release_attack:
		var release := InputEventAction.new()
		release.action = &"attack"
		release.pressed = false
		Input.parse_input_event(release)
		_release_attack = false
	# Let the opponent commit first. Then feed the same manual attack button a human
	# uses. Enemy damage/AI/strikes are never scheduled by this input replay.
	if not benchmark and elapsed >= 4.4:
		var swing := floori((elapsed-4.4)/.70)
		if swing != _last_swing:
			_last_swing = swing
			var press := InputEventAction.new()
			press.action = &"attack"
			press.pressed = true
			Input.parse_input_event(press)
			_release_attack = true

func _process(_delta: float) -> void:
	if not ready_for_combat or _finish: return
	var now := Time.get_ticks_usec()
	var total_us := 0
	for stats in adapter_stats: total_us += int(stats.pose_us)
	var anim_us := total_us - _last_pose_us
	_last_pose_us = total_us
	if benchmark and elapsed >= 2 and player.health.is_alive():
		_frame_rows.append({"frame_ms":(now-_last_us)/1000.0, "physics_ms":Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)*1000,
			"process_ms":Performance.get_monitor(Performance.TIME_PROCESS)*1000, "pose_ms":anim_us/1000.0,
			"render_cpu_ms":RenderingServer.viewport_get_measured_render_time_cpu(get_viewport().get_viewport_rid()),
			"render_setup_cpu_ms":RenderingServer.get_frame_setup_time_cpu(),
			"render_gpu_ms":RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid()),
			"draw_calls":Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
			"primitives":Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME), "alive":spawner.alive_count()})
	_last_us = now

func _complete() -> void:
	if _finish: return
	_finish = true
	for action in ["move_left", "move_right", "move_up", "move_down", "attack"]: Input.action_release(action)
	if not result_path.is_empty():
		var file := FileAccess.open(result_path, FileAccess.WRITE)
		file.store_string(JSON.stringify({"count":count, "seconds":elapsed, "viewport":str(get_viewport().get_visible_rect().size),
			"input":"real player controller / button replay" if review_input else "manual", "benchmark":benchmark,
			"movie":OS.has_feature("movie"), "auto_attack":player.auto_attack, "events":combat_events, "adapters":adapter_history, "frames":_frame_rows}, "  "))
		file.close()
	print("FERAL_COMBAT_DONE events=%d alive=%d frames=%d" % [combat_events.size(), spawner.alive_count(), _frame_rows.size()])
	TestExit.quit(get_tree(), 0)
