class_name LivingCradleJourneyTree
extends "res://tests/forest_rootsnarer_journey.gd"
## Ordinary F5, seven shipped/new registered cat appearances plus the smaller
## Void catalogue look as a fixture. Actual E capture/walk/cast/E throw, real
## skin landmarks/final rendered cuff centres, never assign carried cat state.
## Fixtures: quiet waves, tired cats positioned on clear ground, costume ranks.
const SPECIES := [&"normal_cat",&"fat_cat",&"black_cat",&"ghost_cat",&"golden_cat",&"orange_cat",&"mushroom_cat",&"void_kitten"]
const WEAPONS := [&"lunar_sickle",&"pilgrim_censer",&"bell_of_the_vow"]
var thrown: Dictionary = {}
var released := 0
var _balance: Node
var _origin := Vector3.ZERO

func _check_support(cat: Node3D, label: String) -> bool:
	var view: Node = _p._view
	var rig: Node = view.cradle
	var visual: Node3D = cat.presentation()
	if not expect(view.held()==visual and rig.valid and rig.local_wrists.size()==2 and rig.local_surface.size()==2, label+": actual solver selected both current surfaces"):return false
	var gaps := []
	var heights := []
	for i in 2:
		gaps.append(rig.local_wrists[i].distance_to(rig.local_surface[i]))
		heights.append(rig.local_surface[i].y-rig.local_wrists[i].y)
	var expected_size: Vector3 = cat.definition.look.get("scale",Vector3.ONE)
	var skin_scale: Vector3 = visual.global_basis.get_scale()
	var ok := gaps.all(func(g:float)->bool:return g>=.025 and g<=.045) and heights.all(func(h:float)->bool:return h>.015 and h<.04)
	ok = ok and rig.rendered_wrists[0].distance_to(rig.wrist_targets[0])<.003 and rig.rendered_wrists[1].distance_to(rig.wrist_targets[1])<.003
	ok = ok and skin_scale.distance_to(expected_size)<.002 and visual.global_position.distance_to(view.hold_transform().origin)<.003
	ok = ok and cat.get_parent()==_p.carry_anchor and cat.global_position.distance_to(_p.carry_anchor.global_position)<.001 and not cat.get_collision_layer_value(3)
	ok = ok and not view.dagger_hand.visible and view.ritual_staff.mode==view.ritual_staff.Mode.HIDDEN and view.field_armaments.held_id==&""
	for id in WEAPONS:ok = ok and view.field_armaments.mode(id)==view.field_armaments.Mode.HIDDEN
	return expect(ok,label+": palms support actual skin %s below %s; species scale %s; anchor/weapon state unchanged"%[gaps,heights,skin_scale])

func _original_mittens(view: Node) -> bool:
	# Audit the modifier's calibrated mitten centres independently against
	# the actual original imported, rigidly weighted leather vertices.
	var leather := view._model.find_child("*Leather*",true,false) as MeshInstance3D
	if leather == null:return expect(false,"missing original leather skin")
	var a := leather.mesh.surface_get_arrays(0)
	var points: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = a[Mesh.ARRAY_BONES]
	var stride := bones.size()/points.size()
	var lo := {};var hi := {}
	for j in points.size():
		var bind := bones[j*stride]
		var name := String(leather.skin.get_bind_name(bind))
		if name not in ["arm_L","arm_R"]:continue
		var pt := leather.skin.get_bind_pose(bind)*points[j]
		lo[name]=(lo.get(name,pt) as Vector3).min(pt)
		hi[name]=(hi.get(name,pt) as Vector3).max(pt)
	if lo.size()!=2:return expect(false,"both original skinned leather mittens found")
	var gaps:=[]
	for i in 2:
		var name: String = ["arm_L","arm_R"][i]
		var actual:Vector3=(lo[name]+hi[name])*0.5
		gaps.append(actual.distance_to(view.cradle._mittens[i]))
	return expect(gaps[0]<.003 and gaps[1]<.003,"calibrated wrist centres match original leather skin independently %s"%[gaps])

