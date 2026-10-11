extends Node3D
## Headless smoke tests for the vertical slice.
##
## Drives the REAL main scene rather than a stand-in, so what passes here is what ships.
## Each check prints PASS/FAIL and the run exits non-zero if anything failed.
##
## Run with:
##   ./run_tests.sh res://tests/slice_tests.tscn
## (Godot --headless --path . --scene res://tests/slice_tests.tscn --quit-after 400000;
## project.godot is never edited.)
## The large frame budget is required: headless spins idle frames uncapped while physics
## ticks on a 60 Hz clock, so a small budget ends the run after a fraction of a second of
## simulated time.

const MAIN := preload("res://scenes/world/ritual_clearing.tscn")

enum P { BOOT, CAT_AI, CAT_CATCH, CAT_THROW, RITUAL, DOUBLE_SCORE, FLOW, SUMMON, BOSS, VICTORY, DONE }

var world: Node3D
var phase: P = P.BOOT
var frames: int = 0
var phase_frames: int = 0
var failures: int = 0
var checks: int = 0

# observed event counts
var ritual_complete_count: int = 0
var summon_count: int = 0
var victory_count: int = 0
var sacrifice_count: int = 0
var energy_seen: int = 0
var boss_states: Array[String] = []
var hitbox_opens: int = 0
var _was_open: bool = false

var _cat: Node3D
var _player: Node3D
var _pit: Node3D
var _flow: Node

func _ready() -> void:
	# The vertical slice's economy and its one Common Cat: what this test was written for.
	RunState.requested_mode = RunState.Mode.SLICE
	RunState.begin_run()
	world = MAIN.instantiate()
	add_child(world)
	Events.ritual_complete.connect(func() -> void: ritual_complete_count += 1)
	Events.boss_summon_started.connect(func() -> void: summon_count += 1)
	Events.boss_defeated.connect(func() -> void: victory_count += 1)
	Events.cat_sacrificed.connect(func(_c: Node3D, _e: int) -> void: sacrifice_count += 1)
	Events.ritual_energy_changed.connect(func(e: int, _t: int) -> void: energy_seen = e)
	Events.boss_state_changed.connect(func(s: String) -> void: boss_states.append(s))

func check(name: String, condition: bool, detail: String = "") -> void:
	checks += 1
	if not condition:
		failures += 1
	var tag := "PASS" if condition else "FAIL"
	print("  [%s] %s%s" % [tag, name, ("   " + detail) if detail != "" else ""])

func _next(p: P, title: String) -> void:
	phase = p
	phase_frames = 0
	if title != "":
		print("\n--- %s" % title)

func _physics_process(_delta: float) -> void:
	frames += 1
	phase_frames += 1

	# Track paw hitbox openings whenever a boss exists.
	if _flow != null and _flow.boss != null and is_instance_valid(_flow.boss):
		var hb: AttackHitbox = _flow.boss.get_node_or_null("PawAttackArea")
		if hb != null:
			if hb.is_open() and not _was_open:
				hitbox_opens += 1
			_was_open = hb.is_open()

	match phase:
		P.BOOT: _boot()
		P.CAT_AI: _cat_ai()
		P.CAT_CATCH: _cat_catch()
		P.CAT_THROW: _cat_throw()
		P.RITUAL: _ritual()
		P.DOUBLE_SCORE: _double_score()
		P.FLOW: _flow_phase()
		P.SUMMON: _summon()
		P.BOSS: _boss()
		P.VICTORY: _victory()
		P.DONE: pass

func _boot() -> void:
	_player = world.player
	_pit = world.pit
	_flow = world.flow
	if _flow == null or _player == null:
		return
	# Wait for INTRO to hand over to HUNT.
	if _flow.state_name() != "HUNT":
		return
	print("\n===== PURRITUAL SLICE TESTS =====")
	print("\n--- CAT: idle -> flee")
	# Put the player far away and drop a cat in a known spot.
	_player.global_position = Vector3(0, 0, 11.0)
	_cat = world.spawner.spawn_one()
	_cat.global_position = Vector3(0, 0, -6.0)
	_next(P.CAT_AI, "")

func _cat_ai() -> void:
	if phase_frames == 20:
		check("cat starts idle or wandering", _cat.state in [_cat.State.IDLE, _cat.State.WANDER],
			"state=%s" % _cat.State.keys()[_cat.state])
		# Walk the player onto the cat.
		_player.global_position = _cat.global_position + Vector3(0, 0, 1.4)
	if phase_frames == 60:
		check("cat notices and flees", _cat.state in [_cat.State.ALERT, _cat.State.FLEE],
			"state=%s" % _cat.State.keys()[_cat.state])
		_next(P.CAT_CATCH, "CAT: capture and carry")

func _cat_catch() -> void:
	if phase_frames == 5:
		# Stand next to it and capture through the real API.
		_player.global_position = _cat.global_position + Vector3(0.6, 0, 0)
		_cat.capture()
		check("capture -> CAPTURED", _cat.state == _cat.State.CAPTURED,
			"state=%s" % _cat.State.keys()[_cat.state])
		_cat.attach_to(_player.carry_anchor)
	if phase_frames == 15:
		check("attach -> CARRIED", _cat.state == _cat.State.CARRIED,
			"state=%s" % _cat.State.keys()[_cat.state])
		check("carried cat is parented to the player", _cat.get_parent() == _player.carry_anchor)
		_next(P.CAT_THROW, "CAT: ballistic throw")

