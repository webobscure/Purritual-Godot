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
## Pressure: idle's attack timer starts again on every entry to idle, and hit always ends
## in idle, so damage arriving more often than the phase's attack interval keeps the boss
## from ever starting a swipe; hits closer than 140 ms apart keep it in hit. Those are
## measured below and reported as [KNOWN] lines (finding D10-T-01): the suite describes the
## boss as it is, and a change to that behaviour will show here as changed numbers.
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
	await _pressure()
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
		player.health.grant_invulnerability(100.0)      # its swipes must not end the run
	if artificial_every > 0 and bh != null and (tick - artificial_from) % artificial_every == 0:
		bh.apply_damage(1, null)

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
	boss.state_changed.connect(func(s: String) -> void: states.append([tick, game_ms, s]))
	boss.phase_changed.connect(func(i: int, n: String) -> void: phase_events.append([i, n]))
	Events.level_state_changed.emit("BOSS_FIGHT" if fight else "HUNT")
	await _ticks(1)

func _clear() -> void:
	artificial_every = 0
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

# --- 4. pressure: the weapons a player can have -----------------------------------------------

## Runs `ticks` ticks and sums up what the boss did.
func _measure(ticks: int) -> Dictionary:
	var k := states.size()
	var hp0 := bh.hp
	var t0 := tick
	await _ticks(ticks)
	var swipes := 0
	var hits := 0
	var longest_hit := 0.0
	for j in range(k, states.size()):
		match states[j][2]:
			"paw_swipe": swipes += 1
			"hit":
				hits += 1
				longest_hit = maxf(longest_hit, _span(j))
	if boss.current_state_name() == "hit" and states.size() > k and states[-1][2] == "hit":
		longest_hit = maxf(longest_hit, _span(states.size() - 1))
	# Held in hit from its first entry to the end of the window (counted in ticks: hit-stop
	# slows game time while hits keep coming).
	var held: bool = hits == 1 and states.size() > k and boss.current_state_name() == "hit" \
		and states[-1][2] == "hit" and int(states[-1][0]) - t0 < 30
	return {"swipes": swipes, "hits": hits, "longest_hit": longest_hit, "dps": (hp0 - bh.hp) / ((tick - t0) / 60.0),
		"seconds": (tick - t0) / 60.0, "held": held}

func _fmt(r: Dictionary) -> String:
	return "%d swipes in %.0f s, %d hit entries, longest hit %.0f ms, %.1f damage/s" % [r["swipes"], r["seconds"],
		r["hits"], r["longest_hit"], r["dps"]]

func _take(id: StringName, times: int) -> void:
	for i in times:
		RunState.upgrades.take(UpgradeRegistry.get_upgrade(id))

## The boss next to a standing player; `setup` arms the player; measured after the boss
## has settled at its range.
func _pressure_case(title: String, auto_attack: bool, frenzy: int, fury: bool, bolt: int, quick: int, every: int) -> Dictionary:
	await _fresh(Vector3(0, 0, Balance.boss_preferred_range() * 0.9), true, auto_attack)
	_take(UpgradeRegistry.FRENZY, frenzy)
	_take(UpgradeRegistry.QUICK_RECOVERY, quick)
	_take(UpgradeRegistry.SPIRIT_BOLT, bolt)
	if fury:   # WILD MAGIC's +55 % attack speed, as sacrifice_effects.gd grants it
		RunState.stats.add_modifier(RunState.ATTACK_SPEED, StatBlock.MULT, 0.55, &"sacrifice:wild_fury", 15000.0)
	artificial_from = tick + 1
	artificial_every = every
	var r := await _measure(480)
	print("    %-58s %s%s" % [title, _fmt(r), "  (held in hit the whole window)" if r["held"] else ""])
	return r

func _pressure() -> void:
	print("  -- pressure, phase 1, 8 s each (attack interval %.0f ms, hit %.0f ms) --"
		% [Balance.PHASES[0]["attack_interval_ms"], Balance.BOSS_HIT_REACTION_MS])
	var base := await _pressure_case("no damage", false, 0, false, 0, 0, 0)
	check("no damage: the boss attacks (at least 2 swipes in 8 s)", base["swipes"] >= 2, _fmt(base))
	var melee := await _pressure_case("basic attack 2.2/s (normal play)", true, 0, false, 0, 0, 0)
	var bolt1 := await _pressure_case("SPIRIT BOLT 1 only (1 bolt / 1.5 s)", false, 0, false, 1, 0, 0)
	var frenzy := await _pressure_case("FRENZY 5 (3.52/s)", true, 5, false, 0, 0, 0)
	var maxed := await _pressure_case("FRENZY 5 + WILD FURY + BOLT 5 + QUICK RECOVERY 3", true, 5, true, 5, 3, 0)
	# Basic attack alone is at most 5.46 swings/s (183 ms apart): each hit ends its reaction.
	# Another weapon can land inside a reaction and restart it, but no reachable weapon
	# repeats faster than 140 ms, so the chain ends: Hit is longer, never endless.
	check("basic attack alone: every reaction ends after one hit (under 160 ms)", melee["longest_hit"] < 160.0
		and frenzy["longest_hit"] < 160.0, "%.0f / %.0f ms" % [melee["longest_hit"], frenzy["longest_hit"]])
	check("max reachable combination: hit is extended by overlapping weapons but ends (under 1 s), never held",
		maxed["longest_hit"] < 1000.0 and not maxed["held"], _fmt(maxed))
	var sub := await _pressure_case("ARTIFICIAL: 1 HP every tick (16.7 ms)", false, 0, false, 0, 0, 1)
	var at := await _pressure_case("ARTIFICIAL: 1 HP every 150 ticks (2.5 s)", false, 0, false, 0, 0, 150)
	var slow := await _pressure_case("ARTIFICIAL: 1 HP every 170 ticks (2.83 s)", false, 0, false, 0, 0, 170)
	check("artificial hits slower than interval + reaction: the boss attacks again", slow["swipes"] >= 1, _fmt(slow))
	for r in [[at, "1 HP every 2.5 s (artificial)"], [melee, "basic attack alone"], [bolt1, "SPIRIT BOLT 1 alone"], [frenzy, "FRENZY 5"], [maxed, "max combination"]]:
		if r[0]["swipes"] == 0:
			known("D10-T-01: with %s the boss never starts a swipe (idle's timer restarts after every hit)" % r[1], _fmt(r[0]))
	if sub["held"]:
		known("D10-T-02: hits under 140 ms apart hold the boss in hit for as long as they come (artificial only)", _fmt(sub))
