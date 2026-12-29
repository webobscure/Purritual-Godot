class_name FelineArtJourneyTree
extends "res://tests/altar_gifts_journey.gd"
## Ordinary F5, exact imported mesh/skin/animation geometry. For standing and
## flee review the current free cat's real existing AnimationTree clip plays
## at a controlled position (test-only pose fixture); carried is a true E
## catch with the real living cradle, then genuine same-cat E throw/receipt.
## Old/new are two evaluations of the identical actual skeleton and camera
## frame, overriding only the new art target to 0 vs its real selected value.
const RELEASED: Array[StringName]=[&"normal_cat",&"fat_cat",&"black_cat",&"orange_cat",&"golden_cat",&"ghost_cat",&"mushroom_cat"]
# A catalogue-only fixture remains on the original art. Do not silently
# propagate new rendering to unavailable future species.
const OTHERS: Array[StringName]=[&"void_kitten"]
var rows:Array=[]
var export_geometry:=false
var _pose_label:=""
func _mesh_snapshot(m:MeshInstance3D, is_cat:bool)->Array[Dictionary]:
	var result:Array[Dictionary]=[]
	var cam:=root.get_camera_3d();var canvas:=root.get_final_transform()
	var sk:=m.get_node_or_null(m.skeleton) as Skeleton3D if m.skin!=null else null
	var global_xf:=sk.global_transform if is_instance_valid(sk) else m.global_transform
	var global_normal:=global_xf.basis.inverse().transposed()
	var bind_xf:Array[Transform3D]=[];var bind_normals:Array[Basis]=[]
	if is_instance_valid(sk):
		for i in m.skin.get_bind_count():
			var bone:=m.skin.get_bind_bone(i)
			if bone<0:bone=sk.find_bone(m.skin.get_bind_name(i))
			var xf:=sk.get_bone_global_pose(bone)*m.skin.get_bind_pose(i) if bone>=0 else Transform3D.IDENTITY
			bind_xf.append(xf);bind_normals.append(xf.basis.inverse().transposed())
	for s in m.mesh.get_surface_count():
		var a:=m.mesh.surface_get_arrays(s)
		var points:PackedVector3Array=a[Mesh.ARRAY_VERTEX];var normals:PackedVector3Array=a[Mesh.ARRAY_NORMAL]
		var uv:PackedVector2Array=a[Mesh.ARRAY_TEX_UV] if a[Mesh.ARRAY_TEX_UV]!=null else PackedVector2Array()
		var uv2:PackedVector2Array=a[Mesh.ARRAY_TEX_UV2] if a[Mesh.ARRAY_TEX_UV2]!=null else PackedVector2Array()
		var color:PackedColorArray=a[Mesh.ARRAY_COLOR] if a[Mesh.ARRAY_COLOR]!=null else PackedColorArray()
		var bones:PackedInt32Array=a[Mesh.ARRAY_BONES] if a[Mesh.ARRAY_BONES]!=null else PackedInt32Array()
		var weights:PackedFloat32Array=a[Mesh.ARRAY_WEIGHTS] if a[Mesh.ARRAY_WEIGHTS]!=null else PackedFloat32Array()
		var indices:PackedInt32Array=a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX]!=null else PackedInt32Array()
		if points.is_empty():continue
		# Bone-mounted fungal mantle uses SurfaceTool's nonindexed triangles.
		# Keep these actual unchanged attachments in the matched native frame.
		if indices.is_empty() and m.mesh is ArrayMesh and m.mesh.surface_get_primitive_type(s)==Mesh.PRIMITIVE_TRIANGLES and points.size()%3==0:
			indices=PackedInt32Array(range(points.size()))
		if indices.is_empty():continue
		var stride:=int(bones.size()/points.size());var shapes:Array=m.mesh.surface_get_blend_shape_arrays(s) if m.mesh is ArrayMesh else []
		var anatomy:=m.find_blend_shape_by_name(&"ritual_feline");var relative:bool=m.mesh is ArrayMesh and m.mesh.get_blend_shape_mode()==Mesh.BLEND_SHAPE_MODE_RELATIVE
		var old:Array=[];var new:Array=[];var tex:Array=[]
		for i in points.size():
			var pt:Vector3=points[i];var norm:Vector3=normals[i] if normals.size()==points.size() else Vector3.UP
			var before:=pt;var after:=pt;var n0:=norm;var n1:=norm
			for sh in shapes.size():
				var verts:PackedVector3Array=shapes[sh][Mesh.ARRAY_VERTEX]
				var ns:PackedVector3Array=shapes[sh][Mesh.ARRAY_NORMAL]
				if verts.size()!=points.size():continue
				var delta:Vector3=verts[i] if relative else verts[i]-pt
				var dn:Vector3=Vector3.ZERO
				if ns.size()==points.size():dn=ns[i] if relative else ns[i]-norm
				var weight:float=m.get_blend_shape_value(sh)
				after+=delta*weight;n1+=dn*weight
				if sh!=anatomy:before+=delta*weight;n0+=dn*weight
			var b0:=before;var b1:=after;var bn0:=n0;var bn1:=n1
			if stride>0 and not bind_xf.is_empty():
				b0=Vector3.ZERO;b1=Vector3.ZERO;bn0=Vector3.ZERO;bn1=Vector3.ZERO;var total:=0.0
				for j in stride:
					var w:float=weights[i*stride+j];var idx:int=bones[i*stride+j]
					if w<=.00001 or idx<0 or idx>=bind_xf.size():continue
					b0+=(bind_xf[idx]*before)*w;b1+=(bind_xf[idx]*after)*w
					bn0+=(bind_normals[idx]*n0)*w;bn1+=(bind_normals[idx]*n1)*w;total+=w
				if total>0.:b0/=total;b1/=total;bn0/=total;bn1/=total
				else:b0=before;b1=after;bn0=n0;bn1=n1
			for variant in 2:
				var xyz:=global_xf*(b0 if variant==0 else b1)
				var normal:Vector3=(global_normal*(bn0 if variant==0 else bn1)).normalized()
				var px:Vector2=canvas*cam.unproject_position(xyz)
				var depth:float=-cam.to_local(xyz).z
				var line:=[px.x,px.y,depth,normal.x,normal.y,normal.z]
				if variant==0:old.append(line)
				else:new.append(line)
			if export_geometry:
				var t:=uv[i] if i<uv.size() else Vector2.ZERO;var t2:=uv2[i] if i<uv2.size() else Vector2.ZERO;var c:=color[i] if i<color.size() else Color.WHITE
				tex.append([t.x,t.y,t2.x,t2.y,c.r,c.g,c.b])
		var material:=m.get_active_material(s);var matcolor:=Color("625969")
		if material is StandardMaterial3D:matcolor=material.albedo_color
		result.append({"mesh":String(m.name),"cat":is_cat,"art_only":m.name=="FelineWhiskers","old":old,"new":new,"uv":tex,"triangles":Array(indices) if export_geometry else [],"color":[matcolor.r,matcolor.g,matcolor.b,matcolor.a]})
	return result
