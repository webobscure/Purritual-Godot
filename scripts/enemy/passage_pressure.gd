extends RefCounted
## Run-local admission before a promise (not a damage filter). The actual
## marks, actors, tickets and projectiles are authoritative; no shadow timers.
const LOCAL := 8.0
const STEP := .1
const HORIZON := 2.0
const REACTION := .2
const MARGIN := .10
const DIRECTIONS := 16
const SPECIAL := [&"root_snare",&"marsh_lantern",&"bell_summon"]
const AREAS := [&"root_snare",&"marsh_lantern"]
const LANES := [&"ranged",&"bolt",&"lunge",&"dash"]
const ROOT := preload("res://scripts/enemy/forest_root_snare.gd")
const ISLAND := preload("res://scripts/enemy/marsh_islands.gd")

static func flat(p:Vector3)->Vector2: return Vector2(p.x,p.z)
static func world(p:Vector2)->Vector3: return Vector3(p.x,0,p.y)

static func ordinary(e:Node3D)->bool:
	if not e.is_inside_tree() or World.layout==null or not World.layout.expanded_run or RunState.mode_name()!="RUN":return false
	var scene:=e.get_tree().current_scene
	return scene!=null and scene.has_node("LevelFlow") and scene.get_node("LevelFlow").state_name()=="HUNT"

static func _record(e:Node3D,k:StringName,pos:Vector2,dir:Vector2,start:float)->Dictionary:
	var d:EnemyDefinition=e.definition
	var r:={"kind":k,"serial":e.serial,"at":pos,"dir":dir.normalized(),"start":start,"end":start,"radius":0.0}
	match k:
		&"root_snare": r.radius=ROOT.RADIUS
		&"marsh_lantern":
			r.radius=ISLAND.RADIUS
			r.end=start+ISLAND.ACTIVE_S
		&"ranged":
			r.speed=d.projectile_speed()
			r.radius=EnemyProjectiles.PLAYER_HIT_RADIUS+d.projectile_radius_m
			r.end=start+d.projectile_life_s
		&"dash",&"lunge":
			r.speed=d.lunge_speed_m
			r.radius=d.lunge_hit_radius_m+Balance.player_radius()
			r.end=start+(maxf(e._dash_left,0.0) if k==&"dash" else d.lunge_ms)*.001
		&"melee",&"snatch":
			r.radius=d.attack_range()*d.strike_reach_share+Balance.player_radius()
			r.arc=deg_to_rad(d.strike_arc_deg)*.5
	return r

## Only committed actors, bounded islands, ticket owners and live projectiles.
static func snapshot(tree:SceneTree,near:Vector3)->Array[Dictionary]:
	var out:Array[Dictionary]=[]
	var p:=flat(near)
	for e in tree.get_nodes_in_group("passage_commitment"):
		if e.is_queued_for_deletion() or not e.active or e._attack_run!=RunState.run_number:continue
		var k:StringName=&"dash" if e.state==e.State.DASH else e.windup_kind()
		if k==&"" or k in [&"marsh_lantern",&"bell_summon",&"grab"] or e._strike_at_decoy:continue
		if k==&"root_snare" and not e._root_snare.armed:continue
		var at:=flat(e._root_snare.center if k==&"root_snare" else e.global_position)
		if p.distance_to(at)>LOCAL+3:continue
		out.append(_record(e,k,at,flat(e.aim_dir()),0.0 if k==&"dash" else maxf(e._timer,0)*.001))
	var zones:=tree.get_first_node_in_group("marsh_islands")
	if zones!=null:
		for s:Dictionary in zones.snapshot():
			if s.phase==&"fade" or p.distance_to(flat(s.at))>LOCAL+ISLAND.RADIUS:continue
			var start:float=s.remaining if s.phase==&"warning" else 0
			out.append({"kind":&"marsh_lantern","serial":s.owner_serial,"at":flat(s.at),"radius":ISLAND.RADIUS,
				"start":start,"end":start+ISLAND.ACTIVE_S if start>0 else s.remaining})
	var waves:=tree.get_first_node_in_group("wave_director")
	if waves!=null:
		for slot:Dictionary in waves._bell_slots.values():
			var owner:Node3D=slot.owner.get_ref()
			if is_instance_valid(owner) and slot.run==RunState.run_number and p.distance_to(flat(owner.global_position))<=LOCAL:
				out.append(_record(owner,&"bell_summon",flat(owner.global_position),Vector2.ZERO,0))
	var shots:=tree.get_first_node_in_group("enemy_projectiles")
	if shots!=null:
		for i in shots.count():
			var at:=flat(shots._pos[i])
			var vel:=flat(shots._vel[i])
			# Include an already-launched shot that can enter this passage.
			if p.distance_to(at)>LOCAL+vel.length()*minf(shots._life[i],HORIZON):continue
			out.append({"kind":&"bolt","at":at,"serial":-1,"dir":vel.normalized(),"speed":vel.length(),
				"radius":EnemyProjectiles.PLAYER_HIT_RADIUS+shots._radius[i],"start":0.0,"end":shots._life[i]})
	return out

