extends Node
const HARMONY_WINDOW := 5
const HARMONY_SPECIES := 3
const HARMONY_MANUAL := 2
const DECOY_PLAYER_RADIUS_M := 4.0
const DECOY_PLACEMENT_RADIUS_M := 6.0
const DECOY_SEARCH_RADIUS_M := 6.0
const DECOY_SECONDS := 3.0
const DECOY_MAX_TARGETS := 2
const DECOY_BODY_RADIUS_M := 0.45
const DECOY_FALLBACK_RADIUS_M := 2.0
const DECOY_SEARCH_INTERVAL_S := 0.1
## Spectral Leash (D2): independent of the existing RUN/SLICE balance.
const LEASH_INITIAL_CHARGES := 1
const LEASH_MAX_CHARGES := 2
const LEASH_RECHARGE_OFFERINGS := 2
const LEASH_COOLDOWN_S := 6.0
const LEASH_WINDUP_S := 0.35
const LEASH_RANGE_M := 6.0
const LEASH_FAT_RANGE_M := 3.0
const LEASH_GHOST_RANGE_M := 4.0
const LEASH_SPEED_M := 12.0
const LEASH_FAT_SPEED_M := 8.0
## D3 levels are absolute multipliers of D2's bases, never cumulative applications.
const LEASH_REACH_LEVELS: Array[float] = [1.0, 1.5, 2.0]
const LEASH_CAPACITY_LEVELS: Array[int] = [2, 3, 4]
const LEASH_CURRENT_LEVELS: Array[float] = [1.0, 1.35, 1.7]
## Balance numbers lifted verbatim from the Phaser build's src/core/GameConfig.ts and
## src/bosses/BossRegistry.ts, converted to metres by Scale.
##
## They are copied, not imported: the prototype must not couple to the production project.
## Each value carries the 2D original next to it so drift is visible in review.

# --- player (GameConfig.player) -------------------------------------------------------
const PLAYER_MAX_HP: int = 10                 # 10
const PLAYER_SPEED_PX: float = 300.0          # 300 px/s
const PLAYER_RADIUS_PX: float = 20.0          # 20 px
const PLAYER_IFRAMES_MS: float = 750.0        # 750 ms
const PLAYER_ACCEL: float = 55.0              # 3D only: reaching top speed in ~0.11 s
const PLAYER_DECEL: float = 70.0
const PLAYER_TURN_SPEED: float = 16.0         # rad/s toward movement direction
const PLAYER_ATTACK_DAMAGE: int = 12          # attackDamage 12
const PLAYER_ATTACK_SPEED: float = 2.2        # attackSpeed 2.2 per second
const PLAYER_ATTACK_RANGE_PX: float = 96.0    # attackRange 96 px
# An ordinary HUNT enemy can leave one run-only sidegrade. More damage per
# opening, a narrower (not longer) sweep and a slower recovery at every build.
const KATANA_DROP_DENOMINATOR := 2000
const KATANA_TAKE_RADIUS_M := 1.5
const KATANA_DAMAGE_MULT := 1.75
const KATANA_COOLDOWN_MULT := 1.60
const KATANA_WINDUP_MS := 130.0
const KATANA_ARC_DEG := 92.0
const PLAYER_ATTACK_ARC_DEG: float = 110.0    # attackArcDegrees 110

# --- manual ritual magic (D15-B): independent of the basic attack and upgrades --------
const RITUAL_CAST_DAMAGE: int = 16
const RITUAL_CAST_REACH_M: float = 5.0
const RITUAL_CAST_HALF_ANGLE_DEG: float = 27.0
const RITUAL_CAST_COOLDOWN_S: float = 2.4
const RITUAL_CAST_WINDUP_S: float = 0.18

