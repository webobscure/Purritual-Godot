class_name Enemy
extends CharacterBody3D
## A hostile. Which kind is an EnemyDefinition, set before it enters the world.
##
## SPAWNING -> NOTICE -> CHASE -> WINDUP -> (DASH ->) RECOVER -> CHASE ...      any -> DEAD
##            RETREAT  (a breather: drifting away from the player, no strikes)
##            HOLDING  (a Tiny Demon running off with a stolen cat)
##            PULLED   (the ritual completed: drawn into the pit, then gone; no reward)
##
## How it attacks is its definition's attack_kind, not its id (Stage C2):
##   melee   a wind-up, then one blow in an arc (Shadow Creature; the Tiny Demon's bite)
##   lunge   a wind-up aimed along a line, then a 3.5 m dash that hits what it meets once
##           (Fast Shadow); the dash stops at obstacles
##   ranged  keeps its distance, needs a clear line, winds up, fires a slow shot at where the
##           player stands (Skeleton Cultist); EnemyProjectiles flies it
## and an enemy that steals_cats (Tiny Demon) chooses, every DECIDE_S and whenever its aim
## is gone, between a loose cat it may take (CatThreats), the cat in the player's arms, and
## the player — in that order — and keeps the choice for at least that long.
## At most MAX_RANGED_AIMING shooters wind up at once, and MAX_LUNGING lunges.
##
## The rules are the 2D build's (src/enemies/EnemyAI.ts): a beat of noticing before it
## commits (DETECT, 320 ms), a chase at chaseSpeed, and a strike that is a wind-up, then a
## single blow, then a cooldown. The blow is one check at the end of the wind-up against
## where the strike was aimed when it began, so it lands at most once and can be stepped
## out of. There is no damage on touch.
##
## Movement is the enemy's, getting hurt and dying are Health's, the reward is the death
## event's (Events.enemy_died), and how it looks is EnemyView's. Nothing here reads an
## animation, and the view never decides anything.
##
## Bodies: an enemy collides with the world only — not with other enemies (they keep apart
## by steering, which is a fraction of the physics cost: tests/enemy_test.gd measures it),
## not with the player (a crowd must not shove the player about), not with cats.

enum State { SPAWNING, IDLE, NOTICE, CHASE, WINDUP, DASH, RECOVER, RETREAT, HOLDING, PULLED, DEAD }
enum Goal { PLAYER, LOOSE_CAT, CARRIED_CAT }

const SPAWN_MS := 380.0
const NOTICE_MS := 320.0                  # [2D] DETECT_DURATION_MS
const KNOCKBACK_PX := 420.0               # [2D] the player's swing shoves at 420 px/s
const KNOCKBACK_DECAY := 0.86             # [2D] combat.knockbackDecay, per 60 Hz frame
const CROWD_CELL := 1.0                   # about the spacing kept (2.2 body radii)
const ACCEL := 30.0
const MAX_RANGED_AIMING := 3
const MAX_LUNGING := 4
const DECIDE_S := 1.4
const GRAB_REACH_M := 0.95
## The Feral view (D13-C4; the Shadow Creature's since D13-C5), loaded when first needed: it
## extends the approved candidate, which itself refers to Enemy.
const PassagePressure := preload("res://scripts/enemy/passage_pressure.gd")
const ROOT_SNARE_SCRIPT := preload("res://scripts/enemy/forest_root_snare.gd")
const ROOTSNARER_VIEW_PATH := "res://scripts/enemy/forest_rootsnarer_view.gd"
const BELL_VIEW_PATH := "res://scripts/enemy/bellringer_view.gd"
const BELL_SUMMON_SCRIPT := preload("res://scripts/enemy/bell_summon.gd")
const FERAL_VIEW_PATH := "res://scripts/enemy/feral_view.gd"
const RuinsGuard := preload("res://scripts/enemy/ruins_guard.gd")
const FAR_FROM_PLAYER_M := 30.0

## Set before the enemy enters the tree; null means a Shadow Creature.
var definition: EnemyDefinition
## Per-instance only: a called Shadow uses ordinary HP and behaviour, but
## emits zero XP without touching the shared registry definition.
var xp_value_override := -1
# Set before enemy_spawned; only native ordinary waves qualify for the one-off relic.
var wave_loot_run := -1
var loot_checked := false
var bell_summon: BELL_SUMMON_SCRIPT
var pressure_denials := 0
var bell_casts := 0
var bell_interruptions := 0
var bell_summons := 0
## Its place in the run's order of enemies (RunState.next_serial); its random numbers
## follow from it, so one enemy's luck is not another's.
var serial: int = -1
## False holds it where it is: no movement, no strikes (the run is lost).
var active: bool = true
## False sends it off in a breather (WaveDirector): it backs away and does not strike
## until it is engaged again.
var engaged: bool = true
## A director-born melee shadow may take one graveyard post per ordinary run.
## Not a new enemy kind: same body, damage, telegraph, health and death reward.
var watch_candidate := false
var watch_post: Dictionary = {}
var watch_alerted := false
var _patrol_end := 0

@onready var health: Health = $Health
@onready var model_root: Node3D = $ModelRoot

var state: State = State.SPAWNING
var _timer: float = 0.0
var _cooldown: float = 0.0
var _rng: RandomNumberGenerator
var _player: Node3D
var _player_health: Health
var _steer_dir := Vector3.ZERO
var _strike_dir := Vector3.FORWARD
var _knockback := Vector3.ZERO
## Ritual Blessings' passing effects (Stage D1), all on game time and all this enemy's own,
## so they end with it: a stun (no moving, no attacking), and a slow (a share of its speed).
var _stun_left: float = 0.0
var _slow_left: float = 0.0
var _slow_mult: float = 1.0
var _view: EnemyView
var _root_snare: Node3D
var _died: bool = false
var _strikes: int = 0
## How the last strike ended: "hit", "blocked" (i-frames), "out_of_reach", "out_of_arc",
## "no_target". For tests and the debug view; nothing reads it to decide anything.
var last_strike: String = ""
var _push := Vector3.ZERO
var _push_frame: int = -1
# Its own physics ticks: what staggers re-planning and the crowd push. Not the engine's frame
# count, which runs on across restarts, so one seed would not replay one run.
var _ticks: int = 0
## Stage C2 behaviour state.
var _ability_rng: RandomNumberGenerator
var _windup_kind: StringName = &""
# One cue request after the first real rendered tick of a committed wind-up.
var _warning_pending_kind: StringName = &""
var _dash_left: float = 0.0
var _dash_hit: bool = false
var goal: Goal = Goal.PLAYER
var _goal_cat: Node3D = null
## D4: only Shadow Creature can acquire this alternate melee target. A strike snapshots
## its recipient at begin; losing a decoy cannot turn that strike into a player hit.
var _decoy: Node3D = null
var _strike_decoy: Node3D = null
var _strike_at_decoy := false
var _attack_run := -1
var _decide_left: float = 0.0
var _held_cat: Node3D = null
var _hold_s: float = 0.0
var _hold_damage: int = 0
var _carry_anchor: Node3D
## Counts, for tests and the balance bots.
var lunges: int = 0
var shots: int = 0
var steals: int = 0
var snatches: int = 0
## Run-wide tallies of what enemies did ("lunges", "lunge_hits", "shots", "steals",
## "snatches"), for the balance bots; reset with reset_totals().
static var totals: Dictionary = {}
static var _aiming: Dictionary = {}       # serial -> true, shooters winding up
static var _lunging: Dictionary = {}      # serial -> true

