extends RefCounted
## New Oracle display only. Original 9-driver rig, support spheres, paw
## marker, old art and combat actor continue to run unchanged. The new
## real skin has 35 articulated anatomical bones and no collision nodes.
const ASSET:="res://assets/models/great_one/oracle/standing/oracle_standing.glb"
const EXPECTED_NATIVE_SIGNATURE:="b3cfa19a421298f241505214828e0ff6a42c0317fd0e95b7a46f8c0e8f50c8ff"
const NativeContract=preload("res://scripts/bosses/lunar_guardian_skin.gd")
const Support=preload("veiled_oracle_support.gd")
const Gait=preload("veiled_oracle_gait.gd")
const Surface=preload("veiled_oracle_surface.gd")
var surface:=Surface.new()
var contact_enabled:=false
var model:Node3D
var art:Node3D
var skeleton:Skeleton3D
var rest_art:Transform3D
var support:=Support.new()
var gait:=Gait.new()
var skin_materials:Array[StandardMaterial3D]=[]
var iris_materials:Array[StandardMaterial3D]=[]
var signature:=""
var last_floor_shift:=0.
var last_floor:=0.
var settled:=false

func initialize(owner:Node3D)->bool:
	model=owner
	if not ResourceLoader.exists(ASSET):return false
	var packed:=load(ASSET) as PackedScene
	if packed==null:return false
	art=packed.instantiate() as Node3D
	if art==null:return false
	model.add_child(art)
	var rigs:=art.find_children("*","Skeleton3D",true,false)
	if rigs.size()!=1:return _reject()
	skeleton=rigs[0]
	if skeleton.get_bone_count()!=35:return _reject()
	rest_art=art.transform
	signature=native_signature(art,skeleton)
	if signature!=EXPECTED_NATIVE_SIGNATURE:return _reject()
	if not support.initialize(art,skeleton):return _reject()
	gait.support=support
	if not gait.initialize(skeleton,model):return _reject()
	_prepare_materials()
	contact_enabled=surface.initialize(art,skeleton,signature)
	art.name="OracleStandingNativeSkin"
	update(0.)
	return true

static func native_signature(own:Node3D,sk:Skeleton3D)->String:
	var base:=NativeContract.native_signature(own,sk)
	if base.is_empty():return ""
	# Include the authored root transform as well as native relative node,
	# rest/pose/hierarchy, binds, surface arrays and material contract.
	var h:=HashingContext.new();h.start(HashingContext.HASH_SHA256)
	h.update(var_to_bytes([base,own.transform]))
	return h.finish().hex_encode()

func _reject()->bool:
	if is_instance_valid(art):art.free()
	art=null;skeleton=null;support=null;gait=null
	return false

func _prepare_materials()->void:
	var owned:Dictionary={}
	for mesh:MeshInstance3D in art.find_children("*","MeshInstance3D",true,false):
		mesh.layers=1<<11
		for surf in mesh.mesh.get_surface_count():
			var raw:=mesh.get_active_material(surf) as StandardMaterial3D
			if raw==null:continue
			var name:=String(raw.resource_name)
			if not owned.has(raw):
				var local:=raw.duplicate() as StandardMaterial3D
				owned[raw]=local
				if name in ["OracleSkin","OracleFace"]:skin_materials.append(local)
				if name=="OracleIris":
					local.metallic_specular=.32
					iris_materials.append(local)
			var mat:StandardMaterial3D=owned[raw]
			var arrays:Array=mesh.mesh.surface_get_arrays(surf)
			if arrays[Mesh.ARRAY_COLOR]!=null and not (arrays[Mesh.ARRAY_COLOR] as PackedColorArray).is_empty():
				mat.vertex_color_use_as_albedo=true
				mat.vertex_color_is_srgb=false
			mesh.set_surface_override_material(surf,mat)

func set_phase(colour:Color)->void:
	for iris in iris_materials:
		iris.emission_enabled=true
		iris.emission=Color(1.0,.78,.28).lerp(colour,.30)
		iris.emission_energy_multiplier=.055

func set_flash(amount:float)->void:
	for mat in skin_materials:
		mat.emission_enabled=amount>0.
		mat.emission=Color.WHITE
		mat.emission_energy_multiplier=amount*.85*Accessibility.flash_gain()

