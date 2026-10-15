extends Node3D
## COMMON CAT — rig contract test.
##
## Since D5-M3B the game draws the C2 model (tests/c2_cat_test.gd); the Common Cat stays
## the one-switch rollback (CatVisualModel), so its contract is still held here in full.
##
## Checks what Godot actually receives from the GLB, not what Blender believed it wrote:
## the skeleton, the bone list, the chain that animation depends on, the skin bindings and
## the scale. A rig that is wrong here is wrong in the game, however good the Blender log
## looked.
##
## This does NOT touch gameplay: nothing is spawned into the clearing, CatView is not
## replaced, and the model is loaded into this test scene alone.

const GLB := "res://assets/models/cats/common_cat/export/common_cat.glb"

## The bone list is a contract. Animation authored against it must keep working, so a
## rename or a dropped bone has to fail here rather than silently break clips later.
const EXPECTED_BONES: Array[String] = [
	"Root", "Hips", "Spine_01", "Spine_02", "Neck", "Head", "Jaw",
	"Ear_L", "Ear_R", "Eye_L", "Eye_R",
	"Leg_FrontL_Upper", "Leg_FrontL_Lower", "Leg_FrontL_Paw",
	"Leg_FrontR_Upper", "Leg_FrontR_Lower", "Leg_FrontR_Paw",
	"Leg_BackL_Upper", "Leg_BackL_Lower", "Leg_BackL_Paw",
	"Leg_BackR_Upper", "Leg_BackR_Lower", "Leg_BackR_Paw",
	"Tail_01", "Tail_02", "Tail_03", "Tail_04",
]

## Parent -> child, the spine chain every clip leans on.
const CHAIN: Array[String] = ["Root", "Hips", "Spine_01", "Spine_02", "Neck", "Head", "Jaw"]

## The shape's dimensions are read from the build's freeze record rather than copied in
## here. A copied number goes stale the first time the shape changes on purpose — v2's
## did — and then the test either fails on a correct model or gets edited to pass.
const FREEZE := "res://assets/models/cats/common_cat/source/SHAPE_FREEZE.json"
const SIZE_TOLERANCE_M := 0.005

## Clip names are the same strings `set_pose()` takes; CatPose owns them.
const EXPECTED_CLIP_SECONDS := {
	"idle": 4.0, "walk": 1.0, "run": 2.0 / 3.0, "flee": 2.0 / 3.0, "alert": 2.5,
	"tired": 2.5, "carried": 1.5, "thrown": 1.0, "captured": 5.0 / 24.0,
}

var checks: int = 0
var failures: int = 0

var _view: CatModelView
var _skeleton_in_view: Skeleton3D
var _frames: int = 0
var _sampled := Vector3.ZERO
var _running: bool = false

func check(name: String, condition: bool, detail: String = "") -> void:
	checks += 1
	if not condition:
		failures += 1
	print("  [%s] %s%s" % ["PASS" if condition else "FAIL", name,
		("   " + detail) if detail != "" else ""])

func _ready() -> void:
	print("=== COMMON CAT — RIG TEST ===")
	if not ResourceLoader.exists(GLB):
		check("model is present", false, GLB)
		_report()
		return

	var packed := load(GLB) as PackedScene
	check("GLB loads as a scene", packed != null, GLB)
	if packed == null:
		_report()
		return

	var model: Node3D = packed.instantiate()
	add_child(model)

	var skeleton := _find_skeleton(model)
	check("scene contains a Skeleton3D", skeleton != null)
	if skeleton == null:
		_report()
		return

	_check_bones(skeleton)
	_check_skins(model, skeleton)
	_check_colours(model)
	_check_scale(model)
	_check_facing(skeleton)
	_check_posing(skeleton)
	_check_clips(model)
	_start_live_check()

func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for child in node.get_children():
		var found := _find_skeleton(child)
		if found != null:
			return found
	return null

func _check_bones(skeleton: Skeleton3D) -> void:
	var present: Array[String] = []
	for i in skeleton.get_bone_count():
		present.append(skeleton.get_bone_name(i))

	check("bone count is %d" % EXPECTED_BONES.size(),
		skeleton.get_bone_count() == EXPECTED_BONES.size(),
		"found=%d" % skeleton.get_bone_count())

	var missing: Array[String] = []
	for name in EXPECTED_BONES:
		if not present.has(name):
			missing.append(name)
	check("every contract bone is present", missing.is_empty(),
		"missing=%s" % str(missing) if not missing.is_empty() else "")

	var unexpected: Array[String] = []
	for name in present:
		if not EXPECTED_BONES.has(name):
			unexpected.append(name)
	check("no unexpected bones", unexpected.is_empty(),
		"extra=%s" % str(unexpected) if not unexpected.is_empty() else "")

	# A flat skeleton imports without complaint and animates wrong, so the chain is
	# spelled out instead of assumed.
	var broken: Array[String] = []
	for i in range(1, CHAIN.size()):
		var child_index := skeleton.find_bone(CHAIN[i])
		var parent_index := skeleton.find_bone(CHAIN[i - 1])
		if child_index < 0 or parent_index < 0 or skeleton.get_bone_parent(child_index) != parent_index:
			broken.append("%s<-%s" % [CHAIN[i - 1], CHAIN[i]])
	check("spine chain is parented Root..Jaw", broken.is_empty(),
		"broken=%s" % str(broken) if not broken.is_empty() else "")

	# Root carries the whole cat, so it must sit on the ground at the origin.
	var root := skeleton.find_bone("Root")
	var root_pos := skeleton.get_bone_global_rest(root).origin
	check("Root rests at the origin on the ground", root_pos.length() < 0.005,
		"root=%.3f,%.3f,%.3f" % [root_pos.x, root_pos.y, root_pos.z])

