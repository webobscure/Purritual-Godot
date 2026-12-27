class_name GraphicsQualityJourneyTree
extends "res://tests/newcomer_journey.gd"
## Actual ordinary F5, native settings controls and committed Lunar hazard.
## Filled meter / quiet summon fixture only; not a full boss run. No FPS claim:
## count actual authored emitter budgets, light shadow flags and MultiMesh
## submitted instance/triangle capacities. Headless never measures GPU timing.
const IDS:=[&"graphics_background_particles",&"graphics_shadows",&"graphics_dense_decor"]
const PROFILE:="user://accessibility_v1.json"
var main:Node
var menu:Node
var page:Node
var acc:Node
var world:Node
var builder:Node
var phase:String
var reduced:bool

func _bind()->bool:
	main=await arrival(MAIN)
	if main==null:return false
	await ticks(4)
	var guide:=get_first_node_in_group("first_run_guide")
	if not expect(is_instance_valid(guide) and guide.has_seen_guide() and not guide.is_open(),"old guide seen preference honored"):return false
	if not await hunt(main):return false
	menu=main.get_node("PauseMenu");builder=get_first_node_in_group("world_builder")
	return expect(is_instance_valid(builder) and run_state.is_ordinary_clearing(),"actual ordinary F5 world and scene-owned settings")

func _pad(button:JoyButton)->void:
	for down in [true,false]:
		var e:=InputEventJoypadButton.new();e.button_index=button;e.device=0;e.pressed=down;e.pressure=1.0 if down else 0.0
		Input.parse_input_event(e);Input.flush_buffered_events();await ticks(2)

func _open()->bool:
	await key(KEY_ESCAPE)
	if not expect(paused and menu.is_open(),"actual Escape pauses ordinary play"):return false
	if not await click(menu._settings):return false
	if not expect(root.get_visible_rect().grow(.5).encloses(menu._settings_page.get_global_rect()) and menu._graphics_button.get_global_rect().size.x>0,"settings row preserves reachable Graphics button"):return false
	if not await click(menu._graphics_button):return false
	page=menu._graphics_page
	return expect(page.visible and page.switches[0].has_focus(),"actual separate Graphics page focuses first independent switch")

func _close()->bool:
	await _pad(JOY_BUTTON_B)
	if not expect(menu._settings_page.visible and menu._graphics_button.has_focus() and not page.visible,"actual gamepad Back restores Graphics focus"):return false
	await key(KEY_ESCAPE);await key(KEY_ESCAPE)
	return expect(not paused and not menu.is_open(),"return to actual run without another pause owner")

func _triangles(mesh:Mesh)->int:
	var total:=0
	for i in mesh.get_surface_count():
		var arr:Array=mesh.surface_get_arrays(i)
		var n:int=arr[Mesh.ARRAY_VERTEX].size()
		if arr[Mesh.ARRAY_INDEX]!=null and not arr[Mesh.ARRAY_INDEX].is_empty():n=arr[Mesh.ARRAY_INDEX].size()
		total+=floori(float(n)/3.0)
	return total

