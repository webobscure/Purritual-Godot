class_name WaveDirector
extends Node
## The horde: how many enemies the forest holds right now, where new ones come from, and
## what happens to the ones that fall behind. LevelFlow only tells it the level's state;
## it runs in RUN's HUNT and nowhere else (never in SLICE).
##
## Rhythm. Back-to-back cycles of 60-75 s, each BUILDUP (~40 s, pressure rising) -> PEAK
## (10-15 s) -> BREATHER (10-15 s). A breather is a real window for the hunt, not just a
## slower spawner: new enemies come at a quarter of the rate, AND all but the few nearest
## enemies disengage and drift away from the player — they are not removed; the next
## buildup calls them back. The cycle lengths are drawn in order from the run's seed, so
## one seed is one schedule however the run goes.
##
## How many. A target number alive, from three things:
##
##   base(t)   = 6 + 60 * (t / 14 min)^1.4          t capped at 16 min (6, 13, 24, 43, 66)
##   ritual(p) = 1 + 0.5 * p * min(1, t / 5 min)    the pit's progress raises it, but not
##                                                   in the first minutes however fast
##                                                   cats come in
##   phase     = BUILDUP 0.55 -> 1.0, PEAK 1.25, BREATHER 0.45
##   target    = clamp(round(base * ritual * phase), 1, 120)
##
## and the spawner fills the gap at a rate that grows with it (0.35 enemies per second
## per missing enemy, between 0.4 and 6 per second; a quarter of that in a breather; never
## more than three in one tick). Enemies above the target are not killed off — the target
## only stops new ones.
##
## Where. 14-22 m from the player, on free ground inside the world, clear of the pit, and
## never anywhere the camera can see (tested against the real camera, not a radius). After
## twelve tries it gives up on that spawn rather than put one in view.
##
## Upkeep, twice a second: an enemy more than 30 m away, or one that has not got any closer
## for 6 s, or one standing inside an obstacle, is moved to a fresh spawn point — only when
## the camera cannot see it, and never mid-strike. In a breather, enemies that have drifted
## more than 23 m off while the count is over the target are taken out. None of this is a
## kill: no Events.enemy_died, no reward.
##
## Kinds (Stage C2): each spawn's spot is found first, then its kind is drawn from every
## released EnemyDefinition by its spawn weights (EnemyDefinition.spawn_weight: run time,
## ritual progress, breather or not, the zone of the spot), skipping kinds at their own cap.
## The Shadow Creature weighs 1 from the start; Fast Shadows come in from 1:00, Tiny
## Demons from 1:30 rising with the ritual, Skeleton Cultists from 2:30 — none of it a
## hard spawn schedule, just weights. Specials are thinned in a breather. Native district
## formations apply another weighting at the accepted spawn point (D20-C): Feral
## woodland packs, swamp cat-thieves, graveyard ranged cultists, and ruin crossfire.
## Existing time gates and caps still apply; live enemies can follow across districts.
##
## Random numbers: three streams of the run's (schedule, enemy kinds, spawn points), so the
## cats — or anything else — cannot shift the waves.

signal phase_changed(phase: Phase, cycle: int)

enum Phase { BUILDUP, PEAK, BREATHER }

const DISTRICT_ROSTER := preload("res://scripts/enemy/district_enemy_roster.gd")

const CYCLE_S := Vector2(60.0, 75.0)
const BUILDUP_S := Vector2(38.0, 45.0)
const PEAK_S := Vector2(10.0, 15.0)
const BREATHER_S := Vector2(10.0, 15.0)

const HARD_CAP := 120
const START_ALIVE := 6.0
const RAMP_ALIVE := 60.0
const RAMP_MINUTES := 14.0
const RAMP_EXPONENT := 1.4
const TIME_CAP_MINUTES := 16.0
const RITUAL_WEIGHT := 0.5
const RITUAL_GATE_MINUTES := 5.0
const BUILDUP_FROM := 0.55
const PEAK_MULT := 1.25
const BREATHER_MULT := 0.45

