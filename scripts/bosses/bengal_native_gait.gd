extends "res://scripts/great_one/great_one_standing_gait.gd"
## Measured distance and virtual ground contact only. Anatomical +Z in skin,
## facing -Z in the actual game ModelRoot. The same solver serves the small
## freed cat with normalized step lengths, not a rescaled treadmill.
const BengalKinematics=preload("bengal_native_kinematics.gd")
var support:RefCounted
var world_scale:=1.
var base_walk:=1.6
var base_trot:=2.05
func initialize(sk:Skeleton3D,model:Node3D)->bool:
	var actual:=BengalKinematics.new();actual.support=support;kin=actual
	ready=kin.initialize(sk,model,false) and kin.ready_skin
	if not ready:return false
	var unit:float=(model.global_transform.affine_inverse()*sk.global_transform).basis.get_scale().abs().y
	var front:float=(kin.lengths[0][0]+kin.lengths[0][1]+kin.lengths[1][0]+kin.lengths[1][1])*.5*unit
	leg_scale=clampf(front/1.65,.70,1.30)
	base_walk=clampf(front*.76,1.1,1.8);base_trot=clampf(front*.97,1.45,2.1)
	reset();return true

func step(model:Node3D,state:String,delta:float,allow_motion:bool=true,walking_body:CharacterBody3D=null)->void:
	if not ready:return
	world_scale=maxf(.01,model.global_transform.basis.get_scale().abs().y)
	if state not in [BossModel.STATE_IDLE,BossModel.STATE_CHASE]:
		active=false;tracked=false;return
	if not allow_motion:reset();return
	var xf:=model.global_transform;var before:=previous;previous=xf
	if not tracked or delta>.30 or xf.origin.distance_to(before.origin)>maxf(.75,12.*delta):
		tracked=true;active=false;phase=GAIT_ENTRY_PHASE;trot=0.;weight=0.;turn_rate=0.;return
	if delta<=.00001:
		if active:_apply(model)
		return
	var yaw:=angle_difference(before.basis.get_euler().y,xf.basis.get_euler().y)
	var speed_yaw:=yaw/delta
	var travel:=0.;var rotation_travel:=0.
	for foot:Vector3 in kin.rest_paw:
		var movement:=xf*foot-before*foot
		travel=maxf(travel,Vector2(movement.x,movement.z).length())
		var rotation_step:=xf.basis*foot-before.basis*foot
		rotation_travel=maxf(rotation_travel,Vector2(rotation_step.x,rotation_step.z).length())
	var threshold:=maxf(.00015,.06*delta*world_scale)
	var moving:=travel>threshold
	if moving and is_instance_valid(walking_body) and walking_body.get_slide_collision_count()>0 and rotation_travel<=threshold:
		var step:Vector3=xf.origin-before.origin
		var planar:=Vector2(step.x,step.z)
		if planar.length()<=.002:
			var tangent:=planar;var horizontal_contact:=false
			for i in walking_body.get_slide_collision_count():
				var normal:=walking_body.get_slide_collision(i).get_normal();var flat:=Vector2(normal.x,normal.z)
				if flat.length_squared()<.25:continue
				horizontal_contact=true;tangent=tangent.slide(flat.normalized())
			if horizontal_contact and tangent.length()<=threshold:moving=false
	if not active:
		if not moving:return
		_activate(model)
	weight=lerpf(weight,smoothstep(.04,1.0,travel/delta/world_scale) if moving else 0.,1.-exp(-10.*delta))
	turn_rate=lerpf(turn_rate,clampf(speed_yaw,-3.,3.),1.-exp(-8.*delta))
	var old_phase:=phase;var old_offsets:Array[float]=offsets.duplicate()
	var velocity:=(xf.origin-before.origin)/delta;velocity.y=0.
	var speed:=velocity.length()/world_scale
	var turning:=smoothstep(.65,3.8,absf(speed_yaw))
	var stride:=lerpf(base_walk,base_trot,trot)*world_scale
	stride*=lerpf(.58,1.,smoothstep(.60,2.0,speed))
	stride*=lerpf(1.,.47,turning)*lerpf(.82,1.,weight)
	if moving:
		var advance:=minf(minf(.23,8.*delta),travel/maxf(.05,stride))
		var desired:=smoothstep(1.7,2.55,speed)*(1.-turning)
		trot=move_toward(trot,desired,minf(delta*1.6,advance*1.6))
		for i in 4:offsets[i]=lerpf(float(WALK_OFFSETS[i]),float(TROT_OFFSETS[i]),trot)
		phase=fposmod(old_phase+advance,1.)
	var inv:=xf.affine_inverse();var motion:=0.
	for i in 4:
		var u:=fposmod(phase+offsets[i],1.);var was:=fposmod(old_phase+old_offsets[i],1.)
		var old_duty:=duty[i];var wrapped:=u<was and moving
		if wrapped:duty[i]=lerpf(lerpf(WALK_DUTY,TROT_DUTY,trot),.57,turning)
		var stance:=duty[i];var base:Vector3=kin.rest_paw[i];var at:=pads[i]
		if moving:
			if u>stance:
				var s:float=(u-stance)/(1.-stance)
				var horizon:=minf(.50,(1.-u+.5*stance)*stride/maxf(.02,travel/delta))
				var angle:=clampf(speed_yaw*horizon,-.65,.65)
				var aim:=xf.origin+velocity*horizon+(Basis(Vector3.UP,angle)*xf.basis)*base
				if i>=2 and turning<.4:
					var nearest:=.36*leg_scale*world_scale;var picked:=aim
					for recent:Vector3 in history[i-2]:
						var error:=Vector2(recent.x-aim.x,recent.z-aim.z).length()
						if error<nearest:nearest=error;picked=Vector3(recent.x,aim.y,recent.z)
					aim=aim.lerp(picked,.60*(1.-trot))
				if was<=old_duty:goals[i]=aim
				else:goals[i]=goals[i].move_toward(aim,lerpf(2.65,5.,turning)*leg_scale*world_scale*delta)
				at=anchors[i].lerp(goals[i],smoothstep(0.,1.,s))
				lift[i]=lerpf(.18,.24,trot)*leg_scale*16.*s*s*(1.-s)*(1.-s)*weight*world_scale
				swing_pitch[i]=sin(TAU*s)*.14*weight
				hock_flex[i]=sin(PI*s)*.19*weight if i>=2 else 0.
				at.y=xf.origin.y+base.y*world_scale+lift[i]
			else:
				if wrapped:
					anchors[i]=goals[i]
					if i<2:
						history[i].append(anchors[i])
						if history[i].size()>3:history[i].pop_front()
				at=anchors[i];at.y=xf.origin.y+base.y*world_scale;lift[i]=0.;swing_pitch[i]=0.;hock_flex[i]=0.
		else:
			lift[i]=move_toward(lift[i],0.,.85*leg_scale*world_scale*delta)
			at.y=xf.origin.y+base.y*world_scale+lift[i]
			swing_pitch[i]=move_toward(swing_pitch[i],0.,.80*delta);hock_flex[i]=move_toward(hock_flex[i],0.,.85*delta)
		var local:=inv*at
		local.x=clampf(local.x,base.x-.29*leg_scale,base.x+.29*leg_scale)
		local.z=clampf(local.z,base.z-.65*leg_scale,base.z+.65*leg_scale)
		local.y=clampf(local.y,base.y,base.y+.24*leg_scale)
		var next:=xf*local;motion=maxf(motion,Vector2(next.x-pads[i].x,next.z-pads[i].z).length())
		pads[i]=next
		if u<=stance:anchors[i]=next
	last_foot_motion=motion;_apply(model);_save_modified_pose()

