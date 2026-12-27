class_name ThreatLayersJourneyTree
extends "res://tests/normal_ritual_journey.gd"
## Real F5 composition in generated swamp, true lamp windup/release, actual
## cat candidate/E and XP from accepted Health defeat. Explicit fixture places
## the named ordinary actors at actual free positions; walking/camera, warning
## lifecycle, loot and catch are stock. Samples are camera projections and
## actual mesh/material measurements, NOT headless GPU screenshots.
var layers:Script
var islands:Node
var lamp:Node3D
var cat:Node3D
var mark:MeshInstance3D
var access:Node
var seed_id:int
var composition_count:=0
var min_rim:=1000.0
var min_cat:=1000.0
var min_orb:=1000.0
var max_cover:=0.0
var visible_cover:=0
var _low_entries:Array=[]
var _cpu_vs_renderer_logged:=false

func _walk_goal(at:Vector2,limit:=1300)->bool:
	for i in limit:
		var diff:=at-_xy(p.global_position)
		if diff.length()<.22:
			_drive(Vector2.ZERO);await ticks(4)
			return true
		_drive(_steer(diff)*clampf(diff.length(),.27,1.0))
		await ticks(1)
	_drive(Vector2.ZERO);print("LAYER walk blocked ",p.global_position," -> ",at);return false

func _ring_toward(goal:Vector2)->bool:
	var angle:=_xy(p.global_position).angle()
	var d:=wrapf(goal.angle()-angle,-PI,PI)
	if not await _walk_goal(Vector2.from_angle(angle)*9.):return false
	var steps:=maxi(1,ceili(absf(d)/.45))
	for j in range(1,steps+1):
		if not await _walk_goal(Vector2.from_angle(angle+d*float(j)/steps)*9.):return false
	return true

func _projection(at:Vector3)->Vector2:
	return root.get_final_transform()*root.get_camera_3d().unproject_position(at)

func _bounds(aabb:AABB,transform:Transform3D)->Rect2:
	var rect:=Rect2(_projection(transform*aabb.position),Vector2.ZERO)
	for i in 8:rect=rect.expand(_projection(transform*aabb.get_endpoint(i)))
	return rect

func _radial_width(center:Vector3,outer:float,inner:float)->float:
	var low:=INF
	for i in 16:
		var dir:=Vector3(cos(TAU*i/16),0,sin(TAU*i/16))
		var a:=_projection(center+dir*outer)
		var b:=_projection(center+dir*inner)
		low=minf(low,a.distance_to(b))
	return low

func _cat_bounds()->Rect2:
	var model:Node3D=cat.presentation().active_view()
	var rect:=Rect2()
	for part:MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
		if part.mesh==null or not part.is_visible_in_tree():continue
		var r:=_bounds(part.get_aabb(),part.global_transform)
		rect=r if not rect.has_area() else rect.merge(r)
	return rect

func _prepare_cover()->bool:
	# Headless dummy renderer cannot reliably read MultiMesh instance
	# transforms back. Verify exact live batch mesh identity/count against
	# deterministic actual plan, then project its submitted transforms.
	var builder:=get_first_node_in_group("world_builder")
	var plan: Array=(load("res://scripts/world/world_builder.gd") as Script).plan(w.layout)
	var expected:Dictionary={}
	for e in plan:
		if e.kind in layers.LOW_COVER:expected[e.key]=int(expected.get(e.key,0))+1
	var counts:Dictionary={}
	for key in expected:
		var kind:Dictionary=builder._kinds[key]
		var meshes:Array=[kind.mesh,kind.emissive_mesh]
		for mesh in meshes:
			if mesh==null:continue
			var total:=0
			for child in builder.get_node("Decor").get_children():
				if child is MultiMeshInstance3D and child.multimesh.mesh==mesh and child.is_visible_in_tree():
					total+=child.multimesh.instance_count
			if total!=int(expected[key]):
				print("LAYER BATCH mismatch ",key," ",total," != ",expected[key])
				return false
			counts[mesh]=total
		for e in plan:
			if e.key!=key:continue
			for mesh in meshes:
				if mesh!=null:_low_entries.append({"mesh":mesh,"tx":builder.get_node("Decor").global_transform*e.xform})
	return not _low_entries.is_empty() and not counts.is_empty()