const RATE_PER_MISSING := 0.35
const RATE_MIN := 0.4
const RATE_MAX := 6.0
const BREATHER_RATE := 0.25
const MAX_PER_TICK := 3

const SPAWN_RING := Vector2(14.0, 22.0)
const SPAWN_ATTEMPTS := 12
const PIT_CLEARANCE := 4.0
const SPAWN_CLEARANCE := 0.7

const BREATHER_ENGAGED := 4
const UPKEEP_S := 0.5
const FAR_M := 30.0
const STUCK_S := 6.0
const STUCK_PROGRESS_M := 0.5
## A metre beyond the outer spawn ring: newly disengaged enemies can retreat
## without immediately becoming eligible for off-screen removal.
const RETREAT_DESPAWN_M := 23.0

# Per-caster weak run-local tickets reserve parts of the same ordinary target;
# they are not extra population slots and are never carried between runs.
var _bell_slots: Dictionary = {}
var bell_admitted := 0
var _birth_frame := -1
var _births := 0
var active: bool = false
## Seconds of HUNT in this run (paused time and other states do not count).
var run_time: float = 0.0
var phase: Phase = Phase.BUILDUP
var cycle_index: int = 0

## For tests and the debug view.
var spawned: int = 0
var spawn_failures: int = 0
var repositioned: int = 0
var despawned: int = 0
var last_attempts: int = 0
var max_spawned_in_a_tick: int = 0
## Optional quiet road: scene/run-local HUNT clock and actual admission counts.
## Spending time outside still spends the window; nothing is added to Health,
## StatBlock, the ritual, the enemy roster, or the wave phase schedule.
var quiet_used := false
var quiet_remaining := 0.0
var quiet_opportunities := 0
var quiet_suppressed := 0
var _quiet_run := -1
## Explicit diagnostic/balance-bot override. Empty uses the native district roster.
## A non-empty list uses the old eligibility/weights within that list, including
## original time gates and caps, so a scripted test can still request a sole kind.
var allowed_kinds: Array[StringName] = []
## Spawns per kind (tests, bots).
var spawned_by_kind: Dictionary = {}

var _spawner: EnemySpawner
var _pit: Node3D
var _cycles: Array[Dictionary] = []
var _budget: float = 0.0
var _upkeep: float = 0.0
var _watch_assigned := false
var _progress := {}           # serial -> [best distance, seconds without getting closer]
var _view: Camera3D           # never current: only asked where things would be on screen

func _ready() -> void:
	add_to_group("wave_director")
	Events.level_state_changed.connect(_on_level_state)

func bind(spawner: EnemySpawner, pit: Node3D) -> void:
	_spawner = spawner
	_pit = pit

func _on_level_state(state_name: String) -> void:
	var was := active
	active = state_name == "HUNT" and not RunState.is_slice()
	if not active: _bell_slots.clear()
	if active and not was:
		_budget = 0.0
		_upkeep = 0.0

# --- schedule --------------------------------------------------------------------------------

## Cycle `i`'s timings. Drawn in order from the schedule stream, so cycle 3 is the same
## whatever happened in cycles 0-2.
func cycle(i: int) -> Dictionary:
	var rng := RunState.rng(RunState.STREAM_WAVES)
	while _cycles.size() <= i:
		var start: float = 0.0 if _cycles.is_empty() else _cycles[-1]["end"]
		var peak := rng.randf_range(PEAK_S.x, PEAK_S.y)
		var breather := rng.randf_range(BREATHER_S.x, BREATHER_S.y)
		var buildup := clampf(rng.randf_range(BUILDUP_S.x, BUILDUP_S.y), CYCLE_S.x - peak - breather, CYCLE_S.y - peak - breather)
		_cycles.append({"start": start, "buildup": buildup, "peak": peak, "breather": breather,
			"end": start + buildup + peak + breather})
	return _cycles[i]