func _bounds(meshes:Array, change:String)->Rect2:
	var lo:=Vector2.INF;var hi:=-Vector2.INF
	for mesh in meshes:
		if not mesh.cat or (change=="old" and mesh.get("art_only",false)):continue
		for v in mesh[change]:
			var at:=Vector2(v[0],v[1]);lo=lo.min(at);hi=hi.max(at)
	return Rect2(lo,hi-lo)
func _capture_picture(cat:Node3D,pose:String)->bool:
	var view:Node=cat.presentation().active_view()
	var whiskers:=view.find_child("FelineWhiskers",true,false) as MeshInstance3D
	var attach:=whiskers.get_parent() as BoneAttachment3D
	var rig:=attach.get_parent() as Skeleton3D
	var expected:=rig.global_transform*rig.get_bone_global_pose(rig.find_bone("Head"))*whiskers.transform
	if not expect(expected.origin.distance_to(whiskers.global_position)<.006 and expected.basis.is_equal_approx(whiskers.global_basis),"native Head whiskers follow exact animated %s bone transform"%pose):return false
	var meshes:Array[Dictionary]=[]
	for m:MeshInstance3D in view.find_children("*","MeshInstance3D",true,false):
		if m.is_visible_in_tree() and m.mesh!=null:meshes.append_array(_mesh_snapshot(m,true))
	var b0:=_bounds(meshes,"old");var b1:=_bounds(meshes,"new")
	if cat.definition.id==&"mushroom_cat":
		var actual_fungi:=0
		for mesh in meshes:
			if mesh.mesh.begins_with("MushroomMantle") and mesh.old==mesh.new:actual_fungi+=1
		if not expect(actual_fungi==2,"both original bone-mounted mushroom meshes included and unchanged at matched native pose "+pose):return false
	var dif:=0.0;var eyes0:=0.;var eyes1:=0.
	for mesh in meshes:
		for i in mesh.old.size():dif=maxf(dif,Vector2(mesh.old[i][0]-mesh.new[i][0],mesh.old[i][1]-mesh.new[i][1]).length())
		if mesh.mesh.begins_with("Eye"):
			var bb0:=_bounds([mesh],"old");var bb1:=_bounds([mesh],"new");eyes0+=bb0.size.x*bb0.size.y;eyes1+=bb1.size.x*bb1.size.y
	var valid:=b0.has_area() and b1.has_area() and dif>.25 and eyes1<eyes0 and b1.size.length()/b0.size.length()>.72
	print("FELINE CAMERA ",cat.definition.id," pose=",pose," original=",b0," ground=",b1," max displacement px=",dif," eye bbox area ratio=",eyes1/maxf(.001,eyes0))
	if not expect(valid and view.current_pose()==pose,"actual same rig '%s' matched native projection; retains footprint at 850×480 (%s)"%[pose,cat.definition.id]):return false
	if pose==CatPose.CARRIED:
		var cradle:Node=p._view.cradle
		if not expect(cradle.valid and cat.get_parent()==p.carry_anchor and p.is_carrying() and cat.get_collision_layer_value(3)==false and cradle.local_surface[0].distance_to(cradle.local_wrists[0])<.046 and cradle.local_surface[1].distance_to(cradle.local_wrists[1])<.046,"actual same cat skin and real carry/cradle socket preserved"):return false
		if export_geometry:
			for m:MeshInstance3D in p._view._model.find_children("*","MeshInstance3D",true,false):
				if m.is_visible_in_tree() and m.mesh!=null:meshes.append_array(_mesh_snapshot(m,false))
	if export_geometry:
		var pal:=CatC2Look.palette(cat.definition.look,cat.definition.id)
		var style:=CatC2Look.feline_style(cat.definition.look,cat.definition.id)
		var palettes:Array=[]
		for source in [pal,CatC2Look.art_palette(pal,style)]:
			var pcol:Dictionary={}
			for k in ["fur","marking","patch","belly","iris","iris_inner"]:
				var c:Color=source[k];pcol[k]=[c.r,c.g,c.b]
			for k in ["socks","muzzle","chest"]:
				var entry:Array=source.get(k,[Color.WHITE,0.0]);var z:Color=entry[0];pcol[k]=[z.r,z.g,z.b,entry[1]]
			for k in ["nose","ear"]:
				var c:Color=style[k];pcol[k]=[c.r,c.g,c.b]
			palettes.append(pcol)
		rows.append({"species":String(cat.definition.id),"pose":pose,"old_bounds":[b0.position.x,b0.position.y,b0.size.x,b0.size.y],"new_bounds":[b1.position.x,b1.position.y,b1.size.x,b1.size.y],"meshes":meshes,"palettes":palettes})
	return true

