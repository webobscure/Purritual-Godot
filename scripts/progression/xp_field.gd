class_name XpField
extends Node3D
## Experience on the ground: every orb in the level, as plain numbers, drawn by one
## MultiMesh. An orb is a position and a value; there are no nodes, bodies or areas per orb.
##
## A kill (Events.enemy_died, and nothing else) drops its XP where the enemy fell. An orb
## within the magnet's reach (RunState's xp_magnet, 3 m to start) is pulled to the player,
## accelerating to 8 m/s and staying pulled; within PICKUP_RADIUS it is banked
## (RunState.experience.add_xp) and gone. Despawns, repositions, the ritual's pull and
## debug clears are not deaths, so they drop nothing.
##
## Merging, so hundreds of kills do not make hundreds of orbs: a drop lands on an orb
## within MERGE_RADIUS if there is one; twice a second, resting orbs sharing a 2 m grid
## cell fold into the lowest-numbered one there; and at MAX_ORBS a drop joins the nearest orb.
## Values only ever move from one orb to another, so nothing is lost or counted twice:
## dropped == banked + on the ground, always (tests check it). A merged orb is drawn
## bigger and whiter.
##
## The level's state: when the ritual completes every orb flies to the player and is banked
## (its level-ups wait for the boss fight); DEFEAT freezes them.

const PICKUP_RADIUS := 0.8
const MAGNET_SPEED := 8.0
const MAGNET_ACCEL := 22.0
const VACUUM_SPEED := 18.0
const MERGE_RADIUS := 1.0
## Orbs lying in one cell this size fold together twice a second.
const MERGE_CELL := 2.0
const MERGE_EVERY_S := 0.5
const MAX_ORBS := 300
const FLOAT_HEIGHT := 0.35
const Layers := preload("res://scripts/presentation/threat_layers.gd")
const COLOUR := Layers.XP_COOL

var dropped: int = 0
var banked: int = 0
var merges: int = 0

var _pos := PackedVector3Array()
var _val := PackedInt32Array()
var _pulled := PackedByteArray()
var _speed := PackedFloat32Array()
var _phase := PackedFloat32Array()
var _merge_left: float = MERGE_EVERY_S
var _vacuum: bool = false
var _frozen: bool = false
var _t: float = 0.0
var _mm: MultiMesh
var _rng: RandomNumberGenerator

func _ready() -> void:
	add_to_group("xp_field")
	_rng = RunState.rng(RunState.STREAM_XP_VISUALS)
	Events.enemy_died.connect(_on_enemy_died)
	Events.level_state_changed.connect(_on_level_state)
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = true
	_mm.mesh = Resources.sphere(0.11, 6, 8)
	_mm.instance_count = MAX_ORBS
	_mm.visible_instance_count = 0
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Orbs"
	mmi.multimesh = _mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color.WHITE
	mmi.material_override = mat
	add_child(mmi)

# --- counts, for the HUD, the debug view and tests ------------------------------------------------

func count() -> int:
	return _pos.size()

func on_ground() -> int:
	var n := 0
	for v in _val:
		n += v
	return n

# --- drops ----------------------------------------------------------------------------------------

func _on_enemy_died(enemy: Node3D, xp: int) -> void:
	if enemy != null and xp > 0:
		drop(enemy.global_position, xp)

func drop(at: Vector3, value: int) -> void:
	if value <= 0:
		return
	dropped += value
	var p := Vector3(at.x, FLOAT_HEIGHT, at.z)
	var near := _nearest_resting(p, MERGE_RADIUS)
	if near < 0 and _pos.size() >= MAX_ORBS:
		near = _nearest_resting(p, INF)
		if near < 0:
			near = 0                      # every orb is in flight: ride on the first one
	if near >= 0:
		_val[near] += value
		merges += 1
		return
	_pos.append(p)
	_val.append(value)
	_pulled.append(0)
	_speed.append(0.0)
	_phase.append(_rng.randf() * TAU)

func _nearest_resting(p: Vector3, within: float) -> int:
	var best := -1
	var best_d := within * within
	for i in _pos.size():
		if _pulled[i] != 0:
			continue
		var d := Vector2(_pos[i].x - p.x, _pos[i].z - p.z).length_squared()
		if d <= best_d:
			best_d = d
			best = i
	return best

