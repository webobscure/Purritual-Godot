class_name CatModelView
extends Node3D
## Presentation for an ordinary cat, driven by the rigged COMMON CAT model.
##
## Same seam as the procedural placeholder it replaces: the cat's state machine calls
## `set_pose(name, speed01)` and nothing else. No gameplay decision reads anything here,
## and nothing here reaches back into the cat.

const GLB := "res://assets/models/cats/common_cat/export/common_cat.glb"

## Long enough to read as a settle rather than a snap, short enough that a cat bolting
## from idle to run does not appear to hesitate.
const XFADE := 0.16

## `speed01` is 0..1 of top speed; it drives playback rate rather than a second clip, so
## walk and run each cover their own range of gaits.
const SLOWEST := 0.75
const FASTEST := 1.45

var _tree: AnimationTree
var _pose: String = CatPose.IDLE

func _ready() -> void:
	_build()

func set_pose(pose: String, speed01: float = 0.0) -> void:
	if _tree == null:
		return
	if pose != _pose:
		_pose = pose
		_tree.set("parameters/pose/transition_request", pose)
	var rate := 1.0
	if pose == CatPose.WALK or pose == CatPose.RUN:
		rate = lerpf(SLOWEST, FASTEST, clampf(speed01, 0.0, 1.0))
	_tree.set("parameters/speed/scale", rate)

func _build() -> void:
	var packed := load(GLB) as PackedScene
	if packed == null:
		push_error("CatModelView: %s failed to load" % GLB)
		return
	var model: Node3D = packed.instantiate()

	# The model faces +Z in its own space (nose at z = +0.279); this game, and the
	# placeholder this replaces, face -Z. Corrected once, here, rather than in every
	# place that spawns a cat. `tests/rig_test.gd` pins the model's native facing so this
	# correction cannot quietly become the wrong way round.
	var facing := Node3D.new()
	facing.name = "Facing"
	facing.rotation.y = PI
	add_child(facing)
	facing.add_child(model)

	var player := _find_player(model)
	if player == null:
		push_error("CatModelView: no AnimationPlayer in %s" % GLB)
		return

	# glTF carries no loop flag, so every clip imports as play-once. Looping is a property
	# of the clip itself and is identical for every cat, so setting it on the shared
	# imported resource is correct here — unlike a material, which has to be unique per
	# instance because instances change it.
	for name in player.get_animation_list():
		player.get_animation(name).loop_mode = Animation.LOOP_LINEAR

	_tree = AnimationTree.new()
	_tree.name = "AnimTree"
	add_child(_tree)
	_tree.anim_player = _tree.get_path_to(player)
	_tree.tree_root = _build_graph()
	_tree.active = true
	_tree.set("parameters/pose/transition_request", _pose)

	# Contact shadow, matching the placeholder's — without it the cat floats in the
	# clearing's low light.
	var shadow := BlobShadow.create(0.30, 0.55)
	add_child(shadow)
	shadow.position = Vector3(0, 0.05, 0.03)

## Seven clips into one transition node, then a time scale. A state machine would need a
## transition per ordered pair to say the same thing; a blend tree with a transition node
## says it once.
func _build_graph() -> AnimationNodeBlendTree:
	var graph := AnimationNodeBlendTree.new()

	var switch := AnimationNodeTransition.new()
	switch.xfade_time = XFADE
	switch.allow_transition_to_self = false
	switch.input_count = CatPose.ALL.size()
	for i in CatPose.ALL.size():
		switch.set_input_name(i, CatPose.ALL[i])
	graph.add_node("pose", switch, Vector2(420, 40))

	for i in CatPose.ALL.size():
		var clip := AnimationNodeAnimation.new()
		clip.animation = CatPose.ALL[i]
		graph.add_node(CatPose.ALL[i], clip, Vector2(80, 40 + i * 70))
		graph.connect_node("pose", i, CatPose.ALL[i])

	var rate := AnimationNodeTimeScale.new()
	graph.add_node("speed", rate, Vector2(700, 40))
	graph.connect_node("speed", 0, "pose")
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