func _check_skins(model: Node3D, skeleton: Skeleton3D) -> void:
	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(model, meshes)
	check("every mesh is skinned to the skeleton", _all_skinned(meshes, skeleton),
		"meshes=%d" % meshes.size())
	check("model has the expected mesh count", meshes.size() == 8,
		"meshes=%d" % meshes.size())

## The model's colours are read from Palette by the build. What arrives in the game must
## be those colours: the build once wrote sRGB palette values into glTF's linear base
## colour unconverted, and every cat came out paler than the palette — the ginger
## markings a washed-out peach.
func _check_colours(model: Node3D) -> void:
	var want := {
		"CommonCat_Fur": Palette.COMMON_CAT_FUR,
		"CommonCat_FurGinger": Palette.COMMON_CAT_MARKING,
		"CommonCat_Pink": Palette.COMMON_CAT_PINK,
		"CommonCat_Eye": Palette.CAT_EYES,
	}
	var seen := {}
	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(model, meshes)
	for mesh in meshes:
		for i in mesh.mesh.get_surface_count():
			var mat := mesh.mesh.surface_get_material(i) as BaseMaterial3D
			if mat != null and want.has(mat.resource_name):
				seen[mat.resource_name] = mat.albedo_color
	var wrong: Array[String] = []
	for name in want:
		if not seen.has(name):
			wrong.append("%s missing" % name)
			continue
		var got: Color = seen[name]
		var expected: Color = want[name]
		if absf(got.r - expected.r) > 0.01 or absf(got.g - expected.g) > 0.01 or absf(got.b - expected.b) > 0.01:
			wrong.append("%s %s want %s" % [name, got, expected])
	check("material colours arrive as the Palette colours", wrong.is_empty(),
		str(wrong) if not wrong.is_empty() else "%d materials" % seen.size())

