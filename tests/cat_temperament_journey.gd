class_name CatTemperamentJourneyTree
extends "res://tests/newcomer_journey.gd"
## Ordinary F5 with the actual spawner, Normal Cat definition and run-seeded
## serial/trait/behavior streams. Fixture selects real rolled personalities
## and an open approach lane; never assigns a personality, AI state, pose,
## timer, or behavior RNG. Player enters notice radius using actual movement,
## pursues with E, then uses a documented throw-position fixture and real E
## to observe the accepted ritual receipt for the same base-value species.
const TYPES := [&"curious",&"coward",&"lazy"]
const NONE := &"none"
const IDLE := 0
const ALERT := 2
const FLEE := 3
const APPROACH := 5
var main:Node
var p:Node3D
var rs:Node
var world:Node
var cat:Node3D
var view:Node3D
var rig:Node3D
var sk:Skeleton3D
var origin:=Vector3.ZERO
var native:Resource
var final_pose:Dictionary={}
var idle_poses:Dictionary={}
var notice_dist:Dictionary={}
var movement_rates:Dictionary={}
var prices:Array[int]=[]
var true_receipts:Array[Dictionary]=[]
var live_capture_cues:Array[StringName]=[]
var measure_skin:=false
var skin_summary:Dictionary={}
var side_reference:=Vector2.ZERO
var side_poses:Dictionary={}

func _side_project(world_point:Vector3,camera_inverse:Transform3D,lens:Projection)->Vector2:
	var local:=camera_inverse*world_point
	var clip:=lens*Vector4(local.x,local.y,local.z,1.0)
	var ndc:=Vector2(clip.x,-clip.y)/clip.w
	var rect:=root.get_visible_rect()
	return root.get_final_transform()*(rect.position+(ndc+Vector2.ONE)*.5*rect.size)

func _marker_separation(a:Array,b:Array)->float:
	var total:=0.0
	for i in a.size():total+=(a[i] as Vector2).distance_to(b[i])
	return total

func _lane()->bool:
	# One clear test approach line, chosen from the shipping world, not a
	# new map or collision-free diagnostic stage. Keep all starts off the pit.
	for z in [10.,-10.,13.,-13.,15.,-15.]:
		for x in [9.,11.,13.,8.,12.]:
			var at:=Vector3(x,0,z)
			if world.is_free(at,.85) and world.segment_clear(at-Vector3.RIGHT*10.,at+Vector3.RIGHT*7.,.70):
				origin=at;return true
	return false

func _first_roll(serial:int,personality:Resource)->float:
	# A diagnostic duplicate of this cat's isolated behavior stream, used
	# ONLY to choose a serial whose actual first reaction will exercise the
	# approach branch. It cannot consume or change the real actor's stream.
	var clone:RandomNumberGenerator=rs.make_rng(&"cats_behavior",serial)
	clone.randf();clone.randf() # real _pick_wander() at birth
	clone.randf_range(.7,1.3);clone.randf_range(-personality.jitter,personality.jitter)
	return clone.randf()

func _birth(id:StringName)->bool:
	cat=null
	# Every candidate is a genuine real-run spawn with ordinary serial and
	# rolled personality. Discard non-targets before their first physics tick.
	for n in 72:
		var c:Node3D=main.spawner._spawn_at(origin,native)
		var selected:bool=c.personality_id==id
		if selected and id==&"curious":selected=_first_roll(c.serial,c.personality)<c.personality.approach_chance
		if selected and id==&"lazy":selected=_first_roll(c.serial,c.personality)>=c.personality.approach_chance
		if selected:
			cat=c;break
		c.queue_free()
	if not expect(is_instance_valid(cat) and cat.personality_id==id and cat.definition==native and cat.energy_value==native.ritual_energy and cat.state==IDLE,
		"actual Normal Cat seeded spawn serial %d, personality %s, same base price %d"%[cat.serial if is_instance_valid(cat) else -1,String(id),native.ritual_energy]):return false
	view=cat.presentation();rig=view.active_view();sk=rig.find_children("*","Skeleton3D",true,false)[0] as Skeleton3D
	if not expect(view.is_rigged() and sk!=null,"actual gameplay C2 rig") :return false
	final_pose.clear()
	sk.skeleton_updated.connect(_snapshot)
	return true