func _work()->Dictionary:
	var emitters:=0;var amount:=0
	for p:GPUParticles3D in Array(builder._particles)+Array(main.arena._particle_nodes):
		if p.emitting and p.is_visible_in_tree():emitters+=1;amount+=p.amount
	var shadow_count:=0;var lights:=0
	for light:Light3D in main.find_children("*","Light3D",true,false):
		if light.is_visible_in_tree():
			lights+=1
			if light.shadow_enabled:shadow_count+=1
	var decor:=0;var tiny:=0;var tris:=0;var tiny_tris:=0;var critical:=0
	for mmi:MultiMeshInstance3D in builder._decor_root.find_children("*","MultiMeshInstance3D",true,false):
		var mm:MultiMesh=mmi.multimesh
		var count:=mm.instance_count if mm.visible_instance_count<0 else mm.visible_instance_count
		if not mmi.is_visible_in_tree():count=0
		decor+=count;var tr:=_triangles(mm.mesh)*count;tris+=tr
		if mmi.has_meta(&"graphics_low_count"):tiny+=count;tiny_tris+=tr
		else:critical+=count
	var micro:=0;var micro_total:=0
	for group in main.arena._micro_groups:
		for n in group:
			if not is_instance_valid(n):continue
			micro_total+=1
			if n.is_visible_in_tree():micro+=1
	for mmi:MultiMeshInstance3D in main.arena.find_children("*","MultiMeshInstance3D",true,false):
		if not mmi.has_meta(&"graphics_micro_low_keep"):continue
		micro_total+=mmi.multimesh.instance_count
		if mmi.is_visible_in_tree():micro+=mmi.multimesh.instance_count
	return {"ambient_emitters":emitters,"ambient_authored_capacity":amount,"shadow_lights":shadow_count,"lights":lights,"world_multimesh_instances":decor,"world_multimesh_triangles":tris,"reducible_instances":tiny,"reducible_triangles":tiny_tris,"critical_instances":critical,"clearing_micro_visible":micro,"clearing_micro_capacity":micro_total}

func _mesh_fingerprint()->Dictionary:
	var result:Dictionary={}
	for mmi:MultiMeshInstance3D in builder._decor_root.find_children("*","MultiMeshInstance3D",true,false):
		var mm:MultiMesh=mmi.multimesh;var poses:Array[Transform3D]=[]
		for i in mm.instance_count:poses.append(mm.get_instance_transform(i))
		result[String(mmi.name)]={"poses":poses,"capacity":mm.instance_count,"visible":mmi.visible,"count":mm.visible_instance_count,"shadow":mmi.cast_shadow}
	return result

func _essential_meshes()->Dictionary:
	var result:Dictionary={}
	for mmi:MultiMeshInstance3D in builder._decor_root.find_children("*","MultiMeshInstance3D",true,false):
		if mmi.has_meta(&"graphics_low_count"):continue
		var mm:MultiMesh=mmi.multimesh;var poses:Array[Transform3D]=[]
		for i in mm.instance_count:poses.append(mm.get_instance_transform(i))
		result[String(mmi.name)]={"poses":poses,"count":mm.visible_instance_count,"visible":mmi.is_visible_in_tree(),"shadow":mmi.cast_shadow}
	# Explicit route/gate/refuge markers and true visible mechanics are outside
	# _decor_root. Preserve their actual geometry, including all instance poses.
	for n:Node in builder.get_children():
		if String(n.name) not in ["RuinsGate","CatRefuge","ForkedOmens","DistrictWaymarks","SwampCrossingGuide","QuietBranchGuide"]:continue
		for geom:GeometryInstance3D in n.find_children("*","GeometryInstance3D",true,false):
			result[String(n.get_path_to(geom))+String(n.name)]={"transform":geom.global_transform,"visible":geom.is_visible_in_tree(),"shadow":geom.cast_shadow}
	return result

func _collision()->Array:
	# Godot's auto-generated node names/IDs are different after reload. The
	# ordered actual resolved shapes, transforms, disable and layer/mask are
	# the physical contract, not transient runtime names.
	var out:Array=[]
	for n:CollisionShape3D in builder.find_children("*","CollisionShape3D",true,false):
		var shape:Shape3D=n.shape;var props:Variant=[]
		if shape is CylinderShape3D:props=[shape.radius,shape.height]
		elif shape is BoxShape3D:props=shape.size
		var owner:=n.get_parent() as CollisionObject3D
		out.append([n.global_transform,n.disabled,props,owner.collision_layer if owner!=null else -1,owner.collision_mask if owner!=null else -1])
	return out