func _articulated_pulse_pose(state:String,u:float)->void:
	var k=gait.kin
	var outer:bool=model._annulus
	var crouch:=0.;var tilt:=0.;var head_pitch:=0.;var ear:=0.;var tail:=0.;var spine:=0.
	var widen:=0.;var advance:=0.
	match state:
		BossModel.STATE_WINDUP:
			var charge:=smoothstep(0.,1.,u)
			# The disc: feline low warning crouch. The annulus: upright
			# ritual stare with a lifted neck and flexed shoulders.
			crouch=(.105 if outer else .225)*charge
			tilt=(.045 if outer else -.062)*charge
			head_pitch=(.145 if outer else -.12)*charge
			ear=.11*charge;tail=(-.11 if outer else .10)*charge
			spine=(.038 if outer else -.023)*charge
			widen=.050*charge;advance=.10*charge
		BossModel.STATE_RELEASE:
			var pulse:=sin(PI*u)
			# At t=0 the committed ring actually appears: continue the
			# existing visual tension, then articulate a short release.
			var decay:=1.-smoothstep(0.,1.,u)
			crouch=(.105 if outer else .225)*decay-.025*pulse
			tilt=(.045 if outer else -.062)*decay+.04*pulse
			head_pitch=(.145 if outer else -.12)*decay+(.10 if outer else .065)*pulse
			ear=.11*decay;tail=(-.11 if outer else .10)*decay+.11*pulse
			spine=(.038 if outer else -.023)*decay
			widen=.050*decay;advance=.10*decay
		BossModel.STATE_RECOVERY:
			var relax:=1.-smoothstep(0.,1.,u)
			crouch=.025*sin(PI*u);head_pitch=.028*sin(PI*u)
			tail=.045*sin(PI*u);ear=.024*relax
	if state not in [BossModel.STATE_WINDUP,BossModel.STATE_RELEASE,BossModel.STATE_RECOVERY]:return
	k.shift_skeleton(k.hips,Vector3(0.,-crouch,.016*crouch))
	k.rotate_world_axis(k.hips,Quaternion(Vector3.RIGHT,tilt))
	k.rotate_world_axis(k.chest,Quaternion(Vector3.RIGHT,spine))
	k.rotate_world_axis(k.neck,Quaternion(Vector3.RIGHT,head_pitch*.47))
	k.rotate_world_axis(k.head,Quaternion(Vector3.RIGHT,head_pitch*.53))
	for side:String in ["L","R"]:
		k.rotate_world_axis(skeleton.find_bone("Ear_"+side),Quaternion(Vector3.BACK,ear*(-1. if side=="L" else 1.)))
	for i in k.tail.size():
		k.rotate_world_axis(k.tail[i],Quaternion(Vector3.UP,tail*(1.-.13*i)))
	for i in 4:
		var base:Vector3=k.rest_paw[i]
		var side:float=-1. if i in [0,2] else 1.
		base.x+=side*widen
		if i<2:base.z-=advance
		var goal:=model.global_transform*base
		k.place_world(i,goal,model.global_position.y+.006,0.,0.,true)

# Only the accepted living 35-bone display enters this local pose. The
# legacy clearance body is allowed to perform its old terminal move offscreen.
var _release_entry:Array[Transform3D]=[]
var _release_pads:Array[Vector3]=[]
var _release_sole:Array[float]=[]
var _release_poles:Array[Vector3]=[]

static func _release_ease(x:float)->float:
	var a:=clampf(x,0.,1.)
	return a*a*a*(a*(a*6.-15.)+10.)

func _capture_release()->void:
	var k=gait.kin
	_quiet_entry_met.clear()
	for i in [2,3]:
		var chain:Array=k.chains[i]
		var h:=skeleton.get_bone_global_pose(chain[2]).origin
		var paw:=skeleton.get_bone_global_pose(chain[3]).origin
		var v:Vector3=model.global_transform.basis.inverse()*skeleton.global_transform.basis*(paw-h)
		_quiet_entry_met.append(v.normalized())
	for b in skeleton.get_bone_count():_release_entry.append(skeleton.get_bone_pose(b))
	for i in 4:
		_release_pads.append(model.to_local(k.paw_world(i)))
		_release_sole.append(k.sole_world_y(i)-model.global_position.y)
		_release_poles.append(k.pole_parent[i])