## [phase, cycle index, fraction through the phase] at `t` seconds of the run.
func phase_at(t: float) -> Array:
	var i := 0
	while cycle(i)["end"] <= t:
		i += 1
	var c := cycle(i)
	var into: float = t - c["start"]
	if into < c["buildup"]:
		return [Phase.BUILDUP, i, into / c["buildup"]]
	into -= c["buildup"]
	if into < c["peak"]:
		return [Phase.PEAK, i, into / c["peak"]]
	into -= c["peak"]
	return [Phase.BREATHER, i, into / c["breather"]]

static func phase_name(p: Phase) -> String:
	return Phase.keys()[p]

## How many enemies the forest should hold at `t` seconds, ritual `progress` 0..1.
func target_alive(t: float, progress: float, p: Phase, fraction: float) -> int:
	var minutes := minf(t / 60.0, TIME_CAP_MINUTES)
	var base := START_ALIVE + RAMP_ALIVE * pow(minutes / RAMP_MINUTES, RAMP_EXPONENT)
	var ritual := 1.0 + RITUAL_WEIGHT * clampf(progress, 0.0, 1.0) * clampf(minutes / RITUAL_GATE_MINUTES, 0.0, 1.0)
	var mult := PEAK_MULT if p == Phase.PEAK else (BREATHER_MULT if p == Phase.BREATHER else lerpf(BUILDUP_FROM, 1.0, fraction))
	return clampi(roundi(base * ritual * mult), 1, HARD_CAP)

func current_target() -> int:
	var at := phase_at(run_time)
	return target_alive(run_time, _progress_of_ritual(), at[0], at[2])

func _progress_of_ritual() -> float:
	return _pit.fraction() if _pit != null and _pit.has_method("fraction") else 0.0

# --- each tick -----------------------------------------------------------------------------------

func _tick_quiet(delta: float) -> void:
	if _quiet_run != RunState.run_number:
		_quiet_run = RunState.run_number
		quiet_used = false
		quiet_remaining = 0.0
		quiet_opportunities = 0
		quiet_suppressed = 0
	if World.layout.quiet_branch.is_empty(): return
	if quiet_used:
		quiet_remaining = maxf(0.0,quiet_remaining-delta)
		return
	var walker:=_player()
	if walker != null and World.layout.is_quiet_branch_at(walker.global_position):
		quiet_used=true
		quiet_remaining=WorldLayout.QUIET_BRANCH.WINDOW_S

func _prune_bell_slots() -> void:
	for key in _bell_slots.keys():
		var entry: Dictionary = _bell_slots[key]
		var e: Node = entry["owner"].get_ref()
		if not is_instance_valid(e) or e.is_queued_for_deletion() or not e.is_in_group("enemies") \
				or entry["run"] != RunState.run_number:
			_bell_slots.erase(key)

func bell_pending_count() -> int:
	_prune_bell_slots()
	return _bell_slots.size()

func _births_this_tick() -> int:
	var frame := Engine.get_physics_frames()
	if _birth_frame != frame:
		_birth_frame = frame
		_births = 0
	return _births

func _record_birth() -> void:
	_births_this_tick()
	_births += 1
	max_spawned_in_a_tick = maxi(max_spawned_in_a_tick,_births)

func _can_bell(owner: Enemy) -> bool:
	var scene := get_tree().current_scene
	if scene==null or not scene.has_node("LevelFlow") or scene.get_node("LevelFlow").state_name()!="HUNT": return false
	var player := _player()
	return active and not get_tree().paused and not RunState.is_slice() and World.layout.expanded_run \
		and is_instance_valid(_spawner) and is_instance_valid(owner) and owner.is_in_group("enemies") \
		and not owner.is_queued_for_deletion() and owner.active and not owner.is_dead() \
		and owner.definition.attack_kind == &"bell_summon" and owner._attack_run == RunState.run_number \
		and is_instance_valid(player) and player.health.is_alive() and not quiet_active()