func _cover(center:Vector3)->int:
	var screen:=Rect2(Vector2.ZERO,Vector2(root.size))
	var count:=0
	for e in _low_entries:
		var tx:Transform3D=e.tx
		if tx.origin.distance_to(center)>10.0 or root.get_camera_3d().is_position_behind(tx.origin):continue
		var ab:AABB=e.mesh.get_aabb()
		var bounds:=_bounds(ab,tx)
		if screen.intersects(bounds):
			count+=1
			max_cover=maxf(max_cover,(tx*ab).size.y)
	return count

func _outer(mesh:MeshInstance3D,center:Vector3)->float:
	var biggest:=0.0
	for v: Vector3 in mesh.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		var d:=mesh.to_global(v)-center
		biggest=maxf(biggest,Vector2(d.x,d.z).length())
	return biggest

func _sample(site:Dictionary,warning:bool)->bool:
	var screen:=Rect2(Vector2.ZERO,Vector2(root.size))
	var v:Node3D=site.view
	var ring:MeshInstance3D=v.get_node("Warning") if warning else v.get_node("LiveBoundary")
	var back:MeshInstance3D=v.get_node("WarningBacking") if warning else v.get_node("LiveBacking")
	var center:Vector3=site.at
	var bounds:=_bounds(ring.mesh.get_aabb(),ring.global_transform)
	var backing:=_bounds(back.mesh.get_aabb(),back.global_transform)
	var cat_rect:=_cat_bounds()
	var mark_rect:=_bounds(mark.mesh.get_aabb(),mark.global_transform)
	var rim_px:=_radial_width(ring.global_position,site.radius,site.radius-.245)
	var cpx:=minf(cat_rect.size.x,cat_rect.size.y)
	var bracket_width:=_radial_width(mark.global_position,.58,.58*.62)
	min_rim=minf(min_rim,rim_px)
	min_cat=minf(min_cat,cpx)
	var expected: Color=layers.MARSH_WARNING if warning else layers.MARSH_LIVE
	var fx:Node=game.xp_field
	var mm:MultiMesh=fx._mm
	var orb_ok:=false
	var orb_count:=0
	var submissions:Array=[]
	# Re-submit exact unchanged live visual values through the actual draw
	# method, using its optional diagnostic capture. No gameplay clock,
	# actor, XP value or RNG changes and no headless GPU readback claim.
	fx._draw_orbs(submissions)
	for i in mm.visible_instance_count:
		var local:Transform3D=submissions[i].transform
		if not _cpu_vs_renderer_logged:
			print("LAYER XP CPU submitted=",local.origin," headless getter=",mm.get_instance_transform(i).origin)
			_cpu_vs_renderer_logged=true
		var tx:Transform3D=fx.global_transform*local
		if Vector2(tx.origin.x-center.x,tx.origin.z-center.z).length()>1.3:continue
		var r:=_bounds(mm.mesh.get_aabb(),tx)
		var px:=minf(r.size.x,r.size.y)
		var tint:Color=submissions[i].color
		min_orb=minf(min_orb,px)
		orb_count+=1
		orb_ok=orb_ok or (screen.encloses(r) and px>=2.0 and tint.g>tint.r and tint.b>tint.r and r.intersects(bounds))
	var colour_ok:bool=ring.material_override.albedo_color==expected and back.material_override.albedo_color==layers.MARSH_INSET
	var exact:bool=absf(_outer(ring,center)-site.radius)<.002 and absf(_outer(back,center)-site.radius)<.002 and not ring.material_override.no_depth_test and not back.material_override.no_depth_test and not mark.material_override.no_depth_test
	var same_cat:bool=game.player.get_node("CatchFeedback").indicator_target()==cat
	var mark_center_delta:=Vector2(mark.global_position.x-cat.global_position.x,mark.global_position.z-cat.global_position.z).length()
	# Stationary real cat fixture is isolated for composition; both center
	# and original radius must match the actual live retained cue exactly.
	var radius_ok:=absf(_outer(mark,mark.global_position)-.58)<.002
	var color_count:int=mark.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR].size()
	var cue_ok:bool=mark.is_visible_in_tree() and same_cat and mark_center_delta<.002 and radius_ok and color_count>0 and bracket_width>=1.2 and not cat_rect.intersects(bounds)
	if not cue_ok:print("LAYER CUE diagnostic visible=",mark.is_visible_in_tree()," same=",same_cat," center delta=",mark_center_delta," radius=",_outer(mark,mark.global_position)," vertex colors=",color_count," cat overlap=",cat_rect.intersects(bounds)," state=",cat.state)
	var cover:=_cover(center)
	visible_cover=maxi(visible_cover,cover)
	var ok:bool=screen.encloses(bounds) and screen.encloses(backing) and screen.encloses(cat_rect) and screen.encloses(mark_rect) and cpx>=6.0 and rim_px>=1.3 and colour_ok and exact and cue_ok and orb_ok and cover>0 and ring.is_visible_in_tree() and back.is_visible_in_tree() and v.get_node("LiveHatching").visible==not warning and v.get_node("WarningBacking").visible==warning and v.get_node("LiveBacking").visible==not warning
	composition_count+=1
	print("LAYER COMPOSITION ",root.size," reduced=",access.reduced," phase=",site.phase," rim=",rim_px," cat=",cpx," bracket=",bracket_width," xp=",orb_count," cover=",cover," center=",center," fit=",ok," colour=",colour_ok," exact=",exact," cue=",cue_ok," orb_ok=",orb_ok," bounds=",bounds," cat_bounds=",cat_rect)
	return ok

