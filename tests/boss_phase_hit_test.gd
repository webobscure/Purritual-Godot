extends Node3D
## Stage D10-T: THE GREAT ONE's phases and its reaction to damage, on the real boss and the
## real player with their real weapons. Nothing here changes the boss: every number it
## checks is read from Balance, and the boss runs its own states.
##
## Phases: the three sets of Balance.PHASES change at the exact HP fractions (<= 0.65,
## <= 0.3), once each, and the boss then attacks with that phase's interval, telegraph and
## chase speed. A hit that crosses two boundaries goes straight to the last phase, once.
##
## Hit: from idle and from chase the boss enters hit for BOSS_HIT_REACTION_MS and always
## returns to idle (hit_state.gd); from idle it chases again if the player is out of range.
## A swipe is not interrupted by chip damage. Damage during hit restarts the 140 ms.
##
## Pressure (D10-FIX-01): idle's attack interval counts time in idle since the boss arrived,
## attacked or stood up; a hit that interrupts idle pauses the count instead of restarting
## it, so a player hitting all the time no longer keeps the boss from attacking (finding
## D10-T-01, fixed). Every swipe still begins with the phase's full telegraph, and nothing
## follows a defeat. Hits closer than 140 ms apart still hold the boss in hit (D10-T-02):
## only artificial damage does that, and it stays a [KNOWN] line.
##
## Time is counted in physics ticks and game milliseconds (the delta of each tick, which
## hit-stop scales exactly as it scales the boss's), never in wall-clock time, so the
## results do not depend on the frame rate.

const GREAT_ONE := preload("res://scenes/entities/great_one.tscn")
const PLAYER := preload("res://scenes/entities/player.tscn")
const TICK_MS := 1000.0 / 60.0

var checks: int = 0
var failures: int = 0
var boss: Node3D
var bh: Health
var player: Node3D
var player_at := Vector3.ZERO
var tick: int = 0
var game_ms: float = 0.0
var states: Array = []           # [tick, game_ms, state]
var phase_events: Array = []     # [index, name]
var artificial_every: int = 0    # ticks between artificial 1-point hits (0 = none)
var artificial_from: int = 0     # the tick of the first one
var windups: Array = []          # [game ms from paw_swipe entry to the hitbox opening, phase]
var bad_opens: int = 0           # hitbox openings outside a swipe
var _swipe_entry_ms: float = 0.0
var _was_open: bool = false
var protect_player: bool = true

func check(title: String, condition: bool, detail: String = "") -> void:
	checks += 1
	if not condition:
		failures += 1
	print("  [%s] %s%s" % ["PASS" if condition else "FAIL", title, ("   " + detail) if detail != "" else ""])

func known(title: String, detail: String) -> void:
	print("  [KNOWN] %s   %s" % [title, detail])

func _ready() -> void:
	print("=== GREAT ONE PHASES / HIT (D10-T) ===")
	HitStop.reset()
	_run.call_deferred()

func _run() -> void:
	await _phases()
	await _phase_parameters()
	await _hit_route()
	await _timer_semantics()
	await _pressure()
	await _defeat_under_fire()
	await _paw_kills_player()
	_clear()
	HitStop.reset()
	print("checks: %d    failures: %d\nRESULT: %s" % [checks, failures, "ALL PASS" if failures == 0 else "FAILURES PRESENT"])
	TestExit.quit(get_tree(), 0 if failures == 0 else 1)

# --- plumbing ---------------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	tick += 1
	game_ms += delta * 1000.0
	if player != null:
		player.global_position = player_at              # the player stands; the boss comes
		if protect_player:
			player.health.grant_invulnerability(100.0)  # its swipes must not end the run
	if artificial_every > 0 and bh != null and (tick - artificial_from) % artificial_every == 0:
		bh.apply_damage(1, null)
	# Every opening of the paw's hitbox, with the windup that came before it.
	if boss != null and is_instance_valid(boss):
		var open: bool = boss.hitbox.is_open()
		if open and not _was_open:
			if boss.current_state_name() == "paw_swipe":
				windups.append([game_ms - _swipe_entry_ms, boss.phase_index])
			else:
				bad_opens += 1
		_was_open = open

