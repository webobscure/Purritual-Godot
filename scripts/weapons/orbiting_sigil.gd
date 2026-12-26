extends Node3D
## ORBITING SIGIL: glowing sigils circle the player and cut every enemy they pass through.
## No bodies: each tick, every sigil checks the enemies near its point (flat distance
## against the sigil's radius plus the enemy's), and an enemy can be cut by the sigils at
## most once every HIT_COOLDOWN_S (times the weapon-cooldown stat), so a sigil sitting in a
## crowd does not hurt every physics tick. Enemies only: not cats (no Health), not the
## player, not THE GREAT ONE (it is not in the "enemies" group).
##
## How it reads (Stage D5-C, presentation only): a cut throws ember sparks off the enemy
## along the sigil's sweep, and the sigil swells for a moment as it bites.
##
##   level  sigils  damage  radius  turn
##     1      1       8      1.9 m   2.6 rad/s (a lap in 2.4 s)
##     2      1      11      1.9     2.6
##     3      2      11      1.9     2.6
##     4      2      11      2.3     3.2
##     5      3      14      2.3     3.2

const HIT_RADIUS := 0.5
const HIT_COOLDOWN_S := 0.7
const HEIGHT := 0.9
const LEVELS := [
	{}, {"count": 1, "damage": 8, "radius": 1.9, "turn": 2.6},
	{"count": 1, "damage": 11, "radius": 1.9, "turn": 2.6},
	{"count": 2, "damage": 11, "radius": 1.9, "turn": 2.6},
	{"count": 2, "damage": 11, "radius": 2.3, "turn": 3.2},
	{"count": 3, "damage": 14, "radius": 2.3, "turn": 3.2},
]

var loadout: Node
var level: int = 0
var hits: int = 0
var _angle: float = 0.0
var _clock: float = 0.0
var _last_hit: Dictionary = {}      # enemy serial -> _clock of its last cut
var _sigils: Array[Node3D] = []
var _bite: Array[float] = []
var _effects: Node
const BITE_S := 0.15

static var _ring_mat: StandardMaterial3D
static var _core_mat: StandardMaterial3D

func _ready() -> void:
	name = "OrbitingSigil"
	top_level = true

func set_level(l: int) -> void:
	level = clampi(l, 1, LEVELS.size() - 1)
	var want: int = LEVELS[level]["count"]
	while _sigils.size() < want:
		_sigils.append(_make_sigil())
		_bite.append(0.0)

func stats() -> Dictionary:
	return LEVELS[level]

func sigil_positions() -> Array:
	var out := []
	for s in _sigils:
		out.append(s.global_position)
	return out

func _make_sigil() -> Node3D:
	if _ring_mat == null:
		_ring_mat = Resources.emissive(Color(1.0, 0.62, 0.25), 3.2)
		_core_mat = Resources.emissive(Color(0.82, 0.5, 1.0), 4.0)
	var root := Node3D.new()
	var ring := MeshInstance3D.new()
	ring.mesh = Resources.torus(0.2, 0.3)
	ring.material_override = _ring_mat
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(ring)
	for k in 2:
		var bar := MeshInstance3D.new()
		bar.mesh = Resources.box(Vector3(0.42, 0.05, 0.07))
		bar.material_override = _core_mat
		bar.rotation.y = k * PI * 0.5 + PI * 0.25
		bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(bar)
	add_child(root)
	return root

func _physics_process(delta: float) -> void:
	var player: Node3D = loadout.player if loadout != null else null
	var on: bool = loadout != null and loadout.armed()
	visible = on
	if player == null or level <= 0 or not on:
		return
	var s: Dictionary = LEVELS[level]
	_clock += delta
	_angle = fmod(_angle + float(s["turn"]) * delta, TAU)
	var cooldown := HIT_COOLDOWN_S * RunState.value(RunState.WEAPON_COOLDOWN)
	var centre := player.global_position
	var enemies := get_tree().get_nodes_in_group("enemies")
	for k in _sigils.size():
		var a := _angle + TAU * float(k) / float(_sigils.size())
		var at := centre + Vector3(cos(a) * float(s["radius"]), HEIGHT, sin(a) * float(s["radius"]))
		var sig := _sigils[k]
		sig.global_position = at
		sig.rotation.y = -_clock * 7.0
		sig.rotation.x = 1.2
		_bite[k] = maxf(0.0, _bite[k] - delta)
		sig.scale = Vector3.ONE * (1.0 + 0.35 * sin(_bite[k] / BITE_S * PI))
		for e in enemies:
			var en := e as Enemy
			if en == null or en.is_dead() or en.is_leaving():
				continue
			var d := Vector2(en.global_position.x - at.x, en.global_position.z - at.z).length()
			if d > HIT_RADIUS + en.definition.body_radius():
				continue
			if _clock - float(_last_hit.get(en.serial, -INF)) < cooldown:
				continue
			_last_hit[en.serial] = _clock
			var actual := en.health.apply_damage_amount(int(s["damage"]), player, at)
			if actual > 0:
				hits += 1
				_bite[k] = BITE_S
				_spark(en, a, actual)
	_forget(enemies)

## Ember sparks off a cut enemy, thrown along the sigil's sweep (tangent to its orbit).
func _spark(en: Enemy, a: float, damage: int) -> void:
	if not is_instance_valid(_effects):
		_effects = get_tree().get_first_node_in_group("effects")
	var fx := _effects
	if fx == null:
		return
	var sweep := Vector3(-sin(a), 0.0, cos(a)) * signf(float(LEVELS[level]["turn"]))
	var strong := damage >= CombatFeedback.STRONG_AT
	fx.spark(en.global_position + Vector3.UP * 0.6, Color(1.0, 0.62, 0.25), sweep, 0.7 if strong else 0.4,
		CombatFeedback.FX_MID if strong else CombatFeedback.FX_LOW)

func _forget(enemies: Array) -> void:
	# Forget enemies that are gone, so the table does not grow over a run.
	if Engine.get_physics_frames() % 120 == 0:
		var alive := {}
		for e in enemies:
			alive[(e as Enemy).serial] = true
		for k2 in _last_hit.keys():
			if not alive.has(k2):
				_last_hit.erase(k2)