## Cell -> indices into _crowd_pos / _crowd_ids.
static var _crowd: Dictionary = {}
static var _crowd_pos := PackedVector2Array()
static var _crowd_ids := PackedInt32Array()
static var _crowd_frame: int = -1

func _ready() -> void:
	add_to_group("enemies")
	_attack_run = RunState.run_number
	if definition == null:
		definition = EnemyRegistry.get_enemy(EnemyRegistry.SHADOW_CREATURE)
	if serial < 0:
		serial = RunState.next_serial(&"enemy")
	_rng = RunState.make_rng(RunState.STREAM_ENEMIES, serial)
	# A thief's choices come from the cat-threat stream; everything else's from abilities.
	_ability_rng = RunState.make_rng(RunState.STREAM_CAT_THREATS if definition.steals_cats else RunState.STREAM_ENEMY_ABILITIES, serial)
	health.max_hp = definition.max_hp
	health.hp = definition.max_hp
	health.invulnerable_ms = 0.0
	health.default_impact.connect(AudioManager.play_enemy_impact)
	health.damaged.connect(_on_damaged)
	health.died.connect(_on_died)
	if definition.look.get("shape") == &"bellringer":
		_view = load(BELL_VIEW_PATH).new()
	elif definition.look.get("shape") == &"feral":
		var feral = load(FERAL_VIEW_PATH).new()
		feral.actor = self
		_view = feral
	elif definition.look.get("shape") == &"forest_rootsnarer":
		_view = load(ROOTSNARER_VIEW_PATH).new()
	elif definition.look.get("shape")==&"marsh_lantern":
		_view=load("res://scripts/enemy/marsh_lantern_view.gd").new()
	elif definition.id == &"ruins_sentinel":
		_view = load("res://scripts/enemy/ruins_sentinel_view.gd").new()
		var hull := CapsuleShape3D.new()
		hull.radius = definition.body_radius()
		hull.height = 1.8
		$Collision.shape = hull
		$Collision.position.y = hull.height * .5
		health.damage_modifier = _ruins_guard_damage
		health.damage_mitigated.connect(Callable(_view, &"guard_flash"))
	elif definition.look.get("shape") in [&"slim", &"skeleton", &"imp"]:
		_view = preload("res://scripts/enemy/processional_enemy_view.gd").new()
	else:
		_view = EnemyView.new()
	if definition.attack_kind == &"bell_summon":
		bell_summon = BELL_SUMMON_SCRIPT.new()
	_view.name = "View"
	_view.look = definition.look
	model_root.add_child(_view)
	if definition.attack_kind == &"root_snare":
		_root_snare = ROOT_SNARE_SCRIPT.new()
		_root_snare.name = "RootSnare"
		add_child(_root_snare)
	if definition.steals_cats:
		_carry_anchor = Node3D.new()
		_carry_anchor.name = "CarryAnchor"
		_carry_anchor.position = Vector3(0.0, float(definition.look.get("height", 0.6)) + 0.15, 0.0)
		model_root.add_child(_carry_anchor)
	_decide_left = _ability_rng.randf_range(0.0, DECIDE_S)
	_timer = SPAWN_MS
	# A little individuality in the pursuit, so a pack does not move as one block.
	_cooldown = _rng.randf_range(0.0, definition.attack_cooldown_ms * 0.5)

## However it leaves (freed by a despawn, a clear, a restart), it hands back an aiming or a
## lunging slot it held: a leaked slot would leave the others unable to shoot or lunge.
func _exit_tree() -> void:
	_end_attack()
	_decoy = null

## HEAVY DEVOTION's blast (Stage D1): it stands where it is for `seconds` — a wind-up or a
## dash in flight is called off — and does nothing else to it. A thief keeps its cat.
func stun(seconds: float) -> void:
	if _died or state == State.PULLED or seconds <= 0.0:
		return
	_stun_left = maxf(_stun_left, seconds)
	if is_instance_valid(_root_snare): _root_snare.cancel()
	if state == State.WINDUP or state == State.DASH:
		_end_attack()
		state = State.RECOVER
		_timer = definition.recovery_ms
		_cooldown = maxf(_cooldown, definition.attack_cooldown_ms * 0.5)

## A shove away from `from` at `speed` m/s, decaying like a hit's knockback; its own
## resistance applies.
func shove(from: Vector3, speed: float) -> void:
	if _died or state == State.PULLED:
		return
	var away := global_position - from
	away.y = 0.0
	if away.length_squared() < 1e-4:
		away = Vector3.RIGHT.rotated(Vector3.UP, float(serial))
	_knockback = away.normalized() * speed * (1.0 - definition.knockback_resistance)

## CONSECRATED GROUND (Stage D1): `share` slower for `seconds`. A second slow keeps the
## stronger and the longer; nothing about the enemy changes for good.
func slow(share: float, seconds: float) -> void:
	if _died or state == State.PULLED or seconds <= 0.0:
		return
	if _slow_left <= 0.0:
		_slow_mult = 1.0
	_slow_mult = minf(_slow_mult, 1.0 - share)
	_slow_left = maxf(_slow_left, seconds)

func is_stunned() -> bool:
	return _stun_left > 0.0

func is_slowed() -> bool:
	return _slow_left > 0.0

## Its pace now: the strongest slow on it wins (they never multiply) — a Consecrated slow,
## or WARDING BELL's on a thief with a cat.
func speed_factor() -> float:
	var f := 1.0
	if _slow_left > 0.0:
		f = minf(f, _slow_mult)
	if is_holding() and BlessingRules.level(BlessingRegistry.WARDING_BELL) >= 1:
		f = minf(f, 1.0 - BlessingRules.BELL_SLOW)
	return f