# Two immutable shapes reused across queries; PhysicsServer does not need
# a new shape RID for every sampled heading in a dense fight.
static var _envelopes:Dictionary={}
static func _envelope(radius:float)->CapsuleShape3D:
	if not _envelopes.has(radius):
		var shape:=CapsuleShape3D.new()
		shape.radius=radius
		shape.height=1.70
		_envelopes[radius]=shape
	return _envelopes[radius]

static func _room(player:Node3D,at:Vector2,dir:Vector2,distance:float)->float:
	var rad:=.77 if player.is_carrying() else .46
	var high:=distance
	var a:=world(at)
	var b:=world(at+dir*high)
	if not World.is_inside(b,rad) or not World.segment_clear(a,b,rad):
		var low:=0.0
		for i in 6:
			var mid:=(low+high)*.5
			b=world(at+dir*mid)
			if World.is_inside(b,rad) and World.segment_clear(a,b,rad):low=mid
			else:high=mid
		high=low
	if high<.01:return 0
	var q:=PhysicsShapeQueryParameters3D.new()
	q.shape=_envelope(rad)
	q.transform=Transform3D(Basis.IDENTITY,a+Vector3.UP*.94)
	q.collision_mask=1
	q.collide_with_areas=false
	var space:=player.get_world_3d().direct_space_state
	if not space.intersect_shape(q,1).is_empty():return 0
	q.motion=world(dir*high)
	var cast:=space.cast_motion(q)
	return maxf(0,high*float(cast[0])-.025) if cast.size()==2 else 0.0

static func _narrow(player:Node3D)->bool:
	var n:=0
	var at:=flat(player.global_position)
	for i in 8:
		if _room(player,at,Vector2.from_angle(i*TAU/8),2.45)>=2.30:n+=1
		if n>=6:return false
	return true

static func _speed(p:Node3D)->float:
	var speed:=minf(Balance.player_speed(),p.move_speed())
	if p.is_carrying():
		var cat:Node3D=p.get("_carried_cat")
		speed*=minf(p._carry_factor(),Balance.CARRY_SPEED_MULTIPLIER*(cat.carry_speed_multiplier() if is_instance_valid(cat) else 1.0))
	return speed

static func _walk(p:Node3D,dir:Vector2,speed:float,duration:float)->PackedVector2Array:
	var at:=flat(p.global_position)
	var path:=PackedVector2Array([at])
	var room:=_room(p,at,dir,speed*duration+.12)
	var d:=0.0
	var v:=0.0
	for i in range(1,ceili(duration/STEP)+1):
		if i*STEP>REACTION:
			var pos:=at+dir*d
			var top:=speed*minf(World.layout.swamp_speed_factor(world(pos)),World.layout.swamp_speed_factor(world(pos+dir*speed*STEP)))
			var previous:=minf(v,top)
			v=minf(top,previous+Balance.PLAYER_ACCEL*STEP)
			d=minf(room,d+.5*(previous+v)*STEP)
		path.append(at+dir*d)
	return path

static func _point(path:PackedVector2Array,t:float)->Vector2:
	var f:=clampf(t/STEP,0,path.size()-1)
	var i:=floori(f)
	return path[i].lerp(path[mini(i+1,path.size()-1)],f-i)

static func _distance(p:Vector2,a:Vector2,b:Vector2)->float:
	return p.distance_to(a) if a.distance_squared_to(b)<.000001 else p.distance_to(Geometry2D.get_closest_point_to_segment(p,a,b))

