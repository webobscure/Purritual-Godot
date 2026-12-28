class_name GreatOneModel
extends BossModel
## THE GREAT ONE, drawn by the rigged model built in tools/build_great_one.py.
##
## Exactly the replacement BossModel was written for: the GLB under ModelRoot, a script
## forwarding play_state() to its animations, and nothing else in the game changed. The
## state machine, hitbox, telegraph and every timing number still live in gameplay; this
## file only decides how the boss looks while gameplay decides what it does.
##
## The reference is a real cat — a cream and apricot longhair Scottish Fold. See the
## header of tools/build_great_one.py for what the model is meant to get right.

const GLB := "res://assets/models/great_one/export/great_one.glb"

## Cross-fades into each state. Short where the timing is the gameplay: the release must
## reach its contact pose at 0.10 s, so it barely blends at all — and it starts from the
## same cocked pose the windup ends on, so there is nothing to hide.
const BLEND := {
	STATE_IDLE: 0.25,
	STATE_CHASE: 0.22,
	STATE_WINDUP: 0.12,
	STATE_RELEASE: 0.02,
	STATE_RECOVERY: 0.04,
	STATE_HIT: 0.03,
	STATE_DEFEAT: 0.15,
}

const PAW_TIP_BONE := "PawTip_R"
const FUR_MATERIALS := ["GreatOne_Cream", "GreatOne_Apricot", "GreatOne_Pale", "GreatOne_Ash", "GreatOne_Shadow"]
const EYE_MATERIAL := "GreatOne_Eye"

## The boss's meshes draw on this render layer and no other. The arena is lit blue, which
## can swamp the smoke undercoat; a warm key that lights only this layer preserves its detail,
## and the phase aura lights everything BUT this layer, so the fur is never tinted — the
## aura shows on the ground around the boss and in the eyes. Cameras see every layer and
## the arena's own lights reach every layer, so nothing else changes.
const FUR_LAYER := 1 << 11
const FUR_KEY_ENERGY := 4.9
const FUR_KEY_RANGE := 11.0
const FUR_KEY_POSITION := Vector3(-1.0, 4.4, -4.5)   # above, in front, a little to the left

var _anim: AnimationPlayer
var _skeleton: Skeleton3D
var _layer: GreatOnePoseLayer
var _paw_tip_bone: int = -1
var _aura_lights: Array[OmniLight3D] = []
var _fur_materials: Array[BaseMaterial3D] = []
var _eye_materials: Array[BaseMaterial3D] = []
var _flash_left: float = 0.0
var _current_state: String = ""
const CHASE_STRIDE_M := 1.85

func _ready() -> void:
	_build()
	play_state(STATE_IDLE)

func _process(delta: float) -> void:
	var chasing := _current_state == STATE_CHASE
	if sample_ground_stride(chasing, delta, CHASE_STRIDE_M) and chasing and _anim != null:
		# The Fold keeps its authored GLB shuffle. Only its playback cadence
		# follows the real closing distance; a committed attack never does.
		var duration := _anim.get_animation(STATE_CHASE).length
		_anim.speed_scale = clampf(ground_stride.speed*duration/CHASE_STRIDE_M, 0., 3.)
	if _flash_left <= 0.0:
		return
	_flash_left = maxf(0.0, _flash_left - delta * 1000.0)
	var k := _flash_left / Balance.BOSS_HIT_REACTION_MS
	for mat in _fur_materials:
		mat.emission_enabled = _flash_left > 0.0
		mat.emission = Color(1, 1, 1)
		mat.emission_energy_multiplier = k * 0.9 * Accessibility.flash_gain()

# --- BossModel contract ---------------------------------------------------------------

func play_state(state: String, duration_ms: float = 0.0) -> void:
	if _anim == null or not _anim.has_animation(state):
		return
	_current_state = state
	_anim.speed_scale = 1.0
	var speed := 1.0
	if duration_ms > 0.0:
		var clip := _anim.get_animation(state)
		if clip != null and clip.length > 0.0:
			# The windup is authored at phase 1's 950 ms; phase 3's 560 ms is the same
			# clip played faster, never a second asset.
			speed = clip.length / (duration_ms / 1000.0)
	_anim.play(state, float(BLEND.get(state, 0.1)), speed)

func paw_tip_position() -> Vector3:
	if _skeleton == null or _paw_tip_bone < 0:
		return global_position
	return _skeleton.global_transform * _skeleton.get_bone_global_pose(_paw_tip_bone).origin

## Spheres along the skeleton, sized to the skin round each bone (measured on the fallen
## pose: the trunk lies 4.2 m thick, the head is 3.1 m across, the tail plume 1.4 m).
const BODY_SPHERES := [
	["Hips", 2.1], ["Spine_01", 2.1], ["Spine_02", 1.9], ["Neck", 1.6], ["Head", 1.55],
	["Leg_FrontL_Lower", 0.55], ["Leg_FrontL_Paw", 0.5], ["Leg_FrontR_Lower", 0.55], ["Leg_FrontR_Paw", 0.5],
	["Tail_01", 0.8], ["Tail_02", 0.75], ["Tail_03", 0.75], ["Tail_04", 0.75], ["Tail_05", 0.6],
]

func body_points() -> Array[Vector4]:
	if _skeleton == null:
		return super.body_points()
	var out: Array[Vector4] = []
	for entry in BODY_SPHERES:
		var bone := _skeleton.find_bone(String(entry[0]))
		if bone < 0:
			continue
		var pose := _skeleton.get_bone_global_pose(bone)
		# The bone's middle as well as its head, so a long bone leaves no gap.
		for along: float in [0.0, 0.5]:
			var local: Vector3 = pose.origin + pose.basis.y * (along * _bone_length(bone))
			var at: Vector3 = _skeleton.global_transform * local
			out.append(Vector4(at.x, at.y, at.z, float(entry[1])))
	return out

