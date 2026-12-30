extends "res://scripts/bosses/bengal_huntress_model.gd"
## Role-local standing Bengal. The legacy, invisible BossModel is kept for
## its exact state/age/presentation anchor behavior, not as a visible swap.
## Actor, HP, collision, committed landing plan, tell and hit authority are
## untouched. New geometry is mounted ONCE before the first living frame.
const NATIVE_ASSET="res://assets/models/great_one/bengal/standing/bengal_standing_pilot.glb"
const EXPECTED_SIGNATURE="53962a8287da47d1ac1c9e6dc0cdf485789f7127e58322fc34b179a07aac26bd"
const Support=preload("bengal_native_support.gd")
const Gait=preload("bengal_native_gait.gd")
var native_art:Node3D
var native_sk:Skeleton3D
var native_support:=Support.new()
var native_gait:=Gait.new()
var native_materials:Array[StandardMaterial3D]=[]
var native_irises:Array[StandardMaterial3D]=[]
var native_rest:=Transform3D.IDENTITY
var native_signature:=""
var native_ok:=false
var native_settled:=false
var native_entry:Array[Transform3D]=[]
var native_entry_feet:Array[Vector3]=[]
var native_entry_floor:Array[float]=[]
var native_entry_art:=Transform3D.IDENTITY
var native_entry_state:=""
var native_entry_from:=""
var native_last_floor:=0.
var native_freed:=false
var native_startup:Dictionary={}


func _ready()->void:
	var start:=Time.get_ticks_usec()
	super._ready()
	native_startup["legacy_us"]=Time.get_ticks_usec()-start
	native_ok=_mount_native()
	if not native_ok:
		if is_instance_valid(native_art):native_art.free()
		native_art=null;native_sk=null
		push_warning("Bengal native skin contract failed; keeping existing legacy display")
		return
	# The old support information is still live but its render descendants
	# never participate in a camera frame, not even during defeat/reparent.
	_rig.hide()
	_native_phase()
	_native_update(0.)
	native_startup["total_visible_us"]=Time.get_ticks_usec()-start

func _mount_native()->bool:
	var t:=Time.get_ticks_usec()
	if not ResourceLoader.exists(NATIVE_ASSET):return false
	native_startup["asset_cached_before_ready"]=ResourceLoader.has_cached(NATIVE_ASSET)
	var packed:=load(NATIVE_ASSET) as PackedScene
	if packed==null:return false
	native_art=packed.instantiate() as Node3D
	if native_art==null:return false
	add_child(native_art)
	native_startup["asset_load_and_mount_us"]=Time.get_ticks_usec()-t;t=Time.get_ticks_usec()
	var rigs:=native_art.find_children("*","Skeleton3D",true,false)
	if rigs.size()!=1:return false
	native_sk=rigs[0]
	if native_sk.get_bone_count()!=35:return false
	var base:=Support.native_signature(native_art,native_sk)
	if base.is_empty():return false
	var sig:=HashingContext.new();sig.start(HashingContext.HASH_SHA256)
	sig.update(var_to_bytes([base,native_art.transform]));native_signature=sig.finish().hex_encode()
	if native_signature!=EXPECTED_SIGNATURE:
		print("BENGAL native signature ",native_signature)
		return false
	native_startup["native_signature_us"]=Time.get_ticks_usec()-t;t=Time.get_ticks_usec()
	# The authored cat looks +Z. Actor-facing contract is model -Z.
	native_art.rotate_y(PI);native_rest=native_art.transform
	if not native_support.initialize_signed(native_art,native_sk,native_signature):return false
	native_startup["support_us"]=Time.get_ticks_usec()-t;t=Time.get_ticks_usec()
	native_gait.support=native_support
	if not native_gait.initialize(native_sk,self):return false
	native_startup["gait_us"]=Time.get_ticks_usec()-t;t=Time.get_ticks_usec()
	var owned:Dictionary={}
	for mesh:MeshInstance3D in native_art.find_children("*","MeshInstance3D",true,false):
		mesh.layers=FUR_LAYER
		for s in mesh.mesh.get_surface_count():
			var original:=mesh.get_active_material(s) as StandardMaterial3D
			if original==null:return false
			if not owned.has(original):
				var local:=original.duplicate() as StandardMaterial3D
				owned[original]=local
				if String(original.resource_name)=="Bengal_SmokeRosettes":native_materials.append(local)
				if String(original.resource_name)=="Bengal_AmberIris":
					# Runtime-local eye polish, after the exact imported skin/material signature.
					local.roughness=.29
					native_irises.append(local)
				if String(original.resource_name)=="Bengal_EyePeripheral":
					# Warm dark limbal/corner tissue, not flat black cutout.
					local.albedo_color=Color("#272119")
					local.roughness=.36
			mesh.set_surface_override_material(s,owned[original])
	native_art.name="BengalStandingNativeSkin"
	native_startup["material_us"]=Time.get_ticks_usec()-t
	return true