# D17 — RUN-only magical armaments. Grave Seal rewards actual escape routes;
# Oathfang rewards a deliberate ritual → dagger combo on the same living foe.
const GRAVE_SEAL_MIN_DASH_M := 0.9
const GRAVE_SEAL_ARM_S := 0.20
const GRAVE_SEAL_LEVELS := [
	{}, {"damage": 10, "boss_damage": 8, "radius": 0.80, "life": 3.0, "period": 2.2, "cap": 2},
	{"damage": 12, "boss_damage": 9, "radius": 0.80, "life": 3.0, "period": 2.2, "cap": 2},
	{"damage": 12, "boss_damage": 9, "radius": 1.05, "life": 4.0, "period": 2.2, "cap": 3},
	{"damage": 12, "boss_damage": 9, "radius": 1.05, "life": 4.0, "period": 1.8, "cap": 3},
	{"damage": 16, "boss_damage": 12, "radius": 1.05, "life": 4.0, "period": 1.8, "cap": 3},
]
const OATHFANG_LEVELS := [
	{}, {"bonus": 10, "window": 2.0}, {"bonus": 13, "window": 2.0},
	{"bonus": 13, "window": 3.0}, {"bonus": 16, "window": 3.0},
	{"bonus": 20, "window": 3.0},
]

# 041/046 — Lunar Sickle. All card numbers are derived from these rank tables.
const LUNAR_SICKLE_REACH_M := 7.0
const LUNAR_SICKLE_SPEED_OUT := 11.0
const LUNAR_SICKLE_SPEED_HOME := 14.0
const LUNAR_SICKLE_RADIUS_M := 0.42
const LUNAR_SICKLE_LIFE_S := 1.8
const LUNAR_SICKLE_LEVELS := [
	{}, {"damage": 8, "boss_damage": 6, "reach": LUNAR_SICKLE_REACH_M},
	{"damage": 10, "boss_damage": 7, "reach": 7.0},
	{"damage": 10, "boss_damage": 7, "reach": 8.0},
	{"damage": 12, "boss_damage": 9, "reach": 8.0},
	{"damage": 14, "boss_damage": 10, "reach": 9.0},
]

# 042/046 — Pilgrim's Censer: walking only, finite one-contact marks.
const CENSER_STEP_M := 1.0
const CENSER_RADIUS_M := 0.85
const CENSER_LIFE_S := 1.4
const CENSER_CAP := 5
const CENSER_DAMAGE := 7
const CENSER_BOSS_DAMAGE := 4
const CENSER_REHIT_S := 0.7
const CENSER_LEVELS := [
	{}, {"damage": CENSER_DAMAGE, "boss_damage": CENSER_BOSS_DAMAGE, "life": CENSER_LIFE_S, "radius": CENSER_RADIUS_M},
	{"damage": 9, "boss_damage": 5, "life": 1.4, "radius": 0.85},
	{"damage": 9, "boss_damage": 5, "life": 1.8, "radius": 0.85},
	{"damage": 9, "boss_damage": 5, "life": 1.8, "radius": 1.0},
	{"damage": 12, "boss_damage": 7, "life": 1.8, "radius": 1.0},
]

# 043 — a committed dagger swing spends its quiet interval, even on a miss.
const VOW_BELL_QUIET_S := 1.4
const VOW_BELL_BONUS := 10
const VOW_BELL_LEVELS := [
	{}, {"quiet_s": VOW_BELL_QUIET_S, "bonus": VOW_BELL_BONUS},
	{"quiet_s": 1.4, "bonus": 13},
	{"quiet_s": 1.2, "bonus": 13},
	{"quiet_s": 1.2, "bonus": 16},
	{"quiet_s": 1.1, "bonus": 20},
]

