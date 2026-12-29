extends "res://scripts/enemy/enemy_view.gd"
## Fast Shadow, ranged Skeleton Cultist and Tiny Demon: original ash/resin/bone
## silhouettes, shaped joints, opposing arm swing, and two-link steps. Only reads
## velocity and attack state. Health, body, RNG, AI and hit checks remain Enemy's.
const PARTS:MeshLibrary=preload("res://assets/models/processional/export/actors.res")

# Slender crystalline focus within the caster's bronze cage. Existing warning
# progress and scale semantics remain on this same node.
static var _acolyte_focus:SphereMesh
static func _focus_mesh()->SphereMesh:
	if _acolyte_focus==null:
		_acolyte_focus=SphereMesh.new()
		_acolyte_focus.radius=.024
		_acolyte_focus.height=.097
		_acolyte_focus.radial_segments=5
		_acolyte_focus.rings=1
	return _acolyte_focus

var _figure:Node3D
var _arms:Array[MeshInstance3D]=[]
var _thigh:Array[MeshInstance3D]=[]
var _shin:Array[MeshInstance3D]=[]
var _feet:Array[MeshInstance3D]=[]
var _hips:Array[Vector3]=[]
var _step_distance:=0.0
var _motion:=0.0
var _gait_stride:=.54
var _support_share:=.62
var _scale_unit:=1.0
var _upper_length:=.25
var _lower_length:=.26
var _last_direction:=Vector3.FORWARD

func _body_material(_colour:Color,_accent:Color)->StandardMaterial3D:
	return _body.mesh.surface_get_material(0) as StandardMaterial3D

func _piece(parent:Node3D,label:String,what:StringName,side:=1)->MeshInstance3D:
	var n:=MeshInstance3D.new()
	n.name=label
	n.mesh=PARTS.get_item_mesh(PARTS.find_item_by_name("%s/%s/%d"%[_shape,what,side]))
	n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(n)
	return n

func _build()->void:
	var caster:=_shape==&"skeleton"
	var thief:=_shape==&"imp"
	_scale_unit=1.48 if caster else (.79 if thief else 1.16)
	_upper_length=.25 if caster else .242
	_lower_length=.265 if caster else .253
	_figure=Node3D.new()
	_figure.name="Figure"
	add_child(_figure)
	_figure.scale=Vector3.ONE*_scale_unit
	_pivot=Node3D.new()
	_pivot.name="Pivot"
	_figure.add_child(_pivot)
	_body=_piece(_pivot,"Body",&"body")
	_body.material_override=_body.mesh.surface_get_material(0)
	_body.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_tail=_piece(_pivot,"Tail",&"tail")
	_tail.position=Vector3(.058,.472,.078) if caster else Vector3(0,.416,.145)
	for k in 2:
		var s:=-1 if k==0 else 1
		var arm:=_piece(_pivot,"Arm%d"%k,&"arm",s)
		arm.position=Vector3(s*(.139 if caster else (.181 if thief else .155)),.69 if caster else .66,-.018 if caster else -.08)
		_arms.append(arm)
		if caster and s==1:
			var staff:=_piece(arm,"CrookedCrozier",&"staff")
			staff.position=Vector3(.099,-.254,-.138)
			_orb=MeshInstance3D.new()
			_orb.name="SpellFocus";_orb.mesh=_focus_mesh()
			_orb.material_override=Resources.emissive(look.get("eyes",Color("64ffcf")),2.7)
			_orb.position=Vector3(.001,.553,-.029)
			_orb.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			staff.add_child(_orb)
		var eye:=MeshInstance3D.new()
		eye.name="Eye%d"%k
		eye.mesh=Resources.sphere(.0032 if caster else .020,6,8)
		eye.position=Vector3(s*.0254,.8644,-.1254) if caster else Vector3(s*.086,.798,-.269)
		eye.rotation.z=s*.2
		eye.material_override=Resources.emissive(look.get("eyes",Color("eee3b3")),2.8)
		eye.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_pivot.add_child(eye);_eyes.append(eye)
		var hip:=Vector3(s*(.078 if caster else .101),.477 if caster else .438,.021 if caster else .121)
		_hips.append(hip)
		_thigh.append(_piece(_figure,"Thigh%d"%k,&"upper",s))
		_shin.append(_piece(_figure,"Shin%d"%k,&"lower",s))
		_feet.append(_piece(_figure,"Foot%d"%k,&"foot"))
	_eye_material=_eyes[0].material_override
	if _shape==&"slim":_make_line()
	if thief:_make_tether()
	_step_distance=fposmod(_phase/TAU,1.0)
	_pose_legs(0.0)

