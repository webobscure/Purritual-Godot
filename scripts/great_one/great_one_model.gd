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
	STATE_WINDUP: 0.12,
	STATE_RELEASE: 0.02,
	STATE_RECOVERY: 0.04,
	STATE_HIT: 0.03,
	STATE_DEFEAT: 0.15,
}

const PAW_TIP_BONE := "PawTip_R"
const FUR_MATERIALS := ["GreatOne_Cream", "GreatOne_Apricot", "GreatOne_Pale"]
const EYE_MATERIAL := "GreatOne_Eye"

var _anim: AnimationPlayer
var _skeleton: Skeleton3D
var _paw_tip_bone: int = -1
var _aura_lights: Array[OmniLight3D] = []
var _fur_materials: Array[BaseMaterial3D] = []
var _eye_materials: Array[BaseMaterial3D] = []
var _flash_left: float = 0.0
var _current_state: String = ""

func _ready() -> void:
	_build()
	play_state(STATE_IDLE)

func _process(delta: float) -> void:
	if _flash_left <= 0.0:
		return
	_flash_left = maxf(0.0, _flash_left - delta * 1000.0)
	var k := _flash_left / Balance.BOSS_HIT_REACTION_MS
	for mat in _fur_materials:
		mat.emission_enabled = _flash_left > 0.0
		mat.emission = Color(1, 1, 1)
		mat.emission_energy_multiplier = k * 0.9

# --- BossModel contract ---------------------------------------------------------------

func play_state(state: String, duration_ms: float = 0.0) -> void:
	if _anim == null or not _anim.has_animation(state):
		return
	_current_state = state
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

func set_facing(yaw: float, delta: float) -> void:
	rotation.y = lerp_angle(rotation.y, yaw, clampf(6.0 * delta, 0.0, 1.0))

func set_phase_aura(colour: Color) -> void:
	for light in _aura_lights:
		light.light_color = colour
	for mat in _eye_materials:
		# Eyes stay amber; the phase colour only bleeds in. Tinting the cream fur would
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
		# glTF has no loop flag. Only idle loops; every other state is a one-shot that
		# holds its last pose — a windup that looped would drop the paw just before the
		# strike. Loop mode is the same for every boss, so the shared clip is the right
		# place for it.
		for name in _anim.get_animation_list():
			_anim.get_animation(name).loop_mode = \
				Animation.LOOP_LINEAR if name == STATE_IDLE else Animation.LOOP_NONE

	_own_materials(model)

	# Contact shadow — large and soft, the strongest single cue that this thing has weight.
	var shadow := BlobShadow.create(3.4, 0.72)
	add_child(shadow)
	shadow.position = Vector3(0, 0.08, 0.25)

	# Aura: two low lights, recoloured per phase, as the placeholder had.
	for side in [-1.0, 1.0]:
		var light := OmniLight3D.new()
		light.light_color = Balance.PHASES[0]["aura"]
		light.light_energy = 2.2
		light.omni_range = 7.0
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
				if key in FUR_MATERIALS or key == EYE_MATERIAL:
					var own := source.duplicate() as BaseMaterial3D
					mesh_node.set_surface_override_material(i, own)
					if key == EYE_MATERIAL:
						_eye_materials.append(own)
					else:
						_fur_materials.append(own)
	for child in node.get_children():
		_own_materials(child)

func _find(node: Node, type_name: String) -> Node:
	if node.get_class() == type_name:
		return node
	for child in node.get_children():
		var found := _find(child, type_name)
		if found != null:
			return found
	return null
