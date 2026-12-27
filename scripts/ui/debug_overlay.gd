extends CanvasLayer
## F1 debug readout plus prototype-only shortcuts.
##
## Separate from the HUD so the player-facing UI never depends on debug state.
##
## The readout and every shortcut that bends a run (F2-F4, N / J / K) answer only in
## developer mode (DevMode, Stage D7-A): hidden is not off. R (restart) and F10 (RUN <->
## SLICE) are the player's and always work.

@onready var label: Label = $Panel/Label

var _player: Node
var _boss: Node
var _pit: Node
var _flow: Node
var _frames: int = 0
var _fps_accum: float = 0.0
var _fps: float = 0.0
var _level_state: String = "-"
var _boss_state: String = "-"
var _energy: int = 0
var _carrying: bool = false

## Kill rewards seen this run, until an ExperienceSystem exists to bank them.
var debug_xp: int = 0
var debug_kills: int = 0

func _ready() -> void:
	visible = false   # HUD is the default view; debug is opt-in
	# R must restart a paused game; everything else here waits for the game to run.
	process_mode = Node.PROCESS_MODE_ALWAYS
	Events.enemy_died.connect(_on_enemy_died)
	Events.level_state_changed.connect(func(s: String) -> void: _level_state = s)
	Events.boss_state_changed.connect(func(s: String) -> void: _boss_state = s)
	Events.ritual_energy_changed.connect(func(e: int, _t: int) -> void: _energy = e)
	Events.player_carry_changed.connect(func(c: bool) -> void: _carrying = c)
	Events.boss_spawned.connect(func(b: Node3D) -> void: _boss = b)

func bind(flow: Node, pit: Node) -> void:
	_flow = flow
	_pit = pit