# --- each tick ------------------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	_t += delta
	if not _frozen:
		_attract(delta)
		_merge_left -= delta
		if _merge_left <= 0.0:
			_merge_left = MERGE_EVERY_S
			_merge_pass()
	_draw_orbs()

func _attract(delta: float) -> void:
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player == null or _pos.is_empty():
		return
	var health: Health = player.get_node_or_null("Health")
	if health != null and not health.is_alive():
		return
	var to_at := player.global_position + Vector3.UP * 0.8
	var magnet := RunState.value(RunState.XP_MAGNET)
	var i := _pos.size() - 1
	while i >= 0:
		var flat := Vector2(_pos[i].x - to_at.x, _pos[i].z - to_at.z).length()
		if _pulled[i] == 0 and (_vacuum or flat <= magnet):
			_pulled[i] = 1
		if _pulled[i] != 0:
			var top := VACUUM_SPEED if _vacuum else MAGNET_SPEED
			_speed[i] = minf(top, _speed[i] + MAGNET_ACCEL * delta)
			_pos[i] = _pos[i].move_toward(to_at, _speed[i] * delta)
			flat = Vector2(_pos[i].x - to_at.x, _pos[i].z - to_at.z).length()
		if flat <= PICKUP_RADIUS:
			_bank(i)
		i -= 1

func _bank(i: int) -> void:
	var v := _val[i]
	banked += v
	_remove(i)
	RunState.experience.add_xp(v)

func _remove(i: int) -> void:
	var last := _pos.size() - 1
	if i != last:
		_pos[i] = _pos[last]
		_val[i] = _val[last]
		_pulled[i] = _pulled[last]
		_speed[i] = _speed[last]
		_phase[i] = _phase[last]
	_pos.resize(last)
	_val.resize(last)
	_pulled.resize(last)
	_speed.resize(last)
	_phase.resize(last)

## Resting orbs that share a cell of MERGE_CELL fold into the lowest-numbered one there:
## one grouping, one fold, one compaction — linear in the number of orbs.
func _merge_pass() -> void:
	var first := {}
	var into := PackedInt32Array()
	into.resize(_pos.size())
	var folded := 0
	for i in _pos.size():
		into[i] = i
		if _pulled[i] != 0:
			continue
		var key := Vector2i(floori(_pos[i].x / MERGE_CELL), floori(_pos[i].z / MERGE_CELL))
		if first.has(key):
			var keeper: int = first[key]
			_val[keeper] += _val[i]
			_val[i] = 0
			into[i] = -1
			folded += 1
		else:
			first[key] = i
	if folded == 0:
		return
	merges += folded
	var w := 0
	for i in _pos.size():
		if into[i] < 0:
			continue
		if w != i:
			_pos[w] = _pos[i]
			_val[w] = _val[i]
			_pulled[w] = _pulled[i]
			_speed[w] = _speed[i]
			_phase[w] = _phase[i]
		w += 1
	_pos.resize(w)
	_val.resize(w)
	_pulled.resize(w)
	_speed.resize(w)
	_phase.resize(w)

## Same inline renderer, no per-orb script dispatch or extra normal state.
## Optional diagnostic capture re-submits exact current visual transforms to
## the actual MultiMesh and returns CPU draw arguments (not GPU readback).
func _draw_orbs(capture:Variant=null) -> void:
	var n:=_pos.size()
	_mm.visible_instance_count=n
	var reduced:=Accessibility.reduced
	var recording:=capture is Array
	var cool:=Layers.XP_COOL
	var pale_colour:=Layers.XP_PALE
	for i in n:
		var s:=clampf(1.0+0.42*log(float(_val[i]))/log(2.0),1.0,2.8)
		var phase:=_phase[i]
		var bob:=0.0 if reduced or _pulled[i]!=0 else sin(_t*3.2+phase)*.045
		var transform:=Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*s),_pos[i]+Vector3.UP*bob)
		var pale:=clampf((s-1.0)/1.8,0.0,1.0)*.35
		var intensity:=1.0 if reduced else 1.0+.12*sin(_t*5.0+phase)
		var tint:=cool.lerp(pale_colour,pale)*intensity
		tint.a=1.0
		_mm.set_instance_transform(i,transform)
		_mm.set_instance_color(i,tint)
		if recording:capture.append({"transform":transform,"color":tint})

func _on_level_state(state_name: String) -> void:
	match state_name:
		"RITUAL_COMPLETE":
			_vacuum = true
		"DEFEAT":
			_frozen = true