## A fresh run, player and boss; `fight` puts the player's weapons in the boss fight.
func _fresh(player_pos: Vector3, fight: bool, auto_attack: bool) -> void:
	_clear()
	RunState.begin_run(RunState.Mode.RUN, 1)
	HitStop.reset()
	player_at = player_pos
	player = PLAYER.instantiate()
	add_child(player)
	player.global_position = player_at
	player.auto_attack = auto_attack
	boss = GREAT_ONE.instantiate()
	add_child(boss)
	boss.global_position = Vector3.ZERO
	bh = boss.get_node("Health")
	states.clear()
	phase_events.clear()
	_was_open = false
	boss.state_changed.connect(func(s: String) -> void:
		states.append([tick, game_ms, s])
		if s == "paw_swipe":
			_swipe_entry_ms = game_ms)
	states.append([tick, game_ms, boss.current_state_name()])   # entered in _ready, before the signal was ours
	boss.phase_changed.connect(func(i: int, n: String) -> void: phase_events.append([i, n]))
	Events.level_state_changed.emit("BOSS_FIGHT" if fight else "HUNT")
	await _ticks(1)

func _clear() -> void:
	artificial_every = 0
	protect_player = true
	for n in [boss, player]:
		if n != null and is_instance_valid(n):
			n.queue_free()
	boss = null
	bh = null
	player = null

func _ticks(n: int) -> void:
	for i in n:
		await get_tree().physics_frame

func _until_state(name: String, limit: int) -> bool:
	for i in limit:
		if boss.current_state_name() == name:
			return true
		await get_tree().physics_frame
	return boss.current_state_name() == name

## Game milliseconds spent in `name` from the entry at index k of `states`.
func _span(k: int) -> float:
	var end: float = states[k + 1][1] if k + 1 < states.size() else game_ms
	return end - float(states[k][1])

func _names() -> Array:
	return states.map(func(s: Array) -> String: return s[2])

# --- 1. phases ----------------------------------------------------------------------------------

func _phases() -> void:
	# Out of reach and unarmed: only the damage below touches the boss.
	await _fresh(Vector3(0, 0, 30), false, false)
	var max_hp := bh.max_hp
	check("starts in phase 1 at full HP", boss.phase_index == 0 and bh.hp == Balance.BOSS_MAX_HP and max_hp == 4000)
	var b1 := int(ceil(max_hp * float(Balance.PHASES[1]["hp_fraction"])))     # 2600
	var b2 := int(ceil(max_hp * float(Balance.PHASES[2]["hp_fraction"])))     # 1200
	bh.apply_damage(max_hp - (b1 + 1))
	check("one HP above 65 %%: still phase 1 (%d / %d)" % [bh.hp, max_hp], boss.phase_index == 0 and phase_events.is_empty())
	bh.apply_damage(1)
	check("at exactly 65 %% (%d): phase 2, once" % bh.hp, boss.phase_index == 1 and phase_events.size() == 1
		and phase_events[0][1] == Balance.PHASES[1]["name"], str(phase_events))
	for i in 5:
		bh.apply_damage(200)
		await _ticks(12)
	check("more damage inside phase 2: no further transition", boss.phase_index == 1 and phase_events.size() == 1, "hp %d" % bh.hp)
	bh.apply_damage(bh.hp - (b2 + 1))
	check("one HP above 30 %%: still phase 2 (%d)" % bh.hp, boss.phase_index == 1 and phase_events.size() == 1)
	bh.apply_damage(1)
	check("at exactly 30 %% (%d): phase 3, once" % bh.hp, boss.phase_index == 2 and phase_events.size() == 2
		and phase_events[1][1] == Balance.PHASES[2]["name"], str(phase_events))
	for i in 5:
		bh.apply_damage(150)
		await _ticks(12)
	check("more damage inside phase 3: no further transition", boss.phase_index == 2 and phase_events.size() == 2, "hp %d" % bh.hp)
	bh.apply_damage(bh.hp)
	await _ticks(2)
	check("the lethal hit: defeat, no phase event", boss.current_state_name() == "defeat" and phase_events.size() == 2)
	check("phases only ever went forward: 2 then 3", phase_events.map(func(e: Array) -> int: return e[0]) == [1, 2])
	# One hit across both boundaries.
	await _fresh(Vector3(0, 0, 30), false, false)
	bh.apply_damage(max_hp - 700)
	check("one hit from 100 % to 17.5 %: straight to phase 3, one event", boss.phase_index == 2 and phase_events.size() == 1
		and phase_events[0][0] == 2, str(phase_events))