func _cat_throw() -> void:
	if phase_frames == 5:
		# Aim at the pit from a distance so the arc is real, not a drop.
		_player.global_position = Vector3(0, 0, 7.0)
		var aim := (Vector3.ZERO - _player.global_position).normalized()
		_cat.throw_from(_player.carry_anchor.global_transform, aim)
		check("throw -> THROWN", _cat.state == _cat.State.THROWN,
			"state=%s" % _cat.State.keys()[_cat.state])
	if phase_frames == 10:
		check("thrown cat is airborne", _cat.global_position.y > 0.2,
			"y=%.2f" % _cat.global_position.y)
		_next(P.RITUAL, "RITUAL: sacrifice scores once")

func _ritual() -> void:
	# Drive it straight into the pit rather than relying on the aim landing.
	if phase_frames == 2:
		_cat.global_position = Vector3(0, 1.0, 0)
	if phase_frames == 12:
		check("cat was consumed by the pit", sacrifice_count == 1, "sacrifices=%d" % sacrifice_count)
		check("energy increased by exactly one cat", energy_seen == Balance.ENERGY_PER_COMMON_CAT,
			"energy=%d" % energy_seen)
		_next(P.DOUBLE_SCORE, "RITUAL: same cat cannot score twice")

func _double_score() -> void:
	if phase_frames == 2:
		var before := energy_seen
		# consume() must refuse a second time even if called directly.
		var again: bool = _cat.consume() if is_instance_valid(_cat) else false
		check("second consume() is refused", not again)
		check("energy unchanged after second attempt", energy_seen == before,
			"energy=%d" % energy_seen)
		_next(P.FLOW, "FLOW: 30 energy completes the ritual")

func _flow_phase() -> void:
	if phase_frames == 2:
		_pit.add_energy(Balance.RITUAL_TARGET)   # clamps to the target
	if phase_frames == 10:
		check("energy reached the target", energy_seen == Balance.RITUAL_TARGET,
			"energy=%d/%d" % [energy_seen, Balance.RITUAL_TARGET])
		check("ritual_complete fired exactly once", ritual_complete_count == 1,
			"count=%d" % ritual_complete_count)
		check("level left HUNT", _flow.state_name() != "HUNT", "state=%s" % _flow.state_name())
		_next(P.SUMMON, "FLOW: boss summon happens once")

func _summon() -> void:
	# RITUAL_COMPLETE hold plus the summon cinematic.
	var budget := int((Balance.RITUAL_COMPLETE_HOLD_MS + Balance.BOSS_SUMMON_MS) / 1000.0 * 60.0) + 120
	if phase_frames == budget:
		check("boss summon started exactly once", summon_count == 1, "count=%d" % summon_count)
		check("boss exists", _flow.boss != null and is_instance_valid(_flow.boss))
		check("level reached BOSS_FIGHT", _flow.state_name() == "BOSS_FIGHT",
			"state=%s" % _flow.state_name())
		if _flow.boss != null:
			check("boss finished rising out of the pit", absf(_flow.boss.global_position.y) < 0.01,
				"y=%.3f" % _flow.boss.global_position.y)
		_next(P.BOSS, "BOSS: PawSwipe contract still holds")

func _boss() -> void:
	# Park the player in range so the boss commits to an attack.
	if _flow.boss != null and is_instance_valid(_flow.boss):
		_player.global_position = _flow.boss.global_position + Vector3(0, 0, 4.0)
	# Phase 1 attack interval is 2500 ms; allow two cycles.
	if phase_frames == 420:
		check("boss entered paw_swipe", boss_states.has("paw_swipe"),
			"states=%s" % str(boss_states))
		check("paw hitbox opened", hitbox_opens >= 1, "opens=%d" % hitbox_opens)
		_next(P.VICTORY, "VICTORY: defeat fires once")

func _victory() -> void:
	if phase_frames == 2:
		_flow.debug_damage_boss(999999)
	if phase_frames == 30:
		check("boss_defeated fired exactly once", victory_count == 1, "count=%d" % victory_count)
		check("level reached VICTORY", _flow.state_name() == "VICTORY",
			"state=%s" % _flow.state_name())
	if phase_frames == 60:
		# A second lethal hit must not fire victory again.
		_flow.debug_damage_boss(999999)
	if phase_frames == 90:
		check("victory still fired only once", victory_count == 1, "count=%d" % victory_count)
		_report()

func _report() -> void:
	_next(P.DONE, "")
	print("\n=================================")
	print("checks: %d    failures: %d" % [checks, failures])
	print("RESULT: %s" % ("ALL PASS" if failures == 0 else "FAILURES PRESENT"))
	print("=================================")
	TestExit.quit(get_tree(), 0 if failures == 0 else 1)