# --- ordinary cat (GameConfig.cats) ---------------------------------------------------
const CAT_RADIUS_PX: float = 16.0             # 16 px
const CAT_DETECTION_PX: float = 215.0         # baseDetectionRadius 215 px
const CAT_WANDER_SPEED_PX: float = 78.0       # 3D only: an unhurried amble
const CAT_FLEE_SPEED_PX: float = 330.0        # slightly above the player, as in 2D
const CAT_FLEE_STAMINA_MS: float = 3200.0     # fleeStaminaMs 3200
const CAT_TIRED_MS: float = 1900.0            # tiredMs 1900
const CAT_TIRED_MULTIPLIER: float = 0.45      # tiredFleeMultiplier 0.45
const CAT_FLEE_MEMORY_MS: float = 2600.0      # fleeMemoryMs 2600

# 051 — Orange Cat's own short running rhythm; original species stats unchanged.
const ORANGE_BURST_WAIT_S := Vector2(0.7, 1.2)
const ORANGE_BURST_S := 0.34
const ORANGE_BURST_SPEED_MULTIPLIER := 1.38
const ORANGE_REST_S := 1.15

# --- THE GREAT ONE (BossRegistry + GameConfig.finalBoss) ------------------------------
# Weapon impulses in m/s, applied once by Player on accepted damage.
const HAMMER_PUSH := 12.0
const SCEPTRE_PUSH := 8.0
const SCEPTRE_PULL := 9.0
const LANCE_PUSH := 10.5
const KATANA_PUSH := 7.5
const VOLLEY_PUSH := 5.0
const PIERCING_VOLLEY_PUSH := 9.0

const BOSS_MAX_HP: int = 4000                 # GameConfig.boss.maxHp
const BOSS_BODY_RADIUS_PX: float = 150.0      # bodyRadius 150 px
const BOSS_CONTACT_DAMAGE: int = 1            # contactDamage 1
const BOSS_SCALE_UNITS: float = 6.5           # finalBoss.scaleUnits, player = 1

# --- Experimental Veiled Oracle (Sphynx): opt-in boss roster trial only ---
const ORACLE_HP := 3600
const ORACLE_RADIUS := 2.3
const ORACLE_HEIGHT := 4.4
const ORACLE_PREFERRED := 3.45
const ORACLE_CHASE_AT := 4.15  # within baseline dagger radius + reach; no idle dead band
const ORACLE_DAMAGE := 1
const ORACLE_INNER_RADIUS := 4.1
const ORACLE_OUTER_RADIUS := 6.6
const ORACLE_ACTIVE_S := 0.16
const ORACLE_PHASES: Array[Dictionary] = [
	{"name": "THE VEILED ORACLE", "hp_fraction": 1.0, "speed": 2.1, "interval": 2.30,
		"inner_windup": 1.10, "outer_windup": 0.95, "recovery": 0.65, "aura": Color(0.90, 0.67, 0.35)},
	{"name": "THE SACRED SEALS", "hp_fraction": 0.65, "speed": 2.7, "interval": 1.95,
		"inner_windup": 1.05, "outer_windup": 0.82, "recovery": 0.60, "aura": Color(0.91, 0.44, 0.28)},
	{"name": "THE LAST OMEN", "hp_fraction": 0.30, "speed": 3.3, "interval": 1.60,
		"inner_windup": 1.00, "outer_windup": 0.72, "recovery": 0.55, "aura": Color(0.78, 0.49, 1.0)},
]

# Briar Regent: telegraphed lane is the sweep of the *front paw*, not the whole torso.
const BRIAR_HP := 3200
const BRIAR_RADIUS := 2.55
const BRIAR_HEIGHT := 4.35
const BRIAR_DAMAGE := 1
const BRIAR_PREFERRED := 3.65
const BRIAR_CHASE_AT := 4.35
const BRIAR_CHARGE_M := 7.0
const BRIAR_PAW_OFFSET := 1.10
const BRIAR_LANE_RADIUS := 1.35
const BRIAR_PHASES: Array[Dictionary] = [
	{"name": "THE BRIAR REGENT", "hp_fraction": 1.0, "speed": 2.15, "interval": 1.65,
		"windup": 1.10, "charge_speed": 10.0, "recovery": 1.25, "aura": Color(0.94, 0.59, 0.29)},
	{"name": "THORNBOUND", "hp_fraction": 0.65, "speed": 2.65, "interval": 1.45,
		"windup": 1.03, "charge_speed": 11.5, "recovery": 1.18, "aura": Color(0.96, 0.44, 0.28)},
	{"name": "CROWN OF THORNS", "hp_fraction": 0.30, "speed": 3.05, "interval": 1.25,
		"windup": 0.98, "charge_speed": 13.0, "recovery": 1.10, "aura": Color(0.88, 0.38, 0.49)},
]

