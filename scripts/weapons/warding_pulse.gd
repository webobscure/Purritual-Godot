extends Node3D
## WARDING PULSE: a ring of ward-light pulses out from the player at a steady interval,
## slowing — and, from level 3, shoving back — every enemy it reaches. No bodies, no
## damage: each pulse is a single flat-distance check against the "enemies" group (never
## cats, never the player, never THE GREAT ONE — none of them are in that group), applying
## the existing Enemy.slow() and, where the level has one, Enemy.shove(). The pulse cannot
## kill or hurt anything; it only buys room.
##
## How it reads (presentation only): an expanding ring at the player's feet, visible for a
## fraction of a second after each pulse. Nothing about the ring decides when a pulse lands
## or whom it affects — the enemy loop above does that, every reach check is in metres
## against the enemy's own body radius, same as the other weapons.
##
##   level  radius  slow   slow time  shove   pulse every
##     1     3.0 m  25%     1.0 s      -        2.5 s
##     2     3.0 m  35%     1.2 s      -        2.2 s
##     3     3.5 m  35%     1.2 s     4.0 m/s   2.2 s
##     4     3.5 m  45%     1.4 s     5.0 m/s   2.0 s
##     5     4.0 m  45%     1.4 s     6.0 m/s   1.8 s         (times the weapon-cooldown stat)

const VISUAL_S := 0.35
const LEVELS := [
	{}, {"radius": 3.0, "slow": 0.25, "slow_s": 1.0, "shove": 0.0, "period": 2.5},
	{"radius": 3.0, "slow": 0.35, "slow_s": 1.2, "shove": 0.0, "period": 2.2},
	{"radius": 3.5, "slow": 0.35, "slow_s": 1.2, "shove": 4.0, "period": 2.2},
	{"radius": 3.5, "slow": 0.45, "slow_s": 1.4, "shove": 5.0, "period": 2.0},
	{"radius": 4.0, "slow": 0.45, "slow_s": 1.4, "shove": 6.0, "period": 1.8},
]

var loadout: Node
var level: int = 0
var pulses: int = 0
var _timer: float = 0.4
var _vis_left: float = 0.0
var _ring: MeshInstance3D

static var _ring_mat: StandardMaterial3D
const COLOUR := Color(0.55, 0.92, 0.62)

func _ready() -> void:
	name = "WardingPulse"
	top_level = true

func set_level(l: int) -> void:
	level = clampi(l, 1, LEVELS.size() - 1)
	var radius: float = LEVELS[level]["radius"]
	if _ring == null:
		if _ring_mat == null:
			_ring_mat = Resources.emissive_alpha(COLOUR, 2.5, 0.55)
		_ring = MeshInstance3D.new()
		_ring.material_override = _ring_mat
		_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_ring.visible = false
		add_child(_ring)
	_ring.mesh = Resources.torus(maxf(0.05, radius - 0.12), radius)

func stats() -> Dictionary:
	return LEVELS[level]

func pulse_radius() -> float:
	return float(LEVELS[level].get("radius", 0.0)) if level > 0 else 0.0

func _physics_process(delta: float) -> void:
	var player: Node3D = loadout.player if loadout != null else null
	var on: bool = loadout != null and loadout.armed()
	visible = on
	if _ring != null:
		if _vis_left > 0.0:
			_vis_left = maxf(0.0, _vis_left - delta)
			var u: float = 1.0 - _vis_left / VISUAL_S
			_ring.visible = true
			_ring.scale = Vector3.ONE * lerpf(0.5, 1.15, u)
			if player != null:
				_ring.global_position = player.global_position + Vector3.UP * 0.05
		else:
			_ring.visible = false
	if player == null or level <= 0 or not on:
		return
	_timer -= delta
	if _timer <= 0.0:
		_timer = float(LEVELS[level]["period"]) * RunState.value(RunState.WEAPON_COOLDOWN)
		_fire(player)

## One pulse: every enemy within radius is slowed, and (level 3+) shoved away from the
## player. Never damage, never a cat, never the player, never THE GREAT ONE — none of
## those are in the "enemies" group this loop reads.
func _fire(player: Node3D) -> void:
	var s: Dictionary = LEVELS[level]
	var radius: float = s["radius"]
	var slow_share: float = s["slow"]
	var slow_s: float = s["slow_s"]
	var shove_speed: float = s["shove"]
	var centre := player.global_position
	for e in get_tree().get_nodes_in_group("enemies"):
		var en := e as Enemy
		if en == null or en.is_dead() or en.is_leaving():
			continue
		var d := Vector2(en.global_position.x - centre.x, en.global_position.z - centre.z).length()
		if d > radius + en.definition.body_radius():
			continue
		en.slow(slow_share, slow_s)
		if shove_speed > 0.0:
			en.shove(centre, shove_speed)
		pulses += 1
	_vis_left = VISUAL_S
