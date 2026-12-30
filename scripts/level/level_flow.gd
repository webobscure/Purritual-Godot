extends Node
## The level's own state machine, separate from the boss's.
##
## INTRO -> HUNT -> RITUAL_COMPLETE -> BOSS_SUMMON -> BOSS_FIGHT -> VICTORY
##                         any of these -> DEFEAT, when the player dies
##
## It owns sequencing only. It never applies damage, never moves anything, and never reads
## an animation — it starts and stops systems and lets them run.

enum State { INTRO, HUNT, RITUAL_COMPLETE, BOSS_SUMMON, BOSS_FIGHT, VICTORY, DEFEAT }

# Project Manager Run may still have the pre-routes class index after a Git pull.
const Omens := preload("res://scripts/world/ritual_routes.gd")
const RecapSnapshot := preload("res://scripts/level/run_recap_snapshot.gd")
const ReportBuild := preload("res://scripts/core/report_build.gd")
signal run_finished(result: RecapSnapshot)

var _result: RecapSnapshot
var _encountered_boss: StringName = &""
var _wound_health: Health
var _wound_run := -1
var _last_attacker: StringName = &""
var _last_wound: StringName = &"" # No accepted hit yet; distinct from an unattributed hit.
var _active_ms := 0
var _active_from_ms := -1

const GREAT_ONE := preload("res://scenes/entities/great_one.tscn")

const BOSS_ROSTER_PATH := "res://scripts/bosses/boss_roster.gd"
const StagedBosses := preload("res://scripts/bosses/staged_bosses.gd")
const BengalPrewarm := preload("res://scripts/bosses/bengal_native_prewarm.gd")
var _bengal_prewarm:RefCounted
var _bengal_prewarm_report:Dictionary={}
## Only explicit trials allow a boss override. Ordinary RUN always uses the seeded draw.
@export var boss_roster_trial := false
@export var boss_trial_override: StringName = &""
var _boss_route: StringName = &""
var _boss_zone: StringName = &""
var _committed_boss_id: StringName = &"great_one"

var state: State = State.INTRO
var boss: Node3D = null

var _timer_ms: float = 0.0
var _summon_done: bool = false
var _victory_fired: bool = false
var _defeat_fired: bool = false
var _pit: Node3D
var _spawner: Node3D
var _player: Node3D

func _ready() -> void:
	Pause.changed.connect(_on_recap_pause)
	Events.ritual_complete.connect(_on_ritual_complete)
	Events.boss_defeated.connect(_on_boss_defeated)
	Events.player_died.connect(_on_player_died)
	Events.victory_beat.connect(_on_victory_beat)

func bind(pit: Node3D, spawner: Node3D, player: Node3D) -> void:
	_pit = pit
	_spawner = spawner
	_player = player
	if is_instance_valid(_wound_health) and _wound_health.wound_accepted.is_connected(_observe_wound):
		_wound_health.wound_accepted.disconnect(_observe_wound)
	_wound_health = player.get_node_or_null("Health") as Health if player != null else null
	if _wound_health != null:
		_wound_health.wound_accepted.connect(_observe_wound)
	_wound_run = RunState.run_number
	_last_attacker = &""
	_last_wound = &""
	_result = null
	_encountered_boss = &""
	_active_ms = 0
	_active_from_ms = -1 if get_tree().paused else Time.get_ticks_msec()
	_enter(State.INTRO)

## Monotonic active time includes the summon and the fight, unlike the HUD hunt clock.
## A nested pause (guide, blessing, settings) is excluded until its final owner releases it.
func _on_recap_pause(paused_now: bool) -> void:
	if _result != null or not is_instance_valid(_player): return
	var now := Time.get_ticks_msec()
	if paused_now and _active_from_ms >= 0:
		_active_ms += now - _active_from_ms
		_active_from_ms = -1
	elif not paused_now and _active_from_ms < 0:
		_active_from_ms = now

