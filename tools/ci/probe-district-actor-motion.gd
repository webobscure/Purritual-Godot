extends SceneTree
## External to the PCK. A real title handoff, normal spawned AI and marks;
## isolate a free encounter site and freeze only the director's unrelated births.
var checks:=0
var failures:=0
func expect(ok:bool,label:String)->void:
	checks+=1
	if not ok:failures+=1
	print("%s %s"%["[PASS]" if ok else "[FAIL]",label])
func _initialize()->void:call_deferred("_probe")
func _probe()->void:
	var screenshot:=OS.get_environment("DISTRICT_FRAME")
	var gui:=DisplayServer.get_name()!="headless"
	RenderingServer.render_loop_enabled=false
	expect(FileAccess.file_exists("res://project.binary") and not FileAccess.file_exists("res://project.godot") and not ResourceLoader.exists("res://tests/district_actor_motion_test.tscn"),"exact mounted shipping package, no source test scene")
	var title:String=ProjectSettings.get_setting("application/run/main_scene")
	expect(title=="res://scenes/ui/title_menu.tscn","shipping title entry")
	if change_scene_to_file(title)!=OK:quit(1);return
	var g:Node
	for i in 300:
		await physics_frame
		if is_instance_valid(current_scene) and current_scene.scene_file_path=="res://scenes/world/ritual_clearing.tscn" and current_scene.flow.state_name()=="HUNT":
			g=current_scene;break
	expect(g!=null,"real packed title → seeded playable HUNT")
	if g==null:quit(1);return
	g.waves.set_physics_process(false);g.waves.run_time=120.;g.waves._upkeep=10.
	g.enemy_spawner.clear();g.spawner.set_enabled(false)
	for c in get_nodes_in_group("cats"):c.queue_free()
	g.player.auto_attack=false;g.player.control_enabled=false
	g.player.health.grant_invulnerability(9999999)
	var world=root.get_node("World")
	var at:=Vector3.INF;var away:=Vector3.ZERO
	var islands=load("res://scripts/enemy/marsh_islands.gd")
	for i in 32:
		var dir:=Vector3(cos(TAU*i/32),0,sin(TAU*i/32))
		var point:=dir*8.6
		if world.is_free(point,islands.ESCAPE_RADIUS) and world.is_free(point+dir*4.4,.7) and world.segment_clear(point,point+dir*4.4,.6):
			at=point;away=dir;break
	expect(at.is_finite(),"found free ground and full escape path in the real arena")
	if not at.is_finite():quit(1);return
	g.player.global_position=at+away*4.1
	for i in 18:await physics_frame
	var reg=load("res://scripts/enemy/enemy_registry.gd")
	for id:String in ["forest_rootsnarer","ruins_sentinel","graveyard_bellringer","marsh_lantern"]:
		var pos:Vector3=at if id!="ruins_sentinel" else at+away*2.15
		var e=g.enemy_spawner.spawn(reg.get_enemy(id),pos)
		var view=e._view
		var model:=false
		match id:
			"forest_rootsnarer":model=view._roots.size()==4 and view._gait.get_script().resource_path.ends_with("district_actor_motion.gd")
			"ruins_sentinel":model=view._boots.size()==2 and view._gait.get_script().resource_path.ends_with("district_actor_motion.gd")
			"graveyard_bellringer":model=view._clapper.mesh!=null and view._load_swing.get_script().resource_path.ends_with("district_actor_motion.gd")
			"marsh_lantern":model=view._chain.size()==3 and view._cage.has_node("LampCore") and view._load_swing.get_script().resource_path.ends_with("district_actor_motion.gd")
		expect(model,id+" produced correct compiled anatomy/suspension")
		var start:=false;var marked:=false;var ended:=false
		for i in 620:
			await physics_frame
			var kind:StringName=e.windup_kind()
			if kind!=&"":
				start=true
				if id=="forest_rootsnarer":marked=marked or e._root_snare.warning.is_visible_in_tree()
				elif id=="marsh_lantern":
					var manager=get_first_node_in_group("marsh_islands")
					if manager!=null:
						for site:Dictionary in manager.snapshot():
							if site.phase==&"warning" and site.view.get_node("Warning").is_visible_in_tree():marked=true
				else:marked=marked or view.warning_visible(kind)
			elif start:ended=true;break
			if gui and not screenshot.is_empty() and id=="graveyard_bellringer" and marked:
				await process_frame
				await process_frame
				RenderingServer.force_draw(false,1./60)
				var im:=root.get_texture().get_image()
				expect(root.get_camera_3d()!=null and root.get_camera_3d().is_position_in_frustum(e.global_position+Vector3.UP) and im!=null and im.get_width()>=640 and im.save_png(screenshot)==OK,"native packed gameplay camera captures active Bellringer and visible summon tell")
				screenshot=""
		expect(start and marked,id+" normal AI produced visible committed warning")
		expect(ended,id+" naturally released its warning")
		g.enemy_spawner.clear()
		for i in 24:await physics_frame
	print("checks: %d    failures: %d\nRESULT: %s"%[checks,failures,"ALL PASS" if failures==0 else "FAILURES PRESENT"])
	quit(0 if failures==0 else 1)
