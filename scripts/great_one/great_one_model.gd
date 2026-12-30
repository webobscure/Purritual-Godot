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

# The legacy seated rig remains a known-good fallback. This private
# standing pilot loads only when the exact new presentation resources
# are installed together; no actor/controller/clock depends on them.
const GLB := "res://assets/models/great_one/export/great_one.glb"
const STANDING_GLB := "res://assets/models/great_one/standing/great_one_standing.glb"
const STANDING_CLIPS := "res://assets/models/great_one/standing/standing_motion.res"
# Exact imported skin, skeleton rest/parents and all fitted clip tracks.
# Recomputed only from the actually verified final art+library; source and
# exported PCK must agree. The legacy old-sculpt fit remains separate.
const STANDING_SIGNATURE := "27815f937eb390a75a44e6b67cebc7710c905770a3b4d246db8a35527673f2e2"
const STANDING_LENGTHS := {
	STATE_IDLE: TAU / 2.2, STATE_CHASE: 28.0 / 24.0,
	STATE_WINDUP: .950, STATE_RELEASE: .500, STATE_RECOVERY: .260,
	STATE_HIT: .140, STATE_DEFEAT: 1.800,
}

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
const FUR_MATERIALS := ["GreatOne_Cream", "GreatOne_Apricot", "GreatOne_Pale", "GreatOne_Ash", "GreatOne_Shadow",
	"GreatOne_Original_LongSmoke_Mantle", "GreatOne_Original_LongSmoke_Locks"]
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
var _using_standing := false
var _freed_visual := false
const CHASE_STRIDE_M := 1.85

# Current 25-bone realism sculpt retained the old authored defeat translation.
# Full imported-skin measurements (120 Hz) reveal a ~20 cm gap at the 0.98 s
# contact beat. Apply ONLY vertical offsets on the existing native Hips keys.
# Zero at the attack→defeat blend and at the final still. No gameplay or new
# skeleton, no GLB edit, no scanning vertices each frame. See review proof.
const FALL_CONTACT_SIGNATURE := "050565e28774fd24e3b47c848881acb4c01711d56e0a1af984ee8abb2e874a35"
const FALL_CONTACT_Y := [
	0.0000000, 0.0000000, 0.0000000, 0.0000000, 0.0000000, 0.0000000, -0.0012983,
	-0.0186198, -0.0007980, 0.0018932, 0.0051043, 0.0051270, -0.0063259, 0.0012850,
	0.0005643, 0.0015275, 0.0117159, 0.0122794, 0.0191885, 0.0269163, 0.0259763,
	0.0025332, -0.0199760, -0.0316739, -0.0393573, -0.0527007, -0.0920068, -0.1435645,
	-0.1875682, -0.1952434, -0.1635796, -0.1101716, -0.1102630, -0.1278527, -0.1598688,
	-0.1713602, -0.1108657, -0.0647105, -0.0223014, 0.0116246, 0.0231184, 0.0229910,
	0.0267934, 0.0250063, 0.0165367, -0.0340410, -0.0621748, -0.0740274, -0.0736298,
	-0.0628093, -0.0219975, 0.0040946, 0.0000000, 0.0000000,
]

func _ready() -> void:
	_build()
	play_state(STATE_IDLE)

func _process(delta: float) -> void:
	var chasing := _current_state == STATE_CHASE
	var stride_m:=CHASE_STRIDE_M * maxf(.01,global_basis.get_scale().abs().z) if _freed_visual else CHASE_STRIDE_M
	if sample_ground_stride(chasing, delta, stride_m) and chasing and _anim != null:
		# The Fold keeps its authored GLB shuffle. Only its playback cadence
		# follows the real closing distance; a committed attack never does.
		var duration := _anim.get_animation(STATE_CHASE).length
		_anim.speed_scale = clampf(ground_stride.speed*duration/stride_m, 0., 3.)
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

