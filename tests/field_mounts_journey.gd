class_name FieldMountsJourneyTree
extends "res://tests/newcomer_journey.gd"
## Real F5, actual staged modal cards, keyboard/mouse actions, real GLB skin,
## pose and projection. Test fixture only controls card pool and safe lane,
## retires incidental enemies, makes one actual cat tired. No fake view poses,
## attachment overrides, attack releases, death flags or mount-mode assignments.
const SICKLE:=&"lunar_sickle"
const CENSER:=&"pilgrim_censer"
const BELL:=&"bell_of_the_vow"
const HELD:=1
const STOWED:=2
var main:Node
var p:Node3D
var v:Node3D
var mounts:Node3D
var sk:Skeleton3D
var mitt_local:Dictionary={}
var belt_vertices:Array=[]
var origin:=Vector3.ZERO
var east:=Vector3.RIGHT
var worst_gap:=0.0
var worst_right:=0.0
var lowest_floor:=INF
var worst_belt:=0.0
var held_samples:=0
var stowed_samples:=0
var visual_ok:=true
var belly_ok:=true

func _tap(at:Vector3,button:MouseButton)->void:
	var mouse:=root.get_final_transform()*root.get_camera_3d().unproject_position(at)
	for down in [true,false]:
		var e:=InputEventMouseButton.new();e.button_index=button;e.position=mouse;e.global_position=mouse;e.pressed=down
		Input.parse_input_event(e);Input.flush_buffered_events();await ticks(1)

func _choose(id:StringName)->bool:
	var rs:=root.get_node("RunState")
	var d:Resource=load("res://scripts/progression/upgrade_registry.gd").get_upgrade(id)
	var next_rank:int=rs.upgrades.level_of(id)+1
	var old:Callable=rs.upgrades.pool
	rs.upgrades.pool=func()->Array:return [d]
	rs.experience.add_xp(rs.experience.to_next())
	for i in 180:
		if main.level_up._open:break
		await ticks(1)
	if not expect(main.level_up._open and paused,"actual choice card opened: "+String(id)):return false
	await key(KEY_1)
	rs.upgrades.pool=old
	await ticks(5)
	return expect(not paused and rs.upgrades.level_of(id)==next_rank and is_instance_valid(p.weapons.weapon(id)),"real player took rank %d: %s"%[next_rank,String(id)])

func _skin_landmarks()->void:
	# Independent from mount transforms: read the real original leather skin,
	# recover both mittens and nearby belt weights from its actual GLB vertices.
	var part:=v._model.find_child("*Leather*",true,false) as MeshInstance3D
	if part==null:return
	var a:=part.mesh.surface_get_arrays(0)
	var points:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
	var bones:PackedInt32Array=a[Mesh.ARRAY_BONES]
	var weights:PackedFloat32Array=a[Mesh.ARRAY_WEIGHTS]
	var lo:Dictionary={};var hi:Dictionary={}
	for j in points.size():
		var bind:=bones[4*j]
		var name:=String(part.skin.get_bind_name(bind))
		if name in ["arm_L","arm_R"]:
			var pt:=part.skin.get_bind_pose(bind)*points[j]
			lo[name]=(lo.get(name,pt) as Vector3).min(pt);hi[name]=(hi.get(name,pt) as Vector3).max(pt)
		if absf(points[j].y-.445)<.055 and absf(absf(points[j].x)-.154)<.075 and absf(absf(points[j].z)-.138)<.065:
			var entries:Array=[]
			for k in 4:
				var weight:=weights[j*4+k]
				if weight<=.0001:continue
				var b:=bones[j*4+k]
				entries.append([sk.find_bone(part.skin.get_bind_name(b)),part.skin.get_bind_pose(b)*points[j],weight])
			belt_vertices.append(entries)
	for name in lo:mitt_local[name]=(lo[name]+hi[name])*.5

func _wrist(name:String)->Vector3:
	return sk.global_transform*sk.get_bone_global_pose(sk.find_bone(name))*(mitt_local[name] as Vector3)

func _glove_gap(g:MeshInstance3D,actual:Vector3)->float:
	var local:=g.to_local(actual);var d:=INF
	var vs:PackedVector3Array=g.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	for pt in vs:d=minf(d,pt.distance_squared_to(local))
	return maxf(0.0,sqrt(d)-.04)

