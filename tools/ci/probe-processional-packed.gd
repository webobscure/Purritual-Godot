extends SceneTree
## External QA host, never stored in the tested game PCK. Real title's seeded
## handoff and real EnemySpawner/Enemy AI; deterministic actor placement.
var failures:=0
var checks:=0

func expect(ok:bool,label:String)->void:
	checks+=1
	if not ok:failures+=1
	print("%s %s"%["[PASS]" if ok else "[FAIL]",label])
func _initialize()->void:call_deferred("_probe")
func _probe()->void:
	var screenshot:=OS.get_environment("PROCESSION_FRAME")
	var real_gui:=DisplayServer.get_name()!="headless"
	RenderingServer.render_loop_enabled=false
	expect(FileAccess.file_exists("res://project.binary") and not FileAccess.file_exists("res://project.godot") and not ResourceLoader.exists("res://tests/processional_actor_test.tscn"),"exact mounted packed project, no source test scenes")
	var title:String=ProjectSettings.get_setting("application/run/main_scene")
	expect(title=="res://scenes/ui/title_menu.tscn","packed normal title entry")
	if change_scene_to_file(title)!=OK:quit(1);return
	var g:Node
	for i in 280:
		await physics_frame
		if is_instance_valid(current_scene) and current_scene.scene_file_path=="res://scenes/world/ritual_clearing.tscn" and current_scene.flow.state_name()=="HUNT":
			g=current_scene;break
	expect(g!=null,"real packed title → seeded normal playable HUNT")
	if g==null:quit(1);return
	var reg=load("res://scripts/enemy/enemy_registry.gd")
	var meshes:MeshLibrary=load("res://assets/models/processional/export/actors.res")
	expect(meshes!=null and meshes.get_item_list().size()==28,"actual packaged baked library contains all 28 pieces")
	g.waves.active=false
	g.enemy_spawner.clear();g.spawner.set_enabled(false)
	for c in get_nodes_in_group("cats"):c.queue_free()
	g.player.auto_attack=false
	g.player.control_enabled=false
	g.player.health.grant_invulnerability(9999999)
	var at:Vector3=g.player.global_position
	for id:String in ["fast_shadow","skeleton_cultist","tiny_demon"]:
		var pos:=at+Vector3(-1.3,0,-1.67)
		if id=="skeleton_cultist":pos=at+Vector3(-2.2,0,-5.7)
		var e=g.enemy_spawner.spawn(reg.get_enemy(id),pos)
		var v=e._view
		expect(v._body.mesh==meshes.get_item_mesh(meshes.find_item_by_name("%s/body/1"%e.definition.look.shape)) and v._feet.size()==2,id+" actual spawned model uses baked parts")
		var warning:=false
		var resolved:=false
		for i in 450:
			await physics_frame
			if not is_instance_valid(e):break
			if not warning and e.windup_kind() in [&"lunge",&"ranged",&"melee"] and v.warning_visible(e.windup_kind()):
				warning=true
				if real_gui and id=="fast_shadow" and not screenshot.is_empty():
					await process_frame
					await process_frame
					RenderingServer.force_draw(false,1./60)
					var im:=root.get_texture().get_image()
					expect(im!=null and im.get_width()>=640 and im.save_png(screenshot)==OK,"native packed game rendered a live Fast Shadow warning frame")
			if warning and e.windup_kind()==&"":
				resolved=true;break
		expect(warning,id+" natural AI shows its real committed warning")
		expect(resolved,id+" naturally releases committed attack")
		g.enemy_spawner.remove(e)
		await physics_frame
	# Source/runtime regression separately exercises Feral support; keep route distinct.
	var feral=g.enemy_spawner.spawn(reg.get_enemy("shadow_creature"),at+Vector3(3,0,3))
	expect(feral._view.get_script().resource_path.contains("feral_view.gd") and feral._view.has_method("_support_floor_at"),"packed Feral remains the original paw-support actor")
	print("checks: %d    failures: %d\nRESULT: %s"%[checks,failures,"ALL PASS" if failures==0 else "FAILURES PRESENT"])
	quit(0 if failures==0 else 1)
