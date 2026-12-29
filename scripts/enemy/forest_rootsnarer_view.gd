extends "res://scripts/enemy/enemy_view.gd"
## Original lightning-struck yew. Offline baked geometry lives in its own
## library; only the four original contact roots, arms and tail articulate.
## Neither visual mesh detail nor distance LOD influences collisions or tells.
const TIMBER:=preload("res://assets/models/rootwood/export/rootwood.res")
const DistrictMotion:=preload("res://scripts/enemy/district_actor_motion.gd")
static var _wood:StandardMaterial3D
var _gait:=DistrictMotion.new()
var _roots:Array[MeshInstance3D]=[]
var _root_anchors:Array[Vector3]=[]
var _tips:Array[Vector3]=[]
var _arms:Array[Node3D]=[]

# EnemyView restores this material after a hit; do not strip the baked grain.
func _body_material(_body_col:Color,_accent:Color)->StandardMaterial3D:
	if _wood==null:
		_wood=TIMBER.get_item_mesh(TIMBER.find_item_by_name("SplitBarkTorso")).surface_get_material(0)
	return _wood

func _piece(parent:Node3D,key:String,at:=Vector3.ZERO)->MeshInstance3D:
	var part:=MeshInstance3D.new()
	part.name=key
	part.mesh=TIMBER.get_item_mesh(TIMBER.find_item_by_name(key))
	part.material_override=_body_material(Color.WHITE,Color.WHITE)
	part.position=at
	parent.add_child(part)
	return part

func _build()->void:
	_pivot=Node3D.new()
	_pivot.name="RootStump"
	add_child(_pivot)
	_body=_piece(_pivot,"SplitBarkTorso")
	for key:String in ["CarvedStumpHead","WindbrokenLeader","IronwoodSnag","LightningScar","BarkFlitches0","BarkFlitches4","BarkFlitches8","BracketCluster"]:
		_piece(_pivot,key)
	for sign_value in [-1,1]:
		var s:=float(sign_value)
		var eye:=_piece(_pivot,"Resin%d"%sign_value,Vector3(-.16,1.17,-.2) if sign_value<0 else Vector3(.11,1.14,-.16))
		eye.material_override=_unshaded(Color("caa66d"))
		_eyes.append(eye)
		var arm:=Node3D.new()
		arm.name="RootArm%d"%sign_value
		arm.position=Vector3(s*.29,.92,.035)
		_pivot.add_child(arm)
		_piece(arm,"Grasp%d"%sign_value)
		_arms.append(arm)
		_ground_root(Vector3(s*.22,.30,0),Vector3(s*.40,.018,-.24))
		_ground_root(Vector3(s*.23,.24,.055),Vector3(s*.34,.012,.32))
	_tail=_piece(_pivot,"TrailingRoot",Vector3(0,.14,.18))
	_eye_material=_eyes[0].material_override

func _ground_root(a:Vector3,b:Vector3)->void:
	var foot:=_piece(_pivot,"Buttress%d"%_roots.size(),(a+b)*.5)
	foot.quaternion=Quaternion(Vector3.UP,a.direction_to(b))
	_roots.append(foot);_root_anchors.append(a);_tips.append(b)

func update(enemy:Enemy,delta:float) -> void:
	super.update(enemy,delta)
	if _dying:return
	# This caster doesn't physically leap: only its arms brace and lift.
	_lunge=0.0
	_pivot.position.z=0.0
	var winding:=enemy.windup_kind()==&"root_snare"
	var w:=enemy.windup_progress() if winding else 0.0
	for i in _arms.size():
		var s:float=-1.0 if i==0 else 1.0
		var angles:=Vector3(-.72*w,0,s*.60*w)
		_arms[i].rotation=angles if Accessibility.reduced else _arms[i].rotation.lerp(angles,minf(1.0,delta*14.0))
	_gait.walk(enemy,delta,.83,_phase/TAU)
	var detail:=0. if Accessibility.reduced else 1.
	_pivot.scale=Vector3.ONE
	_pivot.position=Vector3(.02*sin(_gait.phase*TAU)*_gait.gait_weight*detail,.025*w,0)
	_pivot.rotation=Vector3(.039*w,0,-.022*sin(_gait.phase*TAU)*_gait.gait_weight*detail)
	var inverse:=_pivot.transform.affine_inverse()
	for i in _roots.size():
		# Diagonal roots return together. A long root inclines at its actual
		# trunk socket and keeps its tip planted through the supporting sweep.
		var foot:=_tips[i]+_gait.step(0.0 if i in [0,3] else .5,.088)
		var a:=_pivot.transform*_root_anchors[i]
		var d:=foot-a
		var rest_length:=_tips[i].distance_to(_root_anchors[i])
		var b:=Basis(Quaternion(Vector3.UP,d.normalized())).scaled_local(Vector3(1,d.length()/rest_length,1))
		_roots[i].transform=inverse*Transform3D(b,(a+foot)*.5)