func _gameplay()->Dictionary:
	var streams:Dictionary={}
	for k in run_state._streams:streams[k]=run_state._streams[k].state
	var stats:Dictionary={}
	for id in run_state.stats.stat_ids():stats[id]=run_state.value(id)
	var cats:Dictionary={}
	for c:Node3D in get_nodes_in_group("cats"):
		var meshes:Array=[]
		for geom:GeometryInstance3D in c.find_children("*","GeometryInstance3D",true,false):
			meshes.append([String(c.get_path_to(geom)),geom.is_visible_in_tree(),geom.global_transform])
		cats[c.get_instance_id()]=[c.global_transform,c.is_available(),c.serial,meshes]
	return {"seed":run_state.run_seed,"run":run_state.run_number,"streams":streams,"serials":run_state._serials.duplicate(true),"stats":stats,"hp":main.player.health.hp,"energy":main.pit.energy,"state":main.flow.state_name(),"world":world._grid.duplicate(true),"colliders":_collision(),"cats":cats,"rigged":root.get_node("ViewModes").rigged_cats,"reduced":acc.reduced}

func _fits()->bool:
	var box:Rect2=page.get_global_rect()
	if not root.get_visible_rect().grow(.5).encloses(box):return false
	for n:Control in [page.heading,page.intro,page.note,page.back_button]+Array(page.switches)+Array(page.details):
		if not n.is_visible_in_tree():continue
		if not box.grow(.5).encloses(n.get_global_rect()) or n.get_minimum_size().y>n.size.y+.5:return false
		if n is BaseButton:
			var rendered:String=TranslationServer.translate(n.text)
			var width:float=n.get_theme_font("font").get_string_size(rendered,HORIZONTAL_ALIGNMENT_LEFT,-1,n.get_theme_font_size("font_size")).x
			if width+36>n.size.x:return false
	return true

func _values()->Array[bool]:
	var out:Array[bool]=[]
	for id in IDS:out.append(acc.graphics_enabled(id))
	return out

func _all_off()->bool:
	for i in IDS.size():
		if _values()[i] and not await click(page.switches[i]):return false
	return _values()==[false,false,false]

