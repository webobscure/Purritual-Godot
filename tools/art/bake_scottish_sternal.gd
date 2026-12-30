extends SceneTree
## Offline native-rig bake: preserves the signed source motion library. Only
## an already verified 35-bone Scottish Fold uses this one-shot role clip.
const Kinematics = preload("res://scripts/great_one/great_one_standing_kinematics.gd")
const ART = "res://assets/models/great_one/standing/great_one_standing.glb"
const OUTPUT = "res://scripts/great_one/scottish_sternal.res"
const LENGTH = 1.80
const KEYS = 73
const SOLE = .006

func _initialize() -> void: call_deferred("_bake")

func _bake() -> void:
	var scene := (load(ART) as PackedScene).instantiate() as Node3D
	root.add_child(scene)
	var sk := scene.find_children("*","Skeleton3D",true,false)[0] as Skeleton3D
	var fit := Kinematics.new()
	if not fit.initialize(sk,scene,true) or not fit.ready_skin:
		push_error(str(fit.errors)); quit(1);return
	var clip := Animation.new()
	clip.length = LENGTH
	clip.step = LENGTH / (KEYS-1.)
	var path := str(scene.get_path_to(sk))
	for b in sk.get_bone_count():
		for kind in [Animation.TYPE_POSITION_3D, Animation.TYPE_ROTATION_3D, Animation.TYPE_SCALE_3D]:
			var tr := clip.add_track(kind)
			clip.track_set_path(tr,NodePath(path+":"+String(sk.get_bone_name(b))))
			clip.track_set_interpolation_loop_wrap(tr,false)
	var nominal: Array[Vector3] = []
	for i in 4:
		var paw:Vector3=fit.paw_world(i)
		paw.y += SOLE-fit.full_pad_world_y(i)
		nominal.append(paw)
		# Fore elbows point toward the flank, stifles forward, not splayed.
		var parent_basis:Basis=fit._parent_basis(i)
		var side:= -1. if i%2==0 else 1.
		fit.pole_parent[i] = parent_basis.inverse()*Vector3(.06*side,0.,1. if i>=2 else -1.).normalized()
	var prev: Array[Quaternion] = []
	for b in sk.get_bone_count(): prev.append(Quaternion.IDENTITY)
	var min_floor:=INF;var max_floor:=-INF;var max_slide:=0.;var min_pad:=INF;var max_pad:=-INF
	for frame in KEYS:
		var t:=LENGTH*float(frame)/(KEYS-1.)
		var h:=smoothstep(.10,.99,t)
		var f:=smoothstep(.48,1.52,t)
		var settle:=smoothstep(.72,1.78,t)
		fit.reset_pose()
		# Relax the haunches BEFORE the breast. The chest's final settle is
		# not a simultaneous four-leg squat. Small staggered support steps
		# leave the forepaws placed slightly ahead of the low supported breast.
		fit.shift_skeleton(fit.hips,Vector3(0.,-.10*h-1.65*(.53*h+.47*f)+.025*f,-.12*h+.08*f))
		fit.rotate_world_axis(fit.hips,Quaternion(Vector3.RIGHT,-.17*(h-f)+.035*f))
		fit.rotate_world_axis(fit.chest,Quaternion(Vector3.RIGHT,.13*(h-f)+.025*f))
		fit.shift_skeleton(fit.chest,Vector3(0.,-.065*f,.025*f))
		fit.rotate_world_axis(fit.neck,Quaternion(Vector3.RIGHT,.23*settle))
		fit.rotate_world_axis(fit.head,Quaternion(Vector3.RIGHT,-.095*settle))
		for j in fit.tail.size():
			var lag:=smoothstep(.20+.072*j,1.55+.045*j,t)
			fit.rotate_world_axis(fit.tail[j],Quaternion(Vector3.UP,(-.10 if j<3 else -.06)*lag))
			fit.rotate_world_axis(fit.tail[j],Quaternion(Vector3.RIGHT,(-.16 if j==0 else -.022)*lag))
		var targets:Array[Vector3]=[]
		var floors:Array[float]=[]
		for i in 4:
			var start_time:float=[.42,.54,.15,.23][i]
			var end_time:float=[.98,1.10,.44,.53][i]
			var u:=clampf((t-start_time)/(end_time-start_time),0.,1.)
			var move:=smoothstep(0.,1.,u)
			var side:float=-1. if i%2==0 else 1.
			# Fold rests sternally rather than hiding both front pads in a loaf.
			# Tuck rear unchanged, gently stagger the paired natural forearms.
			var forward:float=(.540 if i==0 else .520) if i<2 else .39
			var target:Vector3=nominal[i]+Vector3(side*(.035 if i<2 else -.075)*move,0.,forward*move)
			# A genuine little foot lift, not sliding four contact patches.
			var up:=sin(PI*u)*(.12 if i<2 else .075)
			floors.append(SOLE+up)
			target.y+=up
			targets.append(target)
		# Solve the actual joints and weighted paw soles after shifting trunk.
		for attempt in 3:
			for i in 4:
				var target:=targets[i]
				var wrist:=.10*f if i<2 else .08*f
				for pass_index in 6:
					fit.solve_leg(i,sk.global_transform.affine_inverse()*target,wrist,-.30*f if i>=2 else 0.)
					var error:=floors[i]-fit.full_pad_world_y(i)
					if absf(error)<.00001:break
					target.y+=error
			var actual:=fit.full_floor_world_y()
			if actual>=.003:break
			fit.shift_skeleton(fit.hips,Vector3(0.,.004-actual,0.))
		for i in 4:
			var p:=fit.paw_world(i);var sy:=fit.full_pad_world_y(i)
			max_slide=maxf(max_slide,Vector2(p.x-nominal[i].x,p.z-nominal[i].z).length())
			min_pad=minf(min_pad,sy);max_pad=maxf(max_pad,sy)
		var low:=fit.full_floor_world_y()
		min_floor=minf(min_floor,low);max_floor=maxf(max_floor,low)
		for b in sk.get_bone_count():
			var q:=sk.get_bone_pose_rotation(b).normalized()
			if frame>0 and prev[b].dot(q)<0.:q=-q
			prev[b]=q
			clip.track_insert_key(3*b,t,sk.get_bone_pose_position(b))
			clip.track_insert_key(3*b+1,t,q)
			clip.track_insert_key(3*b+2,t,sk.get_bone_pose_scale(b))
	print("STERNAL BAKE samples=",KEYS," whole floor=",min_floor,"..",max_floor," pad=",min_pad,"..",max_pad," max deliberate foot relocate xz=",max_slide)
	print("chest bone=",fit.parent_bone_world(fit.chest)," hips=",fit.parent_bone_world(fit.hips))
	if min_floor<-.002 or max_floor>.026 or max_slide>.62 or max_pad>.20:
		push_error("Unsupported authored pose");quit(2);return
	var saved:=ResourceSaver.save(clip,OUTPUT,ResourceSaver.FLAG_COMPRESS)
	scene.queue_free();quit(0 if saved==OK else 3)
