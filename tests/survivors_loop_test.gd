extends Node3D
## The first survivors loop, played: a bot drives the real player through the input actions
## (move, dash; E's catch and throw through the same calls the key makes) in the shipped
## RUN scene with the waves running four minutes in, the automatic attack fighting. It hunts
## the nearest cat, carries it home through the enemies and throws it in, again and again;
## then it dies with a cat in its arms. This is a bot, not a person playing.
##
## What it must show: cats caught and offered under pressure (enemies about and striking
## during carries), dashing while carrying, energy banked, kills by the automatic attack,
## no hung state (a carry that never ends, a cat stuck in hand), and the cat dropped when
## the player falls.

const MAIN := preload("res://scenes/world/ritual_clearing.tscn")

var checks: int = 0
var failures: int = 0
var _main: Node
var _player: CharacterBody3D

func check(name: String, condition: bool, detail: String = "") -> void:
	checks += 1
	if not condition:
		failures += 1
	print("  [%s] %s%s" % ["PASS" if condition else "FAIL", name, ("   " + detail) if detail != "" else ""])

func _ready() -> void:
	print("=== SURVIVORS LOOP (bot) ===")
	RunState.requested_mode = RunState.Mode.RUN
	RunState.requested_seed = 31
	var holder := []
	var on_state := func(s: String) -> void:
		if s == "HUNT" and not holder.is_empty():
			holder[0].waves.run_time = 240.0
	Events.level_state_changed.connect(on_state)
	_main = MAIN.instantiate()
	holder.append(_main)
	add_child(_main)
	while _main.flow.state_name() != "HUNT":
		await get_tree().process_frame
	Events.level_state_changed.disconnect(on_state)
	_player = _main.player
	await _play(75.0)
	# A blessing granted by the last offering may still be waiting, and a level-up behind it
	# (the director hands the pause straight over): answer both first.
	var waited := 0.0
	while waited < 3.0 and (_main.blessing_screen.is_open() or _main.level_up.is_open() or get_tree().paused):
		if _main.blessing_screen.is_open():
			_main.blessing_screen.choose(0)
		elif _main.level_up.is_open():
			_main.level_up.choose(0)
		await get_tree().create_timer(0.05, true, false, true).timeout     # real time: the tablet's fall
		waited += 0.05
	await _die_carrying()
	RunState.requested_seed = -1
	for a in ["move_left", "move_right", "move_up", "move_down"]:
		Input.action_release(a)
	print("\n=================================")
	print("checks: %d    failures: %d" % [checks, failures])
	print("RESULT: %s" % ("ALL PASS" if failures == 0 else "FAILURES PRESENT"))
	print("=================================")
	TestExit.quit(get_tree(), 0 if failures == 0 else 1)

func _press(dir: Vector3) -> void:
	var local := dir.rotated(Vector3.UP, -_player._camera_yaw)
	for a in ["move_left", "move_right", "move_up", "move_down"]:
		Input.action_release(a)
	if local.length_squared() < 1e-4:
		return
	local = local.normalized()
	if local.x > 0.0: Input.action_press("move_right", local.x)
	if local.x < 0.0: Input.action_press("move_left", -local.x)
	if local.z > 0.0: Input.action_press("move_down", local.z)
	if local.z < 0.0: Input.action_press("move_up", -local.z)

func _facing() -> Vector3:
	var f: Vector3 = -_player.model_root.global_transform.basis.z
	f.y = 0.0
	return f.normalized()