func _belt_gap(point:Vector3)->float:
	var d:=INF
	for entries in belt_vertices:
		var q:=Vector3.ZERO
		for entry in entries:q+=(sk.get_bone_global_pose(entry[0])*(entry[1] as Vector3))*float(entry[2])
		d=minf(d,(sk.global_transform*q).distance_squared_to(point))
	return sqrt(d)

func _visible(id:StringName)->bool:
	var n:MeshInstance3D=mounts.prop(id)
	return is_instance_valid(n) and n.is_visible_in_tree()

func _nothing()->bool:
	return not _visible(SICKLE) and not _visible(CENSER) and not _visible(BELL) \
		and (not is_instance_valid(mounts.glove) or not mounts.glove.visible) and (not is_instance_valid(mounts.strap) or not mounts.strap.visible)

func _sample()->void:
	# Sample real animation and props through the entire motion, including
	# hidden transitions. The grip and strap must have physical endpoints.
	visual_ok=visual_ok and int(_visible(SICKLE))+int(_visible(CENSER))<=1
	if mounts.held_id!=&"":
		var n:MeshInstance3D=mounts.prop(mounts.held_id)
		visual_ok=visual_ok and n.visible and mounts.mode(mounts.held_id)==HELD and mounts.glove.visible \
			and not v.staff_hand.visible and v.ritual_staff.mode==v.ritual_staff.Mode.STOWED \
			and mounts.glove.global_transform.is_equal_approx(n.global_transform)
		worst_gap=maxf(worst_gap,_glove_gap(mounts.glove,_wrist("arm_L")))
		held_samples+=1
		# The old stave is stowed only while the auxiliary has this hand;
		# its shaft must also be physically supported, not float off the back.
		var strap:MeshInstance3D=mounts.strap
		visual_ok=visual_ok and is_instance_valid(strap) and strap.visible and mounts.mount_anchor.is_finite() \
			and (strap.global_transform*(Vector3.UP*.5)).distance_to(mounts.mount_anchor)<.002 \
			and (strap.global_transform*(Vector3.DOWN*.5)).distance_to(v.ritual_staff.grip_position())<.002
		worst_belt=maxf(worst_belt,_belt_gap(mounts.mount_anchor))
	elif v.ritual_staff.mode==v.ritual_staff.Mode.HELD and v.staff_hand.visible:
		worst_gap=maxf(worst_gap,_glove_gap(v.staff_hand,_wrist("arm_L")))
	if v.dagger_hand.visible:worst_right=maxf(worst_right,_glove_gap(v.dagger_hand,_wrist("arm_R")))
	for id in [SICKLE,CENSER,BELL]:
		if not _visible(id):continue
		var n:MeshInstance3D=mounts.prop(id)
		visual_ok=visual_ok and n.get_parent()==mounts and n.global_transform.is_finite() and n.skin==null
		for corner in 8:
			var pt:=n.global_transform*n.mesh.get_aabb().get_endpoint(corner)
			lowest_floor=minf(lowest_floor,pt.y-p.global_position.y)
		if id==BELL:
			visual_ok=visual_ok and mounts.mode(id)==STOWED and n.global_position.distance_to(mounts.bell_anchor)<.002
			worst_belt=maxf(worst_belt,_belt_gap(mounts.bell_anchor))
		elif mounts.mode(id)==STOWED:
			var strap:MeshInstance3D=mounts.strap
			visual_ok=visual_ok and strap.visible and mounts.mount_anchor.is_finite() \
				and (strap.global_transform*(Vector3.UP*.5)).distance_to(mounts.mount_anchor)<.002 \
				and (strap.global_transform*(Vector3.DOWN*.5)).distance_to(n.global_position)<.002
			worst_belt=maxf(worst_belt,_belt_gap(mounts.mount_anchor))
			stowed_samples+=1
		# Bulk of visible prop (not its grip/hook) must stay outside the robe
		# and hood's central silhouette. Deliberately conservative envelopes.
		for surf in n.mesh.get_surface_count():
			var vs:PackedVector3Array=n.mesh.surface_get_arrays(surf)[Mesh.ARRAY_VERTEX]
			for j in range(0,vs.size(),3):
				var pt:=vs[j]
				if id==BELL and pt.z<.070:continue
				if id!=BELL and absf(pt.y)<.085:continue
				var body:Vector3=sk.to_local(n.global_transform*pt)
				var r:=Vector2(body.x,body.z).length()
				var need:=.19 if body.y>.72 else (.20 if body.y>.36 else .23)
				if body.y>.05 and body.y<1.27 and r<need:belly_ok=false

