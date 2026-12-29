class_name FeralReadabilityView
extends Node3D
## D13-B2 presentation actor only. Manual animation + lightweight planted-foot IK.
## No Enemy, combat, player controller, collision shapes or gameplay decisions.
const DIR := "res://assets/models/feral_readability/export/feral_"
const CLIPS: Array[StringName] = [&"idle", &"walk", &"run", &"attack", &"hit", &"death"]
const SPEED := {&"idle": 0.0, &"walk": .19736842105263155, &"run": 1.3953488372093024}
const FEET := ["FL", "FR", "HL", "HR"]
var variant := "ash"
var model: Node3D
var player: AnimationPlayer
var skeleton: Skeleton3D
var state: StringName = &"idle"
var age := 0.0
var speed := 0.0
var automatic_recovery := true
var move_actor := true
var contact_ik := true
var frozen := false
var floor_probe: Callable
var _speed_from := 0.0
var _blend_age := 1.0
var _blend_duration := .22
var _locks: Dictionary = {}
var _bones: Dictionary = {}
var _lengths: Dictionary = {}
static var _materials: Dictionary = {}

func _ready() -> void:
	model = (load(DIR + variant + ".glb") as PackedScene).instantiate()
	model.rotation.y = PI
	add_child(model)
	player = model.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	skeleton = model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	for clip in CLIPS:
		player.get_animation(clip).loop_mode = Animation.LOOP_LINEAR if clip in [&"idle", &"walk", &"run"] else Animation.LOOP_NONE
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		mesh.custom_aabb = AABB(Vector3(-1.5, -.3, -2), Vector3(3, 2, 4))
		for surface in mesh.mesh.get_surface_count():
			var role := mesh.mesh.surface_get_material(surface).resource_name.trim_prefix("FR_")
			mesh.set_surface_override_material(surface, material_for(role, variant))
	for prefix in FEET:
		var ids: Array[int] = []
		for i in range(4): ids.append(skeleton.find_bone("%s_%d" % [prefix, i]))
		_bones[prefix] = ids
		_lengths[prefix] = Vector2(skeleton.get_bone_rest(ids[1]).origin.length(), skeleton.get_bone_rest(ids[2]).origin.length())
	player.play(state, 0)
	player.advance(0)

static func material_for(role: String, mode: String) -> StandardMaterial3D:
	var key := role + ("_current" if mode == "current" else "_pigment")
	if not _materials.has(key):
		var material := EnemyConceptView.material_for(role).duplicate() as StandardMaterial3D
		if role == "Hide" and mode != "current":
			material.rim_enabled = false
			material.emission_enabled = false
		material.resource_name = "FeralB2_" + key
		_materials[key] = material
	return _materials[key]

func request_state(next: StringName, blend := .22) -> void:
	if state == &"death" or next == state: return
	var previous := state
	var phase := player.current_animation_position / maxf(player.current_animation_length, .001)
	state = next
	age = 0
	_speed_from = speed
	_blend_age = 0
	_blend_duration = blend
	player.play(next, blend)
	if previous in [&"walk", &"run"] and next in [&"walk", &"run"]:
		player.seek(phase * player.get_animation(next).length, false)
	player.advance(0)
	# Keep support through a blend; each paw releases at its incoming swing phase.
	# Death decelerates the existing travel over the blend instead of freezing momentum.

func foot_world(prefix: String) -> Vector3:
	return skeleton.global_transform * skeleton.get_bone_global_pose(_bones[prefix][3]).origin

func _ground(at: Vector3) -> float:
	return float(floor_probe.call(at)) if floor_probe.is_valid() else position.y - .006

func _stance(prefix: String) -> bool:
	if state in [&"idle", &"hit"]: return true
	if state == &"death": return age < .10
	if state == &"attack":
		if prefix.begins_with("H"): return age < .36 or age > .75
		var start := .86 if prefix == "FL" else 1.08
		var end := 1.12 if prefix == "FL" else 1.34
		return age < .27 or (age > .72 and (age < start or age > end))
	var duration := player.get_animation(state).length
	var offsets := {"HL":0.0,"FL":.25,"HR":.51,"FR":.77} if state == &"walk" else {"HL":0.0,"HR":.12,"FL":.47,"FR":.59}
	return fposmod(player.current_animation_position / duration + float(offsets[prefix]), 1.0) < (.76 if state == &"walk" else .43)

func advance(delta: float) -> void:
	if frozen: return
	age += delta
	_blend_age += delta
	var k := smoothstep(0, _blend_duration, _blend_age) if _blend_duration > 0 else 1.0
	speed = lerpf(_speed_from, float(SPEED.get(state, 0.0)), k)
	if move_actor: position += -basis.z * speed * delta
	skeleton.reset_bone_poses()
	player.advance(delta)
	if contact_ik: _place_feet()
	if automatic_recovery and state in [&"attack", &"hit"] and age >= player.get_animation(state).length:
		request_state(&"idle")

func _place_feet() -> void:
	for prefix in FEET:
		var foot := foot_world(prefix)
		var support := _stance(prefix)
		var floor_height := _ground(foot)
		if support and not _locks.has(prefix) and foot.y < floor_height + .075:
			_locks[prefix] = Vector3(foot.x, floor_height + .025, foot.z)
		if not support: _locks.erase(prefix)
		if _locks.has(prefix):
			_solve_leg(prefix, _locks[prefix])
		elif state != &"death" and foot.y < floor_height + .024:
			foot.y = floor_height + .024
			_solve_leg(prefix, foot)

func _aim(pose: Transform3D, origin_at: Vector3, end_at: Vector3) -> Transform3D:
	var direction := (end_at - origin_at).normalized()
	var turn := Quaternion(pose.basis.y.normalized(), direction)
	return Transform3D(Basis(turn) * pose.basis, origin_at)

func _solve_leg(prefix: String, world_target: Vector3) -> void:
	var ids: Array = _bones[prefix]
	var poses: Array[Transform3D] = []
	for id in ids: poses.append(skeleton.get_bone_global_pose(id))
	_solve_leg_sampled(prefix, world_target, ids, poses, skeleton.global_transform.affine_inverse())

## All sampled poses refer to this one solve; never reuse after a bone write, across feet or frames.
func _solve_leg_sampled(prefix: String, world_target: Vector3, ids: Array, poses: Array[Transform3D], to_skeleton: Transform3D) -> void:
	var foot := to_skeleton * world_target
	var ankle := foot + poses[2].origin - poses[3].origin
	var a := poses[0].origin
	var lengths: Vector2 = _lengths[prefix]
	var d := ankle - a
	# A support target beyond the leg's reach is released, never stretching the bone.
	if d.length() > lengths.x + lengths.y - .0002:
		_locks.erase(prefix)
		return
	var distance := maxf(d.length(), absf(lengths.x - lengths.y) + .0002)
	var direction := d.normalized()
	var along := (lengths.x * lengths.x - lengths.y * lengths.y + distance * distance) / (2 * distance)
	var pole := poses[1].origin - a
	pole = (pole - direction * pole.dot(direction)).normalized()
	var knee := a + direction * along + pole * sqrt(maxf(0, lengths.x * lengths.x - along * along))
	skeleton.set_bone_global_pose(ids[0], _aim(poses[0], a, knee))
	skeleton.set_bone_global_pose(ids[1], _aim(poses[1], knee, ankle))
	skeleton.set_bone_global_pose(ids[2], _aim(poses[2], ankle, foot))
	poses[3].origin = foot
	skeleton.set_bone_global_pose(ids[3], poses[3])
