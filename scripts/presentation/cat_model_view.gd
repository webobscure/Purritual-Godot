class_name CatModelView
extends Node3D
## The rigged COMMON CAT — one of the two views CatPresentation can show.
##
## Answers to the same calls as the procedural CatView: `set_pose(name, speed01)` while it
## is shown, `sync_pose()` when it is switched in, `set_active()` when it is switched out.
## No gameplay decision reads anything here, and nothing here reaches back into the cat:
## every clip is in place, the throw's spin belongs to cat.gd, and playback rate follows
## the speed cat.gd reports, never the other way round.

const GLB := "res://assets/models/cats/common_cat/export/common_cat.glb"

## Playback rate range for locomotion, driven by speed01 from cat.gd.
const SLOWEST := 0.75
const FASTEST := 1.45

## Cross-fades by transition, 80-180 ms. Short where the change is a reaction (the
## alert freeze, being grabbed, leaving the hands), longer where it is a change of pace.
const BLEND_DEFAULT := 0.14
const BLEND := {
	"idle>walk": 0.18, "walk>idle": 0.18,
	"walk>run": 0.12, "run>walk": 0.14,
	"idle>alert": 0.08, "walk>alert": 0.08, "run>alert": 0.08,
	"alert>flee": 0.08, "flee>tired": 0.16, "tired>flee": 0.12,
	"run>flee": 0.10, "flee>run": 0.12,
	"flee>carried": 0.10, "tired>carried": 0.10, "alert>carried": 0.10,
	"idle>carried": 0.10, "walk>carried": 0.10, "run>carried": 0.10,
	"carried>thrown": 0.08, "thrown>flee": 0.10,
}

## The capture startle, layered over the carried loop.
const REACT_FADE_IN := 0.03
const REACT_FADE_OUT := 0.08

var _tree: AnimationTree
var _switch: AnimationNodeTransition
var _player: AnimationPlayer
var _pose: String = CatPose.IDLE
var _active: bool = true

func _ready() -> void:
	_build()

# --- the view API -----------------------------------------------------------------------

func set_pose(pose: String, speed01: float = 0.0) -> void:
	if _tree == null:
		return
	if pose != _pose:
		var previous := _pose
		_pose = pose
		_switch.xfade_time = float(BLEND.get("%s>%s" % [previous, pose], BLEND_DEFAULT))
		_tree.set("parameters/pose/transition_request", pose)
		# Exactly once, on the transition. cat.gd asks for CARRIED every frame while the
		# cat is held; only the change from something else fires the startle.
		if pose == CatPose.CARRIED:
			_tree.set("parameters/react/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
	_set_rate(pose, speed01)

## Called when this view is switched in. Takes the cat's current pose WITHOUT reacting to
## it: a cat already being carried when F9 is pressed was not just caught.
func sync_pose(pose: String, speed01: float = 0.0) -> void:
	_pose = pose
	if _tree == null:
		return
	_switch.xfade_time = 0.0
	_tree.set("parameters/pose/transition_request", pose)
	_tree.set("parameters/react/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_ABORT)
	_set_rate(pose, speed01)

## Shown and animating, or hidden and costing nothing.
func set_active(on: bool) -> void:
	_active = on
	visible = on
	if _tree != null:
		_tree.active = on

## The pose the blend tree is actually in. For tests and review only.
func current_pose() -> String:
	return String(_tree.get("parameters/pose/current_state")) if _tree != null else ""

## True while the capture startle is playing. For tests and review only.
func is_reacting() -> bool:
	return _tree != null and bool(_tree.get("parameters/react/active"))

# --- construction -----------------------------------------------------------------------

func _set_rate(pose: String, speed01: float) -> void:
	var rate := 1.0
	if pose in CatPose.LOCOMOTION:
		rate = lerpf(SLOWEST, FASTEST, clampf(speed01, 0.0, 1.0))
	_tree.set("parameters/speed/scale", rate)

func _build() -> void:
	var packed := load(GLB) as PackedScene
	if packed == null:
		push_error("CatModelView: %s failed to load" % GLB)
		return
	var model: Node3D = packed.instantiate()

	# The model faces +Z in its own space (nose at z = +0.279); this game faces -Z.
	# Corrected here, at the presentation root, never in gameplay. tests/rig_test.gd pins
	# both the model's native facing and the corrected one.
	var facing := Node3D.new()
	facing.name = "Facing"
	facing.rotation.y = PI
	add_child(facing)
	facing.add_child(model)

	_player = _find_player(model)
	if _player == null:
		push_error("CatModelView: no AnimationPlayer in %s" % GLB)
		return

	# glTF carries no loop flag. Every pose loops; the capture startle plays once. Loop
	# mode is a property of the clip and the same for every cat, so the shared imported
	# clip is the right place for it — nothing per-cat is written into shared resources.
	for name in _player.get_animation_list():
		_player.get_animation(name).loop_mode = \
			Animation.LOOP_NONE if name == CatPose.CAPTURED else Animation.LOOP_LINEAR

	_tree = AnimationTree.new()
	_tree.name = "AnimTree"
	add_child(_tree)
	_tree.anim_player = _tree.get_path_to(_player)
	_tree.tree_root = _build_graph()
	_tree.active = _active
	_tree.set("parameters/pose/transition_request", _pose)

	# Contact shadow, matching the procedural view's.
	var shadow := BlobShadow.create(0.30, 0.55)
	add_child(shadow)
	shadow.position = Vector3(0, 0.05, 0.03)

## pose clips -> Transition "pose" -> OneShot "react" (capture startle) -> TimeScale -> out.
## Every pose is exclusive and gameplay decides every change, so a transition node says
## what a state machine would need a transition per ordered pair to say.
func _build_graph() -> AnimationNodeBlendTree:
	var graph := AnimationNodeBlendTree.new()

	_switch = AnimationNodeTransition.new()
	_switch.xfade_time = BLEND_DEFAULT
	_switch.allow_transition_to_self = false
	_switch.input_count = CatPose.ALL.size()
	for i in CatPose.ALL.size():
		_switch.set_input_name(i, CatPose.ALL[i])
	graph.add_node("pose", _switch, Vector2(420, 40))
	for i in CatPose.ALL.size():
		var clip := AnimationNodeAnimation.new()
		clip.animation = CatPose.ALL[i]
		graph.add_node(CatPose.ALL[i], clip, Vector2(80, 40 + i * 70))
		graph.connect_node("pose", i, CatPose.ALL[i])

	var react := AnimationNodeOneShot.new()
	react.fadein_time = REACT_FADE_IN
	react.fadeout_time = REACT_FADE_OUT
	graph.add_node("react", react, Vector2(640, 40))
	var startle := AnimationNodeAnimation.new()
	startle.animation = CatPose.CAPTURED
	graph.add_node(CatPose.CAPTURED, startle, Vector2(420, 640))
	graph.connect_node("react", 0, "pose")
	graph.connect_node("react", 1, CatPose.CAPTURED)

	var rate := AnimationNodeTimeScale.new()
	graph.add_node("speed", rate, Vector2(860, 40))
	graph.connect_node("speed", 0, "react")
	graph.connect_node("output", 0, "speed")
	return graph

func _find_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for child in node.get_children():
		var found := _find_player(child)
		if found != null:
			return found
	return null
