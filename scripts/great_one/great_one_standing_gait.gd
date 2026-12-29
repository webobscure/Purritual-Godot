extends RefCounted
## Private presentation-only quadruped approach for a natural standing rig.
## Independent model-distance/yaw clock, actual paw IK, slow lateral walk to
## diagonal trot. No old seated stand morph, no synthetic foot coordinates.
const Kinematics=preload("great_one_standing_kinematics.gd")
const WALK_OFFSETS:=[.80,.30,0.,.50] # LF RF LH RH; touchdown LH→LF→RH→RF
const TROT_OFFSETS:=[.50,0.,0.,.50]  # genuine diagonal pairs
const WALK_DUTY:=.72
const TROT_DUTY:=.60
const GAIT_ENTRY_PHASE:=.205 # all four initially in stance at WALK_DUTY
var kin:=Kinematics.new()
var ready:=false
var active:=false
var tracked:=false
var previous:=Transform3D.IDENTITY
var phase:=GAIT_ENTRY_PHASE
var trot:=0.
var weight:=0.
var turn_rate:=0.
var walk_stride:=1.6
var trot_stride:=2.05
var leg_scale:=1.0
var offsets:Array[float]=[]
var duty:Array[float]=[]
var anchors:Array[Vector3]=[]
var goals:Array[Vector3]=[]
var pads:Array[Vector3]=[]
var actual_pads:Array[Vector3]=[]
var lift:Array[float]=[]
var swing_pitch:Array[float]=[]
var hock_flex:Array[float]=[]
var history:Array[Array]=[[],[]]
var last_pose:Array[Transform3D]=[]
var transition_state:=""
var transition_left:=0.
var transition_total:=0.
var last_state:=""
var reach_error:=0.
var last_foot_motion:=0.

func initialize(sk:Skeleton3D,model:Node3D)->bool:
	ready=kin.initialize(sk,model,false) and kin.ready_skin
	if not ready:return false
	# Actual natural neutral dimensions, not the rejected seated rig's
	# tuned offsets. Convert real lengths from skeleton to model units.
	var skeleton_scale:=model.global_transform.affine_inverse()*sk.global_transform
	var unit:=skeleton_scale.basis.get_scale().abs().y
	var front:float=(float(kin.lengths[0][0])+float(kin.lengths[0][1])+float(kin.lengths[1][0])+float(kin.lengths[1][1]))*.5*unit
	leg_scale=clampf(front/1.65,.70,1.65)
	walk_stride=clampf(front*.86,1.2,2.1)
	trot_stride=clampf(front*1.10,1.55,2.75)
	reset()
	return true

func reset()->void:
	tracked=false;active=false;phase=GAIT_ENTRY_PHASE;trot=0.;weight=0.;turn_rate=0.;transition_left=0.;transition_total=0.;last_pose.clear();last_state="";reach_error=0.;last_foot_motion=0.

func _activate(model:Node3D)->void:
	active=true;anchors.clear();goals.clear();pads.clear();actual_pads.clear();offsets.clear();duty.clear();lift.clear();swing_pitch.clear();hock_flex.clear();history=[[],[]]
	phase=GAIT_ENTRY_PHASE;trot=0.;weight=0.
	for i in 4:
		var p:=kin.paw_world(i)
		var rest:Vector3=model.global_transform*kin.rest_paw[i]
		p.y=rest.y
		anchors.append(p);goals.append(p);pads.append(p);actual_pads.append(p)
		offsets.append(float(WALK_OFFSETS[i]));duty.append(WALK_DUTY);lift.append(0.);swing_pitch.append(0.);hock_flex.append(0.)

func _save_modified_pose()->void:
	last_pose.clear()
	for b in kin.sk.get_bone_count():
		last_pose.append(Transform3D(Basis(kin.sk.get_bone_pose_rotation(b)).scaled(kin.sk.get_bone_pose_scale(b)),kin.sk.get_bone_pose_position(b)))

