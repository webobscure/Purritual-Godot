class_name MushroomMantle
extends RefCounted
## The Mushroom Cat's asymmetrical, low-poly shelf fungi. These are small
## visual attachments, not new hitboxes or a replacement for the shared C2
## rig. Each cluster follows the real spine/pelvis pose. Meshes and material
## are cached across every cat; no particles, per-frame allocations or RNG.
const BARK := Color("a68a62")
const GILL := Color("d0ba87")
const GILL_DARK := Color("97704e")
const CAP := Color("ba7954")
const CAP_HOT := Color("d5a570")
const CAP_RIM := Color("e8ca94")
const CAP_DARK := Color("835139")
static var _mesh_front: ArrayMesh
static var _mesh_back: ArrayMesh
static var _material: StandardMaterial3D

## The root originates a few mm inside the measured C2 rest back; the
## largest shelf rises about 9 cm, below the ears, with a visible flared rim.
## Build in game metres then convert through the actual skeleton+bone rest
## transform (includes native facing, metres/unit and parent visual scale).
static func mount_rig(view: Node3D) -> void:
	if view.find_child("MushroomMantleSpine",true,false)!=null:return
	var skeletons:=view.find_children("*","Skeleton3D",true,false)
	if skeletons.is_empty():return
	var sk:Skeleton3D=skeletons[0]
	var c2:=sk.find_bone("Spine")>=0 and sk.find_bone("Hip")>=0
	var spine:=&"Spine" if c2 else &"Spine_02"
	var hip:=&"Hip" if c2 else &"Hips"
	# Common Cat is retained as a fallback visual model. It has a different
	# rest skeleton; the same decorative mesh attaches at the model back.
	_mount_bone(view,sk,spine,"MushroomMantleSpine",Vector3(0,.255,.065) if c2 else Vector3(0,.284,.065),true)
	_mount_bone(view,sk,hip,"MushroomMantleHip",Vector3(0,.250,.145) if c2 else Vector3(0,.275,.145),false)

static func _mount_bone(view:Node3D,sk:Skeleton3D,bone:StringName,label:String,at:Vector3,front:bool)->void:
	var i:=sk.find_bone(String(bone))
	if i<0:return
	var socket:=BoneAttachment3D.new()
	socket.name=label+"Socket"
	sk.add_child(socket)
	socket.bone_name=String(bone)
	var mesh:=_instance(label,front)
	socket.add_child(mesh)
	var rest_world:=sk.global_transform*sk.get_bone_global_rest(i)
	mesh.transform=rest_world.affine_inverse()*view.global_transform*Transform3D(Basis.IDENTITY,at)

## Procedural F9 fallback has its own body pivot, which bobs and bends with
## the ordinary poses. The mantle remains attached through carry and spin.
static func mount_procedural(body:Node3D)->void:
	if body.get_node_or_null("MushroomMantleSpine")!=null:return
	var front:=_instance("MushroomMantleSpine",true)
	body.add_child(front);front.position=Vector3(0,.312,.060)
	var back:=_instance("MushroomMantleHip",false)
	body.add_child(back);back.position=Vector3(0,.289,.148)

static func _instance(label:String,front:bool)->MeshInstance3D:
	var m:=MeshInstance3D.new()
	m.name=label
	m.mesh=_cluster(front)
	# Match the rest of cat art: matte diffuse, no misleading spell glow.
	m.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	return m

static func _cluster(front:bool)->ArrayMesh:
	if front and _mesh_front!=null:return _mesh_front
	if not front and _mesh_back!=null:return _mesh_back
	if _material==null:
		_material=StandardMaterial3D.new()
		_material.vertex_color_use_as_albedo=true
		_material.roughness=.91
	var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES);st.set_material(_material)
	if front:
		# Asymmetric broad medicinal shelves: an offset stem and flattened,
		# irregular umbrella, not a plush hat or round red candy.
		_fungus(st,Vector3(-.043,0,-.013),.067,.056,0.3)
		_fungus(st,Vector3(.058,-.014,.016),.046,.048,2.1)
	else:
		_fungus(st,Vector3(.039,.001,.005),.044,.039,1.3)
		_fungus(st,Vector3(-.047,-.006,.010),.027,.030,3.8)
	var out:=st.commit()
	if front:_mesh_front=out
	else:_mesh_back=out
	return out