# --- public ---------------------------------------------------------------------------------

func can_take_watch() -> bool:
	return watch_candidate and active and may_be_moved() and health.hp == health.max_hp and not is_stunned() \
		and not is_slowed() and _knockback.length_squared() < .001 and decoy_target() == null and strike_count() == 0

func assign_watch(post: Dictionary) -> void:
	watch_post = post
	watch_candidate = false
	add_to_group("graveyard_sentry")
	var at: Vector2 = post.mid
	teleport_to(Vector3(at.x,0,at.y))
	state = State.IDLE

func _on_watch_lane(at: Vector3) -> bool:
	return WorldLayout.GRAVE_WATCH.covers(watch_post,Vector2(at.x,at.z))

func _patrol_wish(delta: float) -> Vector3:
	var pt: Vector2 = watch_post.patrol[_patrol_end]
	var to := Vector3(pt.x,0,pt.y)-global_position
	to.y = 0.0
	if to.length_squared() < .18*.18:
		_patrol_end = 1-_patrol_end
		_steer_dir = Vector3.ZERO
		return Vector3.ZERO
	return _pursue(to,delta)*definition.move_speed()


func is_dead() -> bool:
	return _died

## 0..1 through the wind-up, for the telegraph; 0 otherwise.
func windup_progress() -> float:
	if state != State.WINDUP:
		return 0.0
	return clampf(1.0 - _timer / _windup_length(), 0.0, 1.0)

func windup_kind() -> StringName:
	return _windup_kind if state == State.WINDUP else &""

func _windup_length() -> float:
	match _windup_kind:
		&"grab":
			return definition.steal_windup_ms
		&"snatch":
			return definition.snatch_windup_ms
	return definition.attack_windup_ms

func is_grabbing() -> bool:
	return state == State.WINDUP and _windup_kind == &"grab"

func is_holding() -> bool:
	return _held_cat != null and is_instance_valid(_held_cat)

func held_cat() -> Node3D:
	return _held_cat if is_holding() else null

## Accepted damage still needed to free the actual cat. A lethal hit also
## releases it; resisted/blocked strikes never count.
func rescue_damage_remaining() -> int:
	if not active or not is_holding() or not health.is_alive(): return 0
	return maxi(0, mini(health.hp, definition.drop_damage - _hold_damage))

func goal_cat() -> Node3D:
	return _goal_cat if _goal_cat != null and is_instance_valid(_goal_cat) else null

func decoy_target() -> Node3D:
	if is_instance_valid(_decoy) and _decoy.is_inside_tree() and not _decoy.is_queued_for_deletion() and _decoy.is_active():
		return _decoy
	return null

## The kind the Spectral Decoy draws: the Shadow Creature.
func falls_for_decoy() -> bool:
	return definition.id == EnemyRegistry.SHADOW_CREATURE

func may_target_decoy() -> bool:
	return falls_for_decoy() and active and engaged and not _died \
		and state in [State.IDLE, State.NOTICE, State.CHASE, State.RECOVER]

func target_decoy(d: Node3D) -> bool:
	if not may_target_decoy() or not is_instance_valid(d) or not d.is_active(): return false
	if not watch_post.is_empty() and not _on_watch_lane(d.global_position): return false
	_decoy = d
	_steer_dir = Vector3.ZERO
	return true

func forget_decoy(d: Node3D) -> void:
	if _decoy == d:
		_decoy = null
		_steer_dir = Vector3.ZERO
	if _strike_decoy == d:
		_strike_decoy = null # Keep _strike_at_decoy: the committed attack misses, not retargets.

func forget_cat_target(cat: Node3D) -> void:
	if _goal_cat != cat:
		return
	_goal_cat = null
	goal = Goal.PLAYER
	_decide_left = 0.0
	if is_grabbing():
		state = State.RECOVER
		if is_instance_valid(_view):
			_view.clear_attack_tell()
		_timer = definition.recovery_ms
		_cooldown = definition.attack_cooldown_ms

## The dash direction it locked when its wind-up began (lunge), for the telegraph.
func aim_dir() -> Vector3:
	return _strike_dir

## Strikes released so far (tests).
func strike_count() -> int:
	return _strikes

func set_active(on: bool) -> void:
	active = on
	if not on:
		if is_instance_valid(_root_snare): _root_snare.cancel()
		if definition!=null and definition.attack_kind==&"marsh_lantern":
			var islands := _marsh_islands()
			if islands!=null: islands.clear_owner(self)
		velocity = Vector3.ZERO
		release_cat()
		if state == State.WINDUP or state == State.DASH:
			_end_attack()
			state = State.RECOVER
			_timer = definition.recovery_ms

func state_name() -> String:
	return State.keys()[state]

func set_engaged(on: bool) -> void:
	engaged = on
	_sync_engagement()

## Reconcile uncommitted pursuit states, even if an upkeep pass repeats the same flag.
## Do not interrupt a committed attack, recovery, stolen-cat escape or terminal state.
## Repeated upkeep in NOTICE/RETREAT does not restart its timer or steering.
func _sync_engagement() -> void:
	if _died or state == State.PULLED:
		return
	if not engaged and (state == State.IDLE or state == State.NOTICE or state == State.CHASE):
		_enter_retreat()
	elif engaged and state == State.RETREAT:
		state = State.NOTICE
		_timer = NOTICE_MS
		_steer_dir = Vector3.ZERO

func _enter_retreat() -> void:
	state = State.RETREAT
	# Don't reuse a formerly forward pursuit vector on the first retreat step.
	_steer_dir = Vector3.ZERO

## Whether the WaveDirector may move or remove it now: not mid-strike, not dying, not
## being drawn into the pit, not still rising out of the ground.
func may_be_moved() -> bool:
	return not _died and not is_holding() and state in [State.IDLE, State.NOTICE, State.CHASE, State.RETREAT]

## Elsewhere at once (the WaveDirector moving a straggler somewhere the camera cannot see).
func teleport_to(at: Vector3) -> void:
	_uncommit_pressure()
	if is_instance_valid(_root_snare): _root_snare.cancel()
	release_cat()
	if is_instance_valid(_view):
		_view.clear_attack_tell()
	global_position = Vector3(at.x, 0.0, at.z)
	velocity = Vector3.ZERO
	_knockback = Vector3.ZERO
	_steer_dir = Vector3.ZERO
	# A relocated breather must remain a breather. An engaged relocation restarts
	# the usual notice, without carrying an old pursuit direction to its new spot.
	if not engaged:
		_enter_retreat()
	else:
		state = State.NOTICE
		_timer = NOTICE_MS