func _snapshot()->void:
	# Read the rendering skeleton after its actual modifier, not the pose
	# request or a fabricated animation tree state. All measurements in metres.
	if not is_instance_valid(sk) or not sk.is_inside_tree():return
	var out:Dictionary={}
	for name in ["Hip","Spine","Head","Ear.002","Ear.004","Tail.007","Foot_front_L","Foot_front_R","Foot_Back_L2","Foot_Back_L2.002"]:
		var i:=sk.find_bone(name)
		if i<0:continue
		var at:=sk.global_transform*sk.get_bone_global_pose(i)
		out[name]=at.origin-cat.global_position
		out[name+"_rot"]=sk.get_bone_global_pose(i).basis.get_rotation_quaternion()
	final_pose=out
	if measure_skin:
		measure_skin=false
		# One full skin evaluation per actual idle (not every frame). Read
		# original mesh weight stride (8 body, 4 eye) and modified skeleton
		# transforms in the rendering callback; do not infer floor from AABB
		# of the unposed mesh, or from the internal stylistic target.
		var low:=INF;var high:=-INF
		var screen_lo:=Vector2(INF,INF);var screen_hi:=Vector2(-INF,-INF)
		var side_lo:=Vector2(INF,INF);var side_hi:=Vector2(-INF,-INF)
		var vertices:=0
		var all_in_frustum:=true
		var cam:=root.get_camera_3d();var screen:=root.get_final_transform()
		# Virtual broadside of the real sampled pose, using the *actual* game
		# projection lens, fixed first-cat camera distance/elevation. This
		# diagnostic neither moves the live camera nor rotates the actor. A
		# genuine head-on view is narrower; its whole silhouette must instead
		# remain inside the actual viewport.
		if side_reference==Vector2.ZERO:
			var offset:=cam.global_position-cat.global_position
			side_reference=Vector2(Vector2(offset.x,offset.z).length(),offset.y)
		var side_axis:Vector3=(cat.model_root.global_basis.x*Vector3(1,0,1)).normalized()
		var target_at:=cat.global_position+Vector3.UP*.12
		var side_eye:=target_at+side_axis*side_reference.x+Vector3.UP*side_reference.y
		var side_cam:=Transform3D(Basis.looking_at(target_at-side_eye),side_eye).affine_inverse()
		var lens:=cam.get_camera_projection()
		for mesh_node in rig.find_children("*","MeshInstance3D",true,false):
			var mi:=mesh_node as MeshInstance3D
			if mi.skin==null:continue
			var bindings:Array[Transform3D]=[]
			for bind in mi.skin.get_bind_count():
				var bone:=sk.find_bone(mi.skin.get_bind_name(bind))
				if bone<0:bone=mi.skin.get_bind_bone(bind)
				if bone>=0:bindings.append(sk.global_transform*sk.get_bone_global_pose(bone)*mi.skin.get_bind_pose(bind))
				else:bindings.append(Transform3D.IDENTITY)
			for surface in mi.mesh.get_surface_count():
				var arr:=mi.mesh.surface_get_arrays(surface)
				var pts:PackedVector3Array=arr[Mesh.ARRAY_VERTEX]
				var bones:PackedInt32Array=arr[Mesh.ARRAY_BONES]
				var weights:PackedFloat32Array=arr[Mesh.ARRAY_WEIGHTS]
				var stride:=bones.size()/maxi(1,pts.size())
				for j in pts.size():
					var at:=Vector3.ZERO
					for k in stride:
						var weight:=weights[j*stride+k]
						if weight>.00001:at+=(bindings[bones[j*stride+k]]*pts[j])*weight
					low=minf(low,at.y-cat.global_position.y);high=maxf(high,at.y-cat.global_position.y)
					all_in_frustum=all_in_frustum and cam.is_position_in_frustum(at)
					var projected:=screen*cam.unproject_position(at)
					screen_lo=screen_lo.min(projected);screen_hi=screen_hi.max(projected)
					var side_p:=_side_project(at,side_cam,lens)
					side_lo=side_lo.min(side_p);side_hi=side_hi.max(side_p)
					vertices+=1
		var paw_origin:Vector3=cat.global_position+((out["Foot_front_L"] as Vector3)+(out["Foot_front_R"] as Vector3))*.5
		var paw_screen:=_side_project(paw_origin,side_cam,lens)
		var markers:Array=[]
		for name in ["Hip","Head","Ear.002","Ear.004","Tail.007"]:
			markers.append(_side_project(cat.global_position+(out[name] as Vector3),side_cam,lens)-paw_screen)
		# Pixel rect from the actual current game camera, not broadside.
		var viewport_px:=Rect2(screen*root.get_visible_rect().position,screen.get_scale()*root.get_visible_rect().size)
		skin_summary={"low":low,"high":high,"extent":screen_hi-screen_lo,"vertices":vertices,
			"inside":all_in_frustum and viewport_px.encloses(Rect2(screen_lo,screen_hi-screen_lo)),"screen_rect":Rect2(screen_lo,screen_hi-screen_lo),"viewport":viewport_px,"side_extent":side_hi-side_lo,"markers":markers}