static func _safe(path:PackedVector2Array,records:Array[Dictionary],duration:float)->bool:
	for r in records:
		if r.kind==&"bell_summon":continue # population, not a fictional damage disc
		var radius:float=r.radius+MARGIN
		var start:float=r.start
		var end:float=r.end
		var at:Vector2=r.at
		var early:=_point(path,start-1.0/60)
		var late:=_point(path,start+1.0/60)
		match r.kind:
			&"root_snare":
				if _distance(at,early,late)<=radius:return false
			&"marsh_lantern":
				var last:=_point(path,minf(end,duration))
				if start==0 and at.distance_to(path[0])<=radius:
					if at.distance_to(last)<=radius or (last-path[0]).dot(path[0]-at)<-.01:return false
				elif _distance(at,early,last)<=radius:return false
			&"melee",&"snatch":
				for here in [early,late]:
					var v:Vector2=here-at
					if v.length()<=radius and (r.kind==&"snatch" or v.length()<.05 or absf(v.angle_to(r.dir))<=r.arc+.06):return false
			&"lunge",&"dash",&"ranged",&"bolt":
				var dir:Vector2=r.dir
				var origin:=at
				if r.kind==&"ranged":
					origin+=dir*.4
					dir=(_point(path,start)-at).normalized() # retarget at actual release
				# Sweep relative motion, not only endpoints. When the walk
				# ends, test the remaining bolt tail against the stopped point.
				var t:=start
				while t<minf(end,duration)-.00001:
					var next:=minf(t+STEP,minf(end,duration))
					var a:=_point(path,t)-(origin+dir*float(r.speed)*(t-start))
					var b:=_point(path,next)-(origin+dir*float(r.speed)*(next-start))
					if _distance(Vector2.ZERO,a,b)<=radius:return false
					t=next
				if end>duration and _distance(path[-1],origin+dir*float(r.speed)*maxf(0,duration-start),origin+dir*float(r.speed)*(end-start))<=radius:return false
	return true

## Conservative finite sampled *current* walking escape, not a promise about
## future attacks, every geometry, a moving player's velocity or arbitrary input.
static func escape(p:Node3D,records:Array[Dictionary])->Dictionary:
	var duration:=.45
	for r in records:duration=maxf(duration,minf(HORIZON,float(r.end)+.05))
	var speed:=_speed(p)
	for i in DIRECTIONS:
		var dir:=Vector2.from_angle(i*TAU/DIRECTIONS)
		var path:=_walk(p,dir,speed,duration)
		if path[-1].distance_to(path[0])>.15 and _safe(path,records,duration):
			return {"allowed":true,"dir":dir,"duration":duration,"speed":speed,"path":path}
	return {"allowed":false,"dir":Vector2.ZERO,"duration":duration,"speed":speed,"path":PackedVector2Array()}

static func assess(e:Node3D,k:StringName,at:Vector3=Vector3.INF)->bool:
	if not ordinary(e) or k==&"grab" or (k==&"melee" and is_instance_valid(e.decoy_target())):return true
	var p:=e.get_tree().get_first_node_in_group("player") as Node3D
	if p==null or not p.health.is_alive():return true
	var pos:=flat(at if at.is_finite() else e.global_position)
	var pp:=flat(p.global_position)
	if pos.distance_to(pp)>LOCAL+1.5:return true
	var records:=snapshot(e.get_tree(),p.global_position)
	var areas:=0
	var calls:=0
	var lanes:=0
	var special:=0
	var windup:float=e.definition.snatch_windup_ms if k==&"snatch" else e.definition.attack_windup_ms
	var candidate:=_record(e,k,pos,(pp-flat(e.global_position)).normalized(),windup*.001)
	for r in records:
		if r.kind in AREAS:
			areas+=1
			if k in AREAS and pos.distance_to(r.at)<float(candidate.radius)+float(r.radius)+MARGIN:return false
		if r.kind==&"bell_summon":calls+=1
		if r.kind in LANES:lanes+=1
		if r.kind in SPECIAL:special+=1
	if not k in SPECIAL and special==0 and records.size()<3 and not (k in LANES and lanes>0):return true
	# Bound the costly search even in an unusually dense open pack.
	if (k in SPECIAL or special>0) and records.size()>=8:return false
	if k==&"marsh_lantern":
		for i in 8:
			if _room(p,pos,Vector2.from_angle(i*TAU/8),2.2)<2.06:return false
	var narrow:=_narrow(p)
	if narrow:
		if records.size()>=3 or (k in AREAS and areas>0) or (k==&"bell_summon" and calls>0) or (k in LANES and lanes>0):return false
	elif (not k in SPECIAL and special==0) or (k==&"bell_summon" and areas==0):return true
	records.append(candidate)
	return escape(p,records).allowed