## The ritual is complete: no more chasing or striking; it is drawn along an arc into the
## pit over `seconds`, shrinking, and gone. Not a death — no Events.enemy_died.
func pull_into(at: Vector3, seconds: float) -> void:
	if _died or state == State.PULLED:
		return
	release_cat()
	_end_attack()
	state = State.PULLED
	if definition.attack_kind==&"marsh_lantern":
		var islands := _marsh_islands()
		if islands!=null: islands.clear_owner(self)
	velocity = Vector3.ZERO
	_knockback = Vector3.ZERO
	collision_layer = 0
	collision_mask = 0
	remove_from_group("enemies")
	add_to_group("enemies_leaving")
	_view.calm()
	var from := global_position
	var spin := 1.0 if serial % 2 == 0 else -1.0
	# On game time (physics ticks), like everything else that moves it.
	var tween := create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	tween.tween_method(func(u: float) -> void:
		var e := u * u                                    # slow to start, then sucked in
		var flat := from.lerp(at, e)
		var side := (at - from).cross(Vector3.UP).normalized() * sin(u * PI) * 1.2 * spin
		global_position = flat + side + Vector3.UP * (sin(u * PI) * 1.4 - u * 1.0)
		model_root.rotation.y += 0.35 * spin
		model_root.scale = Vector3.ONE * lerpf(1.0, 0.15, e), 0.0, 1.0, seconds)
	tween.tween_callback(queue_free)

func is_leaving() -> bool:
	return state == State.PULLED

## What it is after right now.
func current_target() -> EnemyDefinition.Target:
	match goal:
		Goal.LOOSE_CAT:
			return EnemyDefinition.Target.LOOSE_CAT
		Goal.CARRIED_CAT:
			return EnemyDefinition.Target.CARRIED_CAT
	return EnemyDefinition.Target.PLAYER

## Lets go of a stolen cat where it stands (death, the ritual, DEFEAT, being moved,
## enough damage, holding too long). Only a real damaging interruption or kill protects
## the released cat against re-theft for its existing tired interval.
func release_cat(why: String = "other") -> void:
	if is_holding():
		_tally("freed_" + why)
		var c := _held_cat
		_held_cat = null
		var ahead := -model_root.global_transform.basis.z
		c.release_from_holder(global_position + Vector3(ahead.x, 0.0, ahead.z) * 0.6, why in ["hit", "killed"])
	_held_cat = null
	_hold_s = 0.0
	_hold_damage = 0
	if definition.steals_cats and is_inside_tree():
		CatThreats.of(get_tree()).release_claim(self)
	_goal_cat = null
	if goal == Goal.LOOSE_CAT:
		goal = Goal.PLAYER

static func reset_totals() -> void:
	totals = {}
	_aiming = {}
	_lunging = {}

static func _tally(key: String) -> void:
	totals[key] = int(totals.get(key, 0)) + 1

## Scene-local world islands are independent of this moving model.
func _marsh_islands(create: bool=false) -> Node3D:
	if not is_inside_tree() or get_tree().current_scene==null: return null
	var manager := get_tree().get_first_node_in_group("marsh_islands") as Node3D
	if manager==null and create:
		manager=load("res://scripts/enemy/marsh_islands.gd").new()
		manager.name="MarshIslands"
		get_tree().current_scene.add_child(manager)
	return manager

func pressure_allows(kind: StringName, at: Vector3 = Vector3.INF) -> bool:
	if PassagePressure.assess(self,kind,at):return true
	pressure_denials += 1
	# Back off only an uncommitted attempt. Never retime an existing tell.
	_cooldown = maxf(_cooldown,140.0)
	return false

func _uncommit_pressure() -> void:
	if is_in_group("passage_commitment"):remove_from_group("passage_commitment")

func _end_attack() -> void:
	_warning_pending_kind = &""
	_uncommit_pressure()
	if is_instance_valid(_root_snare): _root_snare.cancel()
	if definition!=null and definition.attack_kind==&"marsh_lantern":
		var islands := _marsh_islands()
		if is_instance_valid(islands):
			if _died or not active: islands.clear_owner(self)
			else: islands.cancel_warning(self)
	# An interruption (including defeat or stun between physics ticks) must
	# not leave a cosmetic warning behind. The existing attack state is untouched.
	if is_instance_valid(_view):
		_view.clear_attack_tell()
	if bell_summon != null:
		bell_summon.cancel(self)
	_aiming.erase(serial)
	_lunging.erase(serial)
	_dash_left = 0.0
	_strike_decoy = null
	_strike_at_decoy = false

