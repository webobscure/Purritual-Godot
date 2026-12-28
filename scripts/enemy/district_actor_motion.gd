extends RefCounted
## Observable presentation only. Phase follows travel distance, not time.
## The pendulum is a bounded visual load hanging in the moving frame; no body,
## joints, collision queries, gameplay forces, or per-tick node creation.
var phase:=0.0
var gait_weight:=0.0
var stride:=.65
var support:=.58
var heading:=Vector3.FORWARD
var swing:=Vector2.ZERO
var swing_speed:=Vector2.ZERO
var prior_velocity:=Vector3.ZERO

func walk(enemy:Enemy,dt:float,cycle_m:float,offset:float)->void:
	var v:=Vector3(enemy.velocity.x,0,enemy.velocity.z)
	var m:=v.length()
	var moving:=m>.035 and enemy.state not in [Enemy.State.SPAWNING,Enemy.State.WINDUP,Enemy.State.RECOVER,Enemy.State.PULLED,Enemy.State.DEAD]
	var a:=clampf(m/maxf(enemy.definition.chase_speed(),.1),0,1) if moving else 0.0
	gait_weight=move_toward(gait_weight,a,dt*7.)
	stride=cycle_m*lerpf(.72,1.0,gait_weight)
	support=lerpf(.67,.52,gait_weight)
	if moving:
		var dir:=enemy.model_root.global_basis.inverse()*v.normalized()
		heading=Vector3(dir.x,0,dir.z).normalized()
		phase=fposmod(phase+m*dt/stride,1.0)
	elif gait_weight<=0 and phase==0.0:
		phase=fposmod(offset,1.0)

func step(phase_shift:float,height:float)->Vector3:
	var t:=fposmod(phase+phase_shift,1.0)
	var span:=stride*support*.5
	var shift:float
	var y:=0.
	if t<support:shift=lerpf(span,-span,t/support)
	else:
		var q:=(t-support)/(1.-support)
		shift=lerpf(-span,span,smoothstep(0,1,q))
		y=height*sin(PI*q)
	var weight:=minf(1.,gait_weight/.15)
	return (heading*shift+Vector3.UP*y)*weight

func hang(local_velocity:Vector3,dt:float,rest:Vector2,excitation:Vector2,reduced:bool)->Vector2:
	if reduced or dt<=0 or dt>.18:
		prior_velocity=local_velocity
		swing=Vector2.ZERO if reduced else rest.clamp(Vector2(-.42,-.42),Vector2(.42,.42))
		swing_speed=Vector2.ZERO
		return swing
	var acceleration:Vector3=((local_velocity-prior_velocity)/dt).limit_length(15.)
	prior_velocity=local_velocity
	var target:Vector2=(rest+Vector2(acceleration.z,-acceleration.x)*.028+excitation).clamp(Vector2(-.36,-.36),Vector2(.36,.36))
	# Fixed upper integration step prevents a stutter from exploding a spring.
	var substeps:=ceili(dt/(1./90.))
	var h:=dt/substeps
	for i in substeps:
		swing_speed+=((target-swing)*74.-swing_speed*9.5)*h
		swing+=swing_speed*h
	return swing.clamp(Vector2(-.42,-.42),Vector2(.42,.42))
