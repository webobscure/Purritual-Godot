extends "res://scripts/enemy/enemy_view.gd"
## Original low-poly forest caster, not another recoloured blob or plush.
## A forked stump silhouette, hanging roots and asymmetrical twig antlers
## read from the gameplay camera; pale carved mask/eyes distinguish it on
## dark forest earth. The actor still owns every movement and attack tick.
const BARK := Color("564337")
const WOOD := Color("987448")
const MOSS := Color("728253")
const PALE := Color("cad5a6")
const DistrictMotion:=preload("res://scripts/enemy/district_actor_motion.gd")
var _gait:=DistrictMotion.new()
var _roots:Array[MeshInstance3D]=[]
var _root_anchors:Array[Vector3]=[]
var _tips:Array[Vector3]=[]
var _arms: Array[Node3D]=[]

func _build() -> void:
	_pivot=Node3D.new()
	_pivot.name="RootStump"
	add_child(_pivot)
	_body=_piece(_pivot,"SplitBarkTorso",Resources.cylinder(.25,.36,.91,7),Vector3(0,.61,0),BARK)
	_body.material_override=_body_material(look.get("body",BARK),look.get("accent",MOSS))
	# Three broad asymmetrical bark facets under the head.
	for i in 3:
		var a:float=TAU*i/3
		var rib:=_piece(_pivot,"BarkRib%d"%i,Resources.cylinder(.095,.16,.72,5),Vector3(cos(a)*.24,.62,sin(a)*.24),WOOD)
		rib.rotation.z=sin(a)*.20
		rib.rotation.x=cos(a)*.15
	var neck:=_piece(_pivot,"ThornCollar",Resources.cylinder(.28,.39,.19,7),Vector3(0,1.04,0),MOSS)
	neck.rotation.y=.27
	var head:=_piece(_pivot,"CarvedStumpHead",Resources.cylinder(.21,.29,.43,6),Vector3(0,1.23,-.025),WOOD)
	head.rotation.y=.22
	var mask:=_piece(_pivot,"PaleCarvedMask",Resources.box(Vector3(.37,.31,.05)),Vector3(0,1.23,-.255),PALE)
	mask.rotation.z=-.10
	var mouth:=_piece(_pivot,"MaskCarving",Resources.box(Vector3(.19,.035,.025)),Vector3(0,1.13,-.29),BARK.darkened(.4))
	mouth.rotation.z=.10
	for sign_value in [-1,1]:
		var s:=float(sign_value)
		# Two square luminous eye notches in the pale carved wooden face.
		var eye:=_piece(_pivot,"AmberEye",Resources.box(Vector3(.09,.065,.037)),Vector3(s*.10,1.27,-.294),Color("f6d88c"))
		eye.material_override=_unshaded(Color("f6d88c"))
		_eyes.append(eye)
		# Asymmetric pronged crown against the dark tree line.
		var crown:=Vector3(s*.17,1.43,.015)
		var fork:=Vector3(s*.34,1.73+.07*s,-.035)
		_branch(_pivot,crown,fork,.105,.055,BARK)
		_branch(_pivot,fork,Vector3(s*.44,1.85+.045*s,-.07),.055,.009,WOOD)
		_branch(_pivot,fork.lerp(crown,.23),Vector3(s*.49,1.65,.055),.065,.012,WOOD)
		# Shoulder hinges, with angled hooked root fingers. Lift together on
		# windup; asymmetry is in the wood itself rather than random animation.
		var arm:=Node3D.new()
		arm.name="RootArm%d"%sign_value
		arm.position=Vector3(s*.29,.92,.035)
		_pivot.add_child(arm)
		var elbow:=Vector3(s*.31,-.27,-.025)
		var palm:=Vector3(s*.40,-.48,-.17)
		_branch(arm,Vector3.ZERO,elbow,.14,.095,BARK)
		_branch(arm,elbow,palm,.098,.058,WOOD)
		_branch(arm,palm,palm+Vector3(s*.13,-.11,-.16),.060,.011,PALE)
		_branch(arm,palm,palm+Vector3(-s*.10,-.13,-.18),.050,.01,WOOD)
		_arms.append(arm)
		# Four spreading root feet distinguish it from a humanoid skeleton.
		_ground_root(Vector3(s*.22,.30,0),Vector3(s*.40,.018,-.24),.135,.045,BARK)
		_ground_root(Vector3(s*.23,.24,.055),Vector3(s*.34,.012,.32),.105,.020,WOOD)
	_tail=_piece(_pivot,"TrailingRoot",Resources.cylinder(.04,.11,.53,5),Vector3(0,.22,.29),BARK)
	_tail.rotation.x=1.05
	_eye_material=_eyes[0].material_override

func _piece(parent:Node3D,node_name:String,mesh:Mesh,at:Vector3,col:Color) -> MeshInstance3D:
	var n:=MeshInstance3D.new()
	n.name=node_name
	n.mesh=mesh
	n.material_override=Resources.material(col,.87)
	n.position=at
	parent.add_child(n)
	return n

func _ground_root(a:Vector3,b:Vector3,r0:float,r1:float,col:Color)->void:
	var root:=_branch(_pivot,a,b,r0,r1,col)
	_roots.append(root); _root_anchors.append(a); _tips.append(b)

func _branch(parent:Node3D,a:Vector3,b:Vector3,r0:float,r1:float,col:Color) -> MeshInstance3D:
	var dir:Vector3=a.direction_to(b)
	var node:=_piece(parent,"ForkedRoot",Resources.cylinder(r1,r0,a.distance_to(b),5),(a+b)*.5,col)
	node.quaternion=Quaternion(Vector3.UP,dir)
	return node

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
