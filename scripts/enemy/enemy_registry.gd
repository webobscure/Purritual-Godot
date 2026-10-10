class_name EnemyRegistry
extends RefCounted
## Every enemy kind the 3D build knows. Values are the 2D build's (src/enemies/EnemyTypes.ts)
## unless marked; a kind is added here and nowhere else.

const SHADOW_CREATURE := &"shadow_creature"

static var _all: Dictionary = {}

static func get_enemy(id: StringName) -> EnemyDefinition:
	if _all.is_empty():
		_build()
	return _all.get(id)

static func all() -> Array:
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
	_all[shadow.id] = shadow