# 062 staged Bengal Huntress: actual grounded body, fixed disc and one
# touchdown. The long tail is presentation, not an extra damage collider.
const BENGAL_HP := 3400
const BENGAL_RADIUS := 1.85
const BENGAL_HEIGHT := 2.8
const BENGAL_DAMAGE := 1
const BENGAL_PREFERRED := 3.25
const BENGAL_CHASE_AT := 3.70
const BENGAL_MAX_JUMP := 6.0
const BENGAL_LANDING_RADIUS := 2.30
const BENGAL_PHASES: Array[Dictionary] = [
	{"name": "THE BENGAL HUNTRESS", "hp_fraction": 1.0, "speed": 2.45, "interval": 1.70,
		"windup": 0.96, "flight": 0.52, "peak": 1.55, "recovery": 1.15,
		"aura": Color(0.96, 0.64, 0.35)},
	{"name": "THE SECOND POUNCE", "hp_fraction": 0.55, "speed": 2.55, "interval": 1.80,
		"windup": 0.96, "flight": 0.52, "peak": 1.55, "recovery": 1.15,
		"aura": Color(0.30, 0.82, 0.86), "counter": true},
]
## A second, separate legal commit after the full primary recovery, never a
## second hit from the same animation. Its radius is still larger than the body.
const BENGAL_COUNTER := {"windup": 1.10, "flight": 0.60, "peak": 2.00, "recovery": 1.45,
	"radius": 2.05, "aura": Color(0.26, 0.89, 0.96)}

# Lunar Guardian (trial-only 066/067). The released first-phase wide profile
# remains exact; the new rhythm selects and freezes a separate narrow profile.
const LUNAR_GUARDIAN_HP := 3400
const LUNAR_GUARDIAN_RADIUS := 2.10
const LUNAR_GUARDIAN_HEIGHT := 3.65
const LUNAR_GUARDIAN_PREFERRED := 3.25
const LUNAR_GUARDIAN_CHASE_AT := 3.65
# The movement standoff is not an attack lockout. Basic contact and even
# maximum legal Wide Swing reach (2.10 + 1.92*1.48 = 4.9416 m) can threaten
# the Guardian while it chases. Commit in this range using the SAME wave.
const LUNAR_GUARDIAN_COMMIT_AT := 5.10
const LUNAR_GUARDIAN_DAMAGE := 1
const LUNAR_GUARDIAN_SPEED := 2.2
const LUNAR_GUARDIAN_AURA := Color(.48,.79,.96)
const LUNAR_GUARDIAN_WAVE := {"kind": &"wide", "start": 2.35, "thickness": .85,
	"limit": 9.0, "speed": 5.2, "gap_half": deg_to_rad(43.0),
	"windup": 1.20, "recovery": .90, "interval": 2.0}
const LUNAR_GUARDIAN_RHYTHM_HP := .65
const LUNAR_GUARDIAN_RHYTHM_NAME := "THE CHANGING MOON"
const LUNAR_GUARDIAN_NARROW_AURA := Color(.70,.65,.98)
# The shorter 60-degree candidate walk is screened by the same real capsule
# route test; the narrower ±34-degree gap never removes the stock safe path.
const LUNAR_GUARDIAN_NARROW_WAVE := {"kind": &"narrow", "start": 2.35, "thickness": .44,
	"limit": 9.0, "speed": 8.0, "gap_half": deg_to_rad(34.0), "gap_offset": deg_to_rad(60.0),
	"windup": 1.05, "recovery": .72, "interval": 1.60}

