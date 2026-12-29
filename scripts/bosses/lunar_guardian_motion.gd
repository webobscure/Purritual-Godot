extends RefCounted
## Model-only natural quadruped pose driver. The original #102 GuardianRig
## stays untouched even in approach. All 12 new display drivers own no
## gameplay state, marker, sphere, hitbox, warning or collision shape.
const OFFSETS:=[.80,.30,0.,.50]
const WALK_DUTY:=.71
const TROT_DUTY:=.61
const WALK_STRIDE:=1.42
const TROT_STRIDE:=1.72
var model:Node3D
var skin_ref:WeakRef
var rig:Node3D
var head:Node3D
var upper:Array[Node3D]=[]
var lower:Array[Node3D]=[]
var tail:Array[Node3D]=[]
var original:Array[Node3D]=[]
var display:Array[Node3D]=[]
var rest_local:Array[Transform3D]=[]
var rest_paws:Array[Vector3]=[]
var hip_rest:Array[Vector3]=[]
var pad_local:Array[Vector3]=[]
var previous:=Transform3D.IDENTITY
var tracked:=false
var active:=false
var phase:=.205
var trot:=0.
var mass:=0.
var turn_rate:=0.
var mix:=0.
var offsets:Array[float]=[]
var duty:Array[float]=[]
var starts:Array[Vector3]=[]
var goals:Array[Vector3]=[]
var pads:Array[Vector3]=[]
var history:Array[Array]=[[],[]]
var last_local:Array[Transform3D]=[]
var transition_remaining:=0.
var transition_total:=0.
var last_state:=""
var foot_motion:=0.

func initialize(owner:Node3D,actual:RefCounted)->bool:
	model=owner;skin_ref=weakref(actual);pad_local.assign(actual.pad_local);rest_paws.assign(actual.rest_paws)
	original=[model._rig,model._head,model._upper[0],model._upper[1],model._upper[2],model._upper[3],model._lower[0],model._lower[1],model._lower[2],model._lower[3],model._tail[0],model._tail[1]]
	rig=Node3D.new();rig.name="LunarVisualDrivers";model.add_child(rig)
	display=[rig]
	for i in range(1,original.size()):
		var old:=original[i]
		var parent_index:=original.find(old.get_parent())
		if parent_index<0 or parent_index>=display.size():rig.queue_free();return false
		var copy:=Node3D.new();copy.name="Display_"+String(old.name);display[parent_index].add_child(copy)
		copy.transform=old.transform;display.append(copy)
	head=display[1]
	for i in 4:
		upper.append(display[i+2]);lower.append(display[i+6]);hip_rest.append(upper[i].position)
	for i in 2:tail.append(display[10+i])
	for node in display:rest_local.append(node.transform)
	return true

func _copy_original()->void:
	for i in display.size():display[i].transform=original[i].transform

func _world_pose()->Array[Transform3D]:
	var out:Array[Transform3D]=[]
	for node in display:out.append(node.global_transform)
	return out

func _save_local()->void:
	last_local.clear()
	for node in display:last_local.append(node.transform)

func _activate()->void:
	_copy_original()
	active=true;phase=.205;trot=0.;mass=0.;turn_rate=0.;mix=0.
	offsets.clear();duty.clear();pads.clear();starts.clear();goals.clear();history=[[],[]]
	for i in 4:
		offsets.append(float(OFFSETS[i]));duty.append(WALK_DUTY)
		var at:=lower[i].to_global(pad_local[i]);at.y=model.global_position.y+rest_paws[i].y
		starts.append(at);goals.append(at);pads.append(at)

func _leave(state:String,delta:float)->void:
	if active:
		active=false;tracked=false
		transition_total=.12 if state in ["paw_swipe_windup","windup","wave_windup","defeat"] else (.06 if state=="hit" else 0.)
		# Use existing model constants rather than guessing attack labels.
		if state==BossModel.STATE_WINDUP:transition_total=.12
		if state==BossModel.STATE_HIT:transition_total=.06
		transition_remaining=transition_total
	if last_state!=state and transition_remaining>0. and not active and state not in [BossModel.STATE_WINDUP,BossModel.STATE_HIT,BossModel.STATE_DEFEAT]:
		transition_remaining=0.
	_copy_original()
	if transition_remaining<=0. or last_local.size()!=display.size():return
	transition_remaining=maxf(0.,transition_remaining-maxf(0.,delta))
	var alpha:=smoothstep(0.,1.,transition_remaining/maxf(.001,transition_total))
	for i in display.size():display[i].transform=display[i].transform.interpolate_with(last_local[i],alpha)

