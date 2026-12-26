class_name EnemyRegistry
extends RefCounted
## Every enemy kind the 3D build knows. Values are the 2D build's (src/enemies/EnemyTypes.ts)
## unless marked; a kind is added here and nowhere else.

const SHADOW_CREATURE := &"shadow_creature"
const FAST_SHADOW := &"fast_shadow"
const SKELETON_CULTIST := &"skeleton_cultist"
const TINY_DEMON := &"tiny_demon"
const FOREST_ROOTSNARER := &"forest_rootsnarer"
const GRAVEYARD_BELLRINGER := &"graveyard_bellringer"

static var _all: Dictionary = {}

static func get_enemy(id: StringName) -> EnemyDefinition:
	if _all.is_empty():
		_build()
	return _all.get(id)

## The released hunt roster. Staged archetypes remain addressable by stable ID for
## focused encounter tests until their district rollout; they must not change the
## ordinary weighted RNG, bestiary or frozen achievement group before then.
static func all() -> Array:
	return all_registered().filter(func(d: EnemyDefinition) -> bool: return not d.spawn.get("staged", false))

static func all_registered() -> Array:
	if _all.is_empty():
		_build()
	return _all.values()

static func _build() -> void:
	var shadow := EnemyDefinition.new()
	shadow.id = SHADOW_CREATURE
	shadow.display_name = "Shadow Creature"
	shadow.max_hp = 30
	shadow.damage = 1
	shadow.move_speed_px = 55.0
	shadow.chase_speed_px = 175.0             # 3.5 m/s
	shadow.detection_radius_px = 380.0        # 7.6 m
	shadow.attack_range_px = 52.0             # 1.04 m
	shadow.attack_windup_ms = 320.0
	shadow.attack_cooldown_ms = 1100.0
	shadow.body_radius_px = 22.0              # 0.44 m
	shadow.knockback_resistance = 0.2
	shadow.xp_value = 1                       # essenceValue
	# 2D gives it a taste for cats too (60 / 40 / 25 / 20). Cat theft is decided to be the
	# special kinds' alone, so here it hunts the player only.
	shadow.target_weights = {EnemyDefinition.Target.PLAYER: 1.0}
	shadow.look = {
		"body": Color("1a1230"), "accent": Color("6b3dff"), "eyes": Color("ff5c7a"),
		"height": 1.15, "width": 0.62,
	}
	# D13-C5: the Shadow Creature is drawn as the approved Ash Feral (scripts/enemy/feral_view.gd);
	# its palette still colours the wind-up ring and the death puff.
	shadow.look["shape"] = &"feral"
	_all[shadow.id] = shadow

	# [3D] Not in the 2D build. A narrower, quicker shadow that closes distance in short
	# lunges: it chases slower than the player (4.4 against 6 m/s) and is dangerous only in
	# its dash — a 450 ms aimed wind-up, then 3.5 m at 11 m/s, then a stagger.
	var fast := EnemyDefinition.new()
	fast.id = FAST_SHADOW
	fast.display_name = "Fast Shadow"
	fast.max_hp = 18
	fast.damage = 1
	fast.move_speed_px = 70.0
	fast.chase_speed_px = 220.0               # 4.4 m/s
	fast.detection_radius_px = 520.0
	fast.attack_range_px = 0.0
	fast.attack_kind = &"lunge"
	fast.attack_windup_ms = 450.0
	fast.attack_cooldown_ms = 2200.0
	fast.recovery_ms = 650.0
	fast.lunge_speed_m = 11.0
	fast.lunge_ms = 320.0
	fast.lunge_trigger_m = 4.0
	fast.body_radius_px = 18.0
	fast.knockback_resistance = 0.1
	fast.xp_value = 2
	fast.target_weights = {EnemyDefinition.Target.PLAYER: 1.0}
	fast.spawn = {"from_s": 60.0, "full_s": 180.0, "weight": 0.35, "ritual_weight": 0.0,
		"breather_mult": 0.3, "cap": 20, "zone_mult": {}}
	fast.look = {"shape": &"slim", "body": Color("120d24"), "accent": Color("8b5cff"), "eyes": Color("6bffd4"),
		"height": 1.05, "width": 0.42}
	_all[fast.id] = fast

	# [2D] body and HP from skeleton_cultist (52 HP, 135 px/s, body 25 px, essence 2); in 2D
	# it fights hand to hand. Its ranged attack is the 2D possessed_mushroom's rules (keeps
	# 340 px, 620 ms wind-up, 2100 ms cooldown, a 260 px/s shot): the brief makes the
	# cultist the shooter.
	var skel := EnemyDefinition.new()
	skel.id = SKELETON_CULTIST
	skel.display_name = "Skeleton Cultist"
	skel.max_hp = 52
	skel.damage = 1
	skel.move_speed_px = 48.0
	skel.chase_speed_px = 135.0               # 2.7 m/s
	skel.detection_radius_px = 460.0
	skel.attack_kind = &"ranged"
	skel.attack_range_px = 0.0
	skel.preferred_range_px = 340.0           # 6.8 m
	skel.attack_windup_ms = 620.0
	skel.attack_cooldown_ms = 2100.0
	skel.recovery_ms = 400.0
	skel.projectile_speed_px = 260.0          # 5.2 m/s
	skel.projectile_life_s = 2.6
	skel.body_radius_px = 25.0
	skel.knockback_resistance = 0.45
	skel.xp_value = 2
	skel.target_weights = {EnemyDefinition.Target.PLAYER: 1.0}
	skel.spawn = {"from_s": 150.0, "full_s": 300.0, "weight": 0.22, "ritual_weight": 0.0,
		"breather_mult": 0.3, "cap": 6, "zone_mult": {&"graveyard": 2.0, &"ruins": 1.3}}
	skel.look = {"shape": &"skeleton", "body": Color("d8d2c0"), "accent": Color("4a3f66"), "eyes": Color("64ffcf"),
		"height": 1.3, "width": 0.5}
	_all[skel.id] = skel

	# [2D] tiny_demon: 22 HP, 2 damage, 250 px/s, a 200 ms bite at 46 px, 850 ms cooldown,
	# body 17 px, essence 3, and an appetite for cats (2D weights 20 / 80 / 60 / 45). The
	# theft itself is [3D]: in 2D an enemy only shoos a loose cat and knocks a carried one
	# loose; here it grabs a loose cat and runs off with it.
	var demon := EnemyDefinition.new()
	demon.id = TINY_DEMON
	demon.display_name = "Tiny Demon"
	demon.max_hp = 22
	demon.damage = 2
	demon.move_speed_px = 90.0
	demon.chase_speed_px = 250.0              # 5 m/s: slower than the player, faster than a carrier
	demon.detection_radius_px = 520.0
	demon.attack_range_px = 46.0              # 0.92 m
	demon.attack_windup_ms = 200.0
	demon.attack_cooldown_ms = 850.0
	demon.recovery_ms = 260.0
	demon.body_radius_px = 17.0
	demon.knockback_resistance = 0.05
	demon.xp_value = 3
	demon.steals_cats = true
	demon.target_weights = {EnemyDefinition.Target.PLAYER: 20.0, EnemyDefinition.Target.CARRIED_CAT: 80.0,
		EnemyDefinition.Target.LOOSE_CAT: 60.0}
	# From 1:30, full by 3:30: a run reaches the summon in 3–5 minutes (bot, C2), so a later
	# ramp left the thieves all but unseen.
	demon.spawn = {"from_s": 90.0, "full_s": 210.0, "weight": 0.10, "ritual_weight": 0.10,
		"breather_mult": 0.25, "cap": 3, "zone_mult": {}}
	demon.look = {"shape": &"imp", "body": Color("b3243f"), "accent": Color("ff8a2b"), "eyes": Color("ffe066"),
		"height": 0.62, "width": 0.36}
	_all[demon.id] = demon

	# Step 031: implemented for direct QA/balance. Ordinary roster admission
	# stays staged until its matching district formation is enabled.
	var roots := EnemyDefinition.new()
	roots.id = FOREST_ROOTSNARER
	roots.display_name = "Forest Rootsnarer"
	roots.max_hp = 42
	roots.damage = 1
	roots.move_speed_px = 55.0
	roots.chase_speed_px = 150.0
	roots.detection_radius_px = 500.0
	roots.attack_range_px = 250.0
	roots.attack_kind = &"root_snare"
	roots.attack_windup_ms = 1400.0
	roots.attack_cooldown_ms = 2800.0
	roots.recovery_ms = 550.0
	roots.body_radius_px = 22.0
	roots.knockback_resistance = .30
	roots.xp_value = 2
	roots.target_weights = {EnemyDefinition.Target.PLAYER: 1.0}
	roots.spawn = {"staged":true, "from_s":90.0,"full_s":210.0,"weight":.18,"ritual_weight":.04,"breather_mult":.20,"cap":3,"zone_mult":{&"forest":2.0}}
	roots.look = {"shape":&"forest_rootsnarer","body":Color("564337"),"accent":Color("728253"),"eyes":Color("f6d88c"),"height":1.8,"width":1.0}
	_all[roots.id] = roots

	# Step 032 (staged until the four district rosters are balanced together).
	var lantern := EnemyDefinition.new()
	lantern.id = &"marsh_lantern"
	lantern.display_name = "Marsh Lantern"
	lantern.max_hp = 46
	lantern.damage = 1
	lantern.move_speed_px = 55.0
	lantern.chase_speed_px = 125.0
	lantern.detection_radius_px = 480.0
	lantern.attack_kind = &"marsh_lantern"
	lantern.attack_range_px = 285.0
	lantern.attack_windup_ms = 1350.0
	lantern.attack_cooldown_ms = 2300.0
	lantern.recovery_ms = 350.0
	lantern.body_radius_px = 23.0
	lantern.knockback_resistance = .22
	lantern.xp_value = 2
	lantern.spawn = {"from_s":120.0,"full_s":300.0,"weight":.18,"ritual_weight":0.0,
		"breather_mult":.20,"cap":3,"zone_mult":{&"swamp":2.5},"staged":true}
	lantern.look = {"shape":&"marsh_lantern","body":Color("153f39"),"accent":Color("5bbd9b"),
		"eyes":Color("b7e9bc"),"height":1.55,"width":.84}
	_all[lantern.id] = lantern


	# 033: a one-ticket interrupted call, not a second population director.
	var bell := EnemyDefinition.new()
	bell.id = GRAVEYARD_BELLRINGER
	bell.display_name = "Graveyard Bellringer"
	bell.max_hp = 43
	bell.damage = 1
	bell.move_speed_px = 65.0
	bell.chase_speed_px = 143.0
	bell.body_radius_px = 22.0
	bell.detection_radius_px = 440.0
	bell.attack_range_px = 52.0
	bell.attack_kind = &"bell_summon"
	bell.attack_windup_ms = 1150.0
	bell.attack_cooldown_ms = 3200.0
	bell.recovery_ms = 620.0
	bell.knockback_resistance = .23
	bell.xp_value = 4
	bell.preferred_range_px = 260.0
	bell.spawn = {"staged":true, "from_s": 105.0, "full_s": 215.0, "weight": .22, "ritual_weight": .08,
		"breather_mult": .15, "cap": 2, "zone_mult": {&"graveyard": 2.8}}
	bell.look = {"shape": &"bellringer", "body": Color("c6bea4"), "accent": Color("3b6c66"),
		"eyes": Color("a7ffcf"), "height": 1.65, "width": .65}
	_all[bell.id] = bell

	# D34 staged until the district-roster integration. Heavy, deliberate, never
	# immune: the front plate reduces the wound, not the fact that a hit landed.
	var sentinel := EnemyDefinition.new()
	sentinel.id = &"ruins_sentinel"
	sentinel.display_name = "Ruins Sentinel"
	sentinel.max_hp = 68
	sentinel.damage = 2
	sentinel.move_speed_px = 44.0
	sentinel.chase_speed_px = 112.0
	sentinel.detection_radius_px = 490.0
	sentinel.attack_range_px = 88.0
	sentinel.attack_windup_ms = 800.0
	sentinel.recovery_ms = 1400.0
	sentinel.attack_cooldown_ms = 1850.0
	sentinel.strike_arc_deg = 95.0
	sentinel.body_radius_px = 34.0
	sentinel.knockback_resistance = .85
	sentinel.xp_value = 4
	sentinel.pursue_beyond_detection = false
	sentinel.spawn = {"staged": true, "from_s": 120.0, "full_s": 270.0, "weight": 0.22, "ritual_weight": 0.0,
		"breather_mult": 0.15, "cap": 3, "zone_mult": {&"ruins": 1.0}}
	sentinel.look = {"shape": &"ruins_sentinel", "body": Color("#65717a"), "accent": Color("#beaa7b"),
		"eyes": Color("#ffc078"), "height": 1.85, "width": 1.3}
	_all[sentinel.id] = sentinel