func _observe_wound(attacker_id: StringName, kind: StringName, attack_run: int) -> void:
	if _result != null or get_tree().paused or _wound_run != RunState.run_number:
		return
	if attack_run >= 0 and attack_run != _wound_run:
		return
	_last_attacker = attacker_id
	_last_wound = kind

func terminal_snapshot() -> RecapSnapshot:
	return _result

## Stable machine-readable IDs in both UI languages. The district is where the player
## actually stands, not the last chosen seal. The terminal copy survives victory movement.
func report_line() -> String:
	if _result != null: return _result.report_line
	if not is_instance_valid(_player) or World.layout == null: return ""
	var district := World.zone_at(_player.global_position)
	return "PURRITUAL version=%s seed=%d mode=%s district=%s phase=%s" % [
		ReportBuild.ID, RunState.run_seed, RunState.Mode.keys()[RunState.mode], district, state_name()]

func _finish_recap() -> void:
	if _result != null: return
	var result := RecapSnapshot.new()
	result.outcome = StringName(state_name())
	result.report_line = report_line()
	result.last_attacker = _last_attacker
	result.last_wound = _last_wound
	result.elapsed_ms = _active_ms + (Time.get_ticks_msec() - _active_from_ms if _active_from_ms >= 0 else 0)
	result.offerings = RunState.ledger.offerings
	result.manual_deliveries = RunState.ledger.deliveries
	result.run_seed = RunState.run_seed
	result.run_mode = RunState.mode
	# selected_boss_id() has a default even when no boss has ever entered the world.
	result.boss_id = _encountered_boss
	var omens := get_parent().get_node_or_null("World/ForkedOmens") as Omens
	if omens != null:
		result.district_id = StringName(omens.last_chosen_omen().get("zone", &""))
	_result = result
	run_finished.emit(result)

func state_name() -> String:
	return State.keys()[state]

func _enter(next: State) -> void:
	state = next
	if state in [State.DEFEAT, State.VICTORY]:
		_finish_recap()
	Events.level_state_changed.emit(state_name())
	match state:
		State.INTRO:
			_timer_ms = Balance.INTRO_MS
			if _player != null:
				_player.control_enabled = false
		State.HUNT:
			if _player != null:
				_player.control_enabled = true
			if _spawner != null:
				_spawner.set_enabled(true)
				# Seed the arena so there is something to chase immediately.
				_spawner.spawn_one()
				_spawner.spawn_one()
		State.RITUAL_COMPLETE:
			_timer_ms = Balance.RITUAL_COMPLETE_HOLD_MS
			_start_bengal_prewarm()
			if _spawner != null:
				_spawner.set_enabled(false)
			if _player != null:
				_player.control_enabled = false
			Events.camera_shake.emit(0.6)
		State.BOSS_SUMMON:
			_timer_ms = Balance.BOSS_SUMMON_MS
			_begin_summon()
		State.BOSS_FIGHT:
			if _player != null:
				_player.control_enabled = true
		State.VICTORY:
			if _spawner != null:
				_spawner.set_enabled(false)
			# The victory is a few seconds of staging: the player watches it, then gets
			# control back on the "release" beat. Restart (R) is the debug overlay's and
			# never depends on this.
			if _player != null:
				_player.control_enabled = false
			AudioManager.play("victory")
		State.DEFEAT:
			if _bengal_prewarm!=null:_bengal_prewarm.cancel();_bengal_prewarm=null
			# The run is over: nothing moves the player, nothing new arrives, nothing
			# still in the air scores, and the god stops mid-swing. Restart (R) is the
			# debug overlay's and needs nothing from here.
			if _player != null:
				_player.control_enabled = false
			if _spawner != null:
				_spawner.set_enabled(false)
			if _pit != null and _pit.has_method("set_accepting"):
				_pit.set_accepting(false)
			if boss != null and is_instance_valid(boss):
				boss.set_fight_active(false)
				boss.show_telegraph(false)
			Events.world_dim.emit(1.0)