func _transition_out(state:String,delta:float)->void:
	# The old base clip cannot see the previous frame's temporary modifier.
	# Briefly crossfade *presentation only* from the actual last approach
	# pose into already playing native animation, no delay/clock extension.
	# The committed release, recovery and final rest receive zero override.
	if active:
		active=false;tracked=false
		transition_total=.12 if state=="paw_swipe_windup" else (.12 if state=="defeat" else (.06 if state=="hit" else 0.))
		transition_left=transition_total;transition_state=state
	if transition_state!=state:transition_left=0.
	if transition_left<=0. or last_pose.size()!=kin.sk.get_bone_count():return
	transition_left=maxf(0.,transition_left-maxf(0.,delta))
	var mix:=smoothstep(0.,1.,transition_left/maxf(.001,transition_total))
	for b in last_pose.size():
		var old:Transform3D=last_pose[b]
		var cur_pos:=kin.sk.get_bone_pose_position(b);var cur_rot:=kin.sk.get_bone_pose_rotation(b)
		kin.sk.set_bone_pose_position(b,cur_pos.lerp(old.origin,mix))
		kin.sk.set_bone_pose_rotation(b,cur_rot.slerp(old.basis.orthonormalized().get_rotation_quaternion(),mix).normalized())
	# No scale change; attack animation's native blend remains authoritative.
	if mix>.0001:
		# Local quaternion crossfades are not ground-constrained. Actual
		# native verification found a ~3cm initial fall penetration and
		# ~2cm early windup support dip coming from a moving posture.
		# During only this already-existing .12s visual blend, preserve
		# real planted three-paw support, and raise the presentation Root
		# by the measured actual sole deficit when necessary. Never move or
		# retime the actor/hitbox and never touch committed release/recovery.
		var floor_y:=kin.model.global_position.y+.006
		if state=="paw_swipe_windup" or state=="hit":
			for i in 4:
				var y:=kin.sole_world_y(i)
				# Right fore paw is intentionally lifted into the tell; only
				# stop that striking paw if the blended pad actually sinks.
				if state=="paw_swipe_windup" and i==1 and y>=floor_y-.008:continue
				if is_finite(y) and absf(y-floor_y)>.008:
					kin.place_world(i,kin.paw_world(i),floor_y,0.,0.,true)
		var actual_low:=INF
		for i in 4:actual_low=minf(actual_low,kin.sole_world_y(i))
		if is_finite(actual_low) and actual_low<floor_y-.008:
			var raise_by:=minf(.060,floor_y-actual_low)
			kin.shift_skeleton(kin.sk.find_bone("Root"),kin.sk.global_transform.basis.inverse()*Vector3(0.,raise_by,0.))