# Relaxed adult-cat breast rest. This authored target was fitted in native
# 35-bone space against actual hairless-cat and front-paws-forward reference.
# No change to the signed geometry, bone lengths or combat. The breast and
# abdomen bear weight; it isn't a low four-footed standing stance.
const REST_QUIET_ROTATIONS:=[
    Quaternion(0.00000000,0.00000000,0.00000000,1.00000000), # Trunk
    Quaternion(-0.01863376,0.00000000,0.00000000,0.99982638), # Hips
    Quaternion(-0.02091496,0.00000000,0.00000000,0.99978126), # Spine_01
    Quaternion(-0.02556181,0.00000000,0.00000000,0.99967324), # Spine_02
    Quaternion(-0.09279066,0.00000000,0.00000000,0.99568564), # Neck
    Quaternion(-0.04094556,0.00000000,0.00000000,0.99916138), # Head
    Quaternion(0.00000000,0.00000000,0.00000000,1.00000000), # Jaw
    Quaternion(0.00000000,0.00000000,0.00000000,1.00000000), # Cheek_R
    Quaternion(0.00000000,0.00000000,0.00000000,1.00000000), # Ear_R
    Quaternion(0.00000000,0.00000000,0.00000000,1.00000000), # Eye_R
    Quaternion(0.00000000,0.00000000,0.00000000,1.00000000), # Cheek_L
    Quaternion(0.00000000,0.00000000,0.00000000,1.00000000), # Ear_L
    Quaternion(0.00000000,0.00000000,0.00000000,1.00000000), # Eye_L
    Quaternion(0.01897641,0.00000000,0.00000000,0.99981993), # Scapula_R
    Quaternion(-0.37363585,0.01120081,-0.02309571,0.92722024), # ForeR
    Quaternion(0.93709430,-0.06745319,-0.14896890,0.30840331), # Leg_FrontR_Lower
    Quaternion(0.72042332,-0.14226834,-0.12411344,-0.66734235), # Leg_FrontR_Paw
    Quaternion(0.01897641,0.00000000,0.00000000,0.99981993), # Scapula_L
    Quaternion(-0.37363585,-0.01120081,0.02309571,0.92722024), # ForeL
    Quaternion(0.93709430,0.06745319,0.14896890,0.30840331), # Leg_FrontL_Lower
    Quaternion(0.72042332,0.14226834,0.12411344,-0.66734235), # Leg_FrontL_Paw
    Quaternion(0.00000000,0.00000000,0.00000000,1.00000000), # PawTip_L
    Quaternion(0.28144051,-0.03518932,0.06869684,0.95646939), # HindR
    Quaternion(0.72221541,-0.04662891,0.00630222,-0.69006589), # Leg_HindR_Lower
    Quaternion(0.86863567,0.08006312,0.11491222,0.47524430), # Leg_HindR_Hock
    Quaternion(-0.49296977,-0.14065901,-0.09457234,0.85337678), # Leg_HindR_Paw
    Quaternion(0.28144051,0.03518932,-0.06869684,0.95646939), # HindL
    Quaternion(0.72221541,0.04662891,-0.00630222,-0.69006589), # Leg_HindL_Lower
    Quaternion(0.86863567,-0.08006312,-0.11491222,0.47524430), # Leg_HindL_Hock
    Quaternion(-0.49296977,0.14065901,0.09457234,0.85337678), # Leg_HindL_Paw
    Quaternion(0.11796590,-0.16876104,-0.02710915,0.97819674), # Tail
    Quaternion(0.11198606,-0.14278956,-0.01819983,0.98322888), # Tail_02
    Quaternion(0.15670734,-0.04605003,-0.08134493,0.98321168), # Tail_03
    Quaternion(0.10227956,0.06309517,-0.18644038,0.97508865), # Tail_04
    Quaternion(0.10107304,0.09289762,-0.04936857,0.98930128), # Tail_05
]
const REST_HIPS:=Vector3(0.00000000,0.87190220,1.46807041)
const REST_QUIET_PADS:=[
    Vector3(-0.37656423,0.31393863,-0.88377088),
    Vector3(0.37656423,0.31393863,-0.88377088),
    Vector3(-0.47288566,0.29993863,1.21397657),
    Vector3(0.47288566,0.29993863,1.21397657),
]
const REST_QUIET_HOCKS:=[
    Vector3(-0.02998651,-0.14093910,-0.98956404),
    Vector3(0.02998651,-0.14093910,-0.98956404),
]
var _quiet_entry_met:Array[Vector3]=[]