# --- simulation ----------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if _died or state == State.PULLED:
		return
	_ticks += 1
	if not active:
		velocity = Vector3.ZERO
		_view.update(self, delta)
		return
	# A disengaged actor cannot tick an uncommitted chase even if its flag changed
	# during spawning, or a stale state was assigned between upkeep passes.
	_sync_engagement()
	var ms := delta * 1000.0
	_cooldown = maxf(0.0, _cooldown - ms)
	if _slow_left > 0.0:
		_slow_left = maxf(0.0, _slow_left - delta)
		if _slow_left <= 0.0:
			_slow_mult = 1.0
	_find_player()
	var to := Vector3.ZERO
	var dist := INF
	var hunting := _player != null and _player_health != null and _player_health.is_alive()
	if hunting:
		to = _player.global_position - global_position
		to.y = 0.0
		dist = to.length()
	# Most of a crowd has no alternate target; keep that path free of a script call.
	var decoy: Node3D = decoy_target() if _decoy != null else null
	if decoy != null and state != State.WINDUP:
		to = decoy.global_position - global_position
		to.y = 0.0
		dist = to.length()

	var patrolling := false
	if not watch_post.is_empty():
		# A carried cat does not override the local watch. No through-wall
		# sight, global attraction or ranged damage on the pallbearers' road.
		var sensed := decoy if decoy != null else _player
		watch_alerted = hunting and engaged and sensed != null and _on_watch_lane(sensed.global_position) \
			and global_position.distance_squared_to(sensed.global_position) <= pow(definition.detection_radius(),2) \
			and World.segment_clear(global_position,sensed.global_position,.18)
		patrolling = not watch_alerted and state in [State.NOTICE,State.IDLE,State.CHASE,State.RETREAT]
		if patrolling:
			state = State.IDLE
			_decoy = null
	if definition.steals_cats:
		_decide(delta)
	# What it is closing on: the player, or (a cat thief) the loose cat it has claimed.
	var gto := to
	var gdist := dist
	var gc := goal_cat()
	if goal == Goal.LOOSE_CAT and gc != null:
		gto = gc.global_position - global_position
		gto.y = 0.0
		gdist = gto.length()

	var wish := Vector3.ZERO
	var stunned := _stun_left > 0.0
	if stunned:
		_stun_left = maxf(0.0, _stun_left - delta)
	if patrolling and not stunned:
		wish = _patrol_wish(delta)
	match state if not stunned and not patrolling else -1:
		State.SPAWNING:
			_timer -= ms
			if _timer <= 0.0:
				# WaveDirector can disengage a newborn before it has risen. Do not
				# let its normal spawn-to-idle path bypass the breather.
				if engaged:
					state = State.IDLE
				else:
					_enter_retreat()
		State.IDLE:
			if hunting and (definition.pursue_beyond_detection or dist <= definition.detection_radius()):
				state = State.NOTICE
				_timer = NOTICE_MS
		State.NOTICE:
			_timer -= ms
			if not hunting:
				state = State.IDLE
			elif _timer <= 0.0:
				state = State.CHASE
		State.CHASE:
			if not hunting or (not definition.pursue_beyond_detection and dist > definition.detection_radius() * 1.5):
				state = State.IDLE
			else:
				wish = _chase(to, dist, gto, gdist, delta)
		State.WINDUP:
			_timer -= ms
			if _windup_kind == &"grab" and gc != null:
				_strike_dir = gto.normalized() if gdist > 0.01 else _strike_dir
			if _timer <= 0.0:
				_release()
		State.DASH:
			_dash_left -= ms
			wish = _strike_dir * definition.lunge_speed_m
			if not _dash_hit and hunting:
				var reach := definition.lunge_hit_radius_m + Balance.player_radius()
				if dist <= reach:
					_dash_hit = true
					last_strike = "hit" if _player_health.apply_described_damage(definition.damage, self, definition.id, &"lunge", _attack_run) else "blocked"
					_tally("lunge_hits" if last_strike == "hit" else "lunge_blocked")
			if _dash_left <= 0.0 or _hit_a_wall():
				if not _dash_hit:
					last_strike = "missed"
				_end_attack()
				state = State.RECOVER
				_timer = definition.recovery_ms
				_cooldown = definition.attack_cooldown_ms
		State.RECOVER:
			_timer -= ms
			if _timer <= 0.0:
				if not engaged:
					_enter_retreat()
				else:
					state = State.CHASE if hunting else State.IDLE
		State.RETREAT:
			# Backing off for a breather: away from the player, at its wandering pace.
			if hunting and dist > 0.01:
				wish = _pursue(-to, delta) * definition.move_speed() * 1.4
		State.HOLDING:
			wish = _run_off(to, dist, delta)

	wish *= speed_factor()
	# A dash goes where it was aimed: no separation, no steering.
	if state == State.DASH:
		velocity.x = wish.x
		velocity.z = wish.z
		velocity.y = 0.0
		move_and_slide()
		_face(_strike_dir, delta)
		_view.update(self, delta)
		return

	# Kept apart by steering: the push from close neighbours, and when they are in the way
	# (the push runs against where it wants to go) it eases off, so the back of a pack
	# queues behind the front instead of squeezing through it.
	var sep := _separation()
	if wish.length_squared() > 1e-4:
		var against := clampf(-sep.dot(wish.normalized()), 0.0, 1.0)
		wish *= 1.0 - against
	wish += sep * definition.chase_speed() * 1.6
	velocity.x = move_toward(velocity.x, wish.x, ACCEL * delta) + _knockback.x
	velocity.z = move_toward(velocity.z, wish.z, ACCEL * delta) + _knockback.z
	velocity.y = 0.0
	move_and_slide()
	# The knockback rides on top of the steered velocity for the frame it was added.
	velocity.x -= _knockback.x
	velocity.z -= _knockback.z
	_knockback *= pow(KNOCKBACK_DECAY, delta * 60.0)
	if World.distance_to_edge(global_position) < 0.0:
		global_position = World.contain(global_position, 0.5)
	var look := _strike_dir
	if state in [State.CHASE, State.NOTICE]:
		look = gto
	elif patrolling or state in [State.RETREAT, State.HOLDING]:
		look = velocity
	_face(look, delta)
	_view.update(self, delta)
	if _warning_pending_kind != &"": _announce_warning()