func reserve_bell_slot(owner: Enemy,ticket: int) -> bool:
	_prune_bell_slots()
	if ticket < 0 or not _can_bell(owner) or owner.state != owner.State.CHASE: return false
	var key := owner.get_instance_id()
	if _bell_slots.has(key) or owner.bell_summon == null or owner.bell_summon.live_echo()!=null: return false
	if _spawner.alive_count()+_bell_slots.size()>=mini(current_target(),HARD_CAP): return false
	if not owner.pressure_allows(&"bell_summon"):return false
	_bell_slots[key] = {"owner":weakref(owner),"ticket":ticket,"run":RunState.run_number}
	return true

func cancel_bell_slot(owner: Enemy,ticket: int) -> void:
	var key := owner.get_instance_id()
	if _bell_slots.has(key) and _bell_slots[key]["ticket"]==ticket:
		_bell_slots.erase(key)

## Consume before spawn or signal callbacks. An expired/contested slot or a
## failed ground check simply fizzles, never queues another attempt.
func release_bell_slot(owner: Enemy,ticket: int) -> Enemy:
	var key := owner.get_instance_id()
	if not _bell_slots.has(key) or _bell_slots[key]["ticket"]!=ticket: return null
	var run: int = _bell_slots[key]["run"]
	_bell_slots.erase(key)
	if run != RunState.run_number or not _can_bell(owner) or owner.windup_kind()!=&"bell_summon": return null
	if _spawner.alive_count()>=mini(current_target(),HARD_CAP) or _births_this_tick()>=MAX_PER_TICK: return null
	var player := _player()
	var def := EnemyRegistry.get_enemy(EnemyRegistry.SHADOW_CREATURE)
	var point := _bell_spawn_point(owner,player,def.body_radius())
	if point==Vector3.INF: return null
	# Exactly one ordinary opportunity, including its budget. A negative
	# balance simply delays the next regular wave; a full target resets it
	# by the existing rule. Canceled reservations never touch that balance.
	_budget -= 1.0
	_record_birth()
	bell_admitted += 1
	spawned += 1
	spawned_by_kind[def.id] = int(spawned_by_kind.get(def.id,0))+1
	return _spawner.spawn(def,point,0)

## A visible arriving shadow belongs behind the bell, not on the player,
## inside masonry, a cat, another enemy, or across a sealed postern.
## No fallback point and no unrelated random stream.
func _bell_spawn_point(owner: Enemy, player: Node3D, radius: float) -> Vector3:
	var away := owner.global_position-player.global_position
	away.y=0.0
	if away.length_squared()<.01: return Vector3.INF
	away=away.normalized()
	for distance in [2.4,3.2,4.0]:
		for angle in [0.0,.62,-.62,1.15,-1.15]:
			var p: Vector3 = owner.global_position+away.rotated(Vector3.UP,float(angle))*float(distance)
			p.y=0.0
			if p.distance_to(player.global_position)<3.8 or not World.is_inside(p,radius+.4) or not World.is_free(p,radius+.22): continue
			if _pit!=null and p.distance_to(_pit.global_position)<PIT_CLEARANCE+radius: continue
			if not World.segment_clear(owner.global_position,p,radius+.07): continue
			var occupied := false
			for other in _spawner.alive():
				if p.distance_to(other.global_position)<radius+other.definition.body_radius()+.38:
					occupied=true
					break
			if occupied: continue
			for cat in get_tree().get_nodes_in_group("cats"):
				if is_instance_valid(cat) and p.distance_to(cat.global_position)<radius+.72:
					occupied=true
					break
			if not occupied: return p
	return Vector3.INF

## Local protection means fewer *new* enemies, never frozen/released existing
## actors. Leaving the actual core stops suppression on the next physics tick.
func quiet_active() -> bool:
	if not active or quiet_remaining<=0.0:return false
	var walker:=_player()
	return walker != null and World.layout.is_quiet_branch_at(walker.global_position)

