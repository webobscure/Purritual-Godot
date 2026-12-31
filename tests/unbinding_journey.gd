class_name UnbindingJourneyTree
extends "res://tests/newcomer_journey.gd"
## Only in test main loop, never installed in game. Shorten hunt with supplied
## ritual energy and deliver one lethal accepted hit to the real seeded actor.
## No direct victory-state/snapshot/scene assignment. All files disposable.
const Geometry := preload("res://scripts/presentation/unbinding/visible_geometry.gd")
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
	if rendering and OS.get_environment("UNBINDING_BATTLE_STILL")=="1":
		# Let the encounter take its normal facing before the review hit.
		await ticks(70)
		RenderingServer.render_loop_enabled=true
		await RenderingServer.frame_post_draw
		RenderingServer.render_loop_enabled=false
		if not expect(root.get_texture().get_image().save_jpg("user://battle.jpg",.94)==OK,"live battle still"):return
	var fight_camera := root.get_camera_3d()
	var boss_instance := game._boss_model(boss) as Node3D
	var world_before := boss_instance.get_world_3d()
	var shell:Node3D=boss.get_node("ModelRoot/MonsterShell")
	var native_rows:=_native_rows(boss_instance,shell)
	if not expect(shell.is_visible_in_tree() and shell.get_child_count()==19 and native_rows.all(func(row):return row.node.layers==0),"biped is visible and the inner cat is concealed"):return
	if not expect(native_rows.size()>0,"actual boss mesh and Skin identities before the lethal hit"):return
	var moon: DirectionalLight3D = game.get_node("Lighting/Moonlight")
	var before_shadow_values := [moon.directional_shadow_max_distance, root.positional_shadow_atlas_size, root.positional_shadow_atlas_quad_0, moon.shadow_enabled,
		root.positional_shadow_atlas_quad_1, root.positional_shadow_atlas_quad_2, root.positional_shadow_atlas_quad_3]
	if not expect(boss.health.apply_damage(boss.health.max_hp,game.player),"accepted Health hit on the actual boss"):return
	await ticks(4)
	var film:Node=game.get_node_or_null("UnbindingEpilogue")
	var mix:=root.get_node("AudioManager")
	if how in ["trial","dev"]:
		if not expect(film==null and not run_state.is_ordinary_clearing() and hist.saved==0,"trial/dev exclusions"):return
		_pass(how);return
	# Keep simulation at 60 ticks even on a software renderer. Render only
	# sampled instants, always through the genuine current game camera.
	var stills := rendering and OS.get_environment("UNBINDING_STILLS_ONLY")=="1"
	var instants := [.27,1.30,2.75,3.16,3.56,4.35,6.65]
	var capture_rate := 24. if OS.get_environment("UNBINDING_BATTLE_STILL")=="1" else 8.
	var snap:RefCounted=game.flow.terminal_snapshot()
	if not expect(film!=null and snap!=null and game.flow.state_name()=="VICTORY" and film.boss_id==expected and terminal_count==1 and hist.saved==1,"cinematic exists only after one genuine durable outcome"):return
	if not expect(snap.boss_id==expected and film._god==boss_instance and film._cat.boss_id==expected and _same_native(native_rows,boss_instance),"one exact defeated guardian geometry, same scene and resources"):return
	if not expect(film._god==boss_instance and film._cam==fight_camera and root.get_camera_3d()==fight_camera and not root.disable_3d and film.find_children("*","Viewport",true,false).is_empty(),"real defeated actor and same unoccluded gameplay camera; no separate stage"):return
	var kitten: Node3D = game._kitten
	var serial: int = kitten.serial
	if not expect(film._cat==kitten.get_node("ModelRoot/FreedGuardian") and kitten.get_world_3d()==world_before and film._seal.get_world_3d()==world_before and not kitten.is_physics_processing(),"one ordinary gameplay proxy, hidden C2, same-world ritual seal"):return
	var original_bits:int=book.profile.bits("boss/"+String(expected))
	if not expect((original_bits & 8)!=0,"actual defeated-boss bestiary stamp is present before any skip"):return
	if not expect(not kitten.get_node("ModelRoot/Presentation").visible and not kitten.has_node("ModelRoot/RestoredBreed") and boss.collision_layer==0 and boss.collision_mask==0 and not boss.is_physics_processing(),"generic presentation hidden, old accepted-dead collider and AI retired"):return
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
		var start_scale:float=film._god.global_basis.x.length()
		var anatomy_ok:=true
		var saw_fall:=false
		var saw_shrink:=false
		var last_scale:=1.
		var adult_size_ok:=true
		var seal_at:Vector3=film._seal.global_position
		var seal_ok:=true
		var drew_seal:=false
		var seal_finished:=false
		var saw_cat:=false
		var saw_near_shadows:=false
		var shadow_preference_ok:=true
		var expected_break: float = film.SHRINK_BEGIN
		var expected_call: float = film.CAT_AT_TIME if film.reduced else film.TAKEOFF
		var crash_at := -1.
		var call_at := -1.
		var crash: String = mix.UnbindingSfx.BREAKS[expected]
		while is_instance_valid(film) and not film.done and frame<980:
			var seconds: float = film.age*(film.TOTAL/film.QUIET_TOTAL if film.reduced else 1.)
			if crash_at<0. and mix.instances(crash)>0: crash_at=seconds
			if call_at<0. and mix.instances("kitten_call")>0: call_at=seconds
			var marked:bool=film._seal.is_visible_in_tree()
			if film._settled:
				adult_size_ok=adult_size_ok and film._small_body_length>=.40 and film._small_body_length<=.80
			seal_ok=seal_ok and film._seal.global_position.is_equal_approx(seal_at) and film._seal.global_position.y>.029 and film._seal.global_position.y<.050
			seal_ok=seal_ok and marked==(not film.reduced and film.age<film.FADE_END) and film._seal.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			drew_seal=drew_seal or marked
			seal_finished=seal_finished or not marked
			var relative:float=film._god.global_basis.x.length()/start_scale
			var sc:Vector3=film._god.global_basis.get_scale().abs()
			anatomy_ok=anatomy_ok and film._god==boss_instance and film._god.is_visible_in_tree() and not kitten.visible and _same_native(native_rows,boss_instance) and not film._shard_insert and film._god_alpha==1. and film._cat_alpha==0.
			anatomy_ok=anatomy_ok and relative<=last_scale+.001 and relative>0. and absf(sc.x-sc.y)<.0002 and absf(sc.x-sc.z)<.0002
			last_scale=relative
			if film.reduced and film._settled:anatomy_ok=anatomy_ok and (absf(relative-1.)<.001 or absf(relative-film._target_scale)<.001)
			saw_shrink=saw_shrink or relative<.8
			saw_fall=saw_fall or film._god.current_state()=="defeat"
			saw_cat=saw_cat or (film._settled and absf(relative-film._target_scale)<.001)
			saw_near_shadows=saw_near_shadows or film._near_shadow_active
			shadow_preference_ok=shadow_preference_ok and moon.shadow_enabled==before_shadow_values[3] and root.positional_shadow_atlas_size==before_shadow_values[1] and root.positional_shadow_atlas_quad_1==before_shadow_values[4] and root.positional_shadow_atlas_quad_2==before_shadow_values[5] and root.positional_shadow_atlas_quad_3==before_shadow_values[6]
			var due: bool = captures<instants.size() and film.age>=instants[captures] if stills else film.age*capture_rate>=captures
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
			if how=="quiet" and film._restored and saw_cat:
				if not expect(film.reduced and film._skip.text==("Продолжить" if ru else "Continue") and (not ru or film._folio.text.begins_with("ЭПИЛОГ")),"quiet two-view version and localized Continue"):return
				if not await click(film._skip):return
				break
			await ticks(1); frame+=1
		if not expect(adult_size_ok,"actual same guardian body measured to adult cat dimensions"):return
		if not expect(absf(crash_at-expected_break)<.06 and absf(call_at-expected_call)<.06,
			"armour and kitten follow the visible beats at %.3f and %.3f"%[crash_at,call_at]):return
		if not expect(seal_ok and seal_finished and drew_seal==(how!="quiet"),"original five-glyph inscription stays fixed under the same world actor; it ebbs before hand-off, and is omitted for reduced motion"):return
		if not expect(shadow_preference_ok and saw_near_shadows==(how not in ["shadows_off","quiet"]),"near shadow fitting respects shadows-off and quiet; no shadow enablement toggles"):return
		if not expect(anatomy_ok and saw_fall and saw_cat and saw_shrink,"continuous same-model floor-pivot scale, no visible second animal, quiet uses same two stills"):return
	await ticks(6)
	if not expect(mix.instances("kitten_call")==0 and mix.instances(mix.UnbindingSfx.BREAKS[expected])==0,
		"no ending voices after skip or handoff"):return
	if not expect(beats==["fall","summoned","kitten","release","end"] and game.flow.terminal_snapshot()==snap and terminal_count==1 and hist.saved==1,"one ordered complete release for skip, continue and natural ending; same snapshot"):return
	if not expect(game.player.control_enabled and not paused and not root.disable_3d and not game.has_node("UnbindingEpilogue") and game.get_node("RunRecap").visible and game._kitten.is_physics_processing(),"released player, same gameplay kitten, recap entry"):return
	if not expect([moon.directional_shadow_max_distance, root.positional_shadow_atlas_size, root.positional_shadow_atlas_quad_0, moon.shadow_enabled,
		root.positional_shadow_atlas_quad_1, root.positional_shadow_atlas_quad_2, root.positional_shadow_atlas_quad_3]==before_shadow_values,"exact original light-range and viewport shadow settings after natural end/skip"):return
	if not expect(game._kitten==kitten and game._kitten.serial==serial and root.get_camera_3d()==fight_camera and not game.camera_rig.is_showcasing() and not game.has_node("BrokenWitnessSeal"),"identical cat instance, camera and world returned, transient seal discarded"):return
	var survivor:Node3D=game._kitten.get_node("ModelRoot/FreedGuardian")
	if not expect(survivor.boss_id==expected and survivor.guardian==boss_instance and game._boss_model(boss)==null and game._kitten.is_ancestor_of(boss_instance) and _same_native(native_rows,boss_instance) and not game._kitten.get_node("ModelRoot/Presentation").visible,"same real boss model remains as one ordinary gameplay cat after handoff"):return
	if not expect(not shell.visible and native_rows.all(func(row):return row.node.layers==(1<<11)),"only the ordinary cat is drawn after release"):return
	var ground=load("res://scripts/presentation/unbinding/rendered_floor.gd").new()
	ground.read(game)
	var actual_floor:=_clearance(boss_instance,ground)
	if not expect(actual_floor>=-.025 and actual_floor<=.035 and boss.collision_layer==0 and boss.collision_mask==0 and not boss.health.is_alive(),"same visible adult-size cat remains grounded and old hostile body disabled"):return
	if not expect(survivor._floor.rows_count>0,"same native skinned/rigid floor support cache, not a proxy capsule"):return
	if how=="natural":
		# Exercise genuine resumed controls and cat AI for enough time to
		# see the model rise. Auditing the full native geometry independently
		# prevents a cheap lower-envelope support cache hiding penetration.
		var floor_ok:=true
		var start_hp:int=game.player.health.hp
		for follow in range(18):
			var diff:Vector3=kitten.global_position-game.player.global_position
			if Vector2(diff.x,diff.z).length()>.65:movement(diff)
			else:_stop_moving()
			await ticks(5)
			var actual:=_clearance(boss_instance,ground)
			if actual<-.025 or actual>.040:print("Release clearance ",actual," at ",kitten.global_position," tick ",follow)
			floor_ok=floor_ok and actual>=-.025 and actual<=.040 and _same_native(native_rows,boss_instance)
		_stop_moving()
		if not expect(floor_ok and game.player.health.hp==start_hp and game._kitten==kitten and kitten.serial==serial and terminal_count==1 and hist.saved==1,"actual rise/motion remains on floor and same model, no hostile attack or new victory"):return
	await key(KEY_TAB)
	if not expect(game.get_node("RunRecap")._card.visible,"Tab opens ordinary terminal recap"):return
	print("UNBINDING ",expected," case=",how," logical=",root.get_visible_rect()," frames=",captures)
	_pass(how)

