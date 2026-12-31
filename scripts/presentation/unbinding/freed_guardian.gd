extends Node3D
## The actual BossModel becomes the ordinary Cat's only visible coat. Never
## instantiate another body, skin or skeleton. The proxy retains all existing
## Cat ownership/AI/collision logic and its invisible presentation for sockets.
var boss_id:StringName
var guardian:Node3D
var adopted:=false
var _kitten:Node3D
var _rest:Dictionary={}
var _live:Dictionary={}
var _transition:Dictionary={}
var _players:Array[AnimationPlayer]=[]
var _mesh_nodes:Array[MeshInstance3D]=[]
var _head_skeleton:Skeleton3D
var _head_bone:=-1
var _head_node:Node3D
var _rest_age:=0.
var _started:=false
var _carrying:=false
var _blend_age:=0.
var _state:=""
var visual_scale:=1.
var _curse_materials:Array[Dictionary]=[]
var _quiet_modifiers:Array[Dictionary]=[]
const RenderedFloor:=preload("res://scripts/presentation/unbinding/rendered_floor.gd")
var _terrain:RefCounted
var _last_rest_at:=Vector3.INF
var _last_rest_shift:=0.
const FloorSupport:=preload("res://scripts/presentation/unbinding/freed_floor.gd")
var _floor:=FloorSupport.new()
var _base_origin:Vector3
var last_floor_shift:=0.
# The actual low skin can lose the top of a 7cm step in one tick. Keep
# exact upward contact and a brief, bounded downward settle; no cat physics
# or native leg pose changes. Tracking is discarded in carry/throw and
# teleports, and only the stable friendly gait (not defeat/rise) eases.
const STEP_DOWN_MPS:=1.32 # 22mm per 60Hz tick, 3-4 ticks for the actual pit
const MAX_STEP_HOVER:=.048
var _last_exact_elevation:=NAN
var _last_applied_elevation:=NAN
var _support_at:=Vector3.INF
var _stepping_down:=false
const RISE_S:=.52
const TUCK_S:=.25

func configure(id:StringName,kitten:Node3D)->void:
	boss_id=id;_kitten=kitten
	set_meta("freed_guardian",true);set_meta("boss_id",id)
	set_process(false)

func prepare_terminal(model:Node3D,selected_scale:float,terminal_floor:float,terrain:RefCounted=null,radius:=1.2)->void:
	guardian=model
	_terrain=terrain
	_rest=_capture()
	_floor.begin(guardian,terminal_floor,_kitten.global_position.y,selected_scale)
	_floor.contact_radius=radius
	_mesh_nodes.clear()
	for m in model.find_children("*","MeshInstance3D",true,false):
		if m.mesh!=null and m.is_visible_in_tree():_mesh_nodes.append(m)
	# Only the true head, not eyes/paws or the root; no body displacement.
	for m in _mesh_nodes:
		var sk:=m.get_node_or_null(m.skeleton) as Skeleton3D if m.skin!=null else null
		if sk==null:continue
		var head:=sk.find_bone("Head")
		if head>=0:_head_skeleton=sk;_head_bone=head;break
	if _head_skeleton==null:
		for label in ["LowHead","HeadJoint","WedgeHeadJoint","Head"]:
			var n:=model.find_child(label,true,false) as Node3D
			if n!=null:_head_node=n;break

func prepare_floor_tick()->void:
	if not _floor.ready:_floor.advance()

func gesture(moment:float)->void:
	if not is_instance_valid(guardian) or _rest.is_empty() or Accessibility.reduced:return
	# Gentle living glance around an actually posed, grounded neck. No
	# bobbing/translating body, so the four feet and chest stay where placed.
	var envelope := smoothstep(.05,.46,moment)*(1.-smoothstep(2.22,3.05,moment))
	var amount := .11*sin(moment*1.67)*envelope
	# Look up as the last fragments clear the head. Apply relative to
	# the captured rest pose so the neck cannot accumulate rotation.
	var lift := .24*smoothstep(.04,.78,moment)*(1.-smoothstep(1.86,3.05,moment))
	# Small, breed-specific responses to the last falling fragments.
	match boss_id:
		&"great_one": lift -= .15*sin(minf(PI,moment*3.9))
		&"veiled_oracle": amount = -.29*sin(moment*2.15)*envelope
		&"briar_regent": amount += .25*sin(moment*17.)*smoothstep(.6,.81,moment)*(1.-smoothstep(.84,1.28,moment))
		&"bengal_huntress": amount = .31*cos(moment*2.68)*envelope
		&"lunar_guardian": lift += .16*envelope
	var right := guardian.global_basis.x.normalized()
	if is_instance_valid(_head_skeleton) and _head_bone>=0:
		var sk:=_head_skeleton
		var parent:=sk.get_bone_parent(_head_bone)
		var world_up:=sk.global_transform.basis.orthonormalized().inverse()*Vector3.UP
		var basis:=sk.get_bone_global_pose(parent).basis.orthonormalized() if parent>=0 else Basis.IDENTITY
		var local:=basis.inverse()*world_up
		var pitch := basis.inverse()*sk.global_basis.orthonormalized().inverse()*right
		var row:Array=_rest.bones[sk][_head_bone]
		sk.set_bone_pose_rotation(_head_bone,(Quaternion(local.normalized(),amount)*Quaternion(pitch.normalized(),lift)*row[1]).normalized())
		sk.force_update_all_bone_transforms()
	elif is_instance_valid(_head_node) and _rest.nodes.has(_head_node):
		var xf:Transform3D=_rest.nodes[_head_node]
		var up:=(_head_node.get_parent() as Node3D).global_transform.basis.orthonormalized().inverse()*Vector3.UP
		xf.basis=Basis(Quaternion(up.normalized(),amount))*xf.basis*Basis(Vector3.RIGHT,lift)
		_head_node.transform=xf