# --- 2. what each phase changes -----------------------------------------------------------------

func _phase_parameters() -> void:
	var fractions := [1.0, 0.5, 0.2]
	for i in 3:
		var ph: Dictionary = Balance.PHASES[i]
		# Far away: the boss chases at the phase's speed.
		await _fresh(Vector3(0, 0, 40), false, false)
		var hp_to := int(round(bh.max_hp * float(fractions[i])))
		if hp_to < bh.hp:
			bh.apply_damage(bh.hp - hp_to)
		await _ticks(60)
		var v: Vector3 = boss.velocity
		var speed := Vector2(v.x, v.z).length()
		check("phase %d: chases at %.2f m/s (Balance %.0f px/s)" % [i + 1, Balance.phase_speed(i), ph["move_speed_px"]],
			boss.phase_index == i and boss.current_state_name() == "chase" and absf(speed - Balance.phase_speed(i)) < 0.02,
			"%.3f m/s" % speed)
		var mat := boss.telegraph.material_override as StandardMaterial3D
		check("phase %d: the telegraph takes the phase's aura" % (i + 1), mat.emission.is_equal_approx(ph["aura"]))
		# Close by: from idle, the phase's attack interval, then its telegraph to the release.
		player_at = Vector3(0, 0, Balance.boss_preferred_range() * 0.9)
		var got_idle := await _until_state("idle", 600)
		var idle_ms := game_ms
		var swiped := await _until_state("paw_swipe", 600)
		var interval := game_ms - idle_ms
		check("phase %d: from idle to the swipe in %.0f ms" % [i + 1, ph["attack_interval_ms"]],
			got_idle and swiped and absf(interval - float(ph["attack_interval_ms"])) <= TICK_MS + 0.5, "%.1f ms" % interval)
		var hitbox: AttackHitbox = boss.get_node("PawAttackArea")
		var swipe_ms := game_ms
		for t in 120:
			if hitbox.is_open(): break
			await get_tree().physics_frame
		var windup := game_ms - swipe_ms
		check("phase %d: windup (telegraph) %.0f ms, then the hitbox opens" % [i + 1, ph["telegraph_ms"]],
			hitbox.is_open() and absf(windup - float(ph["telegraph_ms"])) <= TICK_MS + 0.5, "%.1f ms" % windup)
		check("phase %d: no transition from fighting" % (i + 1), boss.phase_index == i)

# --- 3. the hit route ---------------------------------------------------------------------------