func _projection(cat: Node3D, label: String) -> bool:
	var visual: Node3D = cat.presentation()
	var sk: Skeleton3D = visual.active_view().find_children("*","Skeleton3D",true,false)[0]
	var cam := root.get_camera_3d()
	var body_samples: Array[Vector3] = []
	for name in ["Head","Foot_front_L","Foot_front_R","Foot_Back_L","Foot_Back_R"]:
		var idx := sk.find_bone(name)
		if idx < 0:return expect(false,"missing actual C2 anatomy landmark "+name)
		body_samples.append(sk.global_transform*sk.get_bone_global_pose(idx).origin)
	var points: Array[Vector2] = []
	for q in body_samples:points.append(cam.unproject_position(q))
	var head_gap := INF
	for i in range(1,5):head_gap=minf(head_gap,points[0].distance_to(points[i]))
	var front_gap := points[1].distance_to(points[2])
	var hind_gap := points[3].distance_to(points[4])
	var hood := cam.unproject_position(_p.model_root.to_global(Vector3(0,.98,-.10)))
	var hood_gap := points[0].distance_to(hood)
	var clear := true
	for q in body_samples:
		var at: Vector3 = _p.model_root.to_local(q)
		clear = clear and (at.z<-.115 or absf(at.x)>.23) and at.y<1.10
		if not ((at.z<-.115 or absf(at.x)>.23) and at.y<1.10):print("CLEARANCE ",label," landmark ",body_samples.find(q)," local ",at)
	var face: Vector3 = -_p.model_root.global_basis.z
	var camera_dir := cam.global_position-_p.global_position
	face.y=0;camera_dir.y=0
	var front_view := face.normalized().dot(camera_dir.normalized())
	var ok := front_view>.65 and clear and head_gap>6.0 and front_gap>2.0 and hind_gap>2.0 and hood_gap>4.0 and points.all(func(q:Vector2)->bool:return root.get_visible_rect().has_point(q))
	# If 052's real dorsal mantle is integrated, audit its actual bound against
	# the player torso clearance as well; not invented as a surrogate in base 054.
	var ornaments: int = 0
	var crest_clear := true
	for m:MeshInstance3D in visual.find_children("MushroomMantle*","MeshInstance3D",true,false):
		if not m.is_visible_in_tree() or m.mesh==null:continue
		ornaments+=1
		for i in 8:
			var q:Vector3=_p.model_root.to_local(m.to_global(m.mesh.get_aabb().get_endpoint(i)))
			crest_clear=crest_clear and (q.z<-.085 or absf(q.x)>.23) and q.y<1.12
	return expect(ok and crest_clear and (not bool(cat.definition.look.get("mushroom_mantle",false)) or ornaments>=2),label+": front camera projected head/paws gap %.1f/%.1f/%.1f px, hood %.1f; front %.2f model clearance %s; mantle meshes %d"%[head_gap,front_gap,hind_gap,hood_gap,front_view,clear,ornaments])

func _thrown(cat: Node3D) -> void:
	thrown={"cat":cat.get_instance_id(),"origin":cat.global_position,"anchor":_p.carry_anchor.global_position,
		"velocity":cat._throw_velocity,"facing":-_p.model_root.global_basis.z,"parent":cat.get_parent()}