func _process(delta: float) -> void:
	# Input polling bypasses GUI event consumption. The grimoire owns all run keys.
	if get_tree().get_first_node_in_group("open_key_bindings") != null or Pause.holds(&"first_run_guide") or (get_tree().paused and (get_tree().get_first_node_in_group("open_field_bestiary") != null or get_tree().get_first_node_in_group("open_run_history") != null or get_tree().get_first_node_in_group("open_profile_transfer") != null)):
		return
	if not DevMode.enabled():
		visible = false
	elif Input.is_action_just_pressed("toggle_debug"):
		visible = not visible
	if Input.is_action_just_pressed("restart"):
		restart()
		return
	if Input.is_action_just_pressed("toggle_mode"):
		# RUN <-> SLICE, and a fresh run in it.
		RunState.requested_mode = RunState.Mode.SLICE if RunState.requested_mode == RunState.Mode.RUN else RunState.Mode.RUN
		restart()
		return
	if not get_tree().paused and DevMode.enabled():
		_handle_debug_keys()
	if not visible:
		return

	_frames += 1
	_fps_accum += delta
	if _fps_accum >= 0.25:
		_fps = float(_frames) / _fps_accum
		_frames = 0
		_fps_accum = 0.0

	if _player == null:
		_player = get_tree().get_first_node_in_group("player")

	var lines: Array[String] = []
	lines.append("PURRITUAL — 3D vertical slice")
	lines.append("F1 debug  F2 +10 energy  F3 summon  F4 damage boss  R restart")
	lines.append("F5 simplified  F6 lighting  F7 props  F8 particles  F9 cat rig  F10 RUN/SLICE")
	lines.append("N enemy  J 20 enemies  K clear enemies   (debug overlay open)")
	lines.append(ViewModes.summary())
	lines.append("")
	lines.append("FPS            %d" % int(round(_fps)))
	lines.append("Level state    %s" % _level_state)
	lines.append("Ritual energy  %d / %d   (%s)" % [_energy, RunState.ritual_target(), RunState.mode_name()])
	lines.append("Active cats    %d" % get_tree().get_nodes_in_group("cats").size())
	lines.append("Enemies        %d     kills %d   xp (debug) %d" % [get_tree().get_nodes_in_group("enemies").size(), debug_kills, debug_xp])
	var waves := get_tree().get_first_node_in_group("wave_director")
	if waves != null:
		lines.append("Waves          %s  %s  cycle %d  target %d  t %.0f s" % ["on" if waves.active else "off",
			WaveDirector.phase_name(waves.phase), waves.cycle_index, waves.current_target() if waves.active else 0, waves.run_time])
		lines.append("               spawned %d  failed %d  moved %d  culled %d" % [waves.spawned, waves.spawn_failures, waves.repositioned, waves.despawned])
	var field := get_tree().get_first_node_in_group("xp_field")
	if field != null and RunState.experience != null:
		var ex := RunState.experience
		lines.append("Level          %d   xp %d / %d   total %d   queued %d" % [ex.level, ex.xp, ex.to_next(), ex.total_xp, ex.pending])
		lines.append("XP orbs        %d holding %d   dropped %d banked %d merges %d" % [field.count(), field.on_ground(), field.dropped, field.banked, field.merges])
		lines.append("Upgrades       %s" % str(RunState.upgrades.owned()))
	lines.append("Run seed       %d%s" % [RunState.run_seed, "   PAUSED %s" % str(Pause.reasons()) if Pause.is_paused() else ""])
	lines.append("Nodes          %d" % get_tree().get_node_count())
	var res: Dictionary = Resources.stats()
	lines.append("Shared meshes  %d     materials  %d" % [res["meshes"], res["materials"]])
	lines.append("")
	if _player != null and is_instance_valid(_player):
		var ph: Health = _player.get_node_or_null("Health")
		if ph != null:
			lines.append("Player HP      %d / %d%s" % [ph.hp, ph.max_hp, "  (i-frames)" if ph.is_invulnerable() else ""])
		var controllable: bool = _player.control_enabled if "control_enabled" in _player else true
		lines.append("Player state   %s" % ("controllable" if controllable else "locked"))
		lines.append("Carrying cat   %s" % ("yes" if _carrying else "no"))
	lines.append("")
	if _boss != null and is_instance_valid(_boss):
		var bh: Health = _boss.get_node_or_null("Health")
		if bh != null:
			lines.append("Boss HP        %d / %d  (%d%%)" % [bh.hp, bh.max_hp, int(bh.fraction() * 100.0)])
		lines.append("Boss state     %s" % _boss_state)
		if "phase_index" in _boss:
			var idx: int = _boss.phase_index
			var phase_text := String(_boss.call("phase_name")) if _boss.has_method("phase_name") else String(Balance.PHASES[idx]["name"])
			lines.append("Boss phase     %d — %s" % [idx + 1, phase_text])
		var hb: AttackHitbox = _boss.get_node_or_null("PawAttackArea")
		if hb != null:
			lines.append("Paw hitbox     %s" % ("OPEN" if hb.is_open() else "closed"))
	else:
		lines.append("Boss           not summoned")
	label.text = "\n".join(lines)

## Prototype-only shortcuts. They route through LevelFlow rather than poking systems
## directly, so a debug key can never put the level into a state the flow cannot reach.
## A fresh run: unpaused and at full speed first, so the reloaded scene does not start
## frozen (the new run clears both again in RunState.begin_run, whatever reloads the
## scene). This node is gone once the reload is under way, so callers return at once.
func restart() -> void:
	RunState.restart_run()

func _on_enemy_died(_enemy: Node3D, xp: int) -> void:
	debug_kills += 1
	debug_xp += xp

func _handle_debug_keys() -> void:
	if visible:
		var spawner := get_tree().get_first_node_in_group("enemy_spawner")
		if spawner != null:
			var shadow := EnemyRegistry.get_enemy(EnemyRegistry.SHADOW_CREATURE)
			if Input.is_action_just_pressed("debug_enemy_spawn"):
				spawner.spawn_group(shadow, 1)
			if Input.is_action_just_pressed("debug_enemy_group"):
				spawner.spawn_group(shadow, 20)
			if Input.is_action_just_pressed("debug_enemy_clear"):
				spawner.clear()
	if _flow == null:
		return
	if Input.is_action_just_pressed("debug_energy"):
		_flow.debug_add_energy(10)
	if Input.is_action_just_pressed("debug_summon"):
		_flow.debug_force_summon()
	if Input.is_action_just_pressed("debug_damage_boss"):
		_flow.debug_damage_boss(800)
