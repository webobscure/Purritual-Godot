extends SceneTree
## Offline second half of refine_feline_footfalls.py; run on an isolated
## importer copy of the exact 4.7.2 project, never overwrite the approved GLB.
func _initialize() -> void: call_deferred("_bake")
func _bake() -> void:
	var path := "res://assets/models/cats/c2_cat/export/c2_cat.glb"
	if FileAccess.get_sha256(path) != "6af36a9f3acfd5ef9b4c033bc5139f76df1bbbf5f572bbf9dee0540bd41132ff":
		push_error("Only use in an isolated import of the temporary IK bake.")
		quit(1);return
	var scene := (load(path) as PackedScene).instantiate()
	var ap := scene.find_children("*","AnimationPlayer",true,false)[0] as AnimationPlayer
	var library := AnimationLibrary.new()
	for id in ["walk","tired","run","flee"]:
		var clip := ap.get_animation(id).duplicate() as Animation
		clip.loop_mode = Animation.LOOP_LINEAR
		library.add_animation(id, clip)
	var result := ResourceSaver.save(library,"res://assets/models/cats/c2_cat/export/ground_footfalls.res",ResourceSaver.FLAG_COMPRESS)
	scene.free()
	print("Baked four C2 ground clips: ", error_string(result))
	quit(0 if result == OK else 1)