func _journey() -> void:
	if not expect(_isolated(),"isolated ordinary F5 living-cradle test"):return
	var seed_id:=42 if OS.get_cmdline_user_args().has("--run-seed=42") else 83
	root.size=Vector2i(850,480) if seed_id==42 else Vector2i(1280,720)
	await ticks(3)
	_game=await arrival(MAIN)
	if not is_instance_valid(_game):return
	var guide:=get_first_node_in_group("first_run_guide")
	var lng:=root.get_node("Language")
	var lang:="ru" if seed_id==42 else "en"
	if lng.current!=lang and not await click(guide._language):return
	if not await click(guide._skip) or not await hunt(_game):return
	_p=_game.player
	_world=root.get_node("World")
	_balance=root.get_node("Balance")
	var run:=root.get_node("RunState")
	var cat_registry:Script=load("res://scripts/cat/cat_registry.gd")
	var upgrades:Script=load("res://scripts/progression/upgrade_registry.gd")
	_game.waves.active=false
	_game.enemy_spawner.clear()
	_game.spawner.set_enabled(false)
	for c:Node in get_nodes_in_group("cats"):c.queue_free()
	_p.auto_attack=false
	for id in WEAPONS:
		if not expect(run.upgrades.take(upgrades.get_upgrade(id)),"real run owns auxiliary "+String(id)):return
	await ticks(4)
	_origin=_p.global_position
	if not expect(_world.segment_clear(_origin,_origin+Vector3.BACK*3.0,.6),"actual stock front-facing walk lane"):return
	root.get_node("Events").cat_thrown.connect(_thrown)
	_p.ritual_cast.gesture_release.connect(func()->void:released+=1)
	for index in SPECIES.size():
		var id:StringName=SPECIES[index]
		if index==5:root.size=Vector2i(800,600)
		var species:Resource=cat_registry.get_species(id)
		if not expect(species!=null,"registered species fixture "+String(id)):return
		var cat:Node3D=_game.spawner._spawn_at(_p.global_position+Vector3.BACK*.48,species)
		cat.state=cat.State.TIRED
		cat._tired_ms=20000
		await key(KEY_E)
		for i in 90:
			if _p.is_carrying():break
			await ticks(1)
		if not expect(_p.is_carrying() and cat.get_parent()==_p.carry_anchor,"%s actual E captured same body"%id):return
		await ticks(25)
		if not _check_support(cat,String(id)+" standing"):return
		if index==0 and not _original_mittens(_p._view):return
		var start:Vector3=_p.global_position
		movement(Vector3.BACK)
		await ticks(22)
		if not expect(_p.global_position.distance_to(start)>.6,"%s actual carried walk"%id):return
		if not _check_support(cat,String(id)+" walking"):return
		if not _projection(cat,String(id)+" camera "+str(root.size)):return
		_stop_moving()
		await ticks(10)
		if index==0 or index==1:
			var vm:=root.get_node("ViewModes")
			vm.set_rigged_cats(false)
			await ticks(12)
			if not _check_support(cat,String(id)+" actual procedural fallback"):return
			vm.set_rigged_cats(true)
			await ticks(12)
			if not _check_support(cat,String(id)+" restored live C2"):return
		for i in 350:
			if _p.ritual_cast.is_available():break
			await ticks(1)
		var count:=released
		await key(KEY_C)
		for i in 60:
			if released>count:break
			await ticks(1)
		if not expect(released==count+1 and _p._view.ritual_gesture_uses_head,"%s real cast leaves both hands carrying"%id):return
		if not _check_support(cat,String(id)+" committed cast"):return
		thrown.clear()
		await key(KEY_E)
		if not expect(not thrown.is_empty() and thrown.cat==cat.get_instance_id() and thrown.origin.distance_to(thrown.anchor)<.001 and thrown.parent==_game,"%s real E threw same node from untouched physical CarryAnchor"%id):return
		var flat:Vector3=thrown.facing*Vector3(1,0,1)
		var velocity:Vector3=flat.normalized()*_balance.THROW_SPEED*species.throw_multiplier+Vector3.UP*_balance.THROW_ARC_UP
		if not expect(velocity.distance_to(thrown.velocity)<.001,"%s original ballistic velocity %.3f"%[id,velocity.length()]):return
		await ticks(15)
		if not expect(_p._view.held()==null and not _p._view.cradle.valid and cat.presentation().position.length()<.015 and cat.presentation().scale.distance_to(species.look.get("scale",Vector3.ONE))<.003,"%s visual released to actual flying body"%id):return
		cat.queue_free()
		await ticks(3)
		if not expect(await _walk(_p,PackedVector2Array([Vector2(_origin.x,_origin.z)]),false),"%s real walk back to clear pickup lane"%id):return
		await ticks(11)
	var old_run:int=run.run_number
	await key(KEY_R)
	await ticks(12)
	_game=await arrival(MAIN)
	if _game==null or not await hunt(_game):return
	if not expect(run.run_number!=old_run and _game.player._view.held()==null and not _game.player._view.cradle.valid and _game.player.carry_anchor.get_child_count()==0,"actual R replay has no stale cradle, cat or pose solver"):return
	print("checks: %d    failures: 0\nRESULT: ALL PASS (%d)"%[checks,seed_id])
	quit(0)