# PawSwipe, from Boss.ts: reach = bodyRadius + 210, PAW_SPREAD = 0.62 rad
const PAW_SWIPE_REACH_PX: float = 150.0 + 210.0
const PAW_SWIPE_SPREAD_RAD: float = 0.62

# Phase table (greatOnePhases() in BossRegistry.ts)
const PHASES: Array[Dictionary] = [
	{
		"name": "THE AWAKENED CAT",
		"hp_fraction": 1.0,
		"move_speed_px": 96.0,
		"attack_interval_ms": 2500.0,
		"telegraph_ms": 950.0,
		"aura": Palette.BOSS_AURA_P1,
	},
	{
		"name": "THE PIT'S CHOSEN",
		"hp_fraction": 0.65,                   # phase2HpFraction
		"move_speed_px": 132.0,
		"attack_interval_ms": 2000.0,
		"telegraph_ms": 780.0,
		"aura": Palette.BOSS_AURA_P2,
	},
	{
		"name": "ABSOLUTELY DONE WITH THIS",
		"hp_fraction": 0.3,                    # phase3HpFraction
		"move_speed_px": 178.0,
		"attack_interval_ms": 1450.0,
		"telegraph_ms": 560.0,
		"aura": Palette.BOSS_AURA_P3,
	},
]

# Presentation windows (GameConfig.finalBoss). The 2D build fits sprite frame rates to
# these; here they are animation lengths. Same numbers, so the fight keeps its rhythm.
const BOSS_HIT_REACTION_MS: float = 140.0     # hitReactionMs
const BOSS_DEFEAT_COLLAPSE_MS: float = 1800.0 # defeatCollapseMs
const BOSS_BREATH_RATE_PER_MS: float = 0.0022 # breathRatePerMs

## PawSwipe release: 8 frames at 16 fps = 500 ms, frame 0 is contact.
## This is the contract the 2D sheet was being audited against, kept intact.
const PAW_RELEASE_MS: float = 500.0
const PAW_RECOVERY_MS: float = 260.0
## Damage lands at the START of release, exactly as the 2D build does it
## (telegraphMs hits 0 -> releaseAttack() -> onPawSwipe). The hitbox is open for this long.
const PAW_HITBOX_ACTIVE_MS: float = 160.0

# Colours belong in Palette, not here. The boss's colours, the world background and the
# phase auras used to be duplicated in this file; PHASES now points at Palette for its
# aura tints, so each phase still carries its colour without a second copy of it.

# --- metre-space helpers --------------------------------------------------------------
func player_speed() -> float: return Scale.px(PLAYER_SPEED_PX)
func player_radius() -> float: return Scale.px(PLAYER_RADIUS_PX)
func player_attack_range() -> float: return Scale.px(PLAYER_ATTACK_RANGE_PX)
func cat_radius() -> float: return Scale.px(CAT_RADIUS_PX)
func cat_detection() -> float: return Scale.px(CAT_DETECTION_PX)
func cat_wander_speed() -> float: return Scale.px(CAT_WANDER_SPEED_PX)
func cat_flee_speed() -> float: return Scale.px(CAT_FLEE_SPEED_PX)
func boss_body_radius() -> float: return Scale.px(BOSS_BODY_RADIUS_PX)

## The real spawned boss's body, rather than silently giving every future breed
## Great One's reach. Existing fixtures without a body property retain 3 metres.
func boss_radius_for(boss: Node3D) -> float:
	if is_instance_valid(boss) and "body_radius" in boss:
		var radius := float(boss.get("body_radius"))
		if is_finite(radius) and radius > 0.0:
			return radius
	return boss_body_radius()
func paw_reach() -> float: return Scale.px(PAW_SWIPE_REACH_PX)
func phase_speed(index: int) -> float:
	return Scale.px(float(PHASES[clampi(index, 0, PHASES.size() - 1)]["move_speed_px"]))