func _project(n:MeshInstance3D)->Vector2:
	var lo:=Vector2(INF,INF);var hi:=Vector2(-INF,-INF)
	var cam:=root.get_camera_3d();var t:=root.get_final_transform()
	for surface in n.mesh.get_surface_count():
		var points:PackedVector3Array=n.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
		for pt in points:
			var screen:=t*cam.unproject_position(n.global_transform*pt)
			lo=lo.min(screen);hi=hi.max(screen)
	return hi-lo

func _geometry(id:StringName)->bool:
	var n:MeshInstance3D=mounts.prop(id)
	if not is_instance_valid(n):return false
	var all:=true
	var count:=0
	for s in n.mesh.get_surface_count():
		var a:=n.mesh.surface_get_arrays(s);var pts:PackedVector3Array=a[Mesh.ARRAY_VERTEX];var norms:PackedVector3Array=a[Mesh.ARRAY_NORMAL]
		count+=pts.size()/3
		all=all and pts.size()==norms.size() and pts.size()%3==0
		for j in pts.size():all=all and pts[j].is_finite() and norms[j].is_finite() and absf(norms[j].length()-1.0)<.01
		for j in range(0,pts.size(),3):all=all and (pts[j+1]-pts[j]).cross(pts[j+2]-pts[j]).length_squared()>1e-12
	return all and count>50 and count<2500 and n.find_children("*","CollisionObject3D",true,false).is_empty() and n.find_children("*","Light3D",true,false).is_empty()

func _safe_lane()->bool:
	var world:=root.get_node("World")
	for z in [8.,-8.,12.,-12.]:
		for x in [0.,5.,-5.,8.,-8.]:
			var at:=Vector3(x,0,z)
			if world.is_free(at,1.5) and world.segment_clear(at,at+Vector3.RIGHT*8,1.2) and at.length()>5.5:
				origin=at;return true
	return false

