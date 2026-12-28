extends RefCounted
## Original shared tapered whiskers: one tiny mesh, one material per opaque
## species, no physics or bone edits. Native C2 rest-space points sit just
## inside the remodeled upper-lip pads and follow the real Head attachment.
## Ghost owns its transparent material so existing phase solidity is respected.
static var _mesh: ArrayMesh
static var _materials: Dictionary = {}
const ROOTS := [Vector3(.58,1.10,4.52),Vector3(.63,1.19,4.43),Vector3(.65,1.28,4.33),Vector3(.61,1.37,4.35),Vector3(.55,1.43,4.42)]
const TIPS := [Vector3(1.48,.78,4.23),Vector3(1.73,.98,4.28),Vector3(1.79,1.23,4.22),Vector3(1.64,1.48,4.29),Vector3(1.43,1.69,4.39)]

static func mount(view: Node3D, look_id: StringName, spectral: bool) -> StandardMaterial3D:
	var existing:=view.find_child("FelineWhiskers",true,false) as MeshInstance3D
	if existing==null:
		var all:=view.find_children("*","Skeleton3D",true,false)
		if all.is_empty():return null
		var sk:=all[0] as Skeleton3D
		var head:=sk.find_bone("Head")
		if head<0:return null
		var attach:=BoneAttachment3D.new()
		attach.name="FelineWhiskerSocket"
		sk.add_child(attach)
		attach.bone_name="Head"
		existing=MeshInstance3D.new()
		existing.name="FelineWhiskers"
		existing.mesh=_geometry()
		existing.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		attach.add_child(existing)
		# Mesh vertices are in precisely the original skeleton rest coords.
		existing.transform=sk.get_bone_global_rest(head).affine_inverse()
	existing.show()
	var m:StandardMaterial3D
	if spectral:
		m=existing.material_override as StandardMaterial3D
		if m==null or m.transparency!=BaseMaterial3D.TRANSPARENCY_ALPHA:
			m=_make(Color(.55,.70,.78,.50),true)
	else:
		if not _materials.has(look_id):
			var c:=Color("b8b2a1")
			match look_id:
				&"black_cat":c=Color("a09a91")
				&"orange_cat":c=Color("c8b49b")
				&"golden_cat":c=Color("ba9b69")
				&"mushroom_cat":c=Color("a4aa98")
			_materials[look_id]=_make(c,false)
		m=_materials[look_id]
	existing.material_override=m
	return m if spectral else null

static func hide_whiskers(view:Node3D)->void:
	var mesh:=view.find_child("FelineWhiskers",true,false) as MeshInstance3D
	if mesh!=null:mesh.hide()

static func _make(c:Color,alpha:bool)->StandardMaterial3D:
	var m:=StandardMaterial3D.new()
	m.albedo_color=c
	m.roughness=.74
	m.metallic=0.0
	m.cull_mode=BaseMaterial3D.CULL_DISABLED
	if alpha:m.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	return m

static func _curve(a:Vector3,b:Vector3,c:Vector3,t:float)->Vector3:
	return a*(1.-t)*(1.-t)+b*2.*t*(1.-t)+c*t*t

static func _geometry()->ArrayMesh:
	if _mesh!=null:return _mesh
	var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side in [-1.,1.]:
		for k in ROOTS.size():
			var root:Vector3=ROOTS[k]*Vector3(side,1,1)
			var tip:Vector3=TIPS[k]*Vector3(side,1,1)
			var control:=root.lerp(tip,.52)+Vector3(0,.075,.19)
			# Five polygonal segments along curved taper: one shared static render
			# mesh (~300 tiny triangles), never a particle or per-frame CPU job.
			for i in 5:
				var t0:=float(i)/5.;var t1:=float(i+1)/5.
				var a:=_curve(root,control,tip,t0);var b:=_curve(root,control,tip,t1)
				var tangent:=(b-a).normalized()
				var u:=tangent.cross(Vector3.UP).normalized();var v:=tangent.cross(u).normalized()
				var r0:=lerpf(.011,.0015,t0);var r1:=lerpf(.011,.0015,t1)
				for j in 3:
					var n0:=u*cos(TAU*j/3.)+v*sin(TAU*j/3.)
					var n1:=u*cos(TAU*(j+1)/3.)+v*sin(TAU*(j+1)/3.)
					for pair in [[a+n0*r0,n0],[a+n1*r0,n1],[b+n1*r1,n1],[a+n0*r0,n0],[b+n1*r1,n1],[b+n0*r1,n0]]:
						st.set_normal(pair[1]);st.add_vertex(pair[0])
	_mesh=st.commit()
	return _mesh