func _geometry()->bool:
	if final_pose.size()<18:return false
	for name in ["Hip","Spine","Head","Ear.002","Ear.004","Tail.007","Foot_front_L","Foot_front_R","Foot_Back_L2","Foot_Back_L2.002"]:
		if not (final_pose[name] as Vector3).is_finite():return false
	for name in ["Foot_front_L","Foot_front_R","Foot_Back_L2","Foot_Back_L2.002"]:
		var y:float=final_pose[name].y
		if y<-.028 or y>.055:return false # actual idle paws stay grounded
	return true

func _projected_height()->float:
	var cam:=root.get_camera_3d()
	var top:Vector3=final_pose["Head"]+cat.global_position
	var paw:Vector3=((final_pose["Foot_front_L"] as Vector3)+(final_pose["Foot_front_R"] as Vector3))*.5+cat.global_position
	var t:=root.get_final_transform()
	return (t*cam.unproject_position(top)).distance_to(t*cam.unproject_position(paw))

func _capture_and_offer()->bool:
	var serial:int=cat.serial
	var price:int=cat.energy_value
	if not expect(await _pursue_cat(main) and p._carried_cat==cat,"physical movement/E captures the actual personality cat"):return false
	if not expect(not live_capture_cues.is_empty() and live_capture_cues[-1]==NONE and view.temperament_cue()==NONE,"ownership clears personality synchronously on real captured signal"):return false
	await ticks(8)
	if not expect(view.temperament_cue()==NONE and view.active_view().current_pose()=="carried" and cat.get_parent()==p.carry_anchor,"original two-hand carried pose and parent, no personality interference"):return false
	# Throw-position fixture only: use actual known pit mouth range while
	# retaining the genuinely caught cat, original throw velocity/arc, E and
	# real ledger acceptance. No fake consume or receipt. Three prices match.
	p.global_position=main.pit.global_position+Vector3(0,0,6.5)
	p.model_root.rotation=Vector3.ZERO
	p.velocity=Vector3.ZERO
	await ticks(4)
	var before:int=main.pit.energy
	await key(KEY_E)
	if not expect(not p.is_carrying() and cat.state==cat.State.THROWN and view.temperament_cue()==NONE,"actual E ballistic throw, personality layer stays neutral"):return false
	for tick in 160:
		if rs.ledger.has_offering(serial):break
		await ticks(1)
	if not expect(rs.ledger.has_offering(serial) and main.pit.energy-before==price and not true_receipts.is_empty() and true_receipts[-1].id==serial and true_receipts[-1].species==&"normal_cat" and true_receipts[-1].energy==price,"exact same base price awarded by real Normal Cat offering receipt (%d)"%price):return false
	prices.append(price)
	await ticks(3)
	return true