func adopt(model:Node3D,small_scale:float,curse_materials:Array[Dictionary],quiet_modifiers:Array[Dictionary],floor_bias:=0.)->void:
	if adopted:return
	assert(model==guardian and is_instance_valid(_kitten) and model.is_inside_tree())
	visual_scale=small_scale
	_curse_materials=curse_materials.duplicate()
	_quiet_modifiers=quiet_modifiers.duplicate()
	set_meta("freed_visual_scale",small_scale)
	# Same nodes and resources, same last frame and world matrix. Both the
	# reparent and showing its new parent happen in one synchronous call.
	var world:=guardian.global_transform
	guardian.set_process(false)
	guardian.reparent(self,true)
	guardian.global_transform=world
	_base_origin=guardian.position-global_basis.inverse()*Vector3.UP*floor_bias
	_last_rest_at=_kitten.global_position
	_last_rest_shift=floor_bias
	guardian.show()
	adopted=true
	# No giant curse local lights travel with the friendly animal.
	for n in guardian.find_children("*","Light3D",true,false):
		n.light_energy=0.;n.hide()
	for n in guardian.find_children("*","AnimationPlayer",true,false):
		var p:=n as AnimationPlayer
		p.callback_mode_process=AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		_players.append(p)
	# Save exactly the same presented rest pose after the transfer.
	_rest=_capture();_rest_age=0.
	_floor.finish()
	set_process(true)

func _process(dt:float)->void:
	if not adopted or not is_instance_valid(guardian) or not is_instance_valid(_kitten):return
	if not _kitten.is_inside_tree() or not _kitten.is_visible_in_tree():return
	dt=clampf(dt,0.,.05)
	var carry:bool=_kitten.is_carried() or _kitten.is_thrown() or _kitten.is_stolen()
	if carry:_clear_surface_step()
	var velocity:Vector3=_kitten.get_real_velocity()
	var moving:=Vector2(velocity.x,velocity.z).length()>.12 and not carry
	guardian.position=_base_origin
	last_floor_shift=0.
	if not _started and not moving:
		_rest_age+=dt;gesture(_rest_age)
		if not carry:
			if not _kitten.global_position.is_equal_approx(_last_rest_at):
				_floor_support();_last_rest_at=_kitten.global_position;_last_rest_shift=last_floor_shift
			else:_apply_floor_shift(_last_rest_shift)
		else:_last_rest_at=Vector3.INF
		return
	if not _started:
		_transition=_capture();_blend_age=0.
		if not guardian.has_method("begin_freed_visual"):
			# Safe fallback until a role provides its own strictly visual
			# resume contract: never spawn a second animal.
			_rest_age+=dt;gesture(_rest_age)
			_floor_support();return
		var started:Variant=guardian.call("begin_freed_visual")
		if started is bool and not started:return
		guarded_pose_processing()
		# The guarded role reset has discarded prelethal stance transition;
		# the original modifier is safe again on the same living skeleton.
		for row in _quiet_modifiers:
			if is_instance_valid(row.modifier):row.modifier.active=row.active
		_quiet_modifiers.clear()
		_started=true;_state="";_live=_capture()
	if carry!=_carrying:
		_transition=_capture();_blend_age=0.;_carrying=carry
	if carry:
		_blend_age=minf(TUCK_S,_blend_age+dt)
		_blend(_transition,_rest,smoothstep(0.,TUCK_S,_blend_age))
		return
	if not _live.is_empty():_put(_live)
	var wanted:="chase" if moving else "idle"
	if wanted!=_state:
		guardian.play_state(wanted);_state=wanted
	# Continue only the old visual controller; the terminal boss actor
	# remains dead, and the real ordinary Cat is the only moving authority.
	guardian._process(dt)
	for p in _players:
		if is_instance_valid(p):p.advance(dt)
	for row in _curse_materials:
		if is_instance_valid(row.material):row.material.emission_energy_multiplier=0.
	_live=_capture()
	_blend_age=minf(RISE_S,_blend_age+dt)
	if _blend_age<RISE_S:
		_blend(_transition,_live,smoothstep(0.,RISE_S,_blend_age))
	# Continue the real rendered floor support AFTER the rise, too. The
	# cat physics stays on its existing y=0 plane as it walks off the pit.
	_floor_support(dt,_blend_age>=RISE_S)