func _collect_meshes(node: Node, out: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D:
		out.append(node as MeshInstance3D)
	for child in node.get_children():
		_collect_meshes(child, out)

func _all_skinned(meshes: Array[MeshInstance3D], skeleton: Skeleton3D) -> bool:
	if meshes.is_empty():
		return false
	for mesh in meshes:
		if mesh.skin == null:
			print("      %s has no skin" % mesh.name)
			return false
		if mesh.get_node_or_null(mesh.skeleton) != skeleton:
			print("      %s is not bound to the skeleton" % mesh.name)
			return false
	return true

## Blender is +Z up and the cat runs along Y; Godot is +Y up and the cat runs along Z.
func _frozen_size() -> Vector3:
	var text := FileAccess.get_file_as_string(FREEZE)
	var record = JSON.parse_string(text)
	if typeof(record) != TYPE_DICTIONARY:
		return Vector3.ZERO
	var b: Dictionary = record["bounds_m"]
	return Vector3(float(b["x_max"]) - float(b["x_min"]),
		float(b["z_max"]) - float(b["z_min"]),
		float(b["y_max"]) - float(b["y_min"]))

func _check_scale(model: Node3D) -> void:
	var frozen := _frozen_size()
	check("freeze record is readable", frozen != Vector3.ZERO, FREEZE)
	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(model, meshes)
	var lo := Vector3(INF, INF, INF)
	var hi := Vector3(-INF, -INF, -INF)
	for mesh in meshes:
		if mesh.mesh == null:
			continue
		var box := mesh.mesh.get_aabb()
		var transform := mesh.global_transform
		for corner in 8:
			var point := transform * box.get_endpoint(corner)
			lo = lo.min(point)
			hi = hi.max(point)
	var size := hi - lo
	check("height matches the frozen shape",
		absf(size.y - frozen.y) < SIZE_TOLERANCE_M, "y=%.4f m  frozen %.4f" % [size.y, frozen.y])
	check("length matches the frozen shape",
		absf(size.z - frozen.z) < SIZE_TOLERANCE_M, "z=%.4f m  frozen %.4f" % [size.z, frozen.z])
	check("width matches the frozen shape",
		absf(size.x - frozen.x) < SIZE_TOLERANCE_M, "x=%.4f m  frozen %.4f" % [size.x, frozen.x])
	check("feet sit on y = 0", absf(lo.y) < SIZE_TOLERANCE_M, "y_min=%.4f m" % lo.y)
	check("model needs no scale correction",
		model.scale.is_equal_approx(Vector3.ONE), "scale=%s" % str(model.scale))

func _check_posing(skeleton: Skeleton3D) -> void:
	# Rotating a bone must carry its descendants. This is the one thing a GLB can get
	# wrong in a way that only shows up once something animates it.
	var neck := skeleton.find_bone("Neck")
	var head := skeleton.find_bone("Head")
	var before := skeleton.get_bone_global_pose(head).origin
	skeleton.set_bone_pose_rotation(neck, Quaternion(Vector3.UP, deg_to_rad(35.0)))
	skeleton.force_update_all_bone_transforms()
	var after := skeleton.get_bone_global_pose(head).origin
	check("rotating Neck moves Head", before.distance_to(after) > 0.005,
		"moved %.4f m" % before.distance_to(after))
	skeleton.reset_bone_poses()
	skeleton.force_update_all_bone_transforms()
	var restored := skeleton.get_bone_global_pose(head).origin
	check("resetting the pose restores the rest position",
		before.distance_to(restored) < 0.0005, "delta %.5f m" % before.distance_to(restored))

## The view corrects the model's facing, so the model's own facing is part of the
## contract: if a rebuild ever flips it, the correction becomes the wrong way round and
## every cat in the game runs backwards.
func _check_facing(skeleton: Skeleton3D) -> void:
	var jaw := skeleton.get_bone_global_rest(skeleton.find_bone("Jaw")).origin
	var tail := skeleton.get_bone_global_rest(skeleton.find_bone("Tail_02")).origin
	check("the model itself faces +Z", jaw.z > 0.2 and tail.z < 0.0,
		"jaw z=%.3f  tail z=%.3f" % [jaw.z, tail.z])

func _check_clips(model: Node3D) -> void:
	var player := _find_player(model)
	check("GLB carries an AnimationPlayer", player != null)
	if player == null:
		return
	var present := player.get_animation_list()
	var missing: Array[String] = []
	for pose in CatPose.ALL:
		if not present.has(pose):
			missing.append(pose)
	if not present.has(CatPose.CAPTURED):
		missing.append(CatPose.CAPTURED)
	check("one clip per pose in CatPose.ALL, plus the capture startle", missing.is_empty(),
		"missing=%s" % str(missing) if not missing.is_empty() else "clips=%d" % present.size())

	var wrong: Array[String] = []
	for pose in EXPECTED_CLIP_SECONDS:
		if not present.has(pose):
			continue
		var length: float = player.get_animation(pose).length
		if absf(length - float(EXPECTED_CLIP_SECONDS[pose])) > 0.02:
			wrong.append("%s=%.2fs" % [pose, length])
	check("clip lengths match what was authored", wrong.is_empty(),
		"off=%s" % str(wrong) if not wrong.is_empty() else "")

func _find_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for child in node.get_children():
		var found := _find_player(child)
		if found != null:
			return found
	return null

## Everything above tests the asset. This tests the view the game spawns when it is set
## to the Common Cat — what a rollback would put on screen.
func _start_live_check() -> void:
	_view = CatModelView.new()
	_view.name = "LiveCatView"
	_view.model = CatVisualModel.COMMON
	add_child(_view)
	_skeleton_in_view = _find_skeleton(_view)
	check("the view builds a skeleton", _skeleton_in_view != null)

	var player := _find_player(_view)
	var looping := player != null
	if player != null:
		for name in player.get_animation_list():
			var want := Animation.LOOP_NONE if name == CatPose.CAPTURED else Animation.LOOP_LINEAR
			if player.get_animation(name).loop_mode != want:
				looping = false
	check("every pose loops; the capture startle plays once", looping)

	if _skeleton_in_view != null:
		# The view rotates the model 180 degrees, so in the game's space the nose must
		# end up on -Z — which is where the rest of the game looks.
		var jaw := _view.global_transform * _skeleton_in_view.global_transform \
			* _skeleton_in_view.get_bone_global_rest(_skeleton_in_view.find_bone("Jaw")).origin
		check("the view turns the cat to face -Z", jaw.z < -0.2, "jaw z=%.3f" % jaw.z)
		_sampled = _leg_position()

	_view.set_pose(CatPose.WALK, 1.0)
	_running = true

func _leg_position() -> Vector3:
	var bone := _skeleton_in_view.find_bone("Leg_FrontL_Upper")
	return _skeleton_in_view.get_bone_global_pose(bone).origin

func _process(_delta: float) -> void:
	if not _running:
		return
	_frames += 1
	if _frames == 20:
		check("walk drives the skeleton", _leg_position().distance_to(_sampled) > 0.002,
			"moved %.4f m" % _leg_position().distance_to(_sampled))
		_sampled = _leg_position()
		_view.set_pose(CatPose.CARRIED)
	elif _frames == 60:
		check("switching pose keeps the skeleton moving",
			_leg_position().distance_to(_sampled) > 0.002,
			"moved %.4f m" % _leg_position().distance_to(_sampled))
		_running = false
		_report()

func _report() -> void:
	print("\n=================================")
	print("checks: %d    failures: %d" % [checks, failures])
	print("RESULT: %s" % ("ALL PASS" if failures == 0 else "FAILURES PRESENT"))
	print("=================================")
	TestExit.quit(get_tree(), 0 if failures == 0 else 1)