func _journey()->void:
	if not expect(_isolated(),"real F5 with isolated profile"):return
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
	p=main.player;rs=root.get_node("RunState");world=root.get_node("World")
	native=load("res://scripts/cat/cat_registry.gd").get_species(&"normal_cat")
	main.waves.active=false;main.spawner.set_enabled(false);main.enemy_spawner.clear();main.xp_field.set_physics_process(false)
	p.auto_attack=false;p.health.grant_invulnerability(999999.)
	for c in get_nodes_in_group("cats"):c.queue_free()
	await ticks(4)
	if not expect(lang.current==wanted and native.ritual_energy==3 and _lane(),"actual language, stable Normal Cat price and free approach lane"):return
	var events_node:=root.get_node("Events")
	events_node.offering_made.connect(func(receipt:Dictionary)->void:true_receipts.append(receipt.duplicate()))
	events_node.cat_captured.connect(func(c:Node3D)->void:live_capture_cues.append(c.presentation().temperament_cue()))
	var before_behavior:Dictionary={}
	for id in TYPES:
		# Setup the exact same kind at chosen playable soil for each real roll.
		# Put player just outside THAT actual notice radius, so no wander RNG
		# can be consumed before crossing it with ordinary movement.
		# Position the player BEFORE making the cat, and let the existing
		# smoothed gameplay camera settle. No extra cat time or RNG is spent
		# while framing a fixture beyond its genuine notice radius.
		var temper:Resource=load("res://scripts/cat/cat_personality.gd").of(id)
		var notice_hint:float=root.get_node("Balance").cat_detection()*temper.detection_multiplier*rs.value(&"cat_detection")
		p.global_position=origin-Vector3.RIGHT*(notice_hint+.28);p.velocity=Vector3.ZERO
		await ticks(75)
		if not await _birth(id):return
		var notice:float=cat.detection_radius*rs.value(&"cat_detection")
		if not expect(absf(notice-notice_hint)<.001,"settled fixture starts outside actual nose-to-player notice distance"):return
		var rng_before:int=cat._rng.state
		await ticks(23)
		var cue:StringName=view.temperament_cue()
		var idle_expected:Dictionary={&"curious":&"curious_scan",&"coward":&"coward_crouch",&"lazy":&"lazy_loaf"}
		if not expect(cat.state==IDLE and cue==idle_expected[id] and cat._rng.state==rng_before and cat.global_position.distance_to(origin)<.02 and _geometry(),"actual idle body language, grounded paws, identical unmoved actor and RNG: "+String(id)):return
		idle_poses[id]=final_pose.duplicate()
		measure_skin=true;await ticks(2)
		if not expect(skin_summary.get("vertices",0)>1000 and skin_summary.low>=-.025 and skin_summary.inside \
			and skin_summary.extent.x>0.0 and skin_summary.extent.y>0.0 and skin_summary.side_extent.x>0.0 and skin_summary.side_extent.y>0.0,"actual weighted skin grounded and wholly visible; broadside lens diagnostic: "+str(skin_summary)):return
		side_poses[id]=skin_summary.markers.duplicate()
		print("POSE ",id," head ",final_pose.Head," hip ",final_pose.Hip," tail ",final_pose["Tail.007"]," projection ",_projected_height())
		# F9 fallback observation through the real ViewModes switch. The
		# current manner is forwarded without a fabricated capture reaction.
		var modes:=root.get_node("ViewModes")
		modes.set_rigged_cats(false);await ticks(2)
		var fallback:Node3D=view.active_view()
		if not expect(not view.is_rigged() and fallback._manner.cue==cue and not fallback.is_reacting() and cat.state==IDLE,"same actual free-state cue in procedural fallback"):return
		modes.set_rigged_cats(true);await ticks(2)
		if not expect(view.active_view()==rig and view.temperament_cue()==cue and not rig.is_reacting(),"rigged view restored without cue replay or capture animation"):return
		if id==&"lazy":
			# Wait for the existing idle countdown to approach the wander
			# transition. No artificial timer adjustment or an invented state.
			for tick in 240:
				if cat._timer<=.32:break
				await ticks(1)
			if not expect(cat.state==IDLE and view.temperament_cue()==&"lazy_stretch" and cat._rng.state==rng_before and final_pose.Hip.y>idle_poses[id].Hip.y+.006 and _geometry(),"real end of lazy idle raises the loaf into a grounded stretch, no RNG/state override"):return
		# Cross the actual detection radius with actual directional input.
		# There is no personality reaction before the FSM notices the player.
		movement(Vector3.RIGHT)
		for tick in 30:
			await ticks(1)
			if cat.state==ALERT:break
		_stop_moving()
		var gap:float=cat.global_position.distance_to(p.global_position)
		var alert_expected:Dictionary={&"curious":&"curious_listen",&"coward":&"coward_startle",&"lazy":&"lazy_wake"}
		if not expect(cat.state==ALERT and gap<=notice+.12 and view.temperament_cue()==alert_expected[id],"actual notice %.2fm (threshold %.2fm), correct alarm cue %s"%[gap,notice,String(view.temperament_cue())]):return
		notice_dist[id]=gap
		for i in 35:
			await ticks(1)
			if cat.state!=ALERT:break
		var reaction:int=APPROACH if id==&"curious" else FLEE
		var expected:Dictionary={&"curious":&"curious_sniff",&"coward":&"coward_flee",&"lazy":&"lazy_retreat"}
		if not expect(cat.state==reaction and view.temperament_cue()==expected[id],"actual seeded behavior decision and matching visible response: "+String(id)):return
		var old:Vector3=cat.global_position;var old_dist:float=old.distance_to(p.global_position)
		await ticks(24)
		var traveled:float=cat.global_position.distance_to(old)
		var now_dist:float=cat.global_position.distance_to(p.global_position)
		movement_rates[id]=traveled/.4
		print("MOTION ",id," traveled ",traveled," distance ",old_dist," -> ",now_dist)
		if not expect(cat.state==reaction and traveled>.05 and (now_dist<old_dist-.04 if id==&"curious" else now_dist>old_dist+.04),"actual approach/sniff or retreat step agrees with cue"):return
		if not await _capture_and_offer():return
		# Retire no other active cat; selected Normal was consumed by actual
		# pit transaction, not our fixture. The next serial still rolls itself.
	if not expect(notice_dist[&"coward"]>notice_dist[&"curious"]+.9 and notice_dist[&"curious"]>notice_dist[&"lazy"]+.8 and movement_rates[&"coward"]>movement_rates[&"lazy"]+.30,
		"same species really notices at different ranges and coward flees faster than late-reacting lazy"):return
	if not expect(idle_poses[&"curious"].Hip.y>idle_poses[&"coward"].Hip.y+.010 and idle_poses[&"coward"].Hip.y>idle_poses[&"lazy"].Hip.y+.012 and idle_poses[&"lazy"].Head.y<idle_poses[&"curious"].Head.y-.030,
		"three actual skinned idle silhouettes: upright curious, crouching coward, lower loafing lazy"):return
	var first_pixels:=_marker_separation(side_poses[&"curious"],side_poses[&"coward"])
	var second_pixels:=_marker_separation(side_poses[&"coward"],side_poses[&"lazy"])
	var third_pixels:=_marker_separation(side_poses[&"curious"],side_poses[&"lazy"])
	# Each of the 5 physical hip/head/ear/tail landmarks contributes. On a
	# roughly 15–19px silhouette, a combined >2px separation is substantive,
	# unlike imposing a single width threshold on a head-on animal.
	if not expect(minf(first_pixels,minf(second_pixels,third_pixels))>2.0,"same-lens broadside physical marker separation curious/coward %.2f, coward/lazy %.2f, curious/lazy %.2f px"%[first_pixels,second_pixels,third_pixels]):return
	if not expect(prices==[3,3,3] and rs.ledger.deliveries==3,"three temperament variants award exact same declared Normal Cat energy"):return
	print("checks: %d    failures: 0\nRESULT: ALL PASS (%d)"%[checks,seed]);quit(0)