func _native_phase()->void:
	if native_freed:return
	for mat in native_irises:
		mat.emission_enabled=true;mat.emission=Color("#a58a55").lerp(_phase,.16);mat.emission_energy_multiplier=.016

func set_phase_aura(colour:Color)->void:
	super.set_phase_aura(colour)
	if native_ok:_native_phase()

func play_state(state:String,duration_ms:float=0.)->void:
	var before:=_state
	if native_ok and before!=STATE_DEFEAT and state!=before and state in [STATE_IDLE,STATE_CHASE,STATE_WINDUP,STATE_RELEASE,STATE_RECOVERY,STATE_HIT,STATE_DEFEAT]:
		_capture_native_entry()
	super.play_state(state,duration_ms)
	if before!=_state:native_entry_state=_state;native_entry_from=before

func _capture_native_entry()->void:
	native_entry.clear();native_entry_feet.clear();native_entry_floor.clear()
	native_entry_art=native_art.transform
	for b in native_sk.get_bone_count():native_entry.append(native_sk.get_bone_pose(b))
	var unit:=maxf(.01,global_transform.basis.get_scale().abs().y)
	for i in 4:
		native_entry_feet.append(to_local(native_gait.kin.paw_world(i)))
		native_entry_floor.append((native_gait.kin.sole_world_y(i)-global_position.y)/unit)

func begin_freed_visual()->void:
	if _state!=STATE_DEFEAT or get_parent()==null or not get_parent().has_meta("freed_guardian"):return
	if native_ok and not native_settled:return
	super.begin_freed_visual()
	if native_ok:
		native_freed=true;native_settled=false;native_entry.clear();native_entry_feet.clear();native_entry_floor.clear();native_entry_state="";native_entry_from=""
		native_gait.reset()
		for mat in native_irises+native_materials:mat.emission_enabled=false;mat.emission_energy_multiplier=0.
		# Central same-instance wrapper captures the real terminal skeleton
		# before this call, then blends it towards our living targets itself.
		_native_update(0.)

func _process(delta:float)->void:
	super._process(delta)
	if native_ok:_native_update(maxf(0.,delta))

