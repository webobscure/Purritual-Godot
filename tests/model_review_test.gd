extends Node
## The COMMON CAT review scene's animation mode: every clip can be reached, both views play
## it, and the panel names it. Keeps the review scene from rotting unnoticed.

const REVIEW := preload("res://scenes/dev/common_cat_model_review.tscn")

var checks: int = 0
var failures: int = 0
var _scene: Node
var _index: int = -1
var _frames: int = 0
var _wrong: Array[String] = []

func check(name: String, condition: bool, detail: String = "") -> void:
	checks += 1
	if not condition:
		failures += 1
	print("  [%s] %s%s" % ["PASS" if condition else "FAIL", name,
		("   " + detail) if detail != "" else ""])

func _ready() -> void:
	print("=== COMMON CAT — MODEL REVIEW, ANIMATION MODE ===")
	_scene = REVIEW.instantiate()
	add_child(_scene)
	_scene.set_animation_review(true)
	check("animation review builds a rigged and a procedural view",
		_scene._anim_rigged != null and _scene._anim_procedural != null)

func _process(_delta: float) -> void:
	_frames += 1
	if _frames % 12 != 0:
		return
	if _index >= 0:
		_verify(_scene.REVIEW_CLIPS[_index])
	_index += 1
	if _index >= _scene.REVIEW_CLIPS.size():
		_finish()
		return
	_scene.show_clip(_index)

func _verify(clip: String) -> void:
	var rigged: CatModelView = _scene._anim_rigged
	var procedural: CatView = _scene._anim_procedural
	var text: String = _scene.label.text
	if clip == CatPose.CAPTURED:
		if rigged.current_pose() != CatPose.CARRIED or procedural.current_pose() != CatPose.CARRIED:
			_wrong.append("captured: not shown over carried")
	elif rigged.current_pose() != clip or procedural.current_pose() != clip:
		_wrong.append("%s: rigged %s, procedural %s" % [clip, rigged.current_pose(), procedural.current_pose()])
	if not text.contains(clip.to_upper()):
		_wrong.append("%s: panel does not name it" % clip)

func _finish() -> void:
	set_process(false)
	check("all %d clips reachable, played by both views, named on the panel" % _scene.REVIEW_CLIPS.size(),
		_wrong.is_empty(), str(_wrong))
	_scene.show_clip(_scene.REVIEW_CLIPS.find(CatPose.CAPTURED))
	# A OneShot request is taken up on the tree's next update, not in the same frame.
	await get_tree().process_frame
	await get_tree().process_frame
	check("the capture startle fires when selected", _scene._anim_rigged.is_reacting())
	_scene.set_animation_review(false)
	check("leaving the mode hides the animated views", not _scene._anim_rigged.visible)
	print("\n=================================")
	print("checks: %d    failures: %d" % [checks, failures])
	print("RESULT: %s" % ("ALL PASS" if failures == 0 else "FAILURES PRESENT"))
	print("=================================")
	TestExit.quit(get_tree(), 0 if failures == 0 else 1)