func _hit_route() -> void:
	# From idle.
	await _fresh(Vector3(0, 0, Balance.boss_preferred_range() * 0.9), false, false)
	await _until_state("idle", 60)
	await _ticks(10)
	var k := states.size()
	bh.apply_damage(1)
	check("idle + damage: hit at once", boss.current_state_name() == "hit")
	await _until_state("idle", 120)
	var hit_ms := _span(k)
	check("hit lasts %.0f ms, then idle" % Balance.BOSS_HIT_REACTION_MS,
		_names().slice(k) == ["hit", "idle"] and absf(hit_ms - Balance.BOSS_HIT_REACTION_MS) <= TICK_MS + 0.5,
		"%s, %.1f ms" % [str(_names().slice(k)), hit_ms])
	# From chase: hit always hands back to idle, and idle sends it chasing again.
	player_at = Vector3(0, 0, 30)
	await _until_state("chase", 120)
	k = states.size()
	bh.apply_damage(1)
	await _until_state("hit", 5)
	await _until_state("chase", 120)
	check("chase + damage: hit -> idle -> chase (hit_state returns to idle, idle re-decides)",
		_names().slice(k) == ["hit", "idle", "chase"], str(_names().slice(k)))
	# Damage during hit restarts the reaction.
	k = states.size()
	bh.apply_damage(1)
	var first_ms := game_ms
	await _ticks(6)                                   # most of the way into the reaction
	var between := game_ms - first_ms                 # game time: hit-stop slows the first ticks
	bh.apply_damage(1)
	await _until_state("idle", 120)
	var refreshed := _span(k)
	check("a second hit during hit restarts the 140 ms (one hit entry, %.0f + 140 ms)" % between,
		_names().slice(k)[0] == "hit" and _names().slice(k).count("hit") == 1 and between < Balance.BOSS_HIT_REACTION_MS
		and absf(refreshed - (between + Balance.BOSS_HIT_REACTION_MS)) <= 2.0 * TICK_MS + 0.5, "%.1f ms" % refreshed)
	# A swipe is not cancelled by chip damage.
	player_at = Vector3(0, 0, Balance.boss_preferred_range() * 0.9)
	await _until_state("paw_swipe", 900)
	k = states.size()
	bh.apply_damage(1)
	await _ticks(3)
	var hitbox: AttackHitbox = boss.get_node("PawAttackArea")
	var opened := false
	for t in 90:
		opened = opened or hitbox.is_open()
		await get_tree().physics_frame
	check("damage during the windup: the swipe goes on and releases, no hit",
		opened and not _names().slice(k).has("hit"), str(_names().slice(k)))
	# Defeat is terminal, from hit as well.
	bh.apply_damage(1)
	bh.apply_damage(bh.hp)
	await _ticks(30)
	check("the lethal hit ends in defeat and stays there", boss.current_state_name() == "defeat")

# --- 4. the attack timer across a hit (D10-FIX-01) --------------------------------------------

## Game milliseconds in idle from entry index k up to the next paw_swipe entry, and how
## many idle stretches that took.
func _idle_until_swipe(k: int) -> Array:
	var total := 0.0
	var stints := 0
	for j in range(k, states.size()):
		if states[j][2] == "paw_swipe":
			return [total, stints, true]
		if states[j][2] == "idle":
			total += _span(j)
			stints += 1
	return [total, stints, false]