# Measure against the actual opaque floor, including the raised pit lid.
# Use every posed vertex independently of the runtime support cache.
func _clearance(model:Node3D,ground:RefCounted)->float:
	var support:Array[Vector3]=[Vector3.INF]
	var box:AABB=Geometry.bounds(model,[],false,Vector3.ZERO,[],support)
	var gap:=box.position.y
	for i in range(1,support.size()):
		var p:=support[i]
		if p.y<gap+ground.max_height:
			gap=minf(gap,p.y-ground.height_at(Vector2(p.x,p.z)))
	return gap

func _native_rows(model:Node3D,shell:Node3D)->Array[Dictionary]:
	var rows:Array[Dictionary]=[]
	for m in model.find_children("*","MeshInstance3D",true,false):
		if m.mesh==null or not m.is_visible_in_tree() or not shell._cat_layers.has(m):continue
		var name_key:=String(m.name).to_lower()
		if "collar" in name_key or "sigil" in name_key or "rune" in name_key or "aura" in name_key:continue
		var sk:=m.get_node_or_null(m.skeleton) as Skeleton3D if m.skin!=null else null
		var alpha:Array[float]=[]
		for k in m.mesh.get_surface_count():
			var mat:Material=m.get_active_material(k)
			alpha.append(mat.albedo_color.a if mat is BaseMaterial3D else 1.)
		rows.append({"node":m,"mesh":m.mesh,"skin":m.skin,"skeleton":sk,"alpha":alpha})
	return rows

func _same_native(rows:Array[Dictionary],model:Node3D)->bool:
	for row in rows:
		var m:MeshInstance3D=row.node
		if not is_instance_valid(m) or not model.is_ancestor_of(m) or not m.is_visible_in_tree() or m.mesh!=row.mesh or m.skin!=row.skin:return false
		if row.skeleton!=null and m.get_node_or_null(m.skeleton)!=row.skeleton:return false
		for k in m.mesh.get_surface_count():
			var mat:Material=m.get_active_material(k)
			if mat is BaseMaterial3D and absf(mat.albedo_color.a-row.alpha[k])>.0001:return false
	return true

func _pass(which:String)->void:
	print("checks: %d    failures: 0\nRESULT: ALL PASS (%s)"%[checks,which]);quit()