func step(model:Node3D,state:String,delta:float,allow_motion:bool=true,walking_body:CharacterBody3D=null)->void:
	if not ready:return
	var approach:=state in ["idle","chase"]
	if not approach:
		_transition_out(state,delta);last_state=state;return
	if not allow_motion:
		# Turntables without an actual CharacterBody retain authored clips.
		reset();last_state=state;return
	var xf:=model.global_transform;var before:=previous;previous=xf
	if not tracked or delta>.30 or xf.origin.distance_to(before.origin)>maxf(.75,12.*delta):
		tracked=true;active=false;phase=GAIT_ENTRY_PHASE;trot=0.;weight=0.;turn_rate=0.;last_state=state;return
	if delta<=.00001:
		if active:_apply(model)
		return
	var yaw:=angle_difference(before.basis.get_euler().y,xf.basis.get_euler().y)
	var travel:=0.;var rotation_travel:=0.
	for foot:Vector3 in kin.rest_paw:
		var movement:=xf*foot-before*foot
		travel=maxf(travel,Vector2(movement.x,movement.z).length())
		var rotation_step:=xf.basis*foot-before.basis*foot
		rotation_travel=maxf(rotation_travel,Vector2(rotation_step.x,rotation_step.z).length())
	var threshold:=maxf(.00015,.06*delta)
	var moving:=travel>threshold
	# Native CharacterBody recovery/contact slop at a physically blocked
	# wall oscillates by ~1.46mm, but genuine slow/tangent/pivot motion
	# must preserve the original distance threshold. Suppress only tiny
	# displacement along actual slide collision normals and without true
	# planar tangential progress or meaningful turning. Read-only body
	# observations; never change velocity or move_and_slide.
	if moving and is_instance_valid(walking_body) and walking_body.get_slide_collision_count()>0 and rotation_travel<=threshold:
		var step:=xf.origin-before.origin
		var planar:=Vector2(step.x,step.z)
		if planar.length()<=.002:
			var tangent:=planar;var horizontal_contact:=false
			for i in walking_body.get_slide_collision_count():
				var normal:=walking_body.get_slide_collision(i).get_normal()
				var flat:=Vector2(normal.x,normal.z)
				if flat.length_squared()<.25:continue
				horizontal_contact=true;tangent=tangent.slide(flat.normalized())
			if horizontal_contact and tangent.length()<=threshold:moving=false
	if not active:
		if not moving:return
		_activate(model)
	transition_left=0.
	weight=lerpf(weight,smoothstep(.04,1.0,travel/delta) if moving else 0.,1.-exp(-10.*delta))
	turn_rate=lerpf(turn_rate,clampf(yaw/delta,-2.4,2.4),1.-exp(-8.*delta))
	var old_phase:=phase
	var old_offsets:Array[float]=offsets.duplicate()
	var velocity:=(xf.origin-before.origin)/delta;velocity.y=0.
	var stride:=lerpf(walk_stride,trot_stride,trot)
	if moving:
		var advance:=minf(.30,travel/stride)
		# Giant Fold moves 1.92→2.64→3.56 m/s. Deliberate lateral walk
		# at phase1; continuous soft diagonal trot as actual speed rises.
		var desire:=smoothstep(2.10,3.10,velocity.length())*(1.-smoothstep(.72,1.65,absf(yaw/delta)))
		trot=move_toward(trot,desire,minf(delta*1.50,advance*1.50))
		for i in 4:offsets[i]=lerpf(float(WALK_OFFSETS[i]),float(TROT_OFFSETS[i]),trot)
		phase=fposmod(old_phase+advance,1.)
	var inv:=xf.affine_inverse()
	var movement_max:=0.
	for i in 4:
		var u:=fposmod(phase+offsets[i],1.)
		var was:=fposmod(old_phase+old_offsets[i],1.)
		var prev_duty:=duty[i]
		var wrapped:=u<was and moving
		if wrapped:duty[i]=lerpf(WALK_DUTY,TROT_DUTY,trot)
		var stance:=duty[i]
		var base:Vector3=kin.rest_paw[i]
		var at:=pads[i]
		if moving:
			if u>stance:
				var s:float=(u-stance)/(1.-stance)
				var horizon:=minf(.50,(1.-u+.5*stance)*stride/maxf(.25,travel/delta))
				var angle:=clampf(yaw*horizon/delta,-.52,.52)
				var aim:=xf.origin+velocity*horizon+(Basis(Vector3.UP,angle)*xf.basis)*base
				if i>=2:
					# Actual forefoot register history encourages nearby same
					# side direct registration in slower feline walk, never a
						# jump to a distant fore print or a forced trot crossing.
					var nearest:=.36*leg_scale;var picked:=aim
					for recent:Vector3 in history[i-2]:
						var error:=Vector2(recent.x-aim.x,recent.z-aim.z).length()
						if error<nearest:nearest=error;picked=Vector3(recent.x,aim.y,recent.z)
					aim=aim.lerp(picked,.60*(1.-trot))
				if was<=prev_duty:goals[i]=aim
				else:goals[i]=goals[i].move_toward(aim,2.65*leg_scale*delta)
				at=anchors[i].lerp(goals[i],smoothstep(0.,1.,s))
				lift[i]=lerpf(.18,.235,trot)*leg_scale*16.*s*s*(1.-s)*(1.-s)*weight
				# A small toe roll only when airborne; neutral standing
					# paw basis exactly preserved during true planted stance.
				swing_pitch[i]=sin(TAU*s)*.14*weight
				hock_flex[i]=sin(PI*s)*.19*weight if i>=2 else 0.
				at.y=xf.origin.y+base.y+lift[i]
			else:
				if wrapped:
					anchors[i]=goals[i]
					if i<2:
						history[i].append(anchors[i])
						if history[i].size()>3:history[i].pop_front()
				at=anchors[i];at.y=xf.origin.y+base.y;lift[i]=0.;swing_pitch[i]=0.;hock_flex[i]=0.
		else:
			lift[i]=move_toward(lift[i],0.,.85*leg_scale*delta)
			at.y=xf.origin.y+base.y+lift[i]
			swing_pitch[i]=move_toward(swing_pitch[i],0.,.80*delta)
			hock_flex[i]=move_toward(hock_flex[i],0.,.85*delta)
		var local:=inv*at
		# Reach clamp in each actual natural leg rest frame; no pose-induced
		# stretching. The physical solve later reports actual reach error.
		local.x=clampf(local.x,base.x-.31*leg_scale,base.x+.31*leg_scale)
		local.z=clampf(local.z,base.z-.70*leg_scale,base.z+.70*leg_scale)
		local.y=clampf(local.y,base.y,base.y+.24*leg_scale)
		var next:=xf*local
		movement_max=maxf(movement_max,Vector2(next.x-pads[i].x,next.z-pads[i].z).length())
		pads[i]=next
		if u<=stance:anchors[i]=next
	last_foot_motion=movement_max
	_apply(model)
	_save_modified_pose();last_state=state