func _timer_semantics() -> void:
	var interval: float = Balance.PHASES[0]["attack_interval_ms"]
	var near := Vector3(0, 0, Balance.boss_preferred_range() * 0.9)
	# A hit in idle pauses the count: idle time before and after the hit adds up to one interval.
	await _fresh(near, false, false)
	await _until_state("idle", 60)
	var k := states.size() - 1
	await _ticks(60)                                  # 1 s of the 2.5 s spent
	bh.apply_damage(1)
	await _until_state("paw_swipe", 600)
	var r := _idle_until_swipe(k)
	check("idle 1 s, hit, idle again: the swipe comes after %.0f ms of idle in all, not a fresh %.0f ms" % [interval, interval],
		r[2] and r[1] == 2 and absf(float(r[0]) - interval) <= 3.0 * TICK_MS + 0.5,
		"%.1f ms of idle in %d stretches" % [r[0], r[1]])
	check("…and the hit itself is not counted: %s" % str(_names().slice(k)), _names().slice(k) == ["idle", "hit", "idle", "paw_swipe"])
	# A hit taken while chasing ends in a fresh interval, as an arrival does, even when idle
	# had almost run out before the chase.
	await _fresh(near, false, false)
	await _until_state("idle", 60)
	await _ticks(130)                                 # 2.17 s spent: 0.33 s left
	player_at = Vector3(0, 0, 30)
	await _until_state("chase", 60)
	player_at = Vector3(0, 0, Balance.boss_preferred_range() * 1.2)   # inside idle's 1.35 band
	await _ticks(2)
	k = states.size()
	bh.apply_damage(1)
	await _until_state("paw_swipe", 600)
	r = _idle_until_swipe(k)
	check("chase, hit, idle: a fresh %.0f ms, not the 330 ms left from before the chase" % interval,
		_names().slice(k, k + 2) == ["hit", "idle"] and r[2] and absf(float(r[0]) - interval) <= 2.0 * TICK_MS + 0.5,
		"%s, %.1f ms of idle" % [str(_names().slice(k, k + 3)), r[0]])
	# A hit that moves the boss into a faster phase leaves no more than that phase's interval.
	await _fresh(near, false, false)
	await _until_state("idle", 60)
	await _ticks(10)                                  # about 2.33 s of phase 1 left
	k = states.size()
	bh.apply_damage(bh.hp - int(round(bh.max_hp * 0.2)))     # to phase 3 (1450 ms)
	await _until_state("paw_swipe", 600)
	r = _idle_until_swipe(k)
	var p3: float = Balance.PHASES[2]["attack_interval_ms"]
	check("a hit into phase 3 during idle: the wait is cut to phase 3's %.0f ms" % p3,
		boss.phase_index == 2 and r[2] and absf(float(r[0]) - p3) <= 2.0 * TICK_MS + 0.5, "%.1f ms of idle" % r[0])

# --- 5. pressure: the weapons a player can have -----------------------------------------------

## Runs `ticks` ticks and sums up what the boss did.
func _measure(ticks: int) -> Dictionary:
	var k := states.size()
	var hp0 := bh.hp
	var t0 := tick
	var w0 := windups.size()
	await _ticks(ticks)
	var swipes := 0
	var hits := 0
	var longest_hit := 0.0
	var idle_between: Array = []      # idle ms before each swipe after the first, when no chase came between
	var since := -1                   # index after the last swipe
	for j in range(k, states.size()):
		match states[j][2]:
			"paw_swipe":
				swipes += 1
				if since >= 0:
					var r := _idle_until_swipe(since)
					var chased := _names().slice(since, j).has("chase")
					if r[2] and not chased:
						idle_between.append([r[0], r[1], boss.phase_index])
				since = j + 1
			"hit":
				hits += 1
				longest_hit = maxf(longest_hit, _span(j))
	# Held in hit from its first entry to the end of the window (counted in ticks: hit-stop
	# slows game time while hits keep coming).
	var held: bool = hits == 1 and states.size() > k and boss.current_state_name() == "hit" \
		and states[-1][2] == "hit" and int(states[-1][0]) - t0 < 30
	return {"swipes": swipes, "hits": hits, "longest_hit": longest_hit, "dps": (hp0 - bh.hp) / ((tick - t0) / 60.0),
		"seconds": (tick - t0) / 60.0, "held": held, "idle_between": idle_between, "windups": windups.slice(w0)}

func _fmt(r: Dictionary) -> String:
	return "%d swipes in %.0f s, %d hit entries, longest hit %.0f ms, %.1f damage/s" % [r["swipes"], r["seconds"],
		r["hits"], r["longest_hit"], r["dps"]]

func _take(id: StringName, times: int) -> void:
	for i in times:
		RunState.upgrades.take(UpgradeRegistry.get_upgrade(id))