## CHASE, by attack kind: close in and start the wind-up when the moment comes.
func _chase(to: Vector3, dist: float, gto: Vector3, gdist: float, delta: float) -> Vector3:
	if definition.steals_cats and goal == Goal.LOOSE_CAT and goal_cat() != null:
		if gdist <= GRAB_REACH_M and _cooldown <= 0.0:
			_begin(&"grab", gto)
			return Vector3.ZERO
		return _pursue(gto, delta) * definition.chase_speed()
	if definition.steals_cats and goal == Goal.CARRIED_CAT:
		if dist <= definition.attack_range() * 1.15 and _cooldown <= 0.0 and _player.has_method("can_be_snatched") and _player.can_be_snatched() and pressure_allows(&"snatch"):
			_begin(&"snatch", to)
			return Vector3.ZERO
		return _pursue(to, delta) * definition.chase_speed()
	match definition.attack_kind:
		&"root_snare":
			if dist <= definition.attack_range() and _cooldown <= 0.0 and is_instance_valid(_root_snare) \
					and _root_snare.try_mark(self,_player,definition.attack_range(),_attack_run):
				_begin(&"root_snare",to)
				return Vector3.ZERO
			if _cooldown>0.0 and dist<definition.attack_range()*.78:return Vector3.ZERO
			return _pursue(to,delta)*definition.chase_speed()
		&"marsh_lantern":
			# The spirit seeds its own path, not an unavoidable spot under the
			# player. A rim/obstacle/other island rejects the cast.
			if dist<=definition.attack_range() and _cooldown<=0.0 and World.segment_clear(global_position,_player.global_position,.18):
				var islands := _marsh_islands(true)
				if islands!=null and islands.reserve(self):
					_begin(&"marsh_lantern",to)
					return Vector3.ZERO
			# While the previous embers burn, drift to a genuinely different
			# patch of free ground. The annulus and shared cap are authoritative.
			var drift := Vector3(-to.z,0,to.x).normalized()*(1.0 if serial%2==0 else -1.0)
			var heading: Vector3=to.normalized() if dist>definition.attack_range() else (drift+to.normalized()*(.40 if dist>3 else -.6)).normalized()
			return _pursue(heading,delta)*definition.chase_speed()
		&"bell_summon":
			if dist >= 2.5 and dist <= definition.preferred_range() and _cooldown <= 0.0 \
					and World.segment_clear(global_position,_player.global_position,.18) and bell_summon.start(self):
				bell_casts += 1
				_begin(&"bell_summon",to)
				return Vector3.ZERO
			# A full roster, active echo or obstructed casting lane still leaves
			# this actor a normal melee attacker, not a harmless stationary prop.
			# The original melee path below shares cooldown and collision.
		&"lunge":
			if dist <= definition.lunge_trigger_m and _cooldown <= 0.0 and _lunging.size() < MAX_LUNGING and pressure_allows(&"lunge"):
				_lunging[serial] = true
				_begin(&"lunge", to)
				return Vector3.ZERO
			return _pursue(to, delta) * definition.chase_speed()
		&"ranged":
			var keep := definition.preferred_range()
			var clear := World.segment_clear(global_position, _player.global_position, definition.projectile_radius_m)
			if dist <= keep + 1.5 and dist >= keep - 2.5 and clear and _cooldown <= 0.0 \
					and _aiming.size() < MAX_RANGED_AIMING and EnemyProjectiles.of(get_tree()).has_room() and pressure_allows(&"ranged"):
				_aiming[serial] = true
				_begin(&"ranged", to)
				return Vector3.ZERO
			if dist > keep + 0.5 or not clear:
				# Closer, or round to where the line is clear.
				var side := Vector3(-to.z, 0.0, to.x).normalized() * (1.0 if serial % 2 == 0 else -1.0)
				var want := to.normalized() if dist > keep + 0.5 else side
				return _pursue(want, delta) * definition.chase_speed()
			if dist < keep - 2.0:
				return _pursue(-to, delta) * definition.chase_speed() * 0.8
			return Vector3.ZERO
	# melee
	if definition.id == &"ruins_sentinel" and not World.segment_clear(global_position, _player.global_position, .12):
		return _pursue(to, delta) * definition.chase_speed()
	if dist <= definition.attack_range() and _cooldown <= 0.0:
		# The Sentinel must visibly turn its plate into position before striking.
		# Once it commits, the attack and its shield hold this same bearing.
		if definition.id == &"ruins_sentinel" and to.length_squared() > .0001 \
				and (-model_root.global_transform.basis.z).dot(to.normalized()) < .97:
			return Vector3.ZERO
		if not pressure_allows(&"melee"):return Vector3.ZERO
		_begin(&"melee", to)
		return Vector3.ZERO
	if dist <= definition.attack_range() * 0.9:
		# In reach and cooling down: hold its ground rather than push into the player, so a
		# pack rings the player instead of piling onto one spot.
		return Vector3.ZERO
	return _pursue(to, delta) * definition.chase_speed()

## Whether the last move ran into something upright (a trunk, a stone, the edge) — not
## the ground it slides along.
func _hit_a_wall() -> bool:
	for i in get_slide_collision_count():
		if absf(get_slide_collision(i).get_normal().y) < 0.5:
			return true
	return false

func _begin(kind: StringName, toward: Vector3) -> void:
	if kind not in [&"grab",&"marsh_lantern",&"bell_summon"] and not is_in_group("passage_commitment"):
		add_to_group("passage_commitment")
	_strike_decoy = decoy_target() if _decoy != null and falls_for_decoy() and kind == &"melee" else null
	_strike_at_decoy = _strike_decoy != null
	_windup_kind = kind
	_warning_pending_kind = kind
	state = State.WINDUP
	_timer = _windup_length()
	_strike_dir = toward.normalized() if toward.length_squared() > 1e-4 else -model_root.global_transform.basis.z
	if definition.id == &"ruins_sentinel":
		model_root.rotation.y = atan2(-_strike_dir.x,-_strike_dir.z)

## Sound observes the same actual commitment as the visual. A grey decoy
## sector is intentionally NOT a player-danger cue. Off-screen sources and
## cancelled, rejected or not-yet-drawn marks do not produce a late sound.
func _announce_warning() -> void:
	var kind := _warning_pending_kind
	# A ranged orb first swells on the next physics tick. Do not claim its
	# idle orb is a warning; wait exactly until the real visible charge.
	if kind==&"ranged" and state==State.WINDUP and windup_progress()<=0.0: return
	_warning_pending_kind = &""
	if not active or is_stunned() or state != State.WINDUP or windup_kind() != kind \
			or _attack_run != RunState.run_number or not is_visible_in_tree() or _strike_at_decoy:
		return
	var camera := get_viewport().get_camera_3d()
	if camera == null or not camera.is_position_in_frustum(global_position+Vector3.UP*.5): return
	var key := ""
	match kind:
		&"root_snare":
			if is_instance_valid(_root_snare) and _root_snare.armed and _root_snare.warning.is_visible_in_tree(): key="warn_root"
		&"marsh_lantern":
			var islands := _marsh_islands()
			if is_instance_valid(islands) and islands.warning_visible(self): key="warn_marsh"
		_:
			if not is_instance_valid(_view) or not _view.warning_visible(kind): return
			match kind:
				&"melee":key="warn_swipe"
				&"lunge":key="warn_lunge"
				&"ranged":key="warn_bolt"
				&"grab",&"snatch":key="warn_cat"
				&"bell_summon":key="warn_bell"
	if not key.is_empty(): AudioManager.play_warning(key,self)