func _apply(model:Node3D)->void:
	var wave:=phase*TAU
	kin.shift_skeleton(kin.hips,Vector3(.020*sin(wave),(-.083-.065*trot+.016*cos(2.*wave))*leg_scale,-.025*cos(wave))*weight)
	kin.rotate_world_axis(kin.hips,Quaternion(Vector3.BACK,lerpf(.032,.020,trot)*sin(wave)*weight))
	kin.rotate_world_axis(kin.chest,Quaternion(Vector3.BACK,-lerpf(.036,.024,trot)*sin(wave+.4)*weight))
	kin.rotate_world_axis(kin.chest,Quaternion(Vector3.RIGHT,(-.031+.018*cos(2.*wave))*weight))
	kin.rotate_world_axis(kin.neck,Quaternion(Vector3.RIGHT,.025*weight))
	kin.rotate_world_axis(kin.head,Quaternion(Vector3.BACK,-.022*sin(wave)*weight))
	for j in kin.tail.size():
		kin.rotate_world_axis(kin.tail[j],Quaternion(Vector3.UP,(-.047*turn_rate+.052*sin(wave-.8-.48*j)*weight)*(1.-.13*j)))
		kin.rotate_world_axis(kin.tail[j],Quaternion(Vector3.RIGHT,lerpf(-.02,.04,trot)*weight*(1.-.12*j)))
	reach_error=0.
	for i in 4:
		var u:=fposmod(phase+offsets[i],1.);var swing:=u>duty[i]
		var q:float=(u-duty[i])/(1.-duty[i]) if swing else u/duty[i]
		var glide:=lerpf(-1.,1.,smoothstep(0.,1.,q)) if swing else lerpf(1.,-1.,smoothstep(0.,1.,q))
		var rise:=sin(PI*q)*(.024 if i<2 else .016) if swing else 0.
		var bone:int=kin.scapula[i] if i<2 else kin.chains[i][0]
		kin.shift_skeleton(bone,Vector3(0.,rise*leg_scale,glide*(.064 if i<2 else .034)*leg_scale)*weight)
		var p:=kin.place_world(i,pads[i],model.global_position.y+.003*world_scale+lift[i],swing_pitch[i],hock_flex[i],true)
		actual_pads[i]=p;reach_error=maxf(reach_error,Vector2(p.x-pads[i].x,p.z-pads[i].z).length())
	var settle:=0.
	for i in 4:
		if lift[i]>.008*world_scale:continue
		var y:=kin.sole_world_y(i)
		if is_finite(y):settle=maxf(settle,(y-model.global_position.y)/world_scale-.003)
	if settle>.008:
		kin.shift_skeleton(kin.hips,Vector3(0,-minf(.065,settle),0))
		for i in 4:actual_pads[i]=kin.place_world(i,pads[i],model.global_position.y+.003*world_scale+lift[i],swing_pitch[i],hock_flex[i],true)