## The boss next to a standing player, armed as asked; `hp_fraction` sets the phase first.
func _pressure_case(title: String, auto_attack: bool, frenzy: int, fury: bool, bolt: int, quick: int, every: int,
		ticks: int = 480, hp_fraction: float = 1.0) -> Dictionary:
	await _fresh(Vector3(0, 0, Balance.boss_preferred_range() * 0.9), true, auto_attack)
	if hp_fraction < 1.0:
		bh.apply_damage(bh.hp - int(round(bh.max_hp * hp_fraction)))
	_take(UpgradeRegistry.FRENZY, frenzy)
	_take(UpgradeRegistry.QUICK_RECOVERY, quick)
	_take(UpgradeRegistry.SPIRIT_BOLT, bolt)
	if fury:   # WILD MAGIC's +55 % attack speed, as sacrifice_effects.gd grants it
		RunState.stats.add_modifier(RunState.ATTACK_SPEED, StatBlock.MULT, 0.55, &"sacrifice:wild_fury", 15000.0)
	artificial_from = tick + 1
	artificial_every = every
	var r := await _measure(ticks)
	print("    %-58s %s%s" % [title, _fmt(r), "  (held in hit the whole window)" if r["held"] else ""])
	return r

## Every swipe in `r` waited one full interval of idle, and opened after its full telegraph.
func _check_cadence(label: String, r: Dictionary) -> void:
	var ok_idle := true
	var worst := 0.0
	for e in r["idle_between"]:
		var want: float = Balance.PHASES[int(e[2])]["attack_interval_ms"]
		var err := absf(float(e[0]) - want)
		worst = maxf(worst, err)
		ok_idle = ok_idle and err <= (int(e[1]) + 1) * TICK_MS + 0.5
	check("%s: between swipes the boss spends one phase interval in idle (hits pause it, %d gaps)" % [label, r["idle_between"].size()],
		ok_idle and r["idle_between"].size() >= 1, "worst %.1f ms off" % worst)
	_check_windups(label, r["windups"])

func _check_windups(label: String, list: Array) -> void:
	var ok := not list.is_empty()
	var shortest := INF
	for w in list:
		var want: float = Balance.PHASES[int(w[1])]["telegraph_ms"]
		shortest = minf(shortest, float(w[0]) - want)
		ok = ok and float(w[0]) >= want - 0.5 and float(w[0]) <= want + 2.0 * TICK_MS + 0.5
	check("%s: every swipe opened after its full telegraph (%d swipes)" % [label, list.size()], ok,
		"closest to early: %+.1f ms" % shortest)