## The end of the wind-up.
func _release() -> void:
	_warning_pending_kind = &""
	if _windup_kind!=&"lunge":_uncommit_pressure()
	# The warning describes windup, not the recovery or other release effects.
	# Clear before callbacks that may synchronously end the run.
	if is_instance_valid(_view):
		_view.clear_attack_tell()
	match _windup_kind:
		&"root_snare":
			_strikes+=1
			last_strike = _root_snare.release(self,_player,_player_health,definition.damage,definition.id,_attack_run) if is_instance_valid(_root_snare) else "no_mark"
		&"marsh_lantern":
			var islands := _marsh_islands()
			if islands!=null and islands.activate(self):
				_strikes+=1
				_tally("marsh_islands")
		&"bell_summon":
			_strikes += 1
			if bell_summon != null and bell_summon.release(self):
				bell_summons += 1
				_tally("bell_summons")
			# enemy_spawned listeners run synchronously. A lethal hit, defeat
			# or ritual pull during that signal owns the final state.
			if _died or not active or state == State.PULLED:
				return
		&"lunge":
			lunges += 1
			_tally("lunges")
			_strikes += 1
			state = State.DASH
			_dash_left = definition.lunge_ms
			_dash_hit = false
			return
		&"ranged":
			_aiming.erase(serial)
			_strikes += 1
			if _player != null and _player_health != null and _player_health.is_alive():
				var at := _player.global_position - global_position
				if EnemyProjectiles.of(get_tree()).fire(global_position + _strike_dir * 0.4, at, definition.projectile_speed(),
						definition.projectile_life_s, definition.projectile_radius_m, definition.damage, self, definition.id, _attack_run):
					shots += 1
					_tally("shots")
		&"grab":
			var c := goal_cat()
			var threats := CatThreats.of(get_tree())
			if c != null and c.global_position.distance_to(global_position) <= GRAB_REACH_M * 1.5 \
					and threats.claimant_of(c) == self and threats.may_steal(c, definition.steal_max_rarity) \
					and threats.stolen_count() < CatThreats.MAX_STOLEN and c.steal_by(self, _carry_anchor):
				_held_cat = c
				_hold_s = 0.0
				_hold_damage = 0
				steals += 1
				_tally("steals")
				state = State.HOLDING
				return
		&"snatch":
			if _player != null and _player.has_method("knock_cat_loose") and _player.global_position.distance_to(global_position) \
					<= definition.attack_range() * definition.strike_reach_share + Balance.player_radius():
				if _player.knock_cat_loose(self):
					snatches += 1
					_tally("snatches")
			_strikes += 1
			_decide_left = 0.0
		_:
			_strike()
	state = State.RECOVER
	_timer = definition.recovery_ms
	_cooldown = definition.attack_cooldown_ms
	_strike_decoy = null
	_strike_at_decoy = false

## A thief's choice, re-made every DECIDE_S (or when what it was after is gone): a loose cat
## it may take, then the cat in the player's arms, then the player.
func _decide(delta: float) -> void:
	if is_holding() or state in [State.WINDUP, State.DASH, State.PULLED]:
		return
	_decide_left -= delta
	var threats := CatThreats.of(get_tree())
	var gc := goal_cat()
	var lost := goal == Goal.LOOSE_CAT and (gc == null or not threats.may_steal(gc, definition.steal_max_rarity) or threats.claimant_of(gc) != self)
	lost = lost or (goal == Goal.CARRIED_CAT and (_player == null or not _player.has_method("is_carrying") or not _player.is_carrying()))
	if _decide_left > 0.0 and not lost:
		return
	_decide_left = DECIDE_S * _ability_rng.randf_range(0.85, 1.15)
	# A cat it has claimed and can still take stays its aim: the choice holds until it is gone.
	if goal == Goal.LOOSE_CAT and not lost:
		return
	var c := threats.claim_nearest(self, global_position, definition.steal_search(), definition.steal_max_rarity)
	if c != null:
		goal = Goal.LOOSE_CAT
		_goal_cat = c
		return
	threats.release_claim(self)
	_goal_cat = null
	if _player != null and _player.has_method("can_be_snatched") and _player.can_be_snatched():
		goal = Goal.CARRIED_CAT
	else:
		goal = Goal.PLAYER

## How long it keeps a stolen cat: its own hold_max_s, or WARDING BELL II's 6 s.
func hold_limit() -> float:
	if BlessingRules.level(BlessingRegistry.WARDING_BELL) >= 2:
		return minf(definition.hold_max_s, BlessingRules.BELL_HOLD_S)
	return definition.hold_max_s

## HOLDING: off with the cat, away from the pit and the player, slowed by it; it gives up
## after hold_max_s or when the player is far behind.
func _run_off(to: Vector3, dist: float, delta: float) -> Vector3:
	_hold_s += delta
	if not is_holding() or _hold_s >= hold_limit() or dist > FAR_FROM_PLAYER_M:
		release_cat("gave_up")
		state = State.RECOVER
		_timer = definition.recovery_ms
		_cooldown = definition.attack_cooldown_ms
		return Vector3.ZERO
	var pit := get_tree().get_first_node_in_group("ritual_pit") as Node3D
	var away := -to.normalized() if dist > 0.01 else Vector3.RIGHT
	if pit != null:
		var from_pit := global_position - pit.global_position
		from_pit.y = 0.0
		if from_pit.length_squared() > 1e-4:
			away = (away + from_pit.normalized()).normalized()
	return _pursue(away, delta) * definition.chase_speed() * definition.carry_speed_share

func _find_player() -> void:
	if _player != null and is_instance_valid(_player):
		return
	_player = get_tree().get_first_node_in_group("player") as Node3D
	_player_health = _player.get_node_or_null("Health") as Health if _player != null else null

## Toward the player, round whatever is in the way. Re-planned every few frames, staggered
## by serial, which is most of what keeps a hundred of them cheap.
func _pursue(to: Vector3, _delta: float) -> Vector3:
	var every := maxi(1, definition.steer_every_frames)
	if _steer_dir == Vector3.ZERO or (_ticks + serial) % every == 0:
		_steer_dir = World.steer(global_position, to, definition.body_radius(), 1.8)
	return _steer_dir

## The blow: once, at the end of the wind-up, on a player still within reach and inside
## the arc it was aimed along. Health's i-frames decide whether it hurts.
func _strike() -> void:
	_strikes += 1
	if _strike_at_decoy:
		_strike_spectral_decoy()
		return
	if _player == null or _player_health == null or not _player_health.is_alive():
		last_strike = "no_target"
		return
	var to := _player.global_position - global_position
	to.y = 0.0
	var reach := definition.attack_range() * definition.strike_reach_share + Balance.player_radius()
	if to.length() > reach:
		last_strike = "out_of_reach"
		return
	if to.length() > 0.05 and _strike_dir.angle_to(to.normalized()) > deg_to_rad(definition.strike_arc_deg) * 0.5:
		last_strike = "out_of_arc"
		return
	if definition.id == &"ruins_sentinel" and not World.segment_clear(global_position, _player.global_position, .12):
		last_strike = "obstructed"
		return
	last_strike = "hit" if _player_health.apply_described_damage(definition.damage, self, definition.id, &"melee", _attack_run) else "blocked"

