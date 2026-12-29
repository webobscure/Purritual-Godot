extends SceneTree
# Test-only external driver. No tests, dev resources or source project mounted.
func _init() -> void: call_deferred("_probe")
func _ck(ok: bool, label: String) -> bool:
	print(("[PASS] " if ok else "[FAIL] ")+label)
	if not ok: quit(1)
	return ok
func _probe() -> void:
	var profile:=OS.get_environment("PURRITUAL_JOURNEY_USER").simplify_path()
	if not _ck(profile!="" and profile==OS.get_user_data_dir().simplify_path() and FileAccess.file_exists("user://.disposable-journey"),"disposable profile"): return
	if not _ck(FileAccess.file_exists("res://project.binary") and not ResourceLoader.exists("res://tests/connectivity_journey.gd") and not FileAccess.file_exists("res://project.godot"),"real runtime PCK, no source project/test"): return
	var main_path:=String(ProjectSettings.get_setting("application/run/main_scene"))
	if not _ck(main_path=="res://scenes/ui/title_menu.tscn","correct configured F5"): return
	if current_scene==null: change_scene_to_file(main_path)
	for i in 200:
		if current_scene!=null and current_scene.scene_file_path=="res://scenes/world/ritual_clearing.tscn":break
		await physics_frame
	if not _ck(current_scene!=null and current_scene.scene_file_path=="res://scenes/world/ritual_clearing.tscn","actual seeded F5 to clearing"):return
	var owner:=current_scene.get_node("World/DistrictWaymarks")
	var access:=root.get_node("Accessibility")
	if not _ck(owner.labels.size()==4 and owner.layout.seed==83,"four actual district signs, seed 83"):return
	var world:=current_scene.get_node("World")
	for zone:Dictionary in owner.layout.zones:
		var lm:=String(world.LANDMARKS[zone.id])
		var meshes:=world.get_node("Decor").find_children(lm+"*", "MultiMeshInstance3D",false,false)
		if not _ck(not meshes.is_empty() and meshes[0].is_visible_in_tree() and meshes[0].multimesh.instance_count>0,"mounted "+String(zone.id)+" landmark: "+lm):return
	for use_large in [false,true,false]:
		access.choose_large_text(use_large)
		for s:Label3D in owner.labels:
			if not _ck(s.font_size==access.type_px(owner.LABEL_FONT) and not s.text.is_empty(),"mounted %s at %s pt" % [s.name,s.font_size]):return
	print("RESULT: ALL PASS (packed world signs)");quit(0)