func _solve(i:int,world_target:Vector3)->void:
	var thigh:=upper[i];var shin:=lower[i]
	var knee:=shin.position;var pad:=pad_local[i]
	var target:=rig.to_local(world_target)-thigh.position
	var l1:=knee.length();var l2:=pad.length();var dir:=target.normalized()
	if dir.is_zero_approx():dir=Vector3.DOWN
	var d:=clampf(target.length(),absf(l1-l2)+.002,l1+l2-.002)
	var along:float=(l1*l1-l2*l2+d*d)/(2.*d)
	var pole:=Vector3(0,0,1. if i<2 else -1.).slide(dir).normalized()
	if pole.length_squared()<.5:pole=Vector3.RIGHT.slide(dir).normalized()
	var bent:=dir*along+pole*sqrt(maxf(0.,l1*l1-along*along));var distal:=dir*d-bent
	var a:=Quaternion(knee.normalized(),bent.normalized())
	var b:=Quaternion(pad.normalized(),a.inverse()*distal.normalized())
	thigh.quaternion=thigh.quaternion.slerp(a,mix)
	shin.quaternion=shin.quaternion.slerp(b,mix)

func _pose(delta:float)->void:
	var skin:RefCounted=skin_ref.get_ref()
	if skin==null:return
	var cycle:=phase*TAU
	var lean:=(-.022+lerpf(.020,.032,trot)*sin(2.*cycle))*mass
	var roll:=lerpf(.043,.024,trot)*sin(cycle)*mass
	rig.position=Vector3(0,-.074+(-.042+.018*cos(2.*cycle))*mass,0)
	rig.rotation=Vector3(lean,0.,roll)
	rig.scale=rig.scale.lerp(Vector3.ONE,1.-exp(-12.*delta))
	head.rotation.x=lerpf(head.rotation.x,-.043*mass-.80*lean,1.-exp(-12.*delta))
	head.rotation.z=lerpf(head.rotation.z,-roll*.78,1.-exp(-12.*delta))
	var tail_turn:=lerpf(.15,.10,trot)*sin(cycle-1.10)*mass-.066*turn_rate
	tail[0].rotation.y=lerpf(tail[0].rotation.y,tail_turn,1.-exp(-12.*delta))
	tail[0].rotation.x=lerpf(tail[0].rotation.x,(-.050+.018*cos(cycle-.75))*mass,1.-exp(-12.*delta))
	tail[1].rotation.y=lerpf(tail[1].rotation.y,-tail_turn*.58,1.-exp(-12.*delta))
	for i in 4:
		var u:=fposmod(phase+offsets[i],1.);var swing:=u>duty[i]
		var q:float=(u-duty[i])/(1.-duty[i]) if swing else u/duty[i]
		var advance:=lerpf(1.,-1.,smoothstep(0.,1.,q)) if swing else lerpf(-1.,1.,smoothstep(0.,1.,q))
		var glide_y:=sin(PI*q)*(.027 if i<2 else .018) if swing else 0.
		upper[i].position=hip_rest[i]+Vector3(0.,glide_y,advance*(.062 if i<2 else .033))*mass
		var target:=pads[i]
		var wanted:=model.global_position.y+.006+maxf(0.,target.y-model.global_position.y-rest_paws[i].y)
		_solve(i,target)
		for _pass in 2:
			var correction:=wanted-float(skin.pad_y(i,lower[i].global_transform))
			if absf(correction)<.004:break
			target.y+=clampf(correction,-.14,.14);_solve(i,target)

