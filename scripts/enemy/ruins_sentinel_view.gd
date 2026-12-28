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
const STONE := Color("#65717a")
const MORTAR := Color("#34343d")
const BRASS := Color("#beaa7b")
const HEART := Color("#ffc078")
const SLAB := [Vector2(-.64,.52), Vector2(.64,.52), Vector2(.73,.24), Vector2(.57,-.28), Vector2(0,-.55), Vector2(-.57,-.28), Vector2(-.73,.24)]
static var _shield_mesh: ArrayMesh
static var _inset_mesh: ArrayMesh

func _build() -> void:
	_pivot = Node3D.new()
	_pivot.name = "Pivot"
	add_child(_pivot)
	_body = _box(_pivot, "StoneTorso", Vector3(1.02,.92,.57), Vector3(0,1.04,0), _body_material(STONE, BRASS))
	var dark := _flat_lit(MORTAR)
	var stone := _flat_lit(STONE)
	var pale := _flat_lit(BRASS)
	var heart := Resources.emissive(HEART, 1.65)
	_box(_pivot, "Waist", Vector3(.66,.27,.54), Vector3(0,.52,0), dark)
	_box(_pivot, "Crown", Vector3(.64,.32,.5), Vector3(0,1.65,-.02), stone)
	_box(_pivot, "Brow", Vector3(.72,.12,.57), Vector3(0,1.74,-.03), pale)
	for side: float in [-1.0,1.0]:
		var suffix := "L" if side < 0 else "R"
		var shoulder := _box(_pivot,"Shoulder"+suffix,Vector3(.34,.42,.67),Vector3(side*.62,1.25,0),stone)
		shoulder.rotation.z = side*.16
		_box(_pivot,"Arm"+suffix,Vector3(.26,.65,.38),Vector3(side*.62,.89,-.06),stone)
		_box(_pivot,"Gauntlet"+suffix,Vector3(.33,.31,.4),Vector3(side*.61,.62,-.13),pale)
		_legs.append(_box(_pivot,"Leg"+suffix,Vector3(.39,.48,.42),Vector3(side*.26,.29,.03),stone))
		_boots.append(_box(_pivot,"Foot"+suffix,Vector3(.43,.19,.63),Vector3(side*.26,.105,-.07),dark))
		var eye := _box(_pivot,"Eye"+suffix,Vector3(.15,.06,.045),Vector3(side*.15,1.64,-.28),heart)
		_eyes.append(eye)
		# Rear ribs expose a hollow middle and the protruding heart.
		var rib := _box(_pivot,"ExposedRib"+suffix,Vector3(.155,.76,.18),Vector3(side*.36,1.02,.35),pale)
		rib.rotation.z = side*.13
	_eye_material = heart
	# Inherited death handling expects a tail; this inert, hidden node is never
	# shown and does not change the stone silhouette.
	_tail = MeshInstance3D.new()
	_tail.visible = false
	_pivot.add_child(_tail)
	var shield := Node3D.new()
	shield.name = "FrontShield"
	shield.position = Vector3(0,1.03,-.39)
	_pivot.add_child(shield)
	if _shield_mesh == null:
		_shield_mesh = _slab_mesh(1.0,.13)
		_inset_mesh = _slab_mesh(.84,.032)
	_part(shield,"BronzeRim",_shield_mesh,pale,Vector3.ZERO)
	_shield_ink = _flat_lit(Color("#414d5e"))
	_shield_face = _part(shield,"ShieldFace",_inset_mesh,_shield_ink,Vector3(0,0,-.078))
	# Raised, broad chevron and studs: readable while desaturated and from above.
	for side: float in [-1.0,1.0]:
		var stripe := _box(shield,"Chevron",Vector3(.35,.11,.08),Vector3(side*.16,.23,-.115),pale)
		stripe.rotation.z = side * -.48
		_box(shield,"Stud",Vector3(.11,.11,.08),Vector3(side*.41,-.04,-.11),pale)
	var socket := _part(_pivot,"RearSocket",Resources.cylinder(.36,.34,.15,6),dark,Vector3(0,1.06,.36))
	socket.rotation.x = PI*.5
	var weak := _part(_pivot,"ExposedCore",Resources.sphere(.23,4,6),heart,Vector3(0,1.06,.47))
	weak.scale = Vector3(.88,1.16,.5)
	_box(_pivot,"RearCrest",Vector3(.32,.08,.105),Vector3(0,1.46,.39),pale)

func _box(root: Node3D, key: String, extent: Vector3, at: Vector3, mat: Material) -> MeshInstance3D:
	return _part(root,key,Resources.box(extent),mat,at)

func _part(root: Node3D, key: String, mesh: Mesh, mat: Material, at: Vector3) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.name = key
	part.mesh = mesh
	part.material_override = mat
	part.position = at
	root.add_child(part)
	return part

static func _slab_mesh(k: float, thickness: float) -> ArrayMesh:
	# Two convex faces and their thick edge. A genuinely thick slab remains
	# visible from the high gameplay camera, not just as a flat billboard.
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(-1) # faceted stone/metal, including both broad faces
	for i in range(1,SLAB.size()-1):
		for index: int in [0,i+1,i]:
			var p: Vector2 = SLAB[index]*k
			tool.add_vertex(Vector3(p.x,p.y,-thickness*.5))
		for index: int in [0,i,i+1]:
			var p: Vector2 = SLAB[index]*k
			tool.add_vertex(Vector3(p.x,p.y,thickness*.5))
	for i in SLAB.size():
		var a: Vector2 = SLAB[i]*k
		var b: Vector2 = SLAB[(i+1)%SLAB.size()]*k
		var p := Vector3(a.x,a.y,-thickness*.5)
		var q := Vector3(b.x,b.y,-thickness*.5)
		var r := Vector3(b.x,b.y,thickness*.5)
		var s := Vector3(a.x,a.y,thickness*.5)
		for v: Vector3 in [p,q,s,q,r,s]: tool.add_vertex(v)
	tool.generate_normals()
	return tool.commit()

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