func _pounce_pose(state:String,u:float)->void:
	var k=native_gait.kin;var unit:=maxf(.01,global_transform.basis.get_scale().abs().y)
	# Windup brace, release airborne extension, landing compression share
	# the exact same endpoint curves; physics remains on the existing actor.
	var crouch:=0.;var front:=0.;var hind:=0.;var lift:=0.;var twist:=0.;var stretch:=0.
	var fore_spread:=0.;var hind_spread:=0.
	match state:
		STATE_WINDUP:
			crouch=smootherstep01(u);front=-.12*crouch;hind=.16*crouch
			fore_spread=.035*crouch;hind_spread=.045*crouch
		STATE_RELEASE:
			var launch:=smootherstep01(u/.42);var land:=smootherstep01((u-.48)/.52)
			stretch=launch*(1.-land);crouch=(1.-launch)+.77*land
			front=lerpf(-.12,.66,launch)*(1.-land)+.19*land
			hind=lerpf(.16,-.68,launch)*(1.-land)-.12*land
			lift=.36*stretch;fore_spread=.035*(1.-launch)+.055*stretch+.045*land;hind_spread=.04*(1.-launch)+.04*stretch+.035*land
			twist=.035*land
		STATE_RECOVERY:
			crouch=.77*(1.-smootherstep01(u));front=.19*(1.-smootherstep01(u));hind=-.12*(1.-smootherstep01(u))
			fore_spread=.045*(1.-smootherstep01(u));hind_spread=.035*(1.-smootherstep01(u));twist=.035*(1.-smootherstep01(u))
		STATE_HIT:
			crouch=.14*sin(PI*u)
	k.shift_skeleton(k.hips,Vector3(0.,-.43*crouch+.035*stretch,.08*crouch))
	k.rotate_world_axis(k.hips,Quaternion(Vector3.RIGHT,-.09*crouch+.075*stretch))
	k.rotate_world_axis(k.chest,Quaternion(Vector3.RIGHT,.15*crouch-.095*stretch))
	k.rotate_world_axis(k.chest,Quaternion(Vector3.BACK,twist))
	k.rotate_world_axis(k.neck,Quaternion(Vector3.RIGHT,.08*crouch-.075*stretch))
	k.rotate_world_axis(k.head,Quaternion(Vector3.RIGHT,.08*crouch-.03*stretch))
	for j in k.tail.size():
		k.rotate_world_axis(k.tail[j],Quaternion(Vector3.RIGHT,-.065*crouch+.11*stretch*(1.-j*.09)))
		k.rotate_world_axis(k.tail[j],Quaternion(Vector3.UP,.055*crouch*(1.-.1*j)))
	for i in 4:
		var p:Vector3=k.rest_paw[i];var spread:=fore_spread if i<2 else hind_spread
		p.x+=spread*(-1. if i%2==0 else 1.)
		p.z-=front if i<2 else hind
		if i<2:p.z-=twist*(1. if i==1 else -1.)
		p.y+=lift*(1. if i<2 else .85)
		k.place_world(i,to_global(p),global_position.y+(.003+lift*(1. if i<2 else .85))*unit,
			-.09*stretch if i<2 else .08*stretch,.16*stretch if i>=2 else 0.,true)

func _sternal_pose(u:float)->void:
	var k=native_gait.kin;var unit:=maxf(.01,global_transform.basis.get_scale().abs().y)
	var rear:=smootherstep01((u-.055)/.60);var fore:=smootherstep01((u-.21)/.62)
	var end:=smootherstep01((u-.43)/.53)
	k.rest_knee_min=.22
	# Real limb fold, not rotating the whole creature onto a side; each
	# native paw carries independent load and chest follows hind haunches.
	k.shift_skeleton(k.hips,Vector3(0.,-.66*rear-.48*fore,.10*rear-.05*fore))
	k.rotate_world_axis(k.hips,Quaternion(Vector3.RIGHT,.105*(fore-rear)+.028*end))
	k.rotate_world_axis(k.chest,Quaternion(Vector3.RIGHT,-.105*(fore-rear)-.035*end))
	k.rotate_world_axis(k.neck,Quaternion(Vector3.RIGHT,.12*fore-.085*end))
	k.rotate_world_axis(k.head,Quaternion(Vector3.RIGHT,.12*fore-.05*end))
	for j in k.tail.size():
		var lag:=smootherstep01((u-.16-.035*j)/.68)
		k.rotate_world_axis(k.tail[j],Quaternion(Vector3.UP,.21*lag*(1.-.05*j)))
		k.rotate_world_axis(k.tail[j],Quaternion(Vector3.RIGHT,[-.155,-.115,-.025,-.025,-.025][j]*lag))
	for i in 4:
		var start:float=[.15,.22,.025,.075][i]
		var place:=smootherstep01((u-start)/(.39 if i<2 else .35))
		var p:Vector3=k.rest_paw[i]
		# Elbows fold behind their shoulder, rear hocks underneath pelvis.
		# One fore pad is a little further forward than the other.
		p.z-=.30+(.015 if i==1 else 0.) if i<2 else .16+(.015 if i==3 else 0.)
		p.x*=.93 if i<2 else 1.02
		var entry:Vector3=native_entry_feet[i] if native_entry_feet.size()==4 else k.rest_paw[i]
		var sole:float=native_entry_floor[i] if native_entry_floor.size()==4 else .003
		var target:=entry.lerp(p,place)
		if i<2:k.shift_skeleton(k.scapula[i],Vector3(0.,.26,.0065)*fore)
		var prior:Vector3=k.pole_parent[i]
		var side:float=-1. if i%2==0 else 1.
		var pole:=k._parent_basis(i).inverse()*Vector3(.08*side,.45,-1. if i<2 else 1.).normalized()
		k.rest_fold_weight=fore if i<2 else rear
		k.pole_parent[i]=prior.slerp(pole,k.rest_fold_weight).normalized()
		k.place_world(i,to_global(target),global_position.y+(lerpf(sole,.003,smootherstep01(u/.27))+(.105 if i<2 else .06)*sin(PI*place))*unit,
			-.055*end if i<2 else 0.,-.27*end if i>=2 else 0.,true)
		k.pole_parent[i]=prior
	k.rest_fold_weight=0.