## The level's clocks run on game time (Stage D0): physics ticks, which a pause stops and a
## hit-stop slows (Engine.time_scale scales their delta), so the intro lasts the same number
## of ticks whatever the frame rate — and one seed meets the hunt with the cats where it
## always does. Each transition is taken once: _enter() moves the state on.
func _physics_process(delta: float) -> void:
	var ms := delta * 1000.0
	match state:
		State.INTRO:
			_timer_ms -= ms
			if _timer_ms <= 0.0:
				_enter(State.HUNT)
		State.RITUAL_COMPLETE:
			_timer_ms -= ms
			if _timer_ms <= 0.0:
				_enter(State.BOSS_SUMMON)
		State.BOSS_SUMMON:
			_timer_ms -= ms
			if _timer_ms <= 0.0:
				_tick_summon(1.0)
				_finish_summon()
		_:
			pass

## The summon's look follows the clock every drawn frame (smooth at any refresh rate); it
## only reads the time, never moves it on.
func _process(_delta: float) -> void:
	if state == State.BOSS_SUMMON:
		_tick_summon(1.0 - clampf(_timer_ms / Balance.BOSS_SUMMON_MS, 0.0, 1.0))

func _on_ritual_complete() -> void:
	if state == State.HUNT:
		_enter(State.RITUAL_COMPLETE)

# --- summon sequence --------------------------------------------------------------------

## Location owns route selection. It may inject a valid context until the single
## boss commit; the roster does not inspect or mutate a location controller.
func set_boss_route_context(route: StringName, zone: StringName) -> void:
	if not _summon_done:
		_boss_route = route
		_boss_zone = zone

func selected_boss_id() -> StringName:
	return _committed_boss_id

func _read_route_context() -> void:
	# Read at summon, not when new gates open: an unchosen offer must not change affinity.
	if _boss_route != &"" or _boss_zone != &"" or not is_instance_valid(_pit):
		return
	var clearing := _pit.get_parent()
	var omens: Node = clearing.get_node_or_null("World/ForkedOmens") if clearing != null else null
	if omens == null: return
	if omens.has_method("last_chosen_omen"):
		var chosen: Dictionary = omens.call("last_chosen_omen")
		_boss_route = StringName(chosen.get("id", &""))
		_boss_zone = StringName(chosen.get("zone", &""))
		if _boss_route != &"" or _boss_zone != &"": return
	if not ("selection" in omens) or not ("options" in omens):
		return
	var selected := int(omens.get("selection"))
	var choices: Array = omens.get("options")
	if selected >= 0 and selected < choices.size() and choices[selected] is Dictionary:
		_boss_route = StringName(choices[selected].get("id", &""))
		_boss_zone = StringName(choices[selected].get("zone", &""))

# Read-only counterpart of the original committed route read. It never writes
# _boss_route, _boss_zone, _committed_boss_id, clocks or game state.
func _bengal_prewarm_route_snapshot()->Array[StringName]:
	var route:=_boss_route;var zone:=_boss_zone
	if route!=&"" or zone!=&"" or not is_instance_valid(_pit):return [route,zone]
	var clearing:=_pit.get_parent()
	var omens:Node=clearing.get_node_or_null("World/ForkedOmens") if clearing!=null else null
	if omens==null:return [route,zone]
	if omens.has_method("last_chosen_omen"):
		var chosen:Dictionary=omens.call("last_chosen_omen")
		route=StringName(chosen.get("id",&""));zone=StringName(chosen.get("zone",&""))
		if route!=&"" or zone!=&"":return [route,zone]
	if not ("selection" in omens) or not ("options" in omens):return [route,zone]
	var selected:=int(omens.get("selection"));var choices:Array=omens.get("options")
	if selected>=0 and selected<choices.size() and choices[selected] is Dictionary:
		route=StringName(choices[selected].get("id",&""));zone=StringName(choices[selected].get("zone",&""))
	return [route,zone]

