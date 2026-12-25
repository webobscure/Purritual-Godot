extends Node
## D13-C4 review capture (not a test; since D13-C5 the Shadow Creature is the Feral): the shipped main scene as it is played — RUN, HUD,
## game camera, waves — with Ferals placed by the game's own EnemySpawner (their spawn
## weight is 0, so the waves never bring one). The player is driven only through Input
## actions and keeps the game's auto attack. Records what happened for the review notes.
##   -- --scenario=solo|mixed --seconds=N --out=/abs/file.json
## solo:  the waves are off; one Feral, 9 m away, after the player has run 1.5 s.
## mixed: the waves run as in the game; three Ferals join from the spawner's ring at 6 s.
## A level-up or blessing choice that comes up is answered with its first card, as the
## survivors bot does; each is logged so the review notes can mark those frames.
const MAIN := preload("res://scenes/world/ritual_clearing.tscn")

var scenario := "solo"
var seconds := 20.0
var out := ""
var _main: Node
var _t := -1.0
var _frame0 := 0
var _ferals: Array = []
var _placed := false
var events: Array = []
var ticks: Array = []

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--scenario="): scenario = a.get_slice("=", 1)
		if a.begins_with("--seconds="): seconds = float(a.get_slice("=", 1))
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
	# A covered window is not redrawn on macOS: the capture would freeze.
	get_window().always_on_top = true
	process_mode = Node.PROCESS_MODE_ALWAYS     # answers the choice screens while paused
	RunState.requested_mode = RunState.Mode.RUN
	RunState.requested_seed = 2026
	_main = MAIN.instantiate()
	add_child(_main)
	process_physics_priority = -100          # inputs before the player reads them
	_main.player.health.damaged.connect(func(amount: int, hp: int, _s: Node) -> void:
		events.append({"event": "player_damage", "t": _t, "frame": Engine.get_process_frames(), "amount": amount, "hp": hp}))
	Events.enemy_died.connect(func(e: Node3D, _xp: int) -> void:
		events.append({"event": "enemy_death", "t": _t, "frame": Engine.get_process_frames(), "kind": String(e.definition.id), "serial": e.serial}))

func _process(_delta: float) -> void:
	if _main.level_up.is_open():
		events.append({"event": "level_up_choice", "t": _t, "frame": Engine.get_process_frames()})
		_main.level_up.choose(0)
	elif _main.blessing_screen.is_open():
		events.append({"event": "blessing_choice", "t": _t, "frame": Engine.get_process_frames()})
		_main.blessing_screen.choose(0)

func _physics_process(delta: float) -> void:
	if get_tree().paused:
		return
	if _t < 0.0:
		if _main.flow.state_name() != "HUNT":
			return
		_t = 0.0
		_frame0 = Engine.get_process_frames()
		events.append({"event": "hunt", "t": 0.0, "frame": _frame0})
		if scenario == "solo":
			_main.waves.active = false
		return
	_t += delta
	var p: Node3D = _main.player
	# Run left for 1.5 s, then stand and fight with the game's auto attack.
	if scenario == "solo" and _t < 1.5: Input.action_press("move_left", 1.0)
	else: Input.action_release("move_left")
	if not _placed and ((scenario == "solo" and _t >= 1.5) or (scenario == "mixed" and _t >= 6.0)):
		_placed = true
		var feral := EnemyRegistry.get_enemy(EnemyRegistry.SHADOW_CREATURE)
		if scenario == "solo":
			_ferals = [_main.enemy_spawner.spawn(feral, World.contain(p.global_position + Vector3(-9, 0, 0), 1.5))]
		else:
			_ferals = _main.enemy_spawner.spawn_group(feral, 3)
		for e in _ferals:
			var serial: int = e.serial
			e.health.damaged.connect(func(amount: int, hp: int, _s: Node) -> void:
				events.append({"event": "feral_damage", "t": _t, "frame": Engine.get_process_frames(), "serial": serial, "amount": amount, "hp": hp}))
		events.append({"event": "ferals_placed", "t": _t, "frame": Engine.get_process_frames(), "count": _ferals.size()})
	var row := {"t": snappedf(_t, .0001), "frame": Engine.get_process_frames(), "player_hp": p.health.hp, "enemies": _main.enemy_spawner.alive_count(), "f": []}
	for e in _ferals:
		if is_instance_valid(e) and is_instance_valid(e._view):
			row.f.append({"serial": e.serial, "game": e.state_name(), "pose": String(e._view.pose.state),
				"pos": [snappedf(e.global_position.x, .001), snappedf(e.global_position.z, .001)]})
	ticks.append(row)
	if _t >= seconds:
		_finish()

func _finish() -> void:
	set_physics_process(false)
	Input.action_release("move_left")
	var kinds := {}
	for e in _main.enemy_spawner.alive():
		kinds[String(e.definition.id)] = int(kinds.get(String(e.definition.id), 0)) + 1
	var report := {"scenario": scenario, "seconds": seconds, "frame0": _frame0, "viewport": get_viewport().get_visible_rect().size,
		"godot": Engine.get_version_info().string, "alive_at_end": kinds, "events": events, "ticks": ticks}
	if not out.is_empty():
		var f := FileAccess.open(out, FileAccess.WRITE)
		f.store_string(JSON.stringify(report))
		f.close()
	print("C4_CAPTURE_DONE scenario=%s frame0=%d alive=%s" % [scenario, _frame0, kinds])
	get_tree().quit(0)