# =========================================================================================
# VERTICAL SLICE ADDITIONS
# Numbers marked [2D] are copied from the Phaser build. Numbers marked [SLICE] are chosen
# for this prototype only and have no 2D original — they are listed in the final report.
# =========================================================================================

# --- dash (GameConfig.player) ------------------------------------------------------------
const DASH_DISTANCE_PX: float = 260.0         # [2D] dashDistance
const DASH_DURATION_MS: float = 170.0         # [2D] dashDurationMs
const DASH_COOLDOWN_MS: float = 1000.0        # [2D] dashCooldownMs
const DASH_IFRAMES_MS: float = 220.0          # [2D] dashInvulnerabilityMs
const DASH_CARRY_MULTIPLIER: float = 0.55     # [SLICE] dash is weaker while carrying

# --- catching and carrying ----------------------------------------------------------------
const CATCH_RANGE_PX: float = 92.0            # [2D] catchRange
const CATCH_WINDUP_MS: float = 180.0          # [2D] catchWindupMs
const CARRY_SPEED_MULTIPLIER: float = 0.82    # [SLICE] 2D uses 1.0; slowed so carrying reads
const CARRY_BOB_HZ: float = 2.4               # [SLICE]

# --- throwing -------------------------------------------------------------------------------
const THROW_SPEED: float = 11.0               # [SLICE] m/s, ballistic
const THROW_ARC_UP: float = 5.2               # [SLICE] m/s vertical at release
const THROW_GRAVITY: float = 18.0             # [SLICE] m/s^2, stylized not physical
const THROW_SPIN: float = 9.0                 # [SLICE] rad/s while airborne

# --- ritual ------------------------------------------------------------------------------------
const PIT_RADIUS_PX: float = 92.0             # [2D] world.pitRadius
const PIT_INTERACT_RANGE_PX: float = 150.0    # [2D] world.pitInteractRange
const RITUAL_TARGET: int = 30                 # [SLICE] 2D uses 155; three cats for testing
const ENERGY_PER_COMMON_CAT: int = 10         # [SLICE] deliberately 1/3 of the target
## Visual escalation thresholds as fractions of the target.
const RITUAL_STAGES: Array[float] = [0.34, 0.67, 1.0]   # [SLICE] 10/30, 20/30, 30/30

# --- RUN: the full game, on the 2D build's numbers (GameConfig.ritual / .cats) -------------------
# SLICE keeps the slice's own economy above (three Common Cats of 10 for a target of 30).
const RUN_RITUAL_TARGET: int = 155            # [2D] ritual.target
const RUN_CAT_MAX_ALIVE: int = 11             # [2D] cats.maxAlive
const RUN_CAT_SPAWN_INTERVAL_MS: float = 5200.0  # [2D] cats.spawnIntervalMs
const RUN_CAT_MIN_PIT_PX: float = 420.0       # [2D] cats.minPitDistance
const RUN_CAT_MIN_PLAYER_PX: float = 360.0    # [2D] cats.minPlayerDistance
const CAT_FLEE_STAMINA_PER_DIFFICULTY_MS: float = 2600.0  # [2D] cats.fleeStaminaPerDifficultyMs
## The catch wind-up in RUN: catchWindupMs * (0.5 + difficulty * 2.2)   [2D] GameScene.beginCatch
const CATCH_WINDUP_BASE_SHARE: float = 0.5
const CATCH_WINDUP_PER_DIFFICULTY: float = 2.2
const CAT_SPEED_VARIANCE := Vector2(0.9, 1.12)  # [2D] CatFactory speedVariance
## Common, Uncommon, Rare, Epic, Legendary.                             [2D] RaritySelector
const RARITY_WEIGHTS: Array[float] = [660.0, 250.0, 72.0, 15.0, 3.0]
const RARITY_LUCK_INFLUENCE: Array[float] = [-0.45, 0.1, 0.9, 1.6, 2.6]
## [3D] How much a full ritual raises each rarity's weight (1 + progress * boost): rare
## cats can turn up from the start, and more often as the ritual fills.
const RARITY_PROGRESS_BOOST: Array[float] = [0.0, 0.5, 1.5, 2.5, 3.5]