func _physics_process(delta: float) -> void:
	if not active or _spawner == null:
		return
	run_time += delta
	_tick_quiet(delta)
	var quiet_here := quiet_active()
	var at := phase_at(run_time)
	if at[0] != phase or at[1] != cycle_index:
		phase = at[0]
		cycle_index = at[1]
		phase_changed.emit(phase, cycle_index)
		Events.wave_phase_changed.emit(phase_name(phase), cycle_index)
	var alive := _spawner.alive_count()
	var target := target_alive(run_time, _progress_of_ritual(), phase, at[2])
	var missing := target - alive - bell_pending_count()
	if missing <= 0:
		# A reserved vacancy is not available to the regular schedule. Do
		# not bank spawn opportunities through that full-reservation period.
		_budget = 0.0
	else:
		var rate := clampf(missing * RATE_PER_MISSING, RATE_MIN, RATE_MAX)
		if phase == Phase.BREATHER:
			rate *= BREATHER_RATE
		_budget += rate * delta
		var n := maxi(0,mini(mini(floori(_budget), MAX_PER_TICK-_births_this_tick()), mini(missing, HARD_CAP - alive)))
		var made := 0
		for k in n:
			if _births_this_tick()>=MAX_PER_TICK: break
			_budget -= 1.0
			# The attempt was already due on the ordinary clock and counts
			# against this tick's original n. Consuming it prevents a deferred
			# burst upon exit; no extra RNG rolls, actors, slots or rewards.
			if quiet_here:
				quiet_opportunities+=1
				if quiet_opportunities%4!=0:
					quiet_suppressed+=1
					continue
			if _spawn_one() != null:
				made += 1
		max_spawned_in_a_tick = maxi(max_spawned_in_a_tick, made)
	_upkeep -= delta
	if _upkeep <= 0.0:
		_upkeep = UPKEEP_S
		_tend(target)

func _spawn_one() -> Enemy:
	var at := spawn_point()
	if at == Vector3.INF:
		spawn_failures += 1
		return null
	var definition := pick_kind(at)
	if definition == null or not _fits_kind(at,definition):
		spawn_failures += 1
		return null
	_record_birth()
	spawned += 1
	spawned_by_kind[definition.id] = int(spawned_by_kind.get(definition.id, 0)) + 1
	var e := _spawner.spawn(definition, at, -1, allowed_kinds.is_empty())
	e.watch_candidate = not _watch_assigned and allowed_kinds.is_empty() and not World.layout.graveyard_watch.is_empty() \
		and definition.id == EnemyRegistry.SHADOW_CREATURE
	return e

## spawn_point already validated SPAWN_CLEARANCE. Only a wider body needs
## another test after the one kind roll. Reject this ticket, never reroll.
func _fits_kind(at: Vector3, definition: EnemyDefinition) -> bool:
	var clearance := definition.body_radius()+0.19
	return clearance <= SPAWN_CLEARANCE or World.is_free(at,clearance)

