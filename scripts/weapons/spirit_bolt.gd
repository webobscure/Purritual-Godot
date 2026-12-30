extends Node3D
## SPIRIT BOLT: every volley, bolts seek the nearest enemies in range (one bolt per target,
## nearest first, ties by serial — no randomness). In the boss fight they seek THE GREAT ONE.
## A bolt is a point with a velocity, steering toward its target; it hits when it reaches
## the target's body, or, if the target is gone, anything hostile it flies into; it is gone
## after BOLT_LIFE_S either way. At most MAX_BOLTS fly at once. Damage goes through the
## target's Health like any other hit; cats and the player are never targets.
##
## How it reads (Stage D5-C, presentation only): a cold flash at the caster's hand for each
## volley, a fading tail behind each bolt, a burst of cold sparks where a bolt really lands
## (Health accepted it) and a small fizzle where one runs out. All drawn from the bolt's own
## position; nothing here changes its flight or its hit.
##
##   level  bolts  damage  volley every
##     1      1      10      1.5 s
##     2      1      14      1.5
##     3      2      14      1.5
##     4      2      14      1.15
##     5      3      18      1.15         (times the weapon-cooldown stat)

const Contact := preload("res://scripts/presentation/impact_contact.gd")
const RANGE := 10.0
const BOSS_RANGE := 16.0
const SPEED := 13.0
const TURN := 9.0
const BOLT_LIFE_S := 1.6
const MAX_BOLTS := 12
const HIT_SLACK := 0.25
## Graphics meet the original simulated path within 0.14 s (sooner on close shots).
const LAUNCH_BLEND_S := 0.14
const LEVELS := [
	{}, {"count": 1, "damage": 10, "every": 1.5},
	{"count": 1, "damage": 14, "every": 1.5},
	{"count": 2, "damage": 14, "every": 1.5},
	{"count": 2, "damage": 14, "every": 1.15},
	{"count": 3, "damage": 18, "every": 1.15},
]

var loadout: Node
var level: int = 0
var fired: int = 0
var hits: int = 0
var _timer: float = 0.4
var _bolts: Array[Dictionary] = []     # {node, target, pos, vel, life}
var _pool: Array[MeshInstance3D] = []

static var _mat: StandardMaterial3D
static var _tail_mat: StandardMaterial3D
const COLOUR := Color(0.55, 0.85, 1.0)

func _ready() -> void:
	name = "SpiritBolt"
	top_level = true

func set_level(l: int) -> void:
	level = clampi(l, 1, LEVELS.size() - 1)

func stats() -> Dictionary:
	return LEVELS[level]

func in_flight() -> int:
	return _bolts.size()

func _physics_process(delta: float) -> void:
	var player: Node3D = loadout.player if loadout != null else null
	var on: bool = loadout != null and loadout.armed()
	if not on:
		_clear()
	if player == null or level <= 0:
		return
	_fly(delta)
	if not on:
		return
	_timer -= delta
	if _timer <= 0.0:
		_timer = float(LEVELS[level]["every"]) * RunState.value(RunState.WEAPON_COOLDOWN)
		_volley(player)

## The targets of one volley: THE GREAT ONE in the fight, else the nearest enemies.
func pick_targets(player: Node3D, n: int) -> Array:
	if loadout.level_state == "BOSS_FIGHT":
		var boss := get_tree().get_first_node_in_group("boss") as Node3D
		var bh: Health = boss.get_node_or_null("Health") if boss != null else null
		if bh != null and bh.is_alive() and boss.global_position.distance_to(player.global_position) <= BOSS_RANGE:
			return [boss]
		return []
	var found := []
	for e in get_tree().get_nodes_in_group("enemies"):
		var en := e as Enemy
		if en == null or en.is_dead() or en.is_leaving():
			continue
		var d := en.global_position.distance_to(player.global_position)
		if d <= RANGE:
			found.append([d, en.serial, en])
	found.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0] or (a[0] == b[0] and a[1] < b[1]))
	return found.slice(0, n).map(func(f: Array) -> Node3D: return f[2])

func _volley(player: Node3D) -> void:
	var s: Dictionary = LEVELS[level]
	var launched := fired
	var targets := pick_targets(player, int(s["count"]))
	if targets.is_empty() or _bolts.size() >= MAX_BOLTS:
		return
	# Preserve the old simulation origin exactly (steering, contact ticks, life).
	# The retained mesh, its emerging tail and the one volley flash start at the prop.
	var from := player.global_position + Vector3.UP * 1.3
	# Legacy preview fixtures may supply a bare Node3D rather than a full cultist.
	var muzzle := player.to_global(Vector3(0.50, 0.78, -0.10))
	if player.has_method("spell_muzzle_position"):
		var socket: Vector3 = player.spell_muzzle_position()
		if socket.is_finite(): muzzle = socket
	for t in targets:
		if _bolts.size() >= MAX_BOLTS:
			break
		var target_point: Vector3 = t.global_position + Vector3.UP * 0.6
		var aim := (target_point - from).normalized()
		var radius: float = t.definition.body_radius() if t is Enemy else Balance.boss_radius_for(t)
		var xy_distance := Vector2(from.x - target_point.x, from.z - target_point.z).length()
		var join_s := clampf((xy_distance - radius - HIT_SLACK) / SPEED, 0.001, LAUNCH_BLEND_S)
		var node := _take_node()
		_bolts.append({"node": node, "target": t, "pos": from, "vel": aim * SPEED, "life": BOLT_LIFE_S, "damage": int(s["damage"]),
			"launch_offset": muzzle - from, "join_s": join_s})
		fired += 1
		_place(node, muzzle, (target_point - muzzle).normalized(), 0.0)
	if fired > launched:
		var fx := _fx()
		if fx != null:
			fx.cast(muzzle, COLOUR)
		AudioManager.play("bolt_cast")