# --- cat spawning --------------------------------------------------------------------------------
const CAT_MAX_ALIVE: int = 4                  # [SLICE] 2D allows 11; a small arena needs fewer
const CAT_SPAWN_INTERVAL_MS: float = 3200.0   # [SLICE] 2D uses 5200 on a 4200 px map
const CAT_MIN_PIT_DISTANCE: float = 5.0       # [SLICE] metres, keeps the hub walkable
const CAT_MIN_PLAYER_DISTANCE: float = 4.5    # [SLICE] metres, no spawning on top of the player
const CAT_SPAWN_MAX_PLAYER_PX: float = 1400.0  # [2D] cats.maxPlayerDistance: within reach, in a big world

# --- combat feel (GameConfig.combat) ------------------------------------------------------------
const HIT_FLASH_MS: float = 90.0              # [2D] hitFlashMs
const HIT_STOP_SMALL_MS: float = 45.0         # [2D] hitStopSmallMs
const HIT_STOP_BIG_MS: float = 130.0          # [2D] hitStopBigMs
## Hit-stop by what was hit. The boss and the player keep the 2D numbers above; enemies in
## a crowd get much less, or a survivors-like fight would be in slow motion.
const HIT_STOP_ENEMY_HIT_MS: float = 0.0      # [3D] flash and shove are the feedback
const HIT_STOP_ENEMY_KILL_MS: float = 25.0    # [3D] ordinary kill, rate-limited
const HIT_STOP_STRONG_HIT_MS: float = 45.0    # [3D] reserved: heavy hits (abilities)
const HIT_STOP_ELITE_KILL_MS: float = 70.0    # [3D] reserved: elite enemies
const DAMAGE_NUMBER_MS: float = 800.0         # [2D] damageNumberLifetimeMs
const KNOCKBACK_DECAY: float = 0.86           # [2D] knockbackDecay

# --- boss chase / summon --------------------------------------------------------------------------
const BOSS_PREFERRED_RANGE_PX: float = 90.0   # [2D] Boss.ts: bodyRadius + 90
const BOSS_SUMMON_MS: float = 4200.0          # [SLICE] cinematic length
const BOSS_RISE_HEIGHT: float = 9.0           # [SLICE] metres it climbs out of the pit
const BOSS_TELEGRAPH_FLARE_MS: float = 200.0  # [SLICE] brief asks for a brighter last ~200 ms

# --- level flow -------------------------------------------------------------------------------------
const INTRO_MS: float = 1400.0                # [SLICE]
const RITUAL_COMPLETE_HOLD_MS: float = 1600.0 # [SLICE] beat before the summon starts

# --- metre-space helpers ------------------------------------------------------------------------------
func dash_distance() -> float: return Scale.px(DASH_DISTANCE_PX)
func dash_speed() -> float: return dash_distance() / (DASH_DURATION_MS / 1000.0)
func catch_range() -> float: return Scale.px(CATCH_RANGE_PX)
func pit_radius() -> float: return Scale.px(PIT_RADIUS_PX)
func pit_interact_range() -> float: return Scale.px(PIT_INTERACT_RANGE_PX)
func cat_spawn_max_player_distance() -> float: return Scale.px(CAT_SPAWN_MAX_PLAYER_PX)
func run_cat_min_pit_distance() -> float: return Scale.px(RUN_CAT_MIN_PIT_PX)
func run_cat_min_player_distance() -> float: return Scale.px(RUN_CAT_MIN_PLAYER_PX)
func boss_preferred_range() -> float: return boss_body_radius() + Scale.px(BOSS_PREFERRED_RANGE_PX)