func _blend_entry(weight:float)->void:
	if native_entry.size()!=native_sk.get_bone_count():return
	for i in native_entry.size():
		var before:=native_entry[i]
		native_sk.set_bone_pose_position(i,before.origin.lerp(native_sk.get_bone_pose_position(i),weight))
		native_sk.set_bone_pose_rotation(i,before.basis.orthonormalized().get_rotation_quaternion().slerp(native_sk.get_bone_pose_rotation(i),weight).normalized())
	native_art.transform=native_entry_art.interpolate_with(native_art.transform,weight)

func _native_update(delta:float)->void:
	if native_settled and _state==STATE_DEFEAT:return
	var k=native_gait.kin;var unit:=maxf(.01,global_transform.basis.get_scale().abs().y)
	native_art.transform=native_rest;k.reset_pose()
	var u:=clampf(_age/maxf(.025,_duration),0.,1.)
	var approach:=_state in [STATE_IDLE,STATE_CHASE]
	if approach:
		if not native_gait.active:
			k.shift_skeleton(k.chest,Vector3(0.,.008*sin(_age*2.35),0.))
			k.rotate_world_axis(k.head,Quaternion(Vector3.RIGHT,.018*sin(_age*2.1)))
		for j in k.tail.size():k.rotate_world_axis(k.tail[j],Quaternion(Vector3.UP,.018*sin(_age*1.6-.42*j)))
		native_gait.step(self,_state,delta,is_instance_valid(_walking_body),_walking_body)
		if native_entry_state==_state and native_entry_from not in [STATE_IDLE,STATE_CHASE] and not native_entry_from.is_empty() and _age<.12:_blend_entry(smoothstep(0.,.12,_age))
	elif _state==STATE_DEFEAT:
		native_gait.active=false;native_gait.tracked=false;_sternal_pose(u)
		_blend_entry(smootherstep01(u/.20))
	else:
		native_gait.active=false;native_gait.tracked=false;_pounce_pose(_state,u)
		_blend_entry(smoothstep(0.,.10,_age))
	# Observe actual rendered geometry, no synthetic collision spheres. Do
	# not pull an intentionally lifted paw or true airborne landing root to
	# the world plane. Only presentation may admit tiny positive correction.
	native_sk.force_update_all_bone_transforms()
	var pad_low:=INF
	for i in 4:pad_low=minf(pad_low,k.sole_world_y(i))
	var desired:=global_position.y+.003*unit
	var low:=native_support.certified_floor_y(pad_low,desired if _state==STATE_RELEASE or approach else INF)
	if is_finite(low):
		var shift:=desired-low
		if _state==STATE_RELEASE or approach:shift=maxf(0.,shift)
		native_art.global_position+=Vector3.UP*shift
		native_last_floor=low+shift # conservative lower bound in raise-only living phases
	if _state==STATE_DEFEAT:native_settled=_age>=_duration
	if not native_freed:
		for mat in native_materials:
			mat.emission_enabled=_flash>0.;mat.emission=Color("#d8c4a4")
			mat.emission_energy_multiplier=.42*_flash/maxf(.04,Balance.BOSS_HIT_REACTION_MS*.001)*Accessibility.flash_gain()