func _apply(model:Node3D)->void:
	# The neutral model already stands. Only slight living torso movement,
	# no old seated hip lift/morph, no scale/shear. Bone axes are skeleton
	# space (+Z forward) and every chain is solved back to actual supports.
	var wave:=phase*TAU
	kin.shift_skeleton(kin.hips,Vector3(.022*sin(wave),(-.065-.065*trot+.018*cos(2.*wave))*leg_scale,-.020*cos(wave))*weight)
	kin.rotate_world_axis(kin.hips,Quaternion(Vector3.BACK,lerpf(.040,.024,trot)*sin(wave)*weight))
	kin.rotate_world_axis(kin.chest,Quaternion(Vector3.BACK,-lerpf(.038,.020,trot)*sin(wave+.4)*weight))
	kin.rotate_world_axis(kin.chest,Quaternion(Vector3.RIGHT,(-.024+.018*cos(2.*wave))*weight))
	kin.rotate_world_axis(kin.neck,Quaternion(Vector3.RIGHT,.025*weight))
	kin.rotate_world_axis(kin.head,Quaternion(Vector3.BACK,-.022*sin(wave)*weight))
	if not kin.tail.is_empty():
		kin.rotate_world_axis(kin.tail[0],Quaternion(Vector3.UP,(-.080*turn_rate+.065*sin(wave-.9)*weight)))
		kin.rotate_world_axis(kin.tail[0],Quaternion(Vector3.RIGHT,lerpf(-.035,.10,trot)*weight))
		if kin.tail.size()>1:kin.rotate_world_axis(kin.tail[1],Quaternion(Vector3.UP,.055*sin(wave-1.8)*weight-.018*turn_rate))
	reach_error=0.
	for i in 4:
		var u:=fposmod(phase+offsets[i],1.);var swing:=u>duty[i]
		var cycle:float=(u-duty[i])/(1.-duty[i]) if swing else u/duty[i]
		var glide:=lerpf(-1.,1.,smoothstep(0.,1.,cycle)) if swing else lerpf(1.,-1.,smoothstep(0.,1.,cycle))
		var rise:=sin(PI*cycle)*(.027 if i<2 else .018) if swing else 0.
		var glide_bone:int=kin.scapula[i] if i<2 else kin.chains[i][0]
		kin.shift_skeleton(glide_bone,Vector3(0.,rise*leg_scale,glide*(.085 if i<2 else .038)*leg_scale)*weight)
		var floor_y:=model.global_position.y+.006+lift[i]
		var p:=kin.place_world(i,pads[i],floor_y,swing_pitch[i],hock_flex[i],true)
		actual_pads[i]=p
		reach_error=maxf(reach_error,Vector2(p.x-pads[i].x,p.z-pads[i].z).length())
	# A long real standing foreleg may run out of reach as natural crouch
	# fades at the end of movement, leaving one planted-looking paw 1–2cm
	# high. Detect actual distal weighted geometry, not an arbitrary
	# collider or phase. A tiny shared presentation pelvis settle restores
	# reach without a new footstep/phase advance or any actor movement.
	var extra_settle:=0.
	for i in 4:
		if lift[i]>.008:continue
		var y:=kin.sole_world_y(i)
		if is_finite(y):extra_settle=maxf(extra_settle,y-model.global_position.y-.006-lift[i])
	if extra_settle>.008:
		var amount:=minf(.055,extra_settle)
		kin.shift_skeleton(kin.hips,kin.sk.global_transform.basis.inverse()*Vector3(0.,-amount,0.))
		for i in 4:
			actual_pads[i]=kin.place_world(i,pads[i],model.global_position.y+.006+lift[i],swing_pitch[i],hock_flex[i],true)
	# Keep all true skin contacts in the actual floor plane where reachable.
	# A single shared pelvis correction only if a real weighted sole goes
	# below the accepted floor; no web/shape hints, no actor transform.
	var low:=INF
	for i in 4:low=minf(low,kin.sole_world_y(i)-model.global_position.y)
	if is_finite(low) and low<-.016:
		kin.shift_skeleton(kin.hips,Vector3(0,-low+.004,0))
		# Re-solve after this shared motion; it displaces every descendant.
		for i in 4:
			var floor_y:=model.global_position.y+.006+lift[i]
			actual_pads[i]=kin.place_world(i,pads[i],floor_y,swing_pitch[i],hock_flex[i],true)