func _journey()->void:
	if not expect(_isolated(),"089 disposable real F5 only"):return
	acc=root.get_node("Accessibility");language=root.get_node("Language");run_state=root.get_node("RunState");world=root.get_node("World")
	phase=OS.get_environment("PURRITUAL_GRAPHICS_PHASE");requested_language=OS.get_environment("PURRITUAL_JOURNEY_LANGUAGE");reduced=requested_language=="ru"
	root.size=Vector2i(850,480)
	if not expect(language.current==requested_language,"actual saved EN/RU locale"):return
	var before_disk:=FileAccess.get_sha256(PROFILE);var future_backup:=FileAccess.get_sha256(PROFILE+".bak") if FileAccess.file_exists(PROFILE+".bak") else ""
	if not await _bind():return
	if phase=="reload":
		var loaded:=_work()
		if not expect(_values()==[false,false,false] and loaded.ambient_emitters==0 and loaded.shadow_lights==0 and loaded.clearing_micro_visible<loaded.clearing_micro_capacity and acc.reduced==reduced,"fresh independent process applies saved low settings, separate motion preference"):return
		if not expect(FileAccess.get_sha256(PROFILE)==before_disk,"fresh boot does not rewrite supported profile"):return
		print("GRAPHICS RELOAD ",JSON.stringify(loaded));_finish();return
	if phase=="future":
		if not expect(_values()==[true,true,true],"future accessibility profile retains original default graphics"):return
		if not await _open():return
		if not await _all_off():return
		var low:=_work()
		if not expect(page.note.visible and acc.graphics_save_error!=OK and low.ambient_emitters==0 and low.shadow_lights==0 and FileAccess.get_sha256(PROFILE)==before_disk and FileAccess.get_sha256(PROFILE+".bak")==future_backup and not FileAccess.file_exists(PROFILE+".new"),"future profile session-only graphics changes; exact primary and backup untouched"):return
		_finish();return
	if not expect(_values()==[true,true,true] and acc.reduced==reduced,"old V1 missing optional graphics means original full detail; motion unchanged"):return
	for i in 420:
		if not get_nodes_in_group("cats").is_empty():break
		await ticks(1)
	if not expect(not get_nodes_in_group("cats").is_empty(),"actual naturally spawned cat present before graphics test"):return
	if not await _open():return
	var base:=_work();var gameplay:=_gameplay();var essential:=_essential_meshes();var meshes:=_mesh_fingerprint()
	if not expect(base.ambient_emitters==6 and base.ambient_authored_capacity==336 and base.shadow_lights==2 and base.reducible_instances>0 and base.clearing_micro_visible==base.clearing_micro_capacity and not gameplay.cats.is_empty(),"full original ambient budgets/shadow lights, tiny decor and real cat scene"):return
	if not expect(String(TranslationServer.translate(page.heading.text))==("Графика" if requested_language=="ru" else "Graphics") and String(TranslationServer.translate(page.switches[0].text))==("Фоновые частицы" if requested_language=="ru" else "Background particles") and String(TranslationServer.translate(page.switches[1].text))==("Тени" if requested_language=="ru" else "Shadows") and String(TranslationServer.translate(page.switches[2].text))==("Плотный декор" if requested_language=="ru" else "Dense scenery"),"actual runtime EN/RU localized switch labels"):return
	var prior_large:bool=acc.large_text
	for size in [Vector2i(800,600),Vector2i(850,480),Vector2i(1280,720),Vector2i(1600,900)]:
		for large in [false,true]:
			root.size=size;acc.large_text=large;acc.text_size_changed.emit();await ticks(4)
			if not expect(_fits(),"Graphics page fits actual window %s large=%s"%[size,large]):return
	root.size=Vector2i(850,480);acc.large_text=true;acc.text_size_changed.emit();await ticks(4)
	await _pad(JOY_BUTTON_B)
	var row:HBoxContainer=menu._graphics_button.get_parent()
	var row_ok:bool=root.get_visible_rect().grow(.5).encloses(row.get_global_rect())
	for button:Button in row.get_children():
		var width:float=button.get_theme_font("font").get_string_size(String(TranslationServer.translate(button.text)),HORIZONTAL_ALIGNMENT_LEFT,-1,button.get_theme_font_size("font_size")).x
		row_ok=row_ok and row.get_global_rect().grow(.5).encloses(button.get_global_rect()) and width+12<=button.size.x
	if not expect(menu._settings_page.visible and row_ok and menu._graphics_button.has_focus(),"three actual settings row options fit in RU/EN large text at 850x480"):return
	if not await click(menu._graphics_button):return
	acc.large_text=prior_large;acc.text_size_changed.emit();await ticks(4)
	if not await click(page.switches[0]):return
	var p_off:=_work()
	if not expect(_values()==[false,true,true] and p_off.ambient_emitters==0 and p_off.ambient_authored_capacity==0 and p_off.shadow_lights==base.shadow_lights and p_off.world_multimesh_instances==base.world_multimesh_instances and main.pit._embers.emitting,"background particles only: no pit charge/cat/combat/geometry change"):return
	# Actual controller toggles the second checkbox using native routed focus.
	await _pad(JOY_BUTTON_DPAD_DOWN)
	if not expect(page.switches[1].has_focus(),"gamepad moves focus to independent shadow switch"):return
	await _pad(JOY_BUTTON_A)
	var s_off:=_work()
	if not expect(_values()==[false,false,true] and s_off.shadow_lights==0 and s_off.lights==base.lights and s_off.ambient_emitters==0 and s_off.world_multimesh_instances==base.world_multimesh_instances,"shadow pass only: same light visibility, other settings retained"):return
	if not await click(page.switches[2]):return
	var low:=_work()
	if not expect(_values()==[false,false,false] and low.reducible_instances<base.reducible_instances and low.reducible_triangles<base.reducible_triangles and low.clearing_micro_visible<base.clearing_micro_visible and low.critical_instances==base.critical_instances and low.lights==base.lights,"low density actual instance and triangle budgets fall, full solid/landmark batches stay"):return
	# Headless's dummy renderer can return identity transforms for MultiMesh.
	# Inspect the actual source prefix submitted via set_instance_transform,
	# not pretend a GPU readback proves it. The capacity/count properties are
	# real MultiMesh properties checked above.
	var prefix_ok:bool=not builder._density_meshes.is_empty()
	var varied:=false
	for mmi:MultiMeshInstance3D in builder._density_meshes:
		var high_prefix:Array=mmi.get_meta(&"graphics_high_prefix");var low_prefix:Array=mmi.get_meta(&"graphics_low_prefix")
		prefix_ok=prefix_ok and not bool(mmi.get_meta(&"graphics_dense")) and high_prefix.size()==low_prefix.size() and mmi.multimesh.visible_instance_count==low_prefix.size()
		if high_prefix!=low_prefix:varied=true
	if not expect(prefix_ok and varied,"actual low prefix submission selects alternate authored transforms, visible counts match; not GPU readback"):return
	if not expect(_gameplay()==gameplay and _essential_meshes()==essential,"paused exact stats, RNG/serials, world collision shapes, routes/landmarks and actual cat silhouettes unchanged"):return
	for i in IDS.size():
		if not await click(page.switches[i]):return
	var restored:=true
	for mmi:MultiMeshInstance3D in builder._density_meshes:restored=restored and bool(mmi.get_meta(&"graphics_dense")) and mmi.multimesh.visible_instance_count==meshes[String(mmi.name)].count
	if not expect(restored and _work()==base and _mesh_fingerprint()==meshes and _gameplay()==gameplay,"full authored prefix commands/engine counts restored, exact unchanged gameplay"):return
	if not await _all_off():return
	var saved:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(PROFILE))
	var schema:Script=load("res://scripts/profile_transfer/bundle_schema.gd")
	var prior_ok:bool=saved.get("opaque",{}).get("keep",[]).size()==2 and saved.opaque.keep[0]==true and int(saved.opaque.keep[1])==7 and saved.reduced==reduced and int(saved.volume_master)==67
	var setting_ok:bool=not saved.get("graphics_background_particles",true) and not saved.get("graphics_shadows",true) and not saved.get("graphics_dense_decor",true)
	var portable:Dictionary=schema.decode("accessibility",FileAccess.get_file_as_string(PROFILE))
	var invalid:Dictionary=schema.decode("accessibility",'{"version":1,"graphics_shadows":"future"}')
	print("GRAPHICS PROFILE ",JSON.stringify({"prior_ok":prior_ok,"settings_ok":setting_ok,"state":portable.state,"invalid":invalid.state,"save_error":acc.graphics_save_error,"saved":saved}))
	if not expect(prior_ok and setting_ok and acc.graphics_save_error==OK,"old V1 opaque/audio/accessibility and three switches durably retained"):return
	if not expect(portable.state==&"valid" and invalid.state!=&"valid","079 whitelist accepts optional bool fields, refuses unsupported types"):return
	print("GRAPHICS WORKLOAD ",JSON.stringify({"full":base,"low":low,"window":[850,480],"renderer":"headless; authored budgets only"}))
	if not await _close():return
	var old_run:int=run_state.run_number
	await key(KEY_R)
	for i in 350:
		if run_state.run_number>old_run and is_instance_valid(current_scene) and current_scene!=main:break
		await ticks(1)
	if not expect(run_state.run_number>old_run and run_state.run_seed==0,"real R restart of explicit same seed"):return
	if not await _bind():return
	var restart_work:=_work();var restart_shapes:=_collision()
	print("GRAPHICS RESTART ",JSON.stringify({"work_equal":restart_work==low,"values":_values(),"shape_count":restart_shapes.size(),"old_shape_count":gameplay.colliders.size(),"world_equal":world._grid==gameplay.world,"geometry_equal":restart_shapes==gameplay.colliders,"work":restart_work}))
	if not expect(restart_work==low and _values()==[false,false,false],"R restart inherits persisted low workload settings"):return
	if not expect(restart_shapes==gameplay.colliders and world._grid==gameplay.world,"same seeded physical shapes and obstacle layout after real R restart"):return
	# Narrow meter-only boss fixture. No forced boss, teleport, invulnerability,
	# altered Health or synthetic release. Real actor commits its actual warning.
	main.waves.active=false;main.spawner.set_enabled(false);main.enemy_spawner.clear()
	for c:Node in get_nodes_in_group("cats"):c.queue_free()
	await ticks(4);main.pit.add_energy(main.pit.target_energy)
	for i in 750:
		if main.flow.state_name()=="BOSS_FIGHT":break
		await ticks(1)
	var boss:Node3D=main.flow.boss
	if not expect(is_instance_valid(boss) and boss.boss_id()==&"lunar_guardian" and main.flow.selected_boss_id()==&"lunar_guardian" and boss.health.is_alive(),"actual ordinary seeded Lunar summon, meter-only fixture"):return
	for i in 600:
		if boss._tell.is_visible_in_tree() and boss._tell.mode==1:break
		await ticks(1)
	if not expect(boss._tell.is_visible_in_tree() and boss._tell.mode==1 and boss._tell._mesh.get_surface_count()>0,"actual boss starts visible committed crescent warning under low quality"):return
	if not await _open():return
	var tell:Node3D=boss._tell
	var receipt:=[tell.global_transform,tell.mode,tell.progress,tell.inner_radius,tell.outer_radius,tell.gap_heading,tell.gap_half,tell.launch_width,tell._mesh.get_surface_count(),boss.committed_wave(),boss.health.hp,main.player.health.hp]
	for i in IDS.size():
		if not await click(page.switches[i]):return
	if not expect(tell.is_visible_in_tree() and tell._draw.is_visible_in_tree() and [tell.global_transform,tell.mode,tell.progress,tell.inner_radius,tell.outer_radius,tell.gap_heading,tell.gap_half,tell.launch_width,tell._mesh.get_surface_count(),boss.committed_wave(),boss.health.hp,main.player.health.hp]==receipt,"actual committed warning geometry, safe gap, actor/Health unchanged while increasing quality"):return
	if not await _all_off():return
	if not expect(tell.is_visible_in_tree() and tell._draw.is_visible_in_tree() and [tell.global_transform,tell.mode,tell.progress,tell.inner_radius,tell.outer_radius,tell.gap_heading,tell.gap_half,tell.launch_width,tell._mesh.get_surface_count(),boss.committed_wave(),boss.health.hp,main.player.health.hp]==receipt and _work().shadow_lights==0,"actual warning and hit contract remain intact after reducing all three settings"):return
	# Explicit real practice transition after the warning witness; training
	# inherits low shadows and keeps its actual light, player and edging.
	await key(KEY_ESCAPE);await key(KEY_ESCAPE)
	if not expect(menu._menu.visible and paused,"native Back returns from graphics to pause"):return
	if not await click(menu._practice):return
	if not await click(menu._practice_page.get_node("PracticeStart")):return
	var yard:=await arrival(YARD)
	if yard==null:return
	await ticks(4)
	var moon:DirectionalLight3D=yard.get_node("Moon")
	if not expect(not moon.shadow_enabled and moon.is_visible_in_tree() and moon.light_energy>0.0 and yard.get_node("Court").find_children("*","CollisionShape3D",true,false).size()>30 and yard.get_node("Player").is_visible_in_tree(),"actual training scene inherits shadow setting, lit player and physical court retained"):return
	_finish()

func _finish()->void:
	print("checks: %d    failures: 0\nRESULT: ALL PASS (%s %s)"%[checks,requested_language,phase]);quit(0)