func _fly(delta: float) -> void:
	var player: Node3D = loadout.player
	var i := _bolts.size() - 1
	while i >= 0:
		var b: Dictionary = _bolts[i]
		b["life"] -= delta
		var target: Node3D = b["target"] if is_instance_valid(b["target"]) else null
		if target != null and (target is Enemy) and ((target as Enemy).is_dead() or (target as Enemy).is_leaving()):
			target = null
		if target != null:
			var aim: Vector3 = (target.global_position + Vector3.UP * 0.6 - b["pos"]).normalized()
			b["vel"] = (b["vel"] as Vector3).lerp(aim * SPEED, minf(1.0, TURN * delta)).normalized() * SPEED
		var previous: Vector3 = b["pos"]
		b["pos"] += b["vel"] * delta
		var struck := _struck(b["pos"], target)
		if struck != null:
			var h: Health = struck.get_node_or_null("Health")
			var pending := Callable()
			var run := RunState.run_number
			if h != null and struck.is_in_group("boss"):
				var rim := Contact.snapshot(struck, previous, b["vel"])
				pending = Contact.capture_surface(struck, rim)
			var actual := h.apply_damage_amount(b["damage"], player, previous) if h != null else 0
			if actual > 0:
				hits += 1
				var spark_at: Vector3 = b["pos"]
				if pending.is_valid() and run == RunState.run_number:
					var solved: Transform3D = pending.call()
					spark_at = solved.origin
				_spark(spark_at, b["vel"], actual)
			_drop(i)
		elif b["life"] <= 0.0:
			var fx := _fx()
			if fx != null:
				fx.cast(b["pos"], COLOUR.darkened(0.3))
			_drop(i)
		else:
			var age: float = BOLT_LIFE_S - float(b["life"])
			var weight := 1.0 - smoothstep(0.0, float(b["join_s"]), age)
			var render_at: Vector3 = b["pos"] + (b["launch_offset"] as Vector3) * weight
			var visual: MeshInstance3D = b["node"]
			var travel := render_at - visual.global_position
			_place(visual, render_at, travel.normalized(), smoothstep(0.0, 0.075, age))
		i -= 1

## The capsule lies along its Y: turned to lie along the flight (its +Y then points back).
func _place(node: MeshInstance3D, at: Vector3, dir: Vector3, tail_amount: float) -> void:
	if dir.is_zero_approx(): dir = Vector3.FORWARD
	var tail := node.get_node("Tail") as MeshInstance3D
	tail.visible = tail_amount > 0.001
	tail.position.y = 0.21 + 0.21 * tail_amount
	tail.scale.y = maxf(0.001, 1.5 * tail_amount)
	var up := Vector3.UP if absf(dir.y) < 0.98 else Vector3.FORWARD
	node.global_transform = Transform3D(Basis.looking_at(dir, up) * Basis(Vector3.RIGHT, PI * 0.5), at)

## The level's Effects node, looked up once per clearing.
var _effects: Node
func _fx() -> Node:
	if not is_instance_valid(_effects):
		_effects = get_tree().get_first_node_in_group("effects")
	return _effects

## What a bolt at `p` has reached: its target, or any enemy if the target is gone.
func _struck(p: Vector3, target: Node3D) -> Node3D:
	if target != null:
		var r := Balance.boss_radius_for(target) if not (target is Enemy) else (target as Enemy).definition.body_radius()
		if Vector2(p.x - target.global_position.x, p.z - target.global_position.z).length() <= r + HIT_SLACK:
			return target
		return null
	for e in get_tree().get_nodes_in_group("enemies"):
		var en := e as Enemy
		if en == null or en.is_dead() or en.is_leaving():
			continue
		if Vector2(p.x - en.global_position.x, p.z - en.global_position.z).length() <= en.definition.body_radius() + HIT_SLACK:
			return en
	return null

func _spark(at: Vector3, vel: Vector3, damage: int) -> void:
	var fx := _fx()
	if fx != null:
		var strong := damage >= CombatFeedback.STRONG_AT
		fx.spark(at, COLOUR, vel * Vector3(1, 0, 1), 0.75 if strong else 0.5,
			CombatFeedback.FX_MID if strong else CombatFeedback.FX_LOW)

func _take_node() -> MeshInstance3D:
	var n: MeshInstance3D
	if not _pool.is_empty():
		n = _pool.pop_back()
	else:
		if _mat == null:
			_mat = Resources.emissive(Color(0.55, 0.85, 1.0), 4.5)
		n = MeshInstance3D.new()
		n.mesh = Resources.capsule(0.09, 0.5)
		n.material_override = _mat
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.top_level = true
		add_child(n)
		# A faint tail behind the bolt: after its turn the capsule's +Y points back along the flight.
		if _tail_mat == null:
			_tail_mat = Resources.emissive_alpha(COLOUR, 2.0, 0.35)
		var tail := MeshInstance3D.new()
		tail.name = "Tail"
		tail.mesh = Resources.capsule(0.09, 0.5)
		tail.material_override = _tail_mat
		tail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		tail.position = Vector3(0, 0.42, 0)
		tail.scale = Vector3(0.6, 1.5, 0.6)
		n.add_child(tail)
	n.visible = true
	n.rotation = Vector3.ZERO
	return n

func _drop(i: int) -> void:
	var node: MeshInstance3D = _bolts[i]["node"]
	node.visible = false
	_pool.append(node)
	_bolts.remove_at(i)

func _clear() -> void:
	while not _bolts.is_empty():
		_drop(_bolts.size() - 1)