## Which kind a spawn at `at` is: by every registered kind's spawn weight now, kinds at their
## cap left out. One draw from the kinds stream either way, so the sequence of draws does
## not depend on which kinds happened to be capped.
func pick_kind(at: Vector3) -> EnemyDefinition:
	# Only ordinary expanded RUN admits the eight native kinds. D16 and
	# SLICE keep their old four, but explicit diagnostic lists may use any ID.
	var kinds: Array = EnemyRegistry.all_registered() if not allowed_kinds.is_empty() else (
		EnemyRegistry.all() if World.layout.expanded_run else EnemyRegistry.archive_v1())
	kinds.sort_custom(func(a: EnemyDefinition, b: EnemyDefinition) -> bool: return String(a.id) < String(b.id))
	var alive := {}
	for e in _spawner.alive():
		alive[e.definition.id] = int(alive.get(e.definition.id, 0)) + 1
	var breather := phase == Phase.BREATHER
	var zone := World.zone_at(at)
	var weights := []
	var total := 0.0
	for k: EnemyDefinition in kinds:
		var w := k.spawn_weight(run_time, _progress_of_ritual(), breather, zone)
		if allowed_kinds.is_empty():
			w *= DISTRICT_ROSTER.multiplier(zone, k.id)
			# Claw-marked track: change proportions of eligible local spawns only.
			# No additional monster, roll, hidden damage, cap change or forced fight.
			if zone == WorldLayout.FOREST and k.id == &"fast_shadow" and not breather \
					and WorldLayout.WINDFALL.on_game_trail(World.layout.forest_shortcut, Vector2(at.x, at.z)):
				w *= 3.0
		elif not allowed_kinds.has(k.id):
			w = 0.0
		if k.cap() > 0 and int(alive.get(k.id, 0)) >= k.cap():
			w = 0.0
		weights.append(w)
		total += w
	var roll := RunState.rng(RunState.STREAM_WAVE_KINDS).randf() * total
	if total <= 0.0:
		return null
	for i in kinds.size():
		roll -= weights[i]
		if roll <= 0.0 and weights[i] > 0.0:
			return kinds[i]
	for i in range(kinds.size() - 1, -1, -1):
		if weights[i] > 0.0:
			return kinds[i]
	return null

## A spawn point for the next enemy, or Vector3.INF if none was found in SPAWN_ATTEMPTS.
## A free, unseen spot on the ring round the player. New spawns draw from the wave-points
## stream; relocations (Stage C2) from their own, so how many enemies got stuck does not
## move where the next wave lands.
func spawn_point(stream: StringName = RunState.STREAM_WAVE_POINTS) -> Vector3:
	var player := _player()
	if player == null:
		return Vector3.INF
	var rng := RunState.rng(stream)
	var centre := player.global_position
	var pit_at := _pit.global_position if _pit != null else Vector3.ZERO
	var keep_from_pit := Balance.pit_radius() + PIT_CLEARANCE
	last_attempts = 0
	for attempt in SPAWN_ATTEMPTS:
		last_attempts += 1
		var a := rng.randf() * TAU
		var d := rng.randf_range(SPAWN_RING.x, SPAWN_RING.y)
		var p := centre + Vector3(cos(a) * d, 0.0, sin(a) * d)
		p.y = 0.0
		if not World.is_inside(p, 1.5) or not World.is_free(p, SPAWN_CLEARANCE):
			continue
		if Vector2(p.x - pit_at.x, p.z - pit_at.z).length() < keep_from_pit:
			continue
		if is_visible(p):
			continue
		return p
	return Vector3.INF

## Whether the camera can see anything of an enemy standing at `p` (its feet, middle or
## top), with a margin round the screen's edge.
##
## Asked of the follow camera's steady positions (CameraRig.steady_focuses, Stage D0), not of
## the smoothed camera itself: that one moves on frame time, so where a wave could appear
## depended on the frame rate. On screen from any of them counts as seen. Outside the plain
## follow, or without a rig, the real camera answers as before.
func is_visible(p: Vector3) -> bool:
	var cam := get_viewport().get_camera_3d() if get_viewport() != null else null
	if cam == null:
		return false
	var rig := cam.get_parent().get_parent() if cam.get_parent() != null else null
	var focuses: Array[Vector3] = []
	if rig != null and rig.has_method("steady_focuses"):
		focuses = rig.steady_focuses()
	if focuses.is_empty():
		return _seen_by(cam, p)
	if _view == null:
		_view = Camera3D.new()
		_view.name = "VisibilityView"
		add_child(_view)
		_view.current = false
	_view.fov = cam.fov
	_view.near = cam.near
	_view.far = cam.far
	_view.keep_aspect = cam.keep_aspect
	for f in focuses:
		_view.global_transform = rig.view_from(f)
		if _seen_by(_view, p):
			return true
	return false