func _predict_bengal_for_prewarm()->bool:
	if RunState.is_slice():return false
	var experimental:=boss_roster_trial or "--route-trial" in OS.get_cmdline_user_args()
	var override_id:=&""
	if experimental:
		override_id=boss_trial_override
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--boss="):override_id=StringName(arg.get_slice("=",1))
	# Explicit other/staged/invalid trials must not add warnings or loads.
	if experimental and override_id!=&"":return override_id==BengalPrewarm.BENGAL and StagedBosses.definition(override_id).is_empty()
	var roster=load(BOSS_ROSTER_PATH)
	if roster==null:return false
	var context:=_bengal_prewarm_route_snapshot()
	# BossRoster.select makes a new tagged RNG from the immutable run seed;
	# it consumes no shared random or serial stream. Actual selection below
	# is still done at the original time and may choose something else.
	return roster.select(experimental,context[0],context[1],&"")==BengalPrewarm.BENGAL

func _start_bengal_prewarm()->void:
	if not _predict_bengal_for_prewarm():return
	var helper:=BengalPrewarm.new()
	if helper.begin(get_tree(),RunState.run_number):_bengal_prewarm=helper

func _exit_tree()->void:
	if _bengal_prewarm!=null:_bengal_prewarm.cancel();_bengal_prewarm=null

func _choose_boss_scene() -> PackedScene:
	_committed_boss_id = &"great_one"
	var experimental := boss_roster_trial or "--route-trial" in OS.get_cmdline_user_args()
	if RunState.is_slice():
		return GREAT_ONE
	_read_route_context()
	# Explicit trial-only CLI override. Invalid/missing asset falls back safely;
	# forcing it cannot leak into normal play or another named RNG stream.
	var override_id := &""
	if experimental:
		override_id = boss_trial_override
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--boss="):
				override_id = StringName(arg.get_slice("=", 1))
	# Only an EXPLICIT trial override may reach a staged encounter. Ordinary
	# and unforced trial draws keep their original released-only pool/RNG.
	var staged_entry := StagedBosses.definition(override_id) if experimental else {}
	if not staged_entry.is_empty():
		var staged := load(staged_entry["scene"]) as PackedScene
		if staged != null:
			_committed_boss_id = override_id
			return staged
		push_warning("Staged boss trial unavailable; using Great One.")
		return GREAT_ONE
	var roster = load(BOSS_ROSTER_PATH)
	if roster == null:
		push_warning("Boss roster unavailable; using Great One.")
		return GREAT_ONE
	_committed_boss_id = roster.select(experimental, _boss_route, _boss_zone, override_id)
	var entry: Dictionary = roster.definition(_committed_boss_id)
	var path := String(entry.get("scene", ""))
	var packed: PackedScene = load(path) as PackedScene if not path.is_empty() and ResourceLoader.exists(path) else null
	if packed == null:
		push_warning("Boss roster asset unavailable; using Great One.")
		_committed_boss_id = &"great_one"
		return GREAT_ONE
	return packed

func _begin_summon() -> void:
	if _summon_done:
		return
	_summon_done = true
	Events.boss_summon_started.emit()
	if _bengal_prewarm!=null:_bengal_prewarm.poll_ready()
	var chosen_scene:=_choose_boss_scene()
	if _bengal_prewarm!=null:_bengal_prewarm.match_actual(RunState.run_number,_committed_boss_id,chosen_scene)
	boss = chosen_scene.instantiate()
	# Connected before it enters the tree: its _ready reports its health and first phase,
	# and the HUD's bar is filled from that report (Stage D7-A: it used to be missed, and
	# the bar stayed empty until the first hit).
	boss.hp_changed.connect(func(hp: int, mx: int) -> void: Events.boss_hp_changed.emit(hp, mx))
	boss.phase_changed.connect(func(i: int, n: String) -> void: Events.boss_phase_changed.emit(i, n))
	boss.state_changed.connect(func(s: String) -> void: Events.boss_state_changed.emit(s))
	get_tree().current_scene.add_child(boss)
	if _bengal_prewarm!=null:
		_bengal_prewarm_report=_bengal_prewarm.finish_after_spawn();_bengal_prewarm=null
	# Starts buried in the pit and climbs out, so the scale lands as it rises.
	boss.global_position = Vector3(0, -Balance.BOSS_RISE_HEIGHT, 0)
	boss.set_fight_active(false)
	boss.defeated.connect(func() -> void: Events.boss_defeated.emit())
	_encountered_boss = _committed_boss_id
	Events.boss_spawned.emit(boss)