func _quiet_solve_leg(i:int,target:Vector3,met:Vector3,goal_floor:float,hold:float)->void:
	var k=gait.kin
	var chain:Array=k.chains[i]
	var old_pos:Array[Vector3]=[]
	var old_rot:Array[Quaternion]=[]
	for b:int in chain:
		old_pos.append(skeleton.get_bone_pose_position(b))
		old_rot.append(skeleton.get_bone_pose_rotation(b))
	var a:=skeleton.get_bone_global_pose(chain[0]).origin
	var b:=skeleton.get_bone_global_pose(chain[1]).origin
	var c:=skeleton.get_bone_global_pose(chain[2]).origin
	var dir:=(c-a).normalized()
	var pole:=(b-a).slide(dir).normalized()
	var prior:Vector3=k.pole_parent[i]
	if pole.length_squared()>.5:k.pole_parent[i]=k._parent_basis(i).inverse()*pole
	var inverse:=skeleton.global_transform.affine_inverse()
	var goal:=inverse*model.to_global(target)
	# Exact hock vector in the independently fitted rest, not the running
	# gait's limited +/- 0.32 rad standing-hock angle.
	var hock_axis:Vector3=(inverse.basis*model.global_transform.basis*met).normalized()
	for pass_id in 3:
		if i<2:k._two_link(i,goal)
		else:
			k._two_link(i,goal-hock_axis*k.met_lengths[i])
			var h:=skeleton.get_bone_global_pose(chain[2]).origin
			var foot:=skeleton.get_bone_global_pose(chain[3]).origin
			k._apply_from_to(chain[2],foot-h,goal-h)
		var tip:int=chain.back()
		var now:=skeleton.get_bone_global_pose(tip).basis.get_rotation_quaternion()
		var wanted:Quaternion=k.paw_basis[i].get_rotation_quaternion()
		k.rotate_world_axis(tip,wanted*now.inverse())
		var dy:float=goal_floor-k.sole_world_y(i)
		if absf(dy)<.003:break
		goal.y+=clampf(dy,-.22,.22)
	k.pole_parent[i]=prior
	# Once the chest settles, do not force all paws down. Keep the actual
	# authored elbow/hock rest, so the animal isn't suspended on four points.
	for j in chain.size():
		var id:int=chain[j]
		skeleton.set_bone_pose_position(id,old_pos[j].lerp(skeleton.get_bone_pose_position(id),hold))
		skeleton.set_bone_pose_rotation(id,old_rot[j].slerp(skeleton.get_bone_pose_rotation(id),hold).normalized())