static func _fungus(st:SurfaceTool,p:Vector3,r:float,h:float,phase:float)->void:
	# Curved, tapering stem; the visible cuticle varies by facet.
	var stem_bottom:=p-Vector3.UP*.007
	var stem_top:=p+Vector3(.011*sin(phase),h,.008*cos(phase))
	for k in 7:
		var a:=TAU*float(k)/7.;var b:=TAU*float(k+1)/7.
		var u:=Vector3(cos(a),0,sin(a));var v:=Vector3(cos(b),0,sin(b))
		_quad(st,stem_bottom+u*r*.20,stem_bottom+v*r*.20,stem_top+v*r*.16,stem_top+u*r*.16,u+v,BARK.lerp(GILL,.25+.18*sin(float(k))))
	# The upper fan bulges towards the center with a slightly scalloped
	# outer edge. Different facets catch light in actual top-down view.
	var centre:=stem_top+Vector3(.008*cos(phase),0,.009*sin(phase))
	for k in 12:
		var a:=TAU*float(k)/12.;var b:=TAU*float(k+1)/12.
		var rim_a:=_rim(centre,r,a,phase);var rim_b:=_rim(centre,r,b,phase)
		var middle_a:=centre.lerp(rim_a,.58)+Vector3.UP*r*.36
		var middle_b:=centre.lerp(rim_b,.58)+Vector3.UP*r*.36
		var apex:=centre+Vector3.UP*r*.38
		var russet:=CAP.lerp(CAP_HOT,.28+.26*sin(a*2.+phase))
		_tri(st,apex,middle_a,middle_b,Vector3.UP,russet)
		_quad(st,middle_a,rim_a,rim_b,middle_b,Vector3.UP,russet.lerp(CAP_RIM,.18))
		var edge_a:=rim_a-Vector3.UP*r*.10
		var edge_b:=rim_b-Vector3.UP*r*.10
		var radial:Vector3=(rim_a+rim_b)*.5-centre
		radial.y=0
		_quad(st,rim_a,edge_a,edge_b,rim_b,radial,CAP_RIM)
		# A pale underside with radial dark gill wedges. No flat billboard.
		var inner_a:=centre.lerp(edge_a,.22)-Vector3.UP*r*.16
		var inner_b:=centre.lerp(edge_b,.22)-Vector3.UP*r*.16
		_quad(st,edge_a,inner_a,inner_b,edge_b,Vector3.DOWN,GILL if k%2==0 else GILL_DARK)
		_tri(st,inner_a,centre-Vector3.UP*r*.08,inner_b,Vector3.DOWN,CAP_DARK)

static func _rim(c:Vector3,r:float,a:float,p:float)->Vector3:
	var l:=1.+.08*sin(3.*a+p)+.035*cos(5.*a-p)
	return c+Vector3(cos(a)*r*l*1.14,r*.07*sin(2.*a+p),sin(a)*r*l*.88)

static func _tri(st:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,outside:Vector3,col:Color)->void:
	var n:Vector3=(b-a).cross(c-a)
	if n.length_squared()<.00000000001:return
	n=n.normalized()
	if n.dot(outside)<0.:
		var swap:=b;b=c;c=swap;n=-n
	for pt:Vector3 in [a,c,b]:
		st.set_normal(n);st.set_color(col.srgb_to_linear());st.add_vertex(pt)

static func _quad(st:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,d:Vector3,outside:Vector3,col:Color)->void:
	_tri(st,a,b,c,outside,col);_tri(st,a,c,d,outside,col)
