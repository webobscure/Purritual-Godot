extends "res://scripts/enemy/enemy_view.gd"
## Stone pilgrim turned fortress: a wide bronze-rimmed slab on the front and an
## exposed hexagonal heart in the rear. The two sides differ in outline as
## well as colour. Local -Z is precisely the gameplay shield direction.
const DistrictMotion:=preload("res://scripts/enemy/district_actor_motion.gd")
var _gait:=DistrictMotion.new()
var _legs:Array[MeshInstance3D]=[]
var _boots:Array[MeshInstance3D]=[]
var _shield_face: MeshInstance3D
var _shield_ink: Material
var _shield_flash := 0.0
const WARDER := preload("res://assets/models/sentinel_stone/export/warder.res")
const BRASS := Color("#beaa7b")

func _body_material(_colour:Color,_accent:Color)->StandardMaterial3D:
	# Shared hit/death reset restores the exact baked albedo and original grain.
	return WARDER.get_item_mesh(WARDER.find_item_by_name("StoneTorso")).surface_get_material(0)

func _piece(parent:Node3D,key:String,at:=Vector3.ZERO)->MeshInstance3D:
	var p:=MeshInstance3D.new()
	p.name=key
	p.mesh=WARDER.get_item_mesh(WARDER.find_item_by_name(key))
	p.material_override=p.mesh.surface_get_material(0)
	p.position=at
	parent.add_child(p)
	return p

func _build() -> void:
	_pivot=Node3D.new();_pivot.name="Pivot";add_child(_pivot)
	_body=_piece(_pivot,"StoneTorso")
	for key:String in ["BuriedIron","GateHelm","HollowVisor","ExposedRibs","CoreKeys"]:_piece(_pivot,key)
	for s:float in [-1.,1.]:
		var n:="L" if s<0. else "R"
		_piece(_pivot,"Pauldron"+n)
		_piece(_pivot,"Brace"+n)
		_legs.append(_piece(_pivot,"Leg"+n,Vector3(s*.26,.29,.03)))
		_boots.append(_piece(_pivot,"Foot"+n,Vector3(s*.26,.105,-.07)))
		_eyes.append(_piece(_pivot,"Eye"+n,Vector3(s*.15,1.665,-.337)))
	_eye_material=_eyes[0].material_override
	_tail=MeshInstance3D.new();_tail.visible=false;_pivot.add_child(_tail)
	var shield:=Node3D.new();shield.name="FrontShield";shield.position=Vector3(0,1.03,-.39);_pivot.add_child(shield)
	_piece(shield,"BronzeRim")
	_shield_face=_piece(shield,"ShieldFace")
	_shield_ink=_shield_face.material_override
	_piece(shield,"ShieldIron")
	_piece(_pivot,"RearSocket",Vector3(0,1.06,.36))
	_piece(_pivot,"ExposedCore",Vector3(0,1.06,.47))

## Only Health's accepted, reduced result calls this; rejected hits and full
## rear damage do not light the shield. Respect the user's reduced-effects mode.
func guard_flash(_saved: int) -> void:
	if _dying or Accessibility.reduced: return
	_shield_flash = .13
	_shield_face.material_override = Resources.emissive(BRASS,1.35)

func update(enemy: Enemy, delta: float) -> void:
	super.update(enemy,delta)
	if _dying:return
	# Rock the armour over its support, rather than translating two stationary
	# block feet up and down along with the entire shield.
	_gait.walk(enemy,delta,1.02,_phase/TAU)
	var w:=enemy.windup_progress() if enemy.state==Enemy.State.WINDUP else 0.
	var cycle:=_gait.phase*TAU
	var detail:=0.0 if Accessibility.reduced else 1.0
	_pivot.scale=Vector3.ONE
	_pivot.position=Vector3(.045*sin(cycle)*_gait.gait_weight*detail,-.033*w+.017*cos(2*cycle)*_gait.gait_weight*detail,0)
	_pivot.rotation=Vector3(.046*w,0,-.026*sin(cycle)*_gait.gait_weight*detail)
	var inverse:=_pivot.transform.affine_inverse()
	for i in 2:
		var s:=-1. if i==0 else 1.
		var step:=_gait.step(.5*i,.115)
		var feet:=Vector3(s*.26,.095,-.07)+step
		var knee:=_pivot.transform*Vector3(s*.26,.538,.025)
		var ankle:=feet+Vector3(0,.034,.07)
		_boots[i].transform=inverse*Transform3D(Basis.IDENTITY,feet)
		var d:=knee-ankle
		_legs[i].transform=inverse*Transform3D(Basis(Quaternion(Vector3.UP,d.normalized())).scaled_local(Vector3(1,d.length()/.48,1)),(knee+ankle)*.5)
	if _shield_flash > 0.0:
		_shield_flash -= delta
		if _shield_flash <= 0.0 or Accessibility.reduced or not enemy.active: _reset_shield()

func _reset_shield() -> void:
	_shield_flash = 0.0
	_shield_face.material_override = _shield_ink

func calm() -> void:
	_reset_shield()
	super.calm()

func die() -> void:
	_reset_shield()
	super.die()