## Only central epilogue may hand this exact visual to the released cat.
## Actor death/health/fight state remain terminal and unreachable from here.
func begin_freed_visual() -> void:
	if _current_state!=STATE_DEFEAT or not is_instance_valid(get_parent()) or not get_parent().has_meta("freed_guardian"):return
	_freed_visual=true
	_checked_walking_body=false;_walking_body=null;ground_stride=GroundStride.new()
	_flash_left=0.
	if is_instance_valid(_layer) and _layer._standing_gait!=null:_layer._standing_gait.reset()
	# The central adapter holds/blends the exact last native resting pose.
	# Resume ordinary clips on this same skeleton without a model swap.
	play_state(STATE_IDLE)
	set_process(true)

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
	var model: Node3D
	# The old verified fallback is still usable in a source checkout or
	# pack that has no standing pilot files. Validate the native clips and
	# their actual rig paths before selecting the new model; do not graft
	# this library or the exact old fall fit onto an incompatible rig.
	if ResourceLoader.exists(STANDING_GLB) and ResourceLoader.exists(STANDING_CLIPS):
		var standing := load(STANDING_GLB) as PackedScene
		var clips := load(STANDING_CLIPS) as AnimationLibrary
		if standing != null and clips != null:
			var candidate := standing.instantiate() as Node3D
			var candidate_sk := _find(candidate, "Skeleton3D") as Skeleton3D
			if _standing_asset_compatible(candidate, candidate_sk, clips):
				model = candidate
				_using_standing = true
				var player := AnimationPlayer.new()
				player.name = "StandingAnimationPlayer"
				candidate.add_child(player)
				player.root_node = NodePath("..")
				player.add_animation_library(&"", clips)
			else:
				candidate.free()
		if model == null:push_warning("GreatOneModel: standing presentation incompatible; using legacy rig")
	if model == null:
		var packed := load(GLB) as PackedScene
		if packed == null:
			push_error("GreatOneModel: %s failed to load" % GLB)
			return
		model = packed.instantiate()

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
	_install_defeat_contact_clip(model)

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

# Verify actual imported bone hierarchy and all native bone track paths.
# This is a presentation asset selection seam, not a game state gate.
static func _standing_asset_compatible(art: Node3D, skeleton: Skeleton3D, clips: AnimationLibrary) -> bool:
	if art == null or skeleton == null or skeleton.get_bone_count() != 35 or clips == null:
		return false
	for name in ["Root", "Hips", "Spine_01", "Spine_02", "Neck", "Head", "Scapula_L", "Scapula_R", "Leg_FrontL_Upper", "Leg_FrontL_Lower", "Leg_FrontL_Paw", "Leg_FrontR_Upper", "Leg_FrontR_Lower", "Leg_FrontR_Paw", "PawTip_R", "Leg_HindL_Upper", "Leg_HindL_Lower", "Leg_HindL_Hock", "Leg_HindL_Paw", "Leg_HindR_Upper", "Leg_HindR_Lower", "Leg_HindR_Hock", "Leg_HindR_Paw", "Tail_01", "Tail_02"]:
		if skeleton.find_bone(name) < 0:return false
	if clips.get_animation_list().size() != STANDING_LENGTHS.size():return false
	var relative := str(art.get_path_to(skeleton))
	for state in STANDING_LENGTHS:
		if not clips.has_animation(state):return false
		var clip := clips.get_animation(state)
		if absf(clip.length-float(STANDING_LENGTHS[state])) > .0001 or clip.get_track_count()!=skeleton.get_bone_count()*3:return false
		var track_keys: Dictionary = {}
		for i in clip.get_track_count():
			var kind := clip.track_get_type(i)
			var path := clip.track_get_path(i)
			if kind not in [Animation.TYPE_POSITION_3D, Animation.TYPE_ROTATION_3D, Animation.TYPE_SCALE_3D]:return false
			if str(path.get_concatenated_names()) != relative or path.get_subname_count()!=1 or skeleton.find_bone(path.get_subname(0))<0:return false
			var key := str(path.get_subname(0))+":"+str(kind)
			if track_keys.has(key) or clip.track_get_key_count(i)<2:return false
			track_keys[key]=true
	return _standing_signature(art, skeleton, clips) == STANDING_SIGNATURE