func _journey()->void:
	if not expect(_isolated(),"actual F5, isolated profile"):return
	root.size=Vector2i(850,480)
	await ticks(3)
	main=await arrival(MAIN)
	if not is_instance_valid(main):return
	var seed:=42 if OS.get_cmdline_user_args().has("--run-seed=42") else 83
	var wanted:="en" if seed==42 else "ru"
	var lang:Node=root.get_node("Language")
	var guide:=get_first_node_in_group("first_run_guide")
	if lang.current!=wanted:
		if not await click(guide._language):return
	if not await click(guide._skip):return
	if not await hunt(main):return
	p=main.player;v=p._view;mounts=v.field_armaments;sk=v.skeleton
	main.waves.active=false;main.spawner.set_enabled(false);main.enemy_spawner.clear();main.xp_field.set_physics_process(false)
	p.auto_attack=false;p.health.grant_invulnerability(999999.)
	for c in get_nodes_in_group("cats"):c.queue_free()
	if not expect(mounts.props.is_empty() and v.find_children("*","MeshInstance3D",true,false).size()==11 and lang.current==wanted,"unowned base rig unchanged and chosen language"):return
	if not expect(_safe_lane(),"legal clear lane for posed fixtures"):return
	p.global_position=origin;p.velocity=Vector3.ZERO
	await ticks(10)
	_skin_landmarks()
	if not expect(mitt_local.size()==2 and belt_vertices.size()>0,"independent GLB mitten/belt landmarks (%d vertices)"%belt_vertices.size()):return
	if not await _choose(SICKLE):return
	if not expect(_visible(SICKLE) and mounts.mode(SICKLE)==HELD and v.ritual_staff.mode==v.ritual_staff.Mode.STOWED and _geometry(SICKLE),"actual acquired silver sickle fits spare hand, original staff stowed"):return
	var sickle_mesh:int=mounts.prop(SICKLE).mesh.get_instance_id()
	for size in [Vector2i(800,600),Vector2i(1280,720)]:
		root.size=size;await ticks(5)
		var pixels:=_project(mounts.prop(SICKLE))
		if not expect(pixels.x>=4 and pixels.y>=8,"real %s projection of crescent %.1f×%.1f px"%[str(size),pixels.x,pixels.y]):return
	root.size=Vector2i(850,480);await ticks(4)
	if not await _choose(CENSER):return
	Input.action_press("move_right")
	var censer_seen:=0
	for i in 35:
		await ticks(1);_sample()
		if _visible(CENSER) and mounts.mode(CENSER)==HELD:censer_seen+=1
	Input.action_release("move_right")
	if not expect(censer_seen>12 and _geometry(CENSER) and p.weapons.weapon(CENSER).deployments>0,"actual voluntary resolved walk holds cage in spare hand and deploys real embers (%d frames)"%censer_seen):return
	await ticks(18)
	if not await _choose(BELL):return
	if not expect(_visible(BELL) and mounts.mode(BELL)==STOWED and _geometry(BELL),"bell is a real belt charm with hollow mouth, never steals dagger hand"):return
	if not await _choose(&"grave_seal"):return
	if not await _choose(&"oathfang"):return
	if not expect([SICKLE,CENSER,BELL,&"grave_seal",&"oathfang"].all(func(id:StringName)->bool:return is_instance_valid(p.weapons.weapon(id))),"all five actual armaments owned without extra full-size hand prop"):return
	var bell_mesh:int=mounts.prop(BELL).mesh.get_instance_id()
	var censer_mesh:int=mounts.prop(CENSER).mesh.get_instance_id()
	# The unit can run against the first staged runtime OR after 046's complete
	# released ranks. All ranks reuse the same physical instrument, not another
	# attached model. Choose actual higher ranks only when registered.
	var registry:Script=load("res://scripts/progression/upgrade_registry.gd")
	for pair in [[SICKLE,sickle_mesh],[CENSER,censer_mesh],[BELL,bell_mesh]]:
		var limit:int=registry.get_upgrade(pair[0]).max_level
		for rank in range(2,limit+1):
			if not await _choose(pair[0]):return
			if not expect(mounts.prop(pair[0]).mesh.get_instance_id()==pair[1],"real rank %d retains original %s instrument"%[rank,String(pair[0])]):return
	# Normal cursor-facing swings animate the existing right dagger and keep
	# the left grip independent. Sample every frame, not just rest posture.
	for direction in [Vector3.FORWARD,Vector3.BACK,Vector3.RIGHT,Vector3.LEFT]:
		await ticks(25);await _tap(p.global_position+direction*4.,MOUSE_BUTTON_LEFT)
		for i in 20:await ticks(1);_sample()
	if not expect(v.attacks>=4 and visual_ok and worst_gap<.020 and worst_right<.020,"four real dagger directions and left/right posed grip continuity %.4f/%.4f m"%[worst_gap,worst_right]):return
	# Actual committed RMB has staff priority, not an arbitrary pose timer.
	var saw_release:=false
	var seen_no_double:Array=[]
	p.ritual_cast.gesture_release.connect(func()->void:
		seen_no_double.append(p.weapons.weapon(SICKLE).active and not _visible(SICKLE)))
	await _tap(p.global_position+Vector3.RIGHT*6.,MOUSE_BUTTON_RIGHT)
	if not expect(p.ritual_cast.pending and v.ritual_staff.mode==v.ritual_staff.Mode.HELD and mounts.held_id==&"" and _visible(SICKLE) and mounts.mode(SICKLE)==STOWED,"real windup returns staff to actual hand, body sickle attached to belt strap"):return
	for i in 180:
		await ticks(1);_sample()
		if p.weapons.weapon(SICKLE).active:
			saw_release=true
			visual_ok=visual_ok and not _visible(SICKLE)
		elif saw_release:break
	if not expect(saw_release and seen_no_double==[true] and visual_ok and not p.weapons.weapon(SICKLE).active,"actual flight has no duplicate held/stowed blade, including release callback"):return
	await ticks(30)
	if not expect(_visible(SICKLE) and mounts.prop(SICKLE).mesh.get_instance_id()==sickle_mesh,"real blade returns to same retained body model"):return
	# Physical walk with all five, then actual dash and camera projection.
	Input.action_press("move_left")
	for i in 20:await ticks(1);_sample()
	var cpx:=_project(mounts.prop(CENSER));var bpx:=_project(mounts.prop(BELL))
	if not expect(_visible(CENSER) and mounts.mode(CENSER)==HELD and cpx.x>=3 and cpx.y>=5 and bpx.x>=2 and bpx.y>=3,"850×480 cage %.1f×%.1f and belt bell %.1f×%.1f px"%[cpx.x,cpx.y,bpx.x,bpx.y]):return
	await key(KEY_SHIFT)
	for i in 16:
		await ticks(1);_sample()
		if v.pose==v.POSE_DASH:visual_ok=visual_ok and mounts.held_id==&""
	Input.action_release("move_left");await ticks(16)
	if not expect(visual_ok and held_samples>25 and stowed_samples>1 and lowest_floor>=.02 and worst_belt<.065 and belly_ok,
		"posed models retain strain-free grips and real belt endpoints, floor %.3f m, belt %.3f m, samples %d/%d, bulk clearance %s"%[lowest_floor,worst_belt,held_samples,stowed_samples,str(belly_ok)]):return
	# Physical E catch using the real tired cat, then the original two-hand
	# cradle. Listen at the gameplay carry transition, not just after drawing.
	var cat:Node3D=main.spawner._spawn_at(p.global_position+Vector3.RIGHT*.7,load("res://scripts/cat/cat_registry.gd").get_species(&"normal_cat"))
	cat.state=cat.State.TIRED;cat._tired_ms=100000.;cat.set_physics_process(false)
	var carry_events:Array=[]
	var watcher:=func(owned:bool)->void:carry_events.append([owned,_nothing()])
	root.get_node("Events").player_carry_changed.connect(watcher)
	await key(KEY_E)
	for i in 100:
		if p.is_carrying():break
		await ticks(1)
	if not expect(p.is_carrying() and p._carried_cat==cat and carry_events==[[true,true]] and _nothing(),"actual E catch hides all auxiliary meshes before cradle, no prop through cat"):return
	Input.action_press("move_right")
	for i in 18:await ticks(1);visual_ok=visual_ok and _nothing()
	Input.action_release("move_right")
	await _tap(p.global_position+Vector3.RIGHT*3.,MOUSE_BUTTON_LEFT)
	for i in 20:await ticks(1);visual_ok=visual_ok and _nothing()
	if not expect(visual_ok and v.held()==cat.presentation() and not v.staff_hand.is_visible_in_tree() and not v.dagger_hand.visible,"carried run and ordinary attack preserve actual two-handed visual cradle"):return
	await key(KEY_E)
	var saw_throw:=false
	for i in 60:
		await ticks(1)
		var blocked:bool=v.is_playing("offer") or float(v.tree.get("parameters/carry_mix/blend_amount"))>.035
		if blocked:saw_throw=true;visual_ok=visual_ok and _nothing()
		elif saw_throw:break
	if not expect(not p.is_carrying() and carry_events==[[true,true],[false,true]] and saw_throw and visual_ok,"actual E throw and full pose recovery keep all aux hidden until hands free"):return
	root.get_node("Events").player_carry_changed.disconnect(watcher)
	await ticks(15)
	if not expect(_visible(SICKLE) and _visible(BELL) and mounts.prop(BELL).mesh.get_instance_id()==bell_mesh and mounts.prop(CENSER).mesh.get_instance_id()==censer_mesh,"same retained equipment reappears after throw"):return
	p.health._invuln_left=0.
	p.health.apply_damage(1)
	if not expect(_nothing(),"real accepted hit immediately hides auxiliaries during flinch"):return
	await ticks(35)
	p.control_enabled=false
	if not expect(_nothing(),"control/phase lock immediately clears visible mounts"):return
	p.control_enabled=true;await ticks(5)
	var old_id:int=p.get_instance_id();var old_run:int=root.get_node("RunState").run_number
	await key(KEY_ESCAPE)
	var menu:Node=main.get_node("PauseMenu")
	if not expect(menu.is_open(),"real pause before restart"):return
	# Real R restart from the open pause menu, with actual scene reload.
	await key(KEY_R)
	for i in 200:
		if is_instance_valid(current_scene) and current_scene.scene_file_path==MAIN and root.get_node("RunState").run_number>old_run:break
		await ticks(1)
	if not expect(is_instance_valid(current_scene) and current_scene.scene_file_path==MAIN and root.get_node("RunState").run_number>old_run,"actual R restarts run from pause"):return
	var fresh:Node=current_scene.player
	if not expect(fresh.get_instance_id()!=old_id and fresh._view.field_armaments.props.is_empty() and fresh._view.find_children("*","MeshInstance3D",true,false).size()==11 and fresh.weapons.weapon(SICKLE)==null,"restart removes run-local props and original rig remains intact"):return
	print("checks: %d    failures: 0\nRESULT: ALL PASS (%d)"%[checks,seed]);quit(0)
