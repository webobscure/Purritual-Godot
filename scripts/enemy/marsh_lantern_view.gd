extends "res://scripts/enemy/enemy_view.gd"
## New silhouette: a hooded marsh wisp, fluttering shroud, lantern with a
## barred cage hanging beneath one raised arm. No copied concept asset.
## Inherits existing stock view update/death/reduced-flash behaviour.
const DistrictMotion:=preload("res://scripts/enemy/district_actor_motion.gd")
var _load_swing:=DistrictMotion.new()
var _cage:Node3D
var _chain:Array[MeshInstance3D]=[]
const HANGER:=Vector3(.73,1.19,-.13)

func _add_piece(to: Node3D, id: String, mesh: Mesh, mat: Material, at: Vector3, scl: Vector3=Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name=id
	mi.mesh=mesh
	mi.material_override=mat
	mi.position=at
	mi.scale=scl
	mi.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	to.add_child(mi)
	return mi

func _build() -> void:
	var fabric := _body_material(look.get("body",Color("153f39")),look.get("accent",Color("5bbd9b")))
	var trim := _flat_lit(Color("598b79"))
	var iron := _flat_lit(Color("826b45"))
	var flame := _unshaded(Color("b7e9bc"))
	_pivot=Node3D.new()
	_pivot.name="Pivot"
	add_child(_pivot)
	_body=_add_piece(_pivot,"Hood",Resources.sphere(.52,8,12),fabric,Vector3(0,1.14,0),Vector3(.88,.94,.71))
	_add_piece(_pivot,"HollowMask",Resources.sphere(.255,7,9),_unshaded(Color("102629")),Vector3(0,1.10,-.31),Vector3(.9,.85,.66))
	_add_piece(_pivot,"Shroud",Resources.cylinder(.22,.38,.76,9),fabric,Vector3(0,.66,0))
	_add_piece(_pivot,"HemBand",Resources.cylinder(.37,.40,.09,9),trim,Vector3(0,.32,0))
	for i in 5:
		var a := TAU*float(i)/5.0
		var strip := _add_piece(_pivot,"ClothTatter%d" % i,Resources.cylinder(.13,.01,.46,4),fabric,Vector3(cos(a)*.26,.17,sin(a)*.24))
		strip.rotation=Vector3(.26*cos(a),0,.30*sin(a))
	_tail=_add_piece(_pivot,"RearTatter",Resources.cylinder(.08,.005,.6,5),trim,Vector3(0,.35,.27))
	_tail.rotation.x=.45
	for i in [-1,1]:
		var eye := _add_piece(_pivot,"Eye",Resources.sphere(.078,6,8),flame,Vector3(i*.11,1.12,-.49))
		_eyes.append(eye)
	_eye_material=flame
	var arm := _add_piece(_pivot,"LampArm",Resources.cylinder(.065,.09,.62,6),fabric,Vector3(.45,.84,-.04))
	arm.rotation.z=PI*.38
	_add_piece(_pivot,"FreeArm",Resources.sphere(.16,6,8),fabric,Vector3(-.34,.73,-.07),Vector3(.8,2.1,.8))
	var cage := Node3D.new()
	_cage=cage
	cage.name="CagedLantern"
	cage.position=Vector3(.73,.65,-.13)
	_pivot.add_child(cage)
	_add_piece(cage,"LampCore",Resources.sphere(.19,6,10),flame,Vector3.ZERO,Vector3(.8,1.48,.8))
	for end in [-1,1]:
		_add_piece(cage,"CageCap",Resources.cylinder(.24,.24,.085,6),iron,Vector3(0,end*.26,0))
	for i in 6:
		var a := TAU*i/6.0
		_add_piece(cage,"CageBar%d" % i,Resources.cylinder(.026,.026,.51,5),iron,Vector3(cos(a)*.21,0,sin(a)*.21))
	for i in 3:
		_chain.append(_add_piece(_pivot,"LampChain%d" % i,Resources.box(Vector3(.052,.09,.052)),iron,Vector3(.73,1.02+i*.07,-.13)))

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