func _resolve_blessings()->bool:
	for attempt in 14:
		await ticks(9)
		if main.blessing_screen.is_open():
			await key(KEY_1);await key(KEY_1);await ticks(45)
			continue
		if not paused and run_state.ledger.ready==0:return true
	return expect(false,"real earned blessing choices close normally")
func _journey()->void:
	if not expect(_isolated(),"real ordinary F5 isolated feline art proof"):return
	root.size=Vector2i(850,480);await ticks(3)
	main=await arrival(MAIN)
	if main==null:return
	run_state=root.get_node("RunState");events=root.get_node("Events");language=root.get_node("Language");access=root.get_node("Accessibility");audio=root.get_node("AudioManager");registry=load("res://scripts/cat/cat_registry.gd")
	requested_language="en" if run_state.run_seed==42 else "ru";export_geometry=requested_language=="en" and OS.get_environment("PURRITUAL_FELINE_CAPTURE")=="1"
	_observe();_bind();var guide:=get_first_node_in_group("first_run_guide")
	if language.current!=requested_language and not await click(guide._language):return
	if not await click(guide._skip) or not await hunt(main):return
	await _quiet();p.auto_attack=false
	# The staged catalogue-only fixture retains its original fallback art.
	for id in OTHERS:
		await _place_throw(true)
		var cat:=_new_cat(id);await ticks(1)
		var view:Node=cat.presentation().active_view();var body:MeshInstance3D=view.find_child("Body",true,false)
		if not expect(is_zero_approx(body.get_blend_shape_value(body.find_blend_shape_by_name(&"ritual_feline"))) and body.get_surface_override_material(0).get_shader_parameter("feline_style")!=true and view.find_child("FelineWhiskers",true,false)==null,"non-pilot %s retains original style"%id):return
		cat.queue_free();await ticks(3)
	for id in RELEASED:
		await _place_throw(true)
		var cat:Node3D=main.spawner._spawn_at(p.global_position+Vector3(1.45,0,-.8),registry.get_species(id))
		cat.set_physics_process(false)
		# Side-on studio pose orientation on the real gameplay camera makes
		# muzzle/taper readable. This is a fixed review fixture only; the true
		# captured actor subsequently uses the original stock carry orientation.
		cat.model_root.rotation.y = PI * 0.52
		var view:Node=cat.presentation().active_view();var body:MeshInstance3D=view.find_child("Body",true,false)
		var points:=view.find_children("*","MeshInstance3D",true,false).filter(func(m):return m.name=="Body" or m.name.begins_with("Eye"))
		if not expect(points.size()==3 and points.all(func(m):return is_equal_approx(m.get_blend_shape_value(m.find_blend_shape_by_name(&"ritual_feline")),1.0)) and body.get_surface_override_material(0).get_shader_parameter("feline_style")==true and body.get_blend_shape_value(body.find_blend_shape_by_name(&"fat"))==(1.0 if id==&"fat_cat" else 0.0),"actual registry %s view chooses all three anatomical targets, original Fat and materials distinguished"%id):return
		var effective:=CatC2Look.art_palette(CatC2Look.palette(cat.definition.look,id),CatC2Look.feline_style(cat.definition.look,id))
		var eye:MeshInstance3D=view.find_child("Eye_0",true,false)
		var coat:ShaderMaterial=body.get_surface_override_material(0)
		var iris:ShaderMaterial=eye.get_surface_override_material(0)
		if not expect(coat.get_shader_parameter("fur_color")==effective.fur and coat.get_shader_parameter("marking_color")==effective.marking and coat.get_shader_parameter("feline_detail")!=null and is_equal_approx(float(iris.get_shader_parameter("iris_radius")),.94) and is_equal_approx(float(iris.get_shader_parameter("highlight")),.16) and iris.get_shader_parameter("natural_iris")==true,"actual authored muted coat, face detail and restrained feline eye %s"%id):return
		if not expect((coat.get_shader_parameter("baked_undercoat") == true) == (id==&"orange_cat"),"only living Orange uses body-fixed underside; others unchanged: "+id):return
		if id==&"orange_cat":
			if not expect(coat.get_shader_parameter("coat_mask").resource_path.ends_with("orange_tabby_grounded.png"),"Orange preserves exact original UV tabby stripe pattern"):return
		elif id==&"golden_cat":
			if not expect(is_equal_approx(float(coat.get_shader_parameter("metallic_value")),.30) and cat.presentation().find_child("Sparkle",true,false)!=null and cat.presentation().find_child("Trail",true,false)!=null,"Golden retains unique burnished metallic energy, original sparkle and trail"):return
		elif id==&"ghost_cat":
			if not expect(coat.shader.resource_path.ends_with("cat_coat_alpha.gdshader") and is_equal_approx(float(coat.get_shader_parameter("alpha_center")),.32) and is_equal_approx(float(coat.get_shader_parameter("alpha_edge")),.9) and view._own_coat==coat and body.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and is_equal_approx(view._hover,.06),"Ghost preserves exact spectral per-cat alpha, hover, shadow and body silhouette"):return
		elif id==&"mushroom_cat":
			var fungi:=view.find_children("MushroomMantle*","MeshInstance3D",true,false)
			if not expect(fungi.size()==2 and fungi.all(func(m):return m.get_parent() is BoneAttachment3D and m.find_blend_shape_by_name(&"ritual_feline")<0),"Mushroom mantle remains two distinct original bone attachments outside anatomy morph"):return
		var whiskers:=view.find_child("FelineWhiskers",true,false) as MeshInstance3D
		if not expect(is_instance_valid(whiskers) and whiskers.get_parent() is BoneAttachment3D and whiskers.get_parent().bone_name=="Head" and whiskers.mesh.get_surface_count()==1 and whiskers.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,"%s has one real tapered native Head-attached whisker mesh, no shadow or collision"%id):return
		if id==&"ghost_cat" and not expect(view._own_whiskers==whiskers.material_override and view._own_whiskers.transparency==BaseMaterial3D.TRANSPARENCY_ALPHA and view._own_whiskers.albedo_color.a<=.50,"Ghost whiskers use own transparent material matching existing phase"):return
		var before:=[cat.collision_layer,cat.collision_mask,cat.wander_speed,cat.flee_speed,cat.energy_value,cat.presentation().scale]
		view.sync_pose(CatPose.IDLE,0.0);await ticks(28)
		if not _capture_picture(cat,CatPose.IDLE):return
		view.sync_pose(CatPose.FLEE,0.95);await ticks(18)
		if not _capture_picture(cat,CatPose.FLEE):return
		if not expect(before==[cat.collision_layer,cat.collision_mask,cat.wander_speed,cat.flee_speed,cat.energy_value,cat.presentation().scale],"same anatomy review never changes collision/speed/energy/physical scale"):return
		cat.global_position=p.global_position+Vector3(.58,0,0);cat.set_physics_process(true)
		if not expect(await _capture(cat),"true E captures actual revised %s without actor substitution"%id):return
		# True sideways walking turns the actual held cat toward the gameplay
		# camera instead of hiding it behind the cultist's hood. Same real
		# carry contact and socket for both shape evaluations.
		movement(Vector3.RIGHT);await ticks(18);_stop_moving();await ticks(20)
		if not _capture_picture(cat,CatPose.CARRIED):return
		for size in [Vector2i(800,600),Vector2i(1280,720)]:
			root.size=size;await ticks(5)
			var actual_projection:=_mesh_snapshot(body,true);var bb0:=_bounds(actual_projection,"old");var bb1:=_bounds(actual_projection,"new")
			var viewport_rect:=root.get_final_transform()*root.get_visible_rect()
			if not expect(bb0.has_area() and bb1.has_area() and viewport_rect.encloses(bb1) and bb1.size.length()/bb0.size.length()>.72,"actual native carried silhouette retains camera footprint %s at %s"%[id,size]):return
		root.size=Vector2i(850,480);await ticks(5)
		await _position_player(pit.global_position+Vector3(0,0,4.8 if id==&"fat_cat" else 6.5),0.0)
		if not expect(await _throw(cat) and await _await_receipt() and actual[-1].species==id and actual[-1].source==&"manual_throw","true E throw gives same %s actual accepted receipt"%id):return
		if not await _resolve_blessings():return
	if export_geometry:
		var file:=FileAccess.open("user://feline_native_pose_capture.json",FileAccess.WRITE)
		if not expect(file!=null and rows.size()==21,"twenty-one native matched actual-pose rows across all seven released types exported only to disposable profile"):return
		file.store_string(JSON.stringify({"viewport":[850,480],"rows":rows}));file.close()
	print("checks: %d    failures: 0\nRESULT: ALL PASS (%d)"%[checks,run_state.run_seed]);quit(0)
