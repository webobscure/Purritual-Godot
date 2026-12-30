extends "res://scripts/great_one/great_one_standing_gait.gd"
## Independent Sphynx animation over measured actor travel. Existing
## stance/swing world anchors retained; no rigid-time robotic leg swings.
## Unlike the standing Fold the Oracle faces -Z, has a compact pelvis,
## narrow limbs and exposed digitigrade anatomy.
const OracleKinematics=preload("veiled_oracle_kinematics.gd")
var support:RefCounted

func initialize(sk:Skeleton3D,model:Node3D)->bool:
	var actual:=OracleKinematics.new();actual.support=support;kin=actual
	ready=kin.initialize(sk,model,false) and kin.ready_skin
	if not ready:return false
	var unit:float=(model.global_transform.affine_inverse()*sk.global_transform).basis.get_scale().abs().y
	var front:float=(kin.lengths[0][0]+kin.lengths[0][1]+kin.lengths[1][0]+kin.lengths[1][1])*.5*unit
	leg_scale=clampf(front/1.65,.70,1.30)
	walk_stride=clampf(front*.80,1.2,1.8)
	trot_stride=clampf(front*1.03,1.55,2.1)
	reset();return true

func _transition_out(state:String,delta:float)->void:
	if active:
		active=false;tracked=false
		transition_total=.10 if state==BossModel.STATE_WINDUP else (.12 if state==BossModel.STATE_DEFEAT else 0.)
		transition_left=transition_total;transition_state=state
	if transition_state!=state:transition_left=0.
	if transition_left<=0. or last_pose.size()!=kin.sk.get_bone_count():return
	transition_left=maxf(0.,transition_left-maxf(0.,delta))
	var alpha:=smoothstep(0.,1.,transition_left/maxf(.001,transition_total))
	for b in last_pose.size():
		var old:Transform3D=last_pose[b]
		kin.sk.set_bone_pose_position(b,kin.sk.get_bone_pose_position(b).lerp(old.origin,alpha))
		kin.sk.set_bone_pose_rotation(b,kin.sk.get_bone_pose_rotation(b).slerp(old.basis.orthonormalized().get_rotation_quaternion(),alpha).normalized())

func _apply(model:Node3D)->void:
	var cycle:=phase*TAU
	var roll:=lerpf(.035,.019,trot)*sin(cycle)*weight
	# Natural thin shoulder glide and modest articulated hip roll.
	# Directions are mirrored for this rig's actual -Z forward.
	kin.shift_skeleton(kin.hips,Vector3(.020*sin(cycle),(-.072-.052*trot+.014*cos(2.*cycle))*leg_scale,.019*cos(cycle))*weight)
	kin.rotate_world_axis(kin.hips,Quaternion(Vector3.BACK,roll))
	kin.rotate_world_axis(kin.chest,Quaternion(Vector3.BACK,-roll*.86))
	kin.rotate_world_axis(kin.chest,Quaternion(Vector3.RIGHT,(.019-.017*cos(2.*cycle))*weight))
	kin.rotate_world_axis(kin.neck,Quaternion(Vector3.RIGHT,-.028*weight))
	kin.rotate_world_axis(kin.head,Quaternion(Vector3.BACK,-roll*.56))
	# Long whip tail carries the delayed balance motion through five
	# real joints rather than producing a rigid pivot at its root.
	for i in kin.tail.size():
		var gain:=1.-.12*i
		kin.rotate_world_axis(kin.tail[i],Quaternion(Vector3.UP,(-.047*turn_rate+.052*sin(cycle-.8-.48*i)*weight)*gain))
		kin.rotate_world_axis(kin.tail[i],Quaternion(Vector3.RIGHT,lerpf(.020,-.032,trot)*weight*gain))
	reach_error=0.
	for i in 4:
		var u:=fposmod(phase+offsets[i],1.);var swing:=u>duty[i]
		var q:float=(u-duty[i])/(1.-duty[i]) if swing else u/duty[i]
		var glide:=lerpf(1.,-1.,smoothstep(0.,1.,q)) if swing else lerpf(-1.,1.,smoothstep(0.,1.,q))
		var rise:=sin(PI*q)*(.024 if i<2 else .016) if swing else 0.
		var bone:int=kin.scapula[i] if i<2 else kin.chains[i][0]
		kin.shift_skeleton(bone,Vector3(0.,rise*leg_scale,glide*(.063 if i<2 else .029)*leg_scale)*weight)
		var local:=model.to_local(pads[i])
		# The real Sphynx base is narrow. Prevent one leg from crossing
		# the other's centerline in extremely tight pivot/side stepping.
		local.x=minf(local.x,-.14) if i in [0,2] else maxf(local.x,.14)
		pads[i]=model.to_global(local)
		if not swing:anchors[i]=pads[i]
		var floor_y:=model.global_position.y+.006+lift[i]
		var p:=kin.place_world(i,pads[i],floor_y,-swing_pitch[i],-hock_flex[i],true)
		actual_pads[i]=p
		reach_error=maxf(reach_error,Vector2(p.x-pads[i].x,p.z-pads[i].z).length())
	# Correct physical reach using actual distal weighted pad geometry.
	# This is a presentation pelvis translation, not actor movement.
	var settle:=0.
	for i in 4:
		if lift[i]>.008:continue
		var y:=kin.sole_world_y(i)
		if is_finite(y):settle=maxf(settle,y-model.global_position.y-.006)
	if settle>.008:
		kin.shift_skeleton(kin.hips,kin.sk.global_transform.basis.inverse()*Vector3(0.,-minf(.065,settle),0.))
		for i in 4:
			actual_pads[i]=kin.place_world(i,pads[i],model.global_position.y+.006+lift[i],-swing_pitch[i],-hock_flex[i],true)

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
	# A slow stalking cat uses shorter measured steps, then lengthens
	# them as real motion rises. Pivot steps shorten to replant before
	# the narrow limbs reach their physical side/rear limit.
	stride*=lerpf(.62,1.,smoothstep(.65,2.1,velocity.length()))
	stride*=lerpf(1.,.55,smoothstep(.70,3.0,absf(yaw/delta)))
	stride*=lerpf(.78,1.,weight)
	if moving:
		var advance:=minf(minf(.20,6.*delta),travel/stride)
		# Oracle moves 2.10→2.70→3.30 m/s. Deliberate lateral walk
		# at phase1; continuous soft diagonal trot as actual speed rises.
		var desire:=smoothstep(2.15,3.08,velocity.length())*(1.-smoothstep(.72,1.65,absf(yaw/delta)))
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
		local.x=clampf(local.x,base.x-.23*leg_scale,base.x+.23*leg_scale)
		local.z=clampf(local.z,base.z-.64*leg_scale,base.z+.64*leg_scale)
		local.y=clampf(local.y,base.y,base.y+.24*leg_scale)
		var next:=xf*local
		movement_max=maxf(movement_max,Vector2(next.x-pads[i].x,next.z-pads[i].z).length())
		pads[i]=next
		if u<=stance:anchors[i]=next
	last_foot_motion=movement_max
	_apply(model)
	_save_modified_pose();last_state=state

