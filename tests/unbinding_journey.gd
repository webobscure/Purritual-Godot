class_name UnbindingJourneyTree
extends "res://tests/newcomer_journey.gd"
## Only in test main loop, never installed in game. Shorten hunt with supplied
## ritual energy and deliver one lethal accepted hit to the real seeded actor.
## No direct victory-state/snapshot/scene assignment. All files disposable.
var beats:Array[String]=[]
var terminal_count:=0
var captures:=0

func _journey()->void:
	var path:=OS.get_environment("PURRITUAL_JOURNEY_USER").simplify_path()
	if not expect(path==OS.get_user_data_dir().simplify_path() and FileAccess.file_exists("user://.disposable-journey"),"isolated test or render profile"):return
	events=root.get_node("Events"); run_state=root.get_node("RunState"); language=root.get_node("Language")
	var how:=OS.get_environment("UNBINDING_CASE")
	var expected:=StringName(OS.get_environment("UNBINDING_BOSS"))
	var rendering:=DisplayServer.get_name()!="headless"
	if not rendering:root.size=Vector2i(1280,720)
	else: RenderingServer.render_loop_enabled=false # capture only the ending; leave normal physics/UI active
	var ru:=OS.get_environment("UNBINDING_LANGUAGE")=="ru"
	language.choose("ru" if ru else "en")
	var access:=root.get_node("Accessibility")
	if how=="quiet": access.choose_reduced(true)
	if how=="shadows_off": access.choose_graphics(&"graphics_shadows", false)
	var game:=await arrival(MAIN)
	if game==null:return
	await ticks(3)
	var guide:=get_first_node_in_group("first_run_guide")
	if is_instance_valid(guide) and guide.is_open():
		if not await click(guide._skip):return
	if not await hunt(game):return
	var hist:Node=game.get_node("RunHistoryRecorder"); var book:Node=game.get_node("BestiaryRecorder")
	if not rendering:
		if not expect(hist.use_test_profile("user://run_history_test_unbinding.json") and book.use_test_profile("user://bestiary_test_unbinding.json"),"sidecar recorders"):return
	hist.prepare();book.prepare()
	game.flow.run_finished.connect(func(_r):terminal_count+=1)
	events.victory_beat.connect(func(b):beats.append(b))
	game.player.auto_attack=false;game.waves.active=false;game.enemy_spawner.clear();game.spawner.set_enabled(false)
	if how=="practice":
		await key(KEY_ESCAPE)
		var menu:Node=game.get_node("PauseMenu")
		if not await click(menu.find_child("PracticeClearing",true,false)):return
		if not await click(menu.find_child("PracticeStart",true,false)):return
		var yard:=await arrival(YARD)
		if yard==null:return
		events.boss_defeated.emit();await ticks(5)
		if not expect(not yard.has_node("UnbindingEpilogue") and terminal_count==0 and not run_state.is_ordinary_clearing(),"practice yard cannot start or record a boss ending"):return
		_pass(how);return
	if how=="abandon":
		var old:int=run_state.run_number
		await key(KEY_R);await ticks(12)
		if not expect(run_state.run_number!=old and terminal_count==0 and not current_scene.has_node("UnbindingEpilogue"),"abandon never launches ending nor captures a terminal result"):return
		_pass(how);return
	if how=="defeat":
		game.player.health.apply_damage(100,game.player);await ticks(4)
		events.boss_defeated.emit();await ticks(4)
		if not expect(game.flow.state_name()=="DEFEAT" and not game.has_node("UnbindingEpilogue") and terminal_count==1 and hist.saved==1,"lost run stays lost, no ending on late defeat notification"):return
		_pass(how);return
	game.pit.add_energy(game.pit.target_energy-game.pit.energy)
	for i in 950:
		if game.flow.state_name()=="BOSS_FIGHT":break
		await ticks(1)
	var boss:Node3D=game.flow.boss
	if not expect(game.flow.state_name()=="BOSS_FIGHT" and boss.health.is_alive(),"normal meter, summon and combat state"):return
	if not expect(game.flow.selected_boss_id()==expected,"ordinary roster selected %s"%expected):return
	var fight_camera := root.get_camera_3d()
	var boss_instance := game._boss_model(boss) as Node3D
	var world_before := boss_instance.get_world_3d()
	var moon: DirectionalLight3D = game.get_node("Lighting/Moonlight")
	var before_shadow_values := [moon.directional_shadow_max_distance, root.positional_shadow_atlas_size, root.positional_shadow_atlas_quad_0, moon.shadow_enabled,
		root.positional_shadow_atlas_quad_1, root.positional_shadow_atlas_quad_2, root.positional_shadow_atlas_quad_3]
	if not expect(boss.health.apply_damage(boss.health.max_hp,game.player),"accepted Health hit on the actual boss"):return
	await ticks(4)
	var film:Node=game.get_node_or_null("UnbindingEpilogue")
	if how in ["trial","dev"]:
		if not expect(film==null and not run_state.is_ordinary_clearing() and hist.saved==0,"trial/dev exclusions"):return
		_pass(how);return
	# Keep simulation at 60 ticks even on a software renderer. Render only
	# sampled instants, always through the genuine current game camera.
	var stills := rendering and OS.get_environment("UNBINDING_STILLS_ONLY")=="1"
	var instants := [.27,1.30,2.95,4.35,6.65]
	var snap:RefCounted=game.flow.terminal_snapshot()
	if not expect(film!=null and snap!=null and game.flow.state_name()=="VICTORY" and film.boss_id==expected and terminal_count==1 and hist.saved==1,"cinematic exists only after one genuine durable outcome"):return
	if not expect(snap.boss_id==expected and film._god.get_script()==game._boss_model(boss).get_script() and film._cat.boss_id==expected,"same defeated mesh and normal breed model"):return
	if not expect(film._cat.body.mesh.get_surface_count()>0 and film._cat.skeleton.get_bone_count()>=40 and film._cat.body.get_blend_shape_value(film._cat.body.find_blend_shape_by_name(&"ritual_feline"))==1. and film._cat.pose._ears.size()==2,"real normal feline geometry, head, legs and eyes"):return
	if not expect(film._god==boss_instance and film._cam==fight_camera and root.get_camera_3d()==fight_camera and not root.disable_3d and film.find_children("*","Viewport",true,false).is_empty(),"real defeated actor and same unoccluded gameplay camera; no separate stage"):return
	var kitten: Node3D = game._kitten
	var serial: int = kitten.serial
	if not expect(film._cat==kitten.get_node("ModelRoot/RestoredBreed") and kitten.get_world_3d()==world_before and film._seal.get_world_3d()==world_before and not kitten.is_physics_processing(),"one real released breed and in-world seal in the original seeded clearing"):return
	var original_bits:int=book.profile.bits("boss/"+String(expected))
	if not expect((original_bits & 8)!=0,"actual defeated-boss bestiary stamp is present before any skip"):return
	var coat:Material=film._cat.body.get_surface_override_material(0)
	if expected==&"veiled_oracle":
		if not expect(coat is ShaderMaterial and coat.shader.resource_path.ends_with("/sphynx_skin.gdshader"),"hairless skin material rather than generic fur"):return
	if expected==&"briar_regent":
		if not expect(film._cat.rig.find_children("LynxTuft","MeshInstance3D",true,false).size()==2,"two real rig-following ear tufts"):return
	var saved:PackedStringArray=book.profile.durable_milestones()
	var instance:=film.get_instance_id()
	events.boss_defeated.emit();await ticks(3)
	if not expect(game.get_node("UnbindingEpilogue").get_instance_id()==instance and terminal_count==1 and hist.saved==1 and book.profile.bits("boss/"+String(expected))==original_bits and book.profile.durable_milestones()==saved,"repeated boss notification changes neither ending nor durable history/achievement facts"):return
	var pause_node:=root.get_node("Pause")
	if not rendering:
		pause_node.request(&"test_terminal_freeze"); var stopped:float=film.age
		await ticks(15)
		if not expect(is_equal_approx(film.age,stopped) and paused,"pause freezes film, no pause reason stolen"):return
		pause_node.release(&"test_terminal_freeze")
	if how=="escape_close":
		for _i in 320:
			if film._near_shadow_active: break
			await ticks(1)
		if not expect(film._near_shadow_active and moon.directional_shadow_max_distance<=12.,"Esc from active close-shot shadow fit"):return
		await key(KEY_ESCAPE)
	elif how=="restart_close":
		for _i in 320:
			if film._near_shadow_active: break
			await ticks(1)
		if not expect(film._near_shadow_active and moon.directional_shadow_max_distance<=12.,"near framing temporarily fits same Moonlight range"):return
		var before:int=run_state.run_number;await key(KEY_R);await ticks(15)
		if not expect(run_state.run_number!=before and not is_instance_valid(film) and not current_scene.has_node("UnbindingEpilogue") and not paused and terminal_count==1 and root.positional_shadow_atlas_size==before_shadow_values[1] and root.positional_shadow_atlas_quad_0==before_shadow_values[2] and current_scene.get_node("Lighting/Moonlight").directional_shadow_max_distance==before_shadow_values[0],"R during close shot restores exact root render settings"):return
		_pass(how);return
	if how=="restart":
		var before:int=run_state.run_number;await key(KEY_R);await ticks(15)
		if not expect(run_state.run_number!=before and not is_instance_valid(film) and not current_scene.has_node("UnbindingEpilogue") and not paused and terminal_count==1,"R during film discards scene without releasing end into new run"):return
		_pass(how);return
	if how in ["escape","escape_close"]:
		if how=="escape": await key(KEY_ESCAPE)
	elif how=="pad":
		for down in [true,false]:
			var e:=InputEventJoypadButton.new();e.button_index=JOY_BUTTON_B;e.device=0;e.pressed=down
			Input.parse_input_event(e);Input.flush_buffered_events();await ticks(2)
	else:
		var frame:=0
		var start_scale:Vector3=film._god.scale
		var anatomy_ok:=true
		var saw_fall:=false
		var saw_cut:=false
		var saw_cat:=false
		var saw_near_shadows:=false
		var shadow_preference_ok:=true
		while is_instance_valid(film) and not film.done and frame<980:
			anatomy_ok=anatomy_ok and not (film._god.visible and film._cat.visible) and film._god.scale.is_equal_approx(start_scale) and film._cat.scale.is_equal_approx(Vector3.ONE)
			saw_fall=saw_fall or (film._god.visible and film._god.current_state()=="defeat")
			saw_cut=saw_cut or (film._shard_insert and not film._god.visible and not film._cat.visible)
			saw_cat=saw_cat or film._cat.visible
			saw_near_shadows=saw_near_shadows or film._near_shadow_active
			shadow_preference_ok=shadow_preference_ok and moon.shadow_enabled==before_shadow_values[3] and root.positional_shadow_atlas_size==before_shadow_values[1] and root.positional_shadow_atlas_quad_1==before_shadow_values[4] and root.positional_shadow_atlas_quad_2==before_shadow_values[5] and root.positional_shadow_atlas_quad_3==before_shadow_values[6]
			var due: bool = captures<instants.size() and film.age>=instants[captures] if stills else film.age*8.>=captures
			if how in ["shadows_off", "quiet"]:
				shadow_preference_ok = shadow_preference_ok and moon.directional_shadow_max_distance==before_shadow_values[0] and root.positional_shadow_atlas_quad_0==before_shadow_values[2]
			if rendering and due:
				RenderingServer.render_loop_enabled=true
				await RenderingServer.frame_post_draw
				RenderingServer.render_loop_enabled=false
				if is_instance_valid(film) and not film.done:
					var img:=root.get_texture().get_image()
					img.resize(768,432,Image.INTERPOLATE_LANCZOS)
					if not expect(img.save_jpg("user://epilogue_%03d.jpg"%captures,.88)==OK,"rendered frame %d"%captures):return
					captures+=1
			if how=="quiet" and film._restored:
				if not expect(film.reduced and film._skip.text==("Продолжить" if ru else "Continue") and (not ru or film._folio.text.begins_with("ЭПИЛОГ")),"quiet two-view version and localized Continue"):return
				if not await click(film._skip):return
				break
			await ticks(1); frame+=1
		if not expect(shadow_preference_ok and saw_near_shadows==(how not in ["shadows_off","quiet"]),"near shadow fitting respects shadows-off and quiet; no shadow enablement toggles"):return
		if not expect(anatomy_ok and saw_fall and saw_cat and saw_cut==(how!="quiet"),"fixed-size native anatomical fall and restored cat never overlap; only normal mode inserts the in-world seal"):return
	await ticks(6)
	if not expect(beats==["fall","summoned","kitten","release","end"] and game.flow.terminal_snapshot()==snap and terminal_count==1 and hist.saved==1,"one ordered complete release for skip, continue and natural ending; same snapshot"):return
	if not expect(game.player.control_enabled and not paused and not root.disable_3d and not game.has_node("UnbindingEpilogue") and game.get_node("RunRecap").visible and game._kitten.is_physics_processing(),"released player, same gameplay kitten, recap entry"):return
	if not expect([moon.directional_shadow_max_distance, root.positional_shadow_atlas_size, root.positional_shadow_atlas_quad_0, moon.shadow_enabled,
		root.positional_shadow_atlas_quad_1, root.positional_shadow_atlas_quad_2, root.positional_shadow_atlas_quad_3]==before_shadow_values,"exact original light-range and viewport shadow settings after natural end/skip"):return
	if not expect(game._kitten==kitten and game._kitten.serial==serial and root.get_camera_3d()==fight_camera and not game.camera_rig.is_showcasing() and not game.has_node("BrokenWitnessSeal"),"identical cat instance, camera and world returned, transient seal discarded"):return
	if not expect(game._kitten.get_node("ModelRoot/RestoredBreed").boss_id==expected and not game._boss_model(boss).visible,"same ordinary breed remains in clearing instead of duplicate visible fallen boss"):return
	await key(KEY_TAB)
	if not expect(game.get_node("RunRecap")._card.visible,"Tab opens ordinary terminal recap"):return
	print("UNBINDING ",expected," case=",how," logical=",root.get_visible_rect()," frames=",captures)
	_pass(how)

func _pass(which:String)->void:
	print("checks: %d    failures: 0\nRESULT: ALL PASS (%s)"%[checks,which]);quit()