func _seen_by(cam: Camera3D, p: Vector3) -> bool:
	var rect := get_viewport().get_visible_rect().grow(80.0)
	for h in [0.0, 0.7, 1.4]:
		var q: Vector3 = p + Vector3.UP * h
		if cam.is_position_behind(q):
			continue
		if rect.has_point(cam.unproject_position(q)):
			return true
	return false

## Designate an already-budgeted offscreen shadow, not a second spawner.
## A dead/removed sentry is never replaced; ordinary exit/reward rules apply.
## Keep all standard ring spawns and kind draws. Only this authored reassignment
## is outside the ring, when both ends are unseen and the body is uncommitted.
func _post_watch(enemies: Array, player: Node3D) -> void:
	if _watch_assigned or not allowed_kinds.is_empty() or phase == Phase.BREATHER: return
	var post := World.layout.graveyard_watch
	if post.is_empty(): return
	var p: Vector2 = post.mid
	var dest := Vector3(p.x,0,p.y)
	if player.global_position.distance_squared_to(dest) < SPAWN_RING.x*SPAWN_RING.x or is_visible(dest) or not World.is_free(dest,SPAWN_CLEARANCE): return
	for e: Enemy in enemies:
		if e.can_take_watch() and e.global_position.distance_squared_to(player.global_position) > SPAWN_RING.x*SPAWN_RING.x and not is_visible(e.global_position):
			_watch_assigned = true
			e.assign_watch(post)
			repositioned += 1
			break

## Breather disengagement, repositioning and culling (see the header).
func _tend(target: int) -> void:
	var player := _player()
	if player == null:
		return
	var enemies: Array = _spawner.alive()
	enemies.sort_custom(func(a: Enemy, b: Enemy) -> bool: return a.serial < b.serial)
	_post_watch(enemies,player)
	var by_distance := enemies.duplicate()
	var pp := player.global_position
	by_distance.sort_custom(func(a: Enemy, b: Enemy) -> bool:
		return a.global_position.distance_squared_to(pp) < b.global_position.distance_squared_to(pp))
	var engaged_slots := BREATHER_ENGAGED if phase == Phase.BREATHER else HARD_CAP
	for e: Enemy in by_distance:
		# The local watch also eases during a breather. Its off-duty patrol
		# stays at the plot, without spending one of the four pursuit slots.
		if phase == Phase.BREATHER and not e.watch_post.is_empty():
			e.set_engaged(false)
			continue
		e.set_engaged(engaged_slots > 0)
		engaged_slots -= 1
	var alive := enemies.size()
	var seen := {}
	for e: Enemy in enemies:
		seen[e.serial] = true
		if not e.watch_post.is_empty() or e.is_dead() or not e.may_be_moved():
			continue
		var dist := Vector2(e.global_position.x - pp.x, e.global_position.z - pp.z).length()
		var track: Array = _progress.get(e.serial, [dist, 0.0])
		if dist < track[0] - STUCK_PROGRESS_M:
			track = [dist, 0.0]
		else:
			track[1] += UPKEEP_S
		_progress[e.serial] = track
		if is_visible(e.global_position):
			continue
		if phase == Phase.BREATHER and not e.engaged and dist > RETREAT_DESPAWN_M and alive > target:
			_spawner.remove(e)
			alive -= 1
			despawned += 1
			continue
		var stuck: bool = e.engaged and dist > 4.0 and track[1] >= STUCK_S
		var buried := not World.is_free(e.global_position, 0.05)
		if dist > FAR_M or stuck or buried:
			var to := spawn_point(RunState.STREAM_WAVE_RELOCATE)
			if to != Vector3.INF and _fits_kind(to,e.definition):
				e.teleport_to(to)
				_progress[e.serial] = [Vector2(to.x - pp.x, to.z - pp.z).length(), 0.0]
				repositioned += 1
	for serial in _progress.keys():
		if not seen.has(serial):
			_progress.erase(serial)

func _player() -> Node3D:
	return get_tree().get_first_node_in_group("player") as Node3D