func step(state:String,delta:float)->Array[Transform3D]:
	var eligible:bool=is_instance_valid(model._walking_body) and state in [BossModel.STATE_IDLE,BossModel.STATE_CHASE]
	if not eligible:
		_leave(state,delta);last_state=state
		return _world_pose()
	var xf:=model.global_transform;var before:=previous;previous=xf
	if not tracked or delta>.30 or xf.origin.distance_to(before.origin)>maxf(.75,12.*delta):
		tracked=true;active=false;phase=.205;trot=0.;mass=0.;turn_rate=0.;mix=0.;transition_remaining=0.
		_copy_original();last_state=state
		return _world_pose()
	if delta<=.00001:return _world_pose()
	var turn:=angle_difference(before.basis.get_euler().y,xf.basis.get_euler().y)
	var travel:=0.;var rotation_travel:=0.
	for foot in rest_paws:
		var movement:=xf*foot-before*foot
		travel=maxf(travel,Vector2(movement.x,movement.z).length())
		var rotation_step:=xf.basis*foot-before.basis*foot
		rotation_travel=maxf(rotation_travel,Vector2(rotation_step.x,rotation_step.z).length())
	var threshold:=maxf(.00015,.06*delta);var moving:=travel>threshold
	var body:CharacterBody3D=model._walking_body
	# Collision-normal recovery slop is not an actual step. Exact same
	# read-only guard proved by real Great One wall/tangent/slow tests.
	if moving and body.get_slide_collision_count()>0 and rotation_travel<=threshold:
		var shift:=xf.origin-before.origin;var planar:=Vector2(shift.x,shift.z)
		if planar.length()<=.002:
			var tangent:=planar;var horizontal:=false
			for i in body.get_slide_collision_count():
				var normal:=body.get_slide_collision(i).get_normal();var flat:=Vector2(normal.x,normal.z)
				if flat.length_squared()<.25:continue
				horizontal=true;tangent=tangent.slide(flat.normalized())
			if horizontal and tangent.length()<=threshold:moving=false
	if not active:
		if not moving:
			_copy_original();last_state=state;return _world_pose()
		_activate()
	transition_remaining=0.
	var smooth:=1.-exp(-10.*delta)
	mass=lerpf(mass,smoothstep(.04,.82,travel/delta) if moving else 0.,smooth)
	turn_rate=lerpf(turn_rate,clampf(turn/delta,-2.4,2.4),smooth)
	mix=move_toward(mix,1.,delta/.15)
	var old:=phase
	var old_offsets:Array[float]=offsets.duplicate()
	var velocity:Vector3=(xf.origin-before.origin)/delta;velocity.y=0.
	var stride:=lerpf(WALK_STRIDE,TROT_STRIDE,trot)
	if moving:
		var advance:=minf(.30,travel/stride)
		var desire:=smoothstep(1.25,1.98,velocity.length())*(1.-smoothstep(.68,1.55,absf(turn/delta)))
		trot=move_toward(trot,desire,minf(delta*1.65,advance*1.50))
		for i in 4:offsets[i]=lerpf(float(OFFSETS[i]),[.5,0.,0.,.5][i],trot)
		phase=fposmod(old+advance,1.)
	var inv:=xf.affine_inverse();foot_motion=0.
	for i in 4:
		var u:=fposmod(phase+offsets[i],1.);var was:=fposmod(old+old_offsets[i],1.)
		var previous_duty:=duty[i];var wrapped:=u<was and moving
		if wrapped:duty[i]=lerpf(WALK_DUTY,TROT_DUTY,trot)
		var rest:=rest_paws[i];var at:=pads[i]
		if moving:
			if u>duty[i]:
				var s:float=(u-duty[i])/(1.-duty[i])
				var horizon:=minf(.48,(1.-u+.5*duty[i])*stride/maxf(.25,travel/delta))
				var yaw:=clampf(turn*horizon/delta,-.52,.52)
				var aim:=xf.origin+velocity*horizon+(Basis(Vector3.UP,yaw)*xf.basis)*rest
				if i>=2:
					var closest:=.32;var chosen:=aim
					for recent:Vector3 in history[i-2]:
						var error:=Vector2(recent.x-aim.x,recent.z-aim.z).length()
						if error<closest:closest=error;chosen=Vector3(recent.x,aim.y,recent.z)
					aim=aim.lerp(chosen,.65*(1.-trot))
				if was<=previous_duty:goals[i]=aim
				else:goals[i]=goals[i].move_toward(aim,2.*delta)
				at=starts[i].lerp(goals[i],smoothstep(0.,1.,s))
				at.y=xf.origin.y+rest.y+lerpf(.15,.195,trot)*16.*s*s*(1.-s)*(1.-s)*mass
			else:
				if wrapped:
					starts[i]=goals[i]
					if i<2:
						history[i].append(starts[i])
						if history[i].size()>3:history[i].pop_front()
				at=starts[i];at.y=xf.origin.y+rest.y
		else:at.y=move_toward(at.y,xf.origin.y+rest.y,.7*delta)
		var local:=inv*at
		local.x=clampf(local.x,rest.x-.29,rest.x+.29)
		local.z=clampf(local.z,rest.z-.59,rest.z+.59)
		local.y=clampf(local.y,rest.y,rest.y+.21)
		var next:=xf*local
		foot_motion=maxf(foot_motion,Vector2(next.x-pads[i].x,next.z-pads[i].z).length())
		pads[i]=next
		if u<=duty[i]:starts[i]=next
	_pose(delta);_save_local();last_state=state
	return _world_pose()