func _fallen_pose()->void:
	var k=gait.kin
	var t:=clampf(float(model._elapsed)/maxf(float(model._total),.001),0.,1.)
	var rear:=_release_ease((t-.075)/.75)
	var front:=_release_ease((t-.16)/.72)
	var late:=_release_ease((t-.28)/.68)
	var chest:=_release_ease((t-.14)/.72)
	var entry:=_release_ease(t/.14)
	# One grounded load transfer: rear stifles fold first; the chest lags
	# briefly over the front support. Then the elbows/forearms and flank
	# settle. Fur-less belly/skinned ribs become the resting support.
	for j in skeleton.get_bone_count():
		var target_pos:Vector3=skeleton.get_bone_rest(j).origin if j!=k.hips else REST_HIPS
		var amount:=chest
		if j==k.hips:amount=rear
		elif j in k.chains[0] or j in k.chains[1] or j in k.scapula:amount=front
		elif j in k.chains[2] or j in k.chains[3]:amount=rear
		elif j in k.tail or j in [k.neck,k.head]:amount=late
		var old:=_release_entry[j]
		skeleton.set_bone_pose_position(j,old.origin.lerp(target_pos,amount))
		var desired:Quaternion=REST_QUIET_ROTATIONS[j]
		skeleton.set_bone_pose_rotation(j,old.basis.get_rotation_quaternion().slerp(desired,amount).normalized())
	# Brief front-weight delay as the buttocks sink, without rolling the
	# entire actor and without lowering the registered combat root.
	k.rotate_world_axis(k.hips,Quaternion(Vector3.RIGHT,.14*sin(PI*rear)*(1.-chest)))
	# Deliberate small repositioning strokes, not a simultaneous slide of
	# all four feet. Sink the existing paw if airborne; lift before moving.
	var hold:=entry*(1.-_release_ease((t-.67)/.28))
	if hold>.000001:
		for i in 4:
			var start:float=([.20,.24,.065,.105] as Array)[i]
			var u:=clampf((t-start)/(.54 if i<2 else .46),0.,1.)
			var move:=_release_ease(u)
			var pad:Vector3=_release_pads[i].lerp(REST_QUIET_PADS[i],move)
			var lift:=sin(PI*u)*(.13 if i<2 else .09)
			pad.y+=lift
			var floor_y:float=model.global_position.y+lerpf(_release_sole[i],.006,entry)+lift
			var met:=Vector3(0.,-.7,-.3).normalized()
			if i>=2:met=_quiet_entry_met[i-2].slerp(REST_QUIET_HOCKS[i-2],rear).normalized()
			_quiet_solve_leg(i,pad,met,floor_y,hold*(1.-.20*_release_ease((t-.30)/.34)) if i<2 else hold)
	# At t=1 the authored stable breast rest is exact on the same display.
	# A final breathing hold is presented centrally while shrinking.

func _settle_attack_feet()->void:
	var floor_y:float=model.global_position.y+.006
	for i in 4:
		var y:=gait.kin.sole_world_y(i)
		if is_finite(y) and absf(y-floor_y)>.007:
			# Ground a true blended pad in x/z without changing the state,
			# tell or attack. A curled fallen cat is intentionally exempt.
			gait.kin.place_world(i,gait.kin.paw_world(i),floor_y,0.,0.,true)

func update(delta:float)->void:
	if not is_instance_valid(art) or not model.is_visible_in_tree():return
	var state:String=model.current_state()
	if settled and state==BossModel.STATE_DEFEAT:return
	if state!=BossModel.STATE_DEFEAT:
		settled=false
		_release_entry.clear();_release_pads.clear();_release_sole.clear();_release_poles.clear()
	elif _release_entry.is_empty():_capture_release()
	art.transform=rest_art
	gait.kin.reset_pose()
	var approach:=state in [BossModel.STATE_IDLE,BossModel.STATE_CHASE]
	if state==BossModel.STATE_DEFEAT:_fallen_pose()
	elif not approach:_articulated_pulse_pose(state,clampf(float(model._elapsed)/float(model._total),0.,1.))
	elif not gait.active:
		# Subtle idle respiration, articulated torso rather than scaling
		# the mesh proportions or moving the actual collision body.
		gait.kin.shift_skeleton(gait.kin.chest,Vector3(0.,.010*sin(float(model._elapsed)*2.5),0.))
	if state!=BossModel.STATE_DEFEAT:gait.step(model,state,delta,is_instance_valid(model._walking_body),model._walking_body)
	if not approach and state!=BossModel.STATE_DEFEAT:_settle_attack_feet()
	skeleton.force_update_all_bone_transforms()
	var low:=support.floor_y()
	if not is_finite(low):return
	var desired:float=model.global_position.y+.006
	var shift:=desired-low
	if approach and gait.active:shift=maxf(0.,shift)
	# Exact new skin, not the old fitted fallen offset or sphere proxy.
	# Correct display-only vertical support; legacy rig remains untouched.
	art.global_position+=Vector3.UP*shift
	last_floor_shift=shift;last_floor=low+shift
	settled=state==BossModel.STATE_DEFEAT and float(model._elapsed)>=float(model._total)

func capture_contact(rim: Transform3D) -> Callable:
	# Capture values, not the live actor. A lethal Health listener can move,
	# free or replace the display before the accepted cue is published.
	return Surface.resolve_frozen.bind(surface, rim, support.capture_world_pose())
