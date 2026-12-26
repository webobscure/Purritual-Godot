class_name EnemyProjectiles
extends Node3D
## Every enemy shot in the level, as plain numbers drawn by one MultiMesh: a glowing bolt
## that flies straight at its speed, hurts the player it reaches (through Health, with the
## shooter as the source), and is gone on a hit, on an obstacle or the world's edge, or at
## the end of its life. Nothing else is ever hit: not other enemies, not cats, not the boss.
## At most MAX_SHOTS fly at once (a shooter whose shot would be one too many holds fire).
## All of them vanish when the hunt ends — the ritual completing, DEFEAT — and while the
## game is paused they hang where they are.

const MAX_SHOTS := 24
const HEIGHT := 1.0
const PLAYER_HIT_RADIUS := 0.45
const COLOUR := Color(0.55, 1.0, 0.85)

var fired: int = 0
var hits: int = 0
var _pos := PackedVector3Array()
var _vel := PackedVector3Array()
var _life := PackedFloat32Array()
var _radius := PackedFloat32Array()
var _damage := PackedInt32Array()
var _source: Array = []
## Fired-shot facts survive the shooter's death and move with their packed slot.
var _attacker: Array[StringName] = []
var _attack_run := PackedInt64Array()
var _mm: MultiMesh
var _t: float = 0.0

## The level's, or one made on the spot (a test world without a level).
static func of(tree: SceneTree) -> EnemyProjectiles:
	var found := tree.get_first_node_in_group("enemy_projectiles") as EnemyProjectiles
	if found == null:
		found = EnemyProjectiles.new()
		tree.current_scene.add_child(found)
	return found

func _ready() -> void:
	add_to_group("enemy_projectiles")
	Events.level_state_changed.connect(func(s: String) -> void:
		if s in ["RITUAL_COMPLETE", "BOSS_SUMMON", "BOSS_FIGHT", "VICTORY", "DEFEAT"]:
			clear())
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.mesh = Resources.sphere(1.0, 8, 10)
	_mm.instance_count = MAX_SHOTS
	_mm.visible_instance_count = 0
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = _mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.material_override = Resources.emissive(COLOUR, 5.0)
	add_child(mmi)

func count() -> int:
	return _pos.size()

func has_room() -> bool:
	return _pos.size() < MAX_SHOTS

## A shot from `from` along `dir` (flat). False if the cap is reached.
func fire(from: Vector3, dir: Vector3, speed: float, life: float, radius: float, damage: int, source: Node3D, attacker_id: StringName = &"", attack_run: int = -1) -> bool:
	if not has_room():
		return false
	var flat := Vector3(dir.x, 0.0, dir.z).normalized()
	_pos.append(Vector3(from.x, HEIGHT, from.z))
	_vel.append(flat * speed)
	_life.append(life)
	_radius.append(radius)
	_damage.append(damage)
	_source.append(source)
	_attacker.append(attacker_id)
	_attack_run.append(RunState.run_number if attack_run < 0 else attack_run)
	fired += 1
	return true

func clear() -> void:
	_pos.clear(); _vel.clear(); _life.clear(); _radius.clear(); _damage.clear(); _source.clear()
	_attacker.clear(); _attack_run.clear()
	_mm.visible_instance_count = 0

func _physics_process(delta: float) -> void:
	_t += delta
	var player := get_tree().get_first_node_in_group("player") as Node3D
	var ph: Health = player.get_node_or_null("Health") if player != null else null
	var i := _pos.size() - 1
	while i >= 0:
		_life[i] -= delta
		_pos[i] += _vel[i] * delta
		var gone := _life[i] <= 0.0 or not World.is_inside(_pos[i], 0.2) or not World.is_free(_pos[i], _radius[i] * 0.5)
		if not gone and ph != null and ph.is_alive():
			var d := Vector2(_pos[i].x - player.global_position.x, _pos[i].z - player.global_position.z).length()
			if d <= PLAYER_HIT_RADIUS + _radius[i]:
				var src: Node3D = _source[i] if is_instance_valid(_source[i]) else self
				if ph.apply_described_damage(_damage[i], src, _attacker[i], &"bolt", _attack_run[i]):
					hits += 1
				# A killing shot ends the run, and DEFEAT clears every shot from inside that call.
				if i >= _pos.size():
					break
				gone = true
		if gone:
			_remove(i)
		i -= 1
	var n := _pos.size()
	_mm.visible_instance_count = n
	for k in n:
		var s := _radius[k] * (1.0 + 0.15 * sin(_t * 18.0 + k))
		_mm.set_instance_transform(k, Transform3D(Basis().scaled(Vector3.ONE * s), _pos[k]))

func _remove(i: int) -> void:
	var last := _pos.size() - 1
	if i != last:
		_pos[i] = _pos[last]; _vel[i] = _vel[last]; _life[i] = _life[last]
		_radius[i] = _radius[last]; _damage[i] = _damage[last]; _source[i] = _source[last]
		_attacker[i] = _attacker[last]; _attack_run[i] = _attack_run[last]
	_pos.resize(last); _vel.resize(last); _life.resize(last); _radius.resize(last); _damage.resize(last)
	_source.resize(last); _attacker.resize(last); _attack_run.resize(last)
