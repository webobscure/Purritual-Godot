extends "res://scripts/enemy/enemy_view.gd"
## Original drowned ferryman under wet torn cloth. Its separate baked
## MeshLibrary is shared across instances; existing suspended chain and cage
## motion remain authoritative. No cast light or gameplay changes.
const DISTRICT_ART:=preload("res://assets/models/marsh_lantern/export/ferryman.res")
const DistrictMotion:=preload("res://scripts/enemy/district_actor_motion.gd")
var _load_swing:=DistrictMotion.new()
var _cage:Node3D
var _chain:Array[MeshInstance3D]=[]
const HANGER:=Vector3(.73,1.19,-.13)
static var _fabric:Material

# Preserve cloth pigmentation after the inherited hit flash/death.
func _body_material(_body_col:Color,_accent:Color)->StandardMaterial3D:
	if _fabric==null:
		_fabric=DISTRICT_ART.get_item_mesh(DISTRICT_ART.find_item_by_name("Hood")).surface_get_material(0)
	return _fabric

func _piece(to:Node3D,key:String,at:=Vector3.ZERO)->MeshInstance3D:
	var part:=MeshInstance3D.new()
	part.name=key
	part.mesh=DISTRICT_ART.get_item_mesh(DISTRICT_ART.find_item_by_name(key))
	part.material_override=part.mesh.surface_get_material(0)
	part.position=at
	part.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	to.add_child(part)
	return part

func _build()->void:
	_pivot=Node3D.new()
	_pivot.name="Pivot"
	add_child(_pivot)
	_body=_piece(_pivot,"Hood")
	for part:String in ["HollowMask","Shroud","SoakedMantle","Bindings","Sleeves","Hands"]:
		_piece(_pivot,part)
	_tail=_piece(_pivot,"RearTatter",Vector3(.01,.53,.178))
	_tail.rotation.x=.45
	# Cold almond inlays sit on the actual original face sockets, not floating spheres.
	_eyes.append(_piece(_pivot,"Eye-1",Vector3(-0.111000,1.318000,-0.245442)))
	_eyes.append(_piece(_pivot,"Eye1",Vector3(-0.009000,1.318000,-0.234944)))
	_eye_material=_eyes[0].material_override
	_cage=Node3D.new()
	_cage.name="CagedLantern"
	_cage.position=HANGER+Vector3.DOWN*.54
	_pivot.add_child(_cage)
	for key:String in ["LanternFrame","Wick","LampCore"]:
		_piece(_cage,key)
	for i in 3:
		_chain.append(_piece(_pivot,"LampChain%d"%i,HANGER+Vector3.DOWN*(.17-i*.07)))

func update(enemy:Enemy,delta:float)->void:
	super.update(enemy,delta)
	if _dying:return
	# This is a floating spirit; only its hanging load lags acceleration. The
	# entire suspension line and cage share the same fixed upper attachment.
	var local_velocity:=enemy.model_root.global_basis.inverse()*enemy.velocity
	var angles:=_load_swing.hang(local_velocity,delta,Vector2(-_pivot.rotation.x,0),Vector2.ZERO,Accessibility.reduced)
	var b:=Basis.from_euler(Vector3(angles.x,0,angles.y))
	_cage.transform=Transform3D(b,HANGER+b*Vector3(0,-.54,0))
	for i in _chain.size():
		_chain[i].transform=Transform3D(b,HANGER+b*Vector3(0,-.17+i*.07,0))