func _pressure() -> void:
	print("  -- pressure (attack interval %.0f / %.0f / %.0f ms, hit %.0f ms) --"
		% [Balance.PHASES[0]["attack_interval_ms"], Balance.PHASES[1]["attack_interval_ms"],
		Balance.PHASES[2]["attack_interval_ms"], Balance.BOSS_HIT_REACTION_MS])
	var base := await _pressure_case("no damage, 8 s", false, 0, false, 0, 0, 0)
	check("no damage: the boss attacks (at least 2 swipes in 8 s)", base["swipes"] >= 2, _fmt(base))
	# A. The basic attack, in each phase.
	for i in 3:
		var frac: float = [1.0, 0.6, 0.25][i]
		var melee := await _pressure_case("phase %d: basic attack 2.2/s, 12 s" % (i + 1), true, 0, false, 0, 0, 0, 720, frac)
		check("phase %d: under the basic attack the boss still attacks (D10-T-01)" % (i + 1),
			melee["swipes"] >= 2 and boss.phase_index == i, _fmt(melee))
		_check_cadence("phase %d, basic attack" % (i + 1), melee)
	# B. SPIRIT BOLT 1 alone.
	var bolt1 := await _pressure_case("SPIRIT BOLT 1 only, 12 s", false, 0, false, 1, 0, 0, 720)
	check("SPIRIT BOLT 1: the boss still attacks", bolt1["swipes"] >= 2, _fmt(bolt1))
	_check_cadence("SPIRIT BOLT 1", bolt1)
	var frenzy := await _pressure_case("FRENZY 5 (3.52/s), 12 s", true, 5, false, 0, 0, 0, 720)
	check("FRENZY 5: the boss still attacks", frenzy["swipes"] >= 1, _fmt(frenzy))
	# C. The most a player can reach.
	var maxed := await _pressure_case("FRENZY 5 + WILD FURY + BOLT 5 + QUICK RECOVERY 3, 20 s", true, 5, true, 5, 3, 0, 1200)
	check("max reachable combination: the boss is not locked out (attacks within 20 s)", maxed["swipes"] >= 1, _fmt(maxed))
	_check_windups("max combination", maxed["windups"])
	check("basic attack alone: every reaction ends after one hit (under 160 ms)", frenzy["longest_hit"] < 160.0,
		"%.0f ms" % frenzy["longest_hit"])
	check("max reachable combination: hit is extended by overlapping weapons but ends (under 1 s), never held",
		maxed["longest_hit"] < 1000.0 and not maxed["held"], _fmt(maxed))
	# Artificial damage, kept apart from the reachable cases above.
	var at := await _pressure_case("ARTIFICIAL: 1 HP every 150 ticks (2.5 s), 8 s", false, 0, false, 0, 0, 150)
	check("artificial 1 HP every 2.5 s (the old lock-out): the boss attacks", at["swipes"] >= 1, _fmt(at))
	var slow := await _pressure_case("ARTIFICIAL: 1 HP every 170 ticks (2.83 s), 8 s", false, 0, false, 0, 0, 170)
	check("artificial hits slower than interval + reaction: the boss attacks", slow["swipes"] >= 1, _fmt(slow))
	var sub := await _pressure_case("ARTIFICIAL: 1 HP every tick (16.7 ms), 8 s", false, 0, false, 0, 0, 1)
	if sub["held"]:
		known("D10-T-02: hits under 140 ms apart hold the boss in hit for as long as they come (artificial only)", _fmt(sub))
	check("hits under 140 ms apart: no swipe starts without its telegraph, and none at all while held", sub["swipes"] == 0
		and sub["windups"].is_empty())
	check("no hitbox ever opened outside a swipe, in any case above", bad_opens == 0, "%d" % bad_opens)

# --- 6. defeat under fire ------------------------------------------------------------------------

func _defeat_under_fire() -> void:
	await _fresh(Vector3(0, 0, Balance.boss_preferred_range() * 0.9), true, true)
	_take(UpgradeRegistry.SPIRIT_BOLT, 5)
	await _ticks(200)
	var paw: AttackHitbox = boss.hitbox
	bh.apply_damage(bh.hp)
	await _ticks(2)
	var k := states.size()
	var w := windups.size()
	await _ticks(180)
	check("defeat under constant fire: no state, swipe or hitbox after it, telegraph hidden",
		boss.current_state_name() == "defeat" and states.size() == k and windups.size() == w and not paw.is_open()
		and not boss.telegraph.visible, str(_names().slice(k - 1)))

# --- 7. the paw ends the run ---------------------------------------------------------------------

## A swipe that kills the player stops the boss from inside the paw's own body_entered, as
## LevelFlow does on the player's death (set_fight_active(false) closes the hitbox). Before
## D10-FIX-01 the boss never landed a swipe, so this path was never taken; the hitbox now
## defers turning monitoring off there, and the run's log stays free of engine errors.
func _paw_kills_player() -> void:
	await _fresh(Vector3(0, 0, Balance.boss_preferred_range() * 0.9), false, false)
	protect_player = false
	var ph: Health = player.health
	ph.hp = 1
	ph.died.connect(func() -> void:     # as LevelFlow._enter(DEFEAT)
		boss.set_fight_active(false)
		boss.show_telegraph(false))
	for i in 600:
		if not ph.is_alive(): break
		await get_tree().physics_frame
	await _ticks(3)
	var paw: AttackHitbox = boss.hitbox
	check("a swipe kills the player: the boss stops, the paw closes and stops monitoring",
		not ph.is_alive() and not paw.is_open() and not paw.monitoring and not boss.telegraph.visible,
		"alive %s, open %s, monitoring %s" % [ph.is_alive(), paw.is_open(), paw.monitoring])