func update(enemy:Enemy,delta:float)->void:
	if _dying:return
	super.update(enemy,delta) # same warnings, lure, spawn/hit/release clocks.
	var caster:=_shape==&"skeleton"
	var dash:=enemy.state==Enemy.State.DASH
	var winding:=enemy.state==Enemy.State.WINDUP
	var w:=enemy.windup_progress() if winding else 0.0
	var planar:=Vector3(enemy.velocity.x,0,enemy.velocity.z)
	var speed:=planar.length()
	var ground_speed:=clampf(speed/maxf(enemy.definition.chase_speed(),.01),0.0,1.0)
	var walking:=speed>.035 and not winding and not dash and enemy.state not in [Enemy.State.SPAWNING,Enemy.State.RECOVER]
	_motion=move_toward(_motion,ground_speed if walking else 0.0,delta*8.0)
	# Opposing stance follows actual travel direction, including backing away or
	# sidestepping. The stride phase is distance-based, independent of frame rate.
	_gait_stride=lerpf(.54,1.05 if caster else 1.23,_motion)
	_support_share=lerpf(.62,.355 if caster else .294,_motion)
	if walking:
		var local_dir:=enemy.model_root.global_basis.inverse()*planar.normalized()
		_last_direction=Vector3(local_dir.x,0,local_dir.z).normalized()
		_step_distance=fposmod(_step_distance+speed*delta/(_scale_unit*_gait_stride),1.0)
	var cycle:=_step_distance*TAU
	var reduced:=Accessibility.reduced
	var flourish:=.32 if reduced else 1.0
	var breath:=sin(_t*2.15+_phase)*.006*flourish
	var flinch:=sin(_flinch/FLINCH_S*PI)*flourish if _flinch>0 else 0.0
	var stance:=sin(cycle*2.0)*.013*_motion*flourish
	_pivot.position=Vector3(sin(cycle)*.012*_motion,breath+stance-w*.037,-.047*_lunge*flourish)
	_pivot.scale=Vector3.ONE
	_pivot.rotation=Vector3(-.055*_motion+.083*w-.105*float(dash)+.044*flinch,0,-sin(cycle)*.027*_motion)*flourish
	for k in 2:
		var s:=-1.0 if k==0 else 1.0
		var arm_swing:=s*sin(cycle)*(.21 if caster else .36)*_motion
		if caster and k==1:arm_swing*=.28
		var draw_back:=(-.68*w if caster and k==1 else (-.23*w if not caster else -.14*w))
		_arms[k].rotation=Vector3(arm_swing*flourish+draw_back+.20*_lunge*flourish,
			-s*.026*cos(cycle)*_motion,s*(w*.055+.030*_motion))* (.7 if reduced else 1.0)
	_tail.rotation=Vector3(0,sin(cycle-.8)*.16*_motion+.04*sin(_t*2.1+_phase)*flourish,.04*cos(cycle)*_motion)
	_pose_legs(float(dash))

func _pose_legs(dash:float)->void:
	var caster:=_shape==&"skeleton"
	var reach:=_support_share*_gait_stride*.5
	var step_weight:=minf(1.0,_motion/.16)
	for k in 2:
		var phase:=fposmod(_step_distance+k*.5,1.0)
		var h:=_pivot.transform*_hips[k]
		var rest:=Vector3(_hips[k].x*1.10,0,.03 if caster else .083)
		# The full stance sweep equals distance travelled during this phase.
		# Thus a supporting foot stays planted during straight steady travel,
		# rather than visibly skating with the actor. At speed, stance is shorter.
		var support_share:=_support_share
		var aft:float
		var lift:=0.0
		if phase<support_share:
			aft=lerpf(reach,-reach,phase/support_share)
		else:
			var q:=(phase-support_share)/(1.0-support_share)
			aft=lerpf(-reach,reach,smoothstep(0,1,q))
			lift=sin(q*PI)*(.079 if caster else .102)
		var foot:=rest+_last_direction*aft*step_weight
		foot.y=lift*step_weight
		if dash>0:
			foot.z+=(-.116 if k==0 else .094)
			foot.y+=.055 if k==0 else .031
		var ankle:=foot+Vector3.UP*.036
		var dir:=h.direction_to(ankle)
		var length:=clampf(h.distance_to(ankle),.01,_upper_length+_lower_length-.0005)
		var along:=clampf((_upper_length*_upper_length+length*length-_lower_length*_lower_length)/(2.0*length),0.0,_upper_length)
		var bend:Vector3=(Vector3.FORWARD-dir*dir.dot(Vector3.FORWARD)).normalized()
		var knee:=h+dir*along+bend*sqrt(maxf(0,_upper_length*_upper_length-along*along))
		_link(_thigh[k],h,knee);_link(_shin[k],knee,ankle)
		_feet[k].position=foot

func _link(mesh:MeshInstance3D,a:Vector3,b:Vector3)->void:
	var delta:=b-a
	var basis:=Basis(Quaternion(Vector3.DOWN,delta.normalized()))
	mesh.transform=Transform3D(basis.scaled_local(Vector3(1,delta.length(),1)),a)