func _play(seconds: float) -> void:
	var hp: Health = _player.get_node("Health")
	# Enough to see the loop through: the fight is real, the player just does not lose here.
	hp.max_hp = 1000
	hp.hp = 1000
	var sacrificed := []
	var on_sac := func(c: Node3D, e: int) -> void: sacrificed.append([c.definition.id, e])
	Events.cat_sacrificed.connect(on_sac)
	var kills := [0]
	var on_kill := func(_e: Node3D, _x: int) -> void: kills[0] += 1
	Events.enemy_died.connect(on_kill)
	var hits_carrying := [0]
	var on_hit := func(_a: int, _r: int, _s: Node) -> void:
		if _player.is_carrying():
			hits_carrying[0] += 1
	hp.damaged.connect(on_hit)
	var crowd_while_carrying := 0
	var carry_frames := 0
	var longest_carry := 0.0
	var carry_t := 0.0
	var dashes_carrying := 0
	var target: Node3D = null
	var t := 0.0
	var prev := _player.global_position
	var stall := 0.0
	var detour := Vector3.ZERO
	var detour_left := 0.0
	while t < seconds and _main.flow.state_name() == "HUNT":
		# Stage C1: a level-up pauses for a choice; the bot takes the first card.
		if _main.level_up.is_open():
			_main.level_up.choose(0)
			await get_tree().process_frame
			continue
		# Stage D1: a Ritual Blessing pauses for a choice too; the bot takes the first tablet
		# and waits for it to fall.
		if _main.blessing_screen.is_open():
			_main.blessing_screen.choose(0)
			await get_tree().process_frame
			continue
		var p := _player.global_position
		var want := Vector3.ZERO
		if _player.is_carrying():
			carry_frames += 1
			carry_t += 1.0 / 60.0
			longest_carry = maxf(longest_carry, carry_t)
			var near := 0
			for e in _main.enemy_spawner.alive():
				if e.global_position.distance_to(p) < 6.0:
					near += 1
			crowd_while_carrying = maxi(crowd_while_carrying, near)
			var to_pit: Vector3 = _main.pit.global_position - p
			to_pit.y = 0.0
			if to_pit.length() > 2.6:
				want = to_pit.normalized()
				if to_pit.length() > 7.0 and _facing().dot(want) > 0.95 and _player._dash_cooldown <= 0.0 and not _player.is_swinging():
					_player._try_dash()
					if _player._dash_left > 0.0:
						dashes_carrying += 1
			elif _facing().dot(to_pit.normalized()) > 0.95:
				_player._throw_cat()
			else:
				want = to_pit.normalized() * 0.05
		else:
			carry_t = 0.0
			if target == null or not is_instance_valid(target) or not target.is_available():
				target = null
				var best := INF
				for c in get_tree().get_nodes_in_group("cats"):
					if c.is_available():
						var d: float = p.distance_to(c.global_position)
						if d < best:
							best = d
							target = c
			if target != null:
				var to: Vector3 = target.global_position - p
				to.y = 0.0
				want = to.normalized() if to.length() > 0.6 else Vector3.ZERO
				if to.length() <= RunState.value(RunState.CATCH_RANGE) * 0.95 and target.can_be_caught() and _player._catch_windup <= 0.0:
					_player._try_catch()
		if want.length_squared() > 0.01:
			want = World.steer(p, want.normalized(), 0.4, 1.4)
		if detour_left > 0.0:
			detour_left -= 1.0 / 60.0
			want = detour
		stall += 1.0 / 60.0
		if stall > 0.6:
			if want.length_squared() > 0.01 and p.distance_to(prev) < 0.5 and detour_left <= 0.0:
				detour = want.rotated(Vector3.UP, PI * 0.5)
				detour_left = 0.6
			prev = p
			stall = 0.0
		_press(want)
		await get_tree().physics_frame
		t += 1.0 / 60.0
	_press(Vector3.ZERO)
	Events.cat_sacrificed.disconnect(on_sac)
	Events.enemy_died.disconnect(on_kill)
	hp.damaged.disconnect(on_hit)
	var energy: int = _main.pit.energy
	print("  LOOP %.0f s of play from minute 4: %d offerings %s, energy %d, %d kills, carrying %.0f s, up to %d enemies within 6 m while carrying, %d hits taken while carrying, %d dashes while carrying, longest carry %.1f s, enemies now %d, waves %s" % [
		t, sacrificed.size(), str(sacrificed), energy, kills[0], carry_frames / 60.0, crowd_while_carrying, hits_carrying[0], dashes_carrying,
		longest_carry, _main.enemy_spawner.alive_count(), WaveDirector.phase_name(_main.waves.phase)])
	check("cats caught and offered in the middle of the waves", sacrificed.size() >= 3 and energy > 0, "%d offerings, %d energy" % [sacrificed.size(), energy])
	# How often a carrier is actually hit is balance, not a contract (Stage B saw 1, C1's
	# upgraded bot 0): it is reported. That enemies do strike a carrier is shown below, where
	# the horde kills the player with a cat in hand.
	check("carried home through the horde: enemies close round the carrier",
		crowd_while_carrying >= 3, "%d close, %d hits taken while carrying" % [crowd_while_carrying, hits_carrying[0]])
	check("the dash works with a cat in hand", dashes_carrying >= 1)
	check("the automatic attack fought the whole time", kills[0] >= 10, "%d kills" % kills[0])
	check("nothing hung: no carry lasted forever, the run is still hunting", longest_carry < 20.0 and _main.flow.state_name() == "HUNT",
		"longest carry %.1f s" % longest_carry)

## Any choice that has come up (a blessing, a level-up) is answered with its first card, so
## the horde gets its chance; true if one was.
func _answer_windows() -> bool:
	if _main.blessing_screen.is_open():
		_main.blessing_screen.choose(0)
		return true
	if _main.level_up.is_open():
		_main.level_up.choose(0)
		return true
	return get_tree().paused

func _die_carrying() -> void:
	# Catch the nearest cat, then let the horde finish the player.
	var hp: Health = _player.get_node("Health")
	var cat: Node3D = null
	var t := 0.0
	while t < 30.0 and not _player.is_carrying():
		if _answer_windows():
			await get_tree().create_timer(0.05, true, false, true).timeout
			continue
		var best := INF
		for c in get_tree().get_nodes_in_group("cats"):
			if c.is_available() and c.global_position.distance_to(_player.global_position) < best:
				best = c.global_position.distance_to(_player.global_position)
				cat = c
		if cat != null:
			var to := cat.global_position - _player.global_position
			to.y = 0.0
			_press(to.normalized() if to.length() > 0.6 else Vector3.ZERO)
			if to.length() <= RunState.value(RunState.CATCH_RANGE) * 0.95 and cat.can_be_caught() and _player._catch_windup <= 0.0:
				_player._try_catch()
		await get_tree().physics_frame
		t += 1.0 / 60.0
	_press(Vector3.ZERO)
	var held: Node3D = _player._carried_cat
	var energy: int = _main.pit.energy
	hp.max_hp = 10
	hp.hp = 1
	var t2 := 0.0
	while t2 < 20.0 and hp.is_alive():
		if _answer_windows():
			await get_tree().create_timer(0.05, true, false, true).timeout
			continue
		await get_tree().physics_frame
		t2 += 1.0 / 60.0
	await get_tree().create_timer(0.5).timeout
	check("killed by the horde with a cat in hand: the run is lost and the cat is on the ground, loose, uncounted",
		held != null and not hp.is_alive() and _main.flow.state_name() == "DEFEAT" and not _player.is_carrying()
		and is_instance_valid(held) and held.is_available() and _main.pit.energy == energy,
		"died after %.1f s of being caught" % t2)