# Loaded art has not entered the scene tree and no runtime overrides or
# modifiers exist yet. Hash actual native importer output, not a filename
# or a source .glb byte stream that disappears in the exported PCK.
static func _standing_signature(art: Node3D, skeleton: Skeleton3D, clips: AnimationLibrary) -> String:
	if art == null or skeleton == null or clips == null:return ""
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(var_to_bytes([art.transform, str(art.get_path_to(skeleton)), skeleton.get_bone_count()]))
	for node: Node3D in art.find_children("*", "Node3D", true, false):
		digest.update(var_to_bytes([str(art.get_path_to(node)), node.transform, node.visible]))
	for bone in skeleton.get_bone_count():
		digest.update(var_to_bytes([skeleton.get_bone_name(bone), skeleton.get_bone_parent(bone), skeleton.get_bone_rest(bone),
			skeleton.get_bone_pose_position(bone), skeleton.get_bone_pose_rotation(bone), skeleton.get_bone_pose_scale(bone)]))
	for mesh: MeshInstance3D in art.find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh == null or mesh.skin == null or mesh.get_node_or_null(mesh.skeleton) != skeleton:return ""
		digest.update(var_to_bytes([str(art.get_path_to(mesh)), mesh.mesh.get_surface_count(), str(mesh.skeleton), mesh.layers, mesh.visible]))
		for bind in mesh.skin.get_bind_count():
			digest.update(var_to_bytes([mesh.skin.get_bind_bone(bind), mesh.skin.get_bind_name(bind), mesh.skin.get_bind_pose(bind)]))
		for i in mesh.mesh.get_surface_count():
			var a := mesh.mesh.surface_get_arrays(i)
			# Positions/topology/skin are the fitted-support authority. Include
			# normals/UV/color too so unauthorized sculpt/groom changes cannot
			# borrow validated native presentation identity. Texture files are
			# separately pinned/verified by the strict asset audit.
			digest.update(var_to_bytes([mesh.mesh.surface_get_primitive_type(i), a[Mesh.ARRAY_VERTEX], a[Mesh.ARRAY_NORMAL], a[Mesh.ARRAY_TEX_UV], a[Mesh.ARRAY_COLOR], a[Mesh.ARRAY_BONES], a[Mesh.ARRAY_WEIGHTS], a[Mesh.ARRAY_INDEX]]))
	for name in STANDING_LENGTHS:
		if not clips.has_animation(name):return ""
		var clip := clips.get_animation(name)
		digest.update(var_to_bytes([name, clip.length, clip.loop_mode, clip.step, clip.get_track_count()]))
		for track in clip.get_track_count():
			digest.update(var_to_bytes([clip.track_get_type(track), str(clip.track_get_path(track)), clip.track_get_interpolation_type(track), clip.track_get_interpolation_loop_wrap(track), clip.track_is_enabled(track), clip.track_get_key_count(track)]))
			for key in clip.track_get_key_count(track):
				digest.update(var_to_bytes([clip.track_get_key_time(track, key), clip.track_get_key_value(track, key), clip.track_get_key_transition(track,key)]))
	return digest.finish().hex_encode()