## The summon, beat by beat, inside the existing 4.2 s window:
##
##   0.00-0.25  runes peak, the world dims, the pit floods with light
##   0.25-0.55  particles are pulled inward, rumble builds
##   0.55-0.88  the silhouette rises out of the hole
##   0.88-1.00  it lands, the world snaps back
##
## No camera cuts and no control hand-off beyond the lock already in place — it stays a
## set-piece rather than becoming a cutscene.
func _tick_summon(t: float) -> void:
	if _pit != null and _pit.has_method("set_summon_progress"):
		_pit.set_summon_progress(t)

	# The surroundings dim so the pit is the only bright thing, then come back.
	var dim: float = 1.0
	if t < 0.88:
		dim = lerpf(1.0, 0.25, clampf(t / 0.35, 0.0, 1.0))
	else:
		dim = lerpf(0.25, 1.0, clampf((t - 0.88) / 0.12, 0.0, 1.0))
	Events.world_dim.emit(dim)

	if boss == null or not is_instance_valid(boss):
		return

	# It stays buried until the light has had time to build.
	var rise_t: float = clampf((t - 0.55) / 0.33, 0.0, 1.0)
	var eased := 1.0 - pow(1.0 - rise_t, 3.0)
	boss.global_position.y = lerpf(-Balance.BOSS_RISE_HEIGHT, 0.0, eased)

	# Rumble builds through the whole sequence, hardest as it breaches.
	var rumble: float = 0.08 + 0.22 * t
	if rise_t > 0.0:
		rumble += 0.45 * sin(rise_t * PI)
	Events.camera_shake.emit(rumble)

func _finish_summon() -> void:
	if boss != null and is_instance_valid(boss):
		boss.global_position.y = 0.0
		boss.set_fight_active(true)
	if _pit != null and _pit.has_method("summon_finished"):
		_pit.summon_finished()
	Events.world_dim.emit(1.0)
	# The landing: one hard impact, a beat of frozen time, then the fight.
	Events.camera_shake.emit(1.3)
	Events.hit_stop.emit(Balance.HIT_STOP_BIG_MS)
	var fx := get_tree().current_scene.get_node_or_null("Effects")
	if fx != null and fx.has_method("paw_impact"):
		fx.paw_impact(boss.global_position + Vector3(0, 0.3, 0))
	_enter(State.BOSS_FIGHT)

func _on_victory_beat(beat: String) -> void:
	if beat == "release" and state == State.VICTORY and _player != null:
		_player.control_enabled = true

## Once, from any state but VICTORY: a run that is won stays won.
func _on_player_died() -> void:
	if _defeat_fired or state == State.VICTORY or state == State.DEFEAT:
		return
	_defeat_fired = true
	_enter(State.DEFEAT)

func _on_boss_defeated() -> void:
	if _victory_fired or state != State.BOSS_FIGHT:
		return
	_victory_fired = true
	_enter(State.VICTORY)

# --- debug ---------------------------------------------------------------------------------

func debug_add_energy(amount: int) -> void:
	if _pit != null and state == State.HUNT:
		_pit.add_energy(amount)

func debug_force_summon() -> void:
	if state == State.HUNT:
		if _pit != null:
			_pit.set_accepting(false)
		_enter(State.RITUAL_COMPLETE)

func debug_damage_boss(amount: int) -> void:
	if boss != null and is_instance_valid(boss):
		var h: Health = boss.get_node_or_null("Health")
		if h != null:
			h.apply_damage(amount)