## The actual same visual body rises rather than sinking as local joints
## crossfade. Only its render root receives a grounded correction; physical
## proxy position, velocity, ownership and original mesh never change.
func _floor_support(dt:=0.,friendly_gait:=false)->void:
	if _floor.rows_count<=0:return
	var ground:=_kitten.global_position.y
	var low:=_floor.minimum_y(_terrain,ground)
	if not is_finite(low):return
	var correction:float=_floor.surface_shift if _terrain!=null else ground+.001-low
	if _terrain!=null:
		# Separate the real terrain elevation from the native low pose Y.
		# The old conservative lookahead stays useful to climb UP a cap;
		# after the last actual low skin point clears its lip, it must not
		# hold the whole cat 7cm above the lower surface.
		var exact:float=_floor.surface_exact_shift+low
		var wanted:float=correction+low
		var at:=_kitten.global_position
		var continuous:=_support_at.is_finite() and _support_at.distance_to(at)<=maxf(.14,dt*8.)
		if friendly_gait and continuous and is_finite(_last_exact_elevation) and is_finite(_last_applied_elevation):
			if exact<_last_exact_elevation-.002:_stepping_down=true
			elif exact>_last_exact_elevation+.003:_stepping_down=false
			if _stepping_down:
				# Real exact support is a HARD lower bound; no delayed lift
				# on a raised surface. Bounded extra height only while
				# settling down after the actual contact has dropped.
				wanted=maxf(exact,minf(_last_applied_elevation-STEP_DOWN_MPS*dt,exact+MAX_STEP_HOVER))
				if wanted<=exact+.0005 and correction+low<=exact+.002:_stepping_down=false
		else:_stepping_down=false
		_last_exact_elevation=exact;_last_applied_elevation=wanted;_support_at=at
		correction=wanted-low
	_apply_floor_shift(clampf(correction,-.12,.18))

func _clear_surface_step()->void:
	_stepping_down=false;_last_exact_elevation=NAN;_last_applied_elevation=NAN;_support_at=Vector3.INF

func _apply_floor_shift(shift:float)->void:
	last_floor_shift=shift
	if absf(shift)<=.00005:return
	var xf:=guardian.global_transform
	xf.origin.y+=shift
	guardian.global_transform=xf

func guarded_pose_processing()->void:
	guardian.set_process(false)
	for p in _players:
		p.callback_mode_process=AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL

func _capture()->Dictionary:
	var nodes:Dictionary={};var bones:Dictionary={}
	if not is_instance_valid(guardian):return {"nodes":nodes,"bones":bones}
	for n in guardian.find_children("*","Node3D",true,false):
		if n is Light3D or n is PhysicalBoneSimulator3D:continue
		nodes[n]=n.transform
		if n is Skeleton3D:
			var sk:=n as Skeleton3D
			var rows:Array=[]
			for b in sk.get_bone_count():rows.append([sk.get_bone_pose_position(b),sk.get_bone_pose_rotation(b),sk.get_bone_pose_scale(b)])
			bones[sk]=rows
	return {"nodes":nodes,"bones":bones}

func _put(pose:Dictionary)->void:
	if pose.is_empty():return
	for n in pose.nodes:
		if is_instance_valid(n):n.transform=pose.nodes[n]
	for sk in pose.bones:
		if not is_instance_valid(sk):continue
		for b in pose.bones[sk].size():
			var row:Array=pose.bones[sk][b]
			sk.set_bone_pose_position(b,row[0]);sk.set_bone_pose_rotation(b,row[1]);sk.set_bone_pose_scale(b,row[2])
		sk.force_update_all_bone_transforms()

func _blend(from:Dictionary,to:Dictionary,k:float)->void:
	if from.is_empty() or to.is_empty():_put(to);return
	for n in to.nodes:
		if is_instance_valid(n) and from.nodes.has(n):n.transform=from.nodes[n].interpolate_with(to.nodes[n],k)
	for sk in to.bones:
		if not is_instance_valid(sk) or not from.bones.has(sk):continue
		for b in mini(from.bones[sk].size(),to.bones[sk].size()):
			var a:Array=from.bones[sk][b];var v:Array=to.bones[sk][b]
			sk.set_bone_pose_position(b,a[0].lerp(v[0],k));sk.set_bone_pose_rotation(b,a[1].slerp(v[1],k));sk.set_bone_pose_scale(b,a[2].lerp(v[2],k))
		sk.force_update_all_bone_transforms()

func _notification(what:int)->void:
	# Reparenting a carried Cat briefly exits/enters the tree but should NOT
	# bring back glowing boss eyes. Restore original resource parameter only
	# when this actual surviving visual instance is finally deleted.
	if what==NOTIFICATION_PREDELETE:
		for row in _curse_materials:
			if is_instance_valid(row.material):row.material.emission_energy_multiplier=row.energy