# This replacement happens before any playback, so the real attack/defeat
# cross-fade is still owned by AnimationPlayer. The shared imported resource
# must never be edited: clone only the defeat animation and use a local library.
func _install_defeat_contact_clip(art: Node3D) -> void:
	if _using_standing:
		# Signed source library was validated before this role-only replacement.
		# Preserve shared attack/gait resources, including their original tracks.
		var rest := preload("res://scripts/great_one/scottish_sternal.res") as Animation
		var shared := _anim.get_animation_library(&"")
		var role := AnimationLibrary.new()
		for key in shared.get_animation_list():
			role.add_animation(key, rest if key == STATE_DEFEAT else shared.get_animation(key))
		_anim.remove_animation_library(&"")
		_anim.add_animation_library(&"", role)
		return
	if _skeleton == null or _skeleton.get_bone_count() != 25 or _anim == null or not _anim.has_animation(STATE_DEFEAT):
		return
	var clip := _anim.get_animation(STATE_DEFEAT)
	var track := -1
	for i in clip.get_track_count():
		if clip.track_get_type(i) == Animation.TYPE_POSITION_3D and String(clip.track_get_path(i)).ends_with(":Hips"):
			track = i
			break
	if track < 0 or clip.track_get_key_count(track) != FALL_CONTACT_Y.size(): return
	if _defeat_contact_signature(art, _skeleton, clip, track) != FALL_CONTACT_SIGNATURE:
		return # Never apply this exact-sculpt correction to a different rig or skin.
	var corrected := clip.duplicate() as Animation
	for i in FALL_CONTACT_Y.size():
		if FALL_CONTACT_Y[i] == 0.: continue
		var p: Vector3 = corrected.track_get_key_value(track, i)
		p.y += float(FALL_CONTACT_Y[i])
		corrected.track_set_key_value(track, i, p)
	var imported := _anim.get_animation_library(&"")
	var local := AnimationLibrary.new()
	for name in imported.get_animation_list():
		local.add_animation(name, corrected if name == STATE_DEFEAT else imported.get_animation(name))
	_anim.remove_animation_library(&"")
	_anim.add_animation_library(&"", local)

# Tie the offline correction to the exact original imported skin, complete
# transform clip and local placement. Reject any other defeat track type
# (including value tracks with a different update mode) rather than guessing.
static func _defeat_contact_signature(art: Node3D, skeleton: Skeleton3D, clip: Animation, track: int) -> String:
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(var_to_bytes([clip.length, clip.loop_mode, clip.step, clip.get_track_count(), track]))
	for t in clip.get_track_count():
		var kind := clip.track_get_type(t)
		if kind not in [Animation.TYPE_POSITION_3D, Animation.TYPE_ROTATION_3D, Animation.TYPE_SCALE_3D]: return ""
		digest.update(var_to_bytes([kind, clip.track_get_path(t), clip.track_get_interpolation_type(t),
			clip.track_get_interpolation_loop_wrap(t), clip.track_is_enabled(t), clip.track_is_imported(t),
			clip.track_is_compressed(t), clip.track_get_key_count(t)]))
		for key in clip.track_get_key_count(t):
			digest.update(var_to_bytes([clip.track_get_key_time(t, key), clip.track_get_key_value(t, key),
				clip.track_get_key_transition(t, key)]))
	# Only local transforms, never the character's current world position/yaw.
	# The fixed Facing and model mounts also matter to the fitted contact.
	var mount := art.get_parent() as Node3D
	if mount == null or not mount.get_parent() is Node3D: return ""
	digest.update(var_to_bytes([art.transform, mount.transform, (mount.get_parent() as Node3D).transform]))
	for node: Node3D in art.find_children("*", "Node3D", true, false):
		if node is SkeletonModifier3D: continue # Runtime PoseLayer is not imported art.
		digest.update(var_to_bytes([art.get_path_to(node), node.transform, node.visible]))
	for bone in skeleton.get_bone_count():
		digest.update(var_to_bytes([skeleton.get_bone_name(bone), skeleton.get_bone_parent(bone), skeleton.get_bone_rest(bone),
			skeleton.get_bone_pose_position(bone), skeleton.get_bone_pose_rotation(bone), skeleton.get_bone_pose_scale(bone)]))
	for mesh: MeshInstance3D in art.find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh == null: continue
		digest.update(var_to_bytes([String(mesh.name), mesh.mesh.get_surface_count(), mesh.skeleton, mesh.layers, mesh.visible]))
		if mesh.skin != null:
			for bind in mesh.skin.get_bind_count():
				digest.update(var_to_bytes([mesh.skin.get_bind_bone(bind), mesh.skin.get_bind_name(bind), mesh.skin.get_bind_pose(bind)]))
		for i in mesh.mesh.get_surface_count():
			var a := mesh.mesh.surface_get_arrays(i)
			digest.update(var_to_bytes([mesh.mesh.surface_get_primitive_type(i), a[Mesh.ARRAY_VERTEX],
				a[Mesh.ARRAY_BONES], a[Mesh.ARRAY_WEIGHTS], a[Mesh.ARRAY_INDEX]]))
	return digest.finish().hex_encode()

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