func _strike_spectral_decoy() -> void:
	if not is_instance_valid(_strike_decoy) or not _strike_decoy.is_inside_tree() or not _strike_decoy.is_active():
		last_strike = "no_target"
		return
	var to := _strike_decoy.global_position - global_position
	to.y = 0.0
	var reach := definition.attack_range() * definition.strike_reach_share + Balance.DECOY_BODY_RADIUS_M
	if to.length() > reach:
		last_strike = "out_of_reach"
		return
	if to.length() > 0.05 and _strike_dir.angle_to(to.normalized()) > deg_to_rad(definition.strike_arc_deg) * 0.5:
		last_strike = "out_of_arc"
		return
	last_strike = "decoy_hit" if _strike_decoy.receive_hit(self) else "no_target"

## Keeps a pack from stacking into one body without the physics cost of real collisions:
## a coarse grid of everyone's ground position, built once per physics frame, and a push
## away from close neighbours. Positions are copied into the grid as plain numbers, so the
## inner loop never asks a node for its transform; each enemy recomputes its push every
## other frame (staggered by serial) and reuses it in between.
func _separation() -> Vector3:
	if (_ticks + serial) % 2 == 1 and _push_frame >= 0:
		return _push
	_push_frame = _ticks
	_build_crowd()
	var here := Vector2(global_position.x, global_position.z)
	var me := Vector2i(floori(here.x / CROWD_CELL), floori(here.y / CROWD_CELL))
	var push := Vector2.ZERO
	var spacing := definition.body_radius() * 2.2
	var spacing_sq := spacing * spacing
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var key := me + Vector2i(dx, dz)
			if not _crowd.has(key):
				continue
			for i: int in _crowd[key]:
				var other: int = _crowd_ids[i]
				if other == serial:
					continue
				var away := here - _crowd_pos[i]
				var d_sq := away.length_squared()
				if d_sq >= spacing_sq:
					continue
				var d := sqrt(d_sq)
				if d < 0.001:
					# Exactly on top of each other: split along one axis, chosen by the
					# lower serial, in opposite directions.
					var lo := mini(serial, other)
					away = Vector2.RIGHT.rotated(float(lo) * 2.4) * (1.0 if serial > other else -1.0)
					d = 0.001
				else:
					away /= d
				push += away * (1.0 - d / spacing)
	push = push.limit_length(1.0)
	_push = Vector3(push.x, 0.0, push.y)
	return _push

static func _build_crowd_from(tree: SceneTree) -> void:
	_crowd.clear()
	_crowd_pos.clear()
	_crowd_ids.clear()
	for e in tree.get_nodes_in_group("enemies"):
		var en := e as Enemy
		if en == null or en._died:
			continue
		var p := en.global_position
		var key := Vector2i(floori(p.x / CROWD_CELL), floori(p.z / CROWD_CELL))
		if not _crowd.has(key):
			_crowd[key] = []
		_crowd[key].append(_crowd_pos.size())
		_crowd_pos.append(Vector2(p.x, p.z))
		_crowd_ids.append(en.serial)

func _build_crowd() -> void:
	var frame := Engine.get_physics_frames()
	if frame != _crowd_frame:
		_crowd_frame = frame
		_build_crowd_from(get_tree())

func _face(dir: Vector3, delta: float) -> void:
	if dir.length_squared() < 1e-4:
		return
	var yaw := atan2(-dir.x, -dir.z)
	if definition.id == &"ruins_sentinel":
		if is_stunned(): return
		if state in [State.WINDUP, State.RECOVER]:
			# _begin aligns once within 14°, then retains the actual strike aim.
			return
		model_root.rotation.y = rotate_toward(model_root.rotation.y, yaw, RuinsGuard.TURN_SPEED * delta)
		return
	model_root.rotation.y = lerp_angle(model_root.rotation.y, yaw, 10.0 * delta)

func _ruins_guard_damage(amount: int, origin: Vector3) -> int:
	return RuinsGuard.resolve(amount, global_position, -model_root.global_transform.basis.z, origin)

# --- getting hurt -----------------------------------------------------------------------------

func _on_damaged(amount: int, _remaining: int, source: Node) -> void:
	# Health.damaged only runs for a real accepted hit, never a rejected
	# i-frame, zero damage or already dead actor.
	if state == State.WINDUP and _windup_kind == &"bell_summon" and bell_summon != null and bell_summon.pending >= 0:
		bell_interruptions += 1
		_end_attack()
		state = State.RECOVER
		_timer = definition.recovery_ms
		_cooldown = definition.attack_cooldown_ms
	Events.enemy_hit_number.emit(self, amount)
	# A thief's grab or swipe is broken by any hit; a held cat is let go after enough.
	if state == State.WINDUP and _windup_kind in [&"grab", &"snatch"]:
		_uncommit_pressure()
		state = State.RECOVER
		if is_instance_valid(_view):
			_view.clear_attack_tell()
		_timer = definition.recovery_ms
		_cooldown = definition.attack_cooldown_ms * 0.5
	if is_holding():
		_hold_damage += amount
		if _hold_damage >= definition.drop_damage:
			release_cat("hit")
			state = State.RECOVER
			_timer = definition.recovery_ms
			_cooldown = definition.attack_cooldown_ms
	if Balance.HIT_STOP_ENEMY_HIT_MS > 0.0:
		Events.hit_stop_minor.emit(Balance.HIT_STOP_ENEMY_HIT_MS)
	if source is Node3D:
		var away := global_position - (source as Node3D).global_position
		away.y = 0.0
		if away.length_squared() > 1e-4:
			_knockback = away.normalized() * Scale.px(KNOCKBACK_PX) * (1.0 - definition.knockback_resistance)
	_view.flash()

## Dead the instant HP reaches 0: no more movement, strikes or collisions, and the reward
## announced exactly once. Only the view outlives this, for its fade.
func _on_died() -> void:
	if _died:
		return
	_died = true
	release_cat("killed")
	_end_attack()
	state = State.DEAD
	velocity = Vector3.ZERO
	_knockback = Vector3.ZERO
	collision_layer = 0
	collision_mask = 0
	remove_from_group("enemies")
	Events.hit_stop_minor.emit(Balance.HIT_STOP_ENEMY_KILL_MS)
	Events.enemy_died.emit(self, xp_value_override if xp_value_override >= 0 else definition.xp_value)
	_view.die()
	var fx := get_tree().get_first_node_in_group("effects")
	if fx != null and fx.has_method("puff"):
		fx.puff(global_position + Vector3.UP * 0.5, definition.look.get("accent", Color.MEDIUM_PURPLE))
	var tween := create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	tween.tween_interval(EnemyView.DEATH_S)
	tween.tween_callback(queue_free)