func _all_samples(warning:bool)->bool:
	var ok:=true
	for reduced in [false,true]:
		access.choose_reduced(reduced)
		for sz in [Vector2i(800,600),Vector2i(850,480),Vector2i(1280,720)]:
			root.size=sz
			await ticks(3)
			var sites: Array=islands.snapshot()
			if sites.size()!=1 or (sites[0].phase==&"warning")!=warning:return false
			var sampled:=_sample(sites[0],warning)
			ok=ok and sampled
	return ok

func _journey()->void:
	if not expect(_isolated(),"isolated real F5 threat field"):return
	root.size=Vector2i(850,480);await ticks(4)
	game=await arrival(MAIN)
	if game==null:return
	w=root.get_node("World");p=game.player;run_state=root.get_node("RunState");language=root.get_node("Language");access=root.get_node("Accessibility")
	seed_id=run_state.run_seed;requested_language="ru" if seed_id==83 else "en"
	layers=load("res://scripts/presentation/threat_layers.gd")
	var guide:=get_first_node_in_group("first_run_guide")
	if language.current!=requested_language and not await click(guide._language):return
	if not await click(guide._skip) or not await hunt(game):return
	game.waves.active=false;game.spawner.set_enabled(false);game.enemy_spawner.clear()
	for c in get_nodes_in_group("cats"):c.queue_free()
	await ticks(4)
	# Search ordinary native path for a clear fixed hazard disk + actual
	# approach. Player walks through protected generated path, no teleport.
	var path:Dictionary={}
	for entry in w.layout.paths:
		if entry.zone==&"swamp":path=entry;break
	if not expect(_prepare_cover(),"live decor batch mesh identities/counts match unchanged deterministic plan before projection"):return
	var points:PackedVector2Array=path.points
	var at:=Vector2.INF
	var home:=Vector2.INF
	var axis:=Vector2.ZERO
	var segment:=0
	for j in range(points.size()-1):
		var a:=points[j];var b:=points[j+1]
		var dir:=a.direction_to(b)
		for i in range(3,10):
			var q:=a.lerp(b,i/10.0)
			var start:=q-dir*4.3
			if w.zone_at(_xyz(q))==&"swamp" and w.is_free(_xyz(q),2.65) and w.is_free(_xyz(start),1.25) and w.segment_clear(_xyz(start),_xyz(q),.50):
				at=q;home=start;axis=dir;segment=j;break
		if at.is_finite():break
	if not expect(at.is_finite() and await _ring_toward(points[0]),"chosen actual swamp native site has free escape disk and actual path approach"):return
	for j in range(segment+1):
		if not expect(await _walk_goal(points[j]),"walk actual generated native road waypoint %d"%j):return
	if not expect(await _walk_goal(home),"real physical approach near native swamp placement"):return
	await ticks(75) # actual camera follows and settles, player stands outside
	var catreg:Script=load("res://scripts/cat/cat_registry.gd")
	var place:=Vector3.INF
	for angle in [PI*.5,-PI*.5,PI,0.]:
		var c:=p.global_position+_xyz(axis.rotated(angle)*.78)
		if w.is_free(c,.30):place=c;break
	if not expect(place.is_finite(),"known actual free foot position for cat fixture"):return
	cat=game.spawner._spawn_at(place,catreg.get_species(&"normal_cat"))
	cat.state=cat.State.TIRED;cat._tired_ms=15000
	await ticks(5)
	var fb:Node=game.player.get_node("CatchFeedback")
	mark=fb._candidate
	if not expect(fb.indicator_target()==cat and mark.is_visible_in_tree(),"actual stock E candidate is the same real tired cat"):return
	# TIRED cats still flee slowly. Keep this real actor stationary to
	# sample a repeatable camera composition, not to change gameplay AI.
	cat.set_physics_process(false)
	var enemyreg:Script=load("res://scripts/enemy/enemy_registry.gd")
	lamp=game.enemy_spawner.spawn(enemyreg.get_enemy(&"marsh_lantern"),_xyz(at))
	for i in 180:
		islands=get_first_node_in_group("marsh_islands")
		if is_instance_valid(islands) and islands.count()==1 and lamp.windup_kind()==&"marsh_lantern":break
		await ticks(1)
	if not expect(is_instance_valid(islands) and islands.count()==1 and lamp.windup_kind()==&"marsh_lantern","ordinary actor enters genuine locked warning, not a manually drawn hazard"):return
	var site:Dictionary=islands.snapshot()[0]
	var center:Vector3=site.at
	var far:=p.global_position.direction_to(center);far.y=0.0
	var loot_pos:=center+far.normalized()*.65
	var hp:int=p.health.hp
	var old_dropped:int=game.xp_field.dropped
	# Two accepted real enemy deaths at same clear location, so actual
	# existing XP merge gives one visible soul inside hostile footprint.
	for i in 2:
		var foe:Node3D=game.enemy_spawner.spawn(enemyreg.get_enemy(&"shadow_creature"),loot_pos)
		if not expect(foe.health.apply_damage(foe.health.hp,p),"actual Health defeat deposits ordinary XP"):return
	await ticks(3)
	if not expect(game.xp_field.dropped==old_dropped+2 and game.xp_field.on_ground()>=2 and game.xp_field._mm.visible_instance_count>0,"actual retained merged XP instance is in the real loot field"):return
	if not expect(await _all_samples(true),"six real projected warning / cat / loot / terrain compositions fit; outline within danger radius, depth tested"):return
	for i in 140:
		var s:Array=islands.snapshot()
		if s.size()==1 and s[0].phase==&"active":break
		await ticks(1)
	if not expect(islands.count()==1 and islands.snapshot()[0].phase==&"active" and islands.snapshot()[0].at==center and p.health.hp==hp,"real fixed warning ignites without shifting boundary or hurting outside carrier"):return
	if not expect(await _all_samples(false),"six real projected live / cat / loot / terrain compositions fit; warm hatching, cool XP, no x-ray"):return
	if not expect(p.health.hp==hp and fb.indicator_target()==cat and visible_cover>0 and composition_count==12,"no hidden danger or stale catch target; real cover visible in all samples"):return
	await key(KEY_E)
	for i in 80:
		if p.is_carrying():break
		await ticks(1)
	if not expect(p.is_carrying() and cat.get_parent()==p.carry_anchor and not mark.visible,"true E captures same candidate, bracket retires on ownership change"):return
	cat.set_physics_process(true)
	print("LAYER F5 seed=",seed_id," locale=",requested_language," samples=",composition_count," min rim px=",min_rim," min cat px=",min_cat," min loot px=",min_orb," max low cover m=",max_cover," visible low props=",visible_cover)
	print("checks: %d    failures: 0\nRESULT: ALL PASS (%d)"%[checks,seed_id]);quit()