func _bone_length(bone: int) -> float:
	for child in _skeleton.get_bone_children(bone):
		return _skeleton.get_bone_rest(child).origin.length()
	return 0.3

func set_facing(yaw: float, delta: float) -> void:
	rotation.y = lerp_angle(rotation.y, yaw, clampf(6.0 * delta, 0.0, 1.0))

func set_phase_aura(colour: Color) -> void:
	for light in _aura_lights:
		light.light_color = colour
	for mat in _eye_materials:
		# Eyes stay amber; the phase colour only bleeds in. Tinting the smoke fur would
		# destroy the likeness — the same rule the 2D build and the placeholder follow.
		mat.emission = Palette.GREAT_ONE_EYES.lerp(colour, 0.35)

func flash_hit() -> void:
	_flash_left = Balance.BOSS_HIT_REACTION_MS

## The state most recently asked for. For tests and debug overlays only; gameplay keeps
## its own state and never reads this back.
func current_state() -> String:
	return _current_state

# --- construction ---------------------------------------------------------------------

func _build() -> void:
	var packed := load(GLB) as PackedScene
	if packed == null:
		push_error("GreatOneModel: %s failed to load" % GLB)
		return
	var model: Node3D = packed.instantiate()

	# The model faces +Z in its own space and the game faces -Z — the same convention and
	# the same correction as CatModelView. tests/boss_model_test.gd pins both facings.
	var facing := Node3D.new()
	facing.name = "Facing"
	facing.rotation.y = PI
	add_child(facing)
	facing.add_child(model)

	_skeleton = _find(model, "Skeleton3D") as Skeleton3D
	_anim = _find(model, "AnimationPlayer") as AnimationPlayer
	if _skeleton != null:
		_paw_tip_bone = _skeleton.find_bone(PAW_TIP_BONE)
	if _anim != null:
		# glTF has no loop flag. Idle and chase loop; every other state is a one-shot that
		# holds its last pose — a windup that looped would drop the paw just before the
		# strike. Loop mode is the same for every boss, so the shared clip is the right
		# place for it.
		for name in _anim.get_animation_list():
			_anim.get_animation(name).loop_mode = \
				Animation.LOOP_LINEAR if name in [STATE_IDLE, STATE_CHASE] else Animation.LOOP_NONE

	_own_materials(model)
	_set_fur_layer(model)

	# Head tracking, cheek lag and the idle ear twitch, applied after the clips each frame.
	if _skeleton != null:
		_layer = GreatOnePoseLayer.new()
		_layer.name = "PoseLayer"
		_layer.model = self
		_skeleton.add_child(_layer)

	# Contact shadow — large and soft, the strongest single cue that this thing has weight.
	var shadow := BlobShadow.create(3.4, 0.72)
	add_child(shadow)
	shadow.position = Vector3(0, 0.08, 0.25)

	# Warm key: the fur and nothing else.
	var key := OmniLight3D.new()
	key.name = "FurKey"
	key.light_color = Palette.GREAT_ONE_FUR_KEY
	key.light_energy = FUR_KEY_ENERGY
	key.omni_range = FUR_KEY_RANGE
	key.light_cull_mask = FUR_LAYER
	key.shadow_enabled = false
	add_child(key)
	key.position = FUR_KEY_POSITION

	# Aura: two low lights, recoloured per phase, as the placeholder had. They light the
	# ground round the boss, never the fur.
	for side in [-1.0, 1.0]:
		var light := OmniLight3D.new()
		light.light_color = Balance.PHASES[0]["aura"]
		light.light_energy = 2.2
		light.omni_range = 7.0
		light.light_cull_mask = 0xFFFFF & ~FUR_LAYER
		light.shadow_enabled = false
		add_child(light)
		light.position = Vector3(1.6 * side, 1.4, -0.5)
		_aura_lights.append(light)

## The hit flash and the phase tint change materials at runtime. Imported materials are
## shared by every instance of the GLB, so each one this model will change is duplicated
## onto this instance first — otherwise flashing one boss would flash any other, and the
## change would outlive the boss.
func _own_materials(node: Node) -> void:
	if node is MeshInstance3D:
		var mesh_node := node as MeshInstance3D
		if mesh_node.mesh != null:
			for i in mesh_node.mesh.get_surface_count():
				var source := mesh_node.get_active_material(i) as BaseMaterial3D
				if source == null:
					continue
				var key := source.resource_name
				var colored := mesh_node.mesh is ArrayMesh and \
					((mesh_node.mesh as ArrayMesh).surface_get_format(i) & Mesh.ARRAY_FORMAT_COLOR) != 0
				if colored or key in FUR_MATERIALS or key == EYE_MATERIAL:
					var own := source.duplicate() as BaseMaterial3D
					# The sculpt stores linear pigment in glTF COLOR_0; own
					# all colored materials, including the nose and pupils.
					if colored:
						own.vertex_color_use_as_albedo = true
						own.vertex_color_is_srgb = false
					mesh_node.set_surface_override_material(i, own)
					if key == EYE_MATERIAL:
						_eye_materials.append(own)
					elif key in FUR_MATERIALS:
						_fur_materials.append(own)
	for child in node.get_children():
		_own_materials(child)

func _set_fur_layer(node: Node) -> void:
	if node is VisualInstance3D:
		(node as VisualInstance3D).layers = FUR_LAYER
	for child in node.get_children():
		_set_fur_layer(child)

func _find(node: Node, type_name: String) -> Node:
	if node.get_class() == type_name:
		return node
	for child in node.get_children():
		var found := _find(child, type_name)
		if found != null:
			return found
	return null
