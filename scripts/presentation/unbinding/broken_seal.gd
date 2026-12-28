extends Node3D
## A small in-world seal for the epilogue's insert. Two cast pieces, divided
## along one irregular seam. No alpha overlay or second, pre-rendered image.
const RADIUS := .177
const THICK := .016
var halves:Array[Node3D]=[]
var inlay:StandardMaterial3D

func _ready()->void:
	var bronze:=_metal(Color("#5e5147"),.23)
	var edge:=_metal(Color("#d5b68b"),.34)
	inlay=_metal(Color("#dfbb78"),.36)
	inlay.emission_enabled=true
	inlay.emission=Color("#b87336")
	for side:float in [-1.,1.]:
		var part:=Node3D.new(); add_child(part);halves.append(part)
		var loop:=PackedVector2Array()
		for j in 35:
			var a:float=lerpf(-PI*.5,PI*.5,j/34.)
			loop.append(Vector2(side*RADIUS*cos(a),RADIUS*sin(a)))
		# Both cast edges share this same jagged path before the seal cracks.
		loop.append_array(PackedVector2Array([Vector2(.009,.103),Vector2(-.008,.071),
			Vector2(.012,.036),Vector2(-.006,.010),Vector2(.008,-.034),Vector2(-.012,-.077),Vector2(.006,-.119)]))
		_disc(part,loop,bronze)
		var arc:=PackedVector2Array()
		for j in 25:
			var a:=lerpf(-1.48,1.48,j/24.)
			arc.append(Vector2(side*cos(a),sin(a))*RADIUS*.88)
		_stroke(part,arc,.004,edge)
		for j in 8:
			var a:=lerpf(-1.33,1.33,j/7.)
			var unit:=Vector2(side*cos(a),sin(a))
			_stroke(part,PackedVector2Array([unit*.140,unit*(.130 if j%2 else .124)]),.0025,edge)
		# Engraved eye bisected by the seam: upper and lower almond, with a
		# narrow vertical pupil. A real inset in every shot, not a title card.
		for up:float in [-1.,1.]:
			var lid:=PackedVector2Array()
			for k in 15:
				var u:=k/14.
				lid.append(Vector2(side*(.012+.104*u),up*.044*(1.-u*u)))
			_stroke(part,lid,.005,inlay)
		_stroke(part,PackedVector2Array([Vector2(side*.012,-.025),Vector2(side*.017,0.),Vector2(side*.012,.025)]),.003,inlay)
	settle(0.)

func _metal(ink:Color,metallic:float)->StandardMaterial3D:
	var m:=StandardMaterial3D.new();m.albedo_color=ink;m.metallic=metallic;m.roughness=.69;m.cull_mode=BaseMaterial3D.CULL_DISABLED
	return m

func _tri(st:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,normal:Vector3)->void:
	for p:Vector3 in [a,b,c]:st.set_normal(normal);st.add_vertex(p)

func _done(parent:Node3D,st:SurfaceTool,mat:Material)->void:
	var mi:=MeshInstance3D.new();mi.mesh=st.commit();mi.material_override=mat;parent.add_child(mi)

func _disc(parent:Node3D,points:PackedVector2Array,mat:Material)->void:
	var lower:=points.duplicate()
	# Narrow bevel catches the grazing light around the cast silhouette.
	for j in lower.size():
		if lower[j].length()>.96*RADIUS:lower[j]*=1.036
	var tiles:=Geometry2D.triangulate_polygon(points)
	var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(0,tiles.size(),3):
		var a:=points[tiles[i]];var b:=points[tiles[i+1]];var c:=points[tiles[i+2]]
		_tri(st,Vector3(a.x,THICK,a.y),Vector3(b.x,THICK,b.y),Vector3(c.x,THICK,c.y),Vector3.UP)
	for i in points.size():
		var a:=points[i];var b:=points[(i+1)%points.size()]
		var p:=Vector3(a.x,THICK,a.y);var q:=Vector3(b.x,THICK,b.y)
		var l:=Vector3(lower[i].x,THICK*.53,lower[i].y)
		var r:=Vector3(lower[(i+1)%points.size()].x,THICK*.53,lower[(i+1)%points.size()].y)
		var n:=Vector3(b.y-a.y,0.,a.x-b.x).normalized()
		if n.dot(p+q)<0.:n=-n
		var bevel:=(n+Vector3.UP*.85).normalized()
		_tri(st,p,q,r,bevel);_tri(st,p,r,l,bevel)
		_tri(st,l,r,r-Vector3.UP*THICK*.53,n);_tri(st,l,r-Vector3.UP*THICK*.53,l-Vector3.UP*THICK*.53,n)
	_done(parent,st,mat)

func _stroke(parent:Node3D,path:PackedVector2Array,width:float,mat:Material)->void:
	var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in path.size()-1:
		var a:=path[j];var b:=path[j+1];var v:=(b-a).orthogonal().normalized()*width*.5
		var p:=Vector3(a.x+v.x,THICK+.0009,a.y+v.y);var q:=Vector3(a.x-v.x,THICK+.0009,a.y-v.y)
		var r:=Vector3(b.x-v.x,THICK+.0009,b.y-v.y);var s:=Vector3(b.x+v.x,THICK+.0009,b.y+v.y)
		_tri(st,p,q,r,Vector3.UP);_tri(st,r,s,p,Vector3.UP)
	_done(parent,st,mat)

func settle(t:float)->void:
	if halves.is_empty():return
	var split:=smoothstep(2.40,3.04,t)
	var settle_angle:=sin(PI*smoothstep(2.42,3.15,t))*.075
	for j in halves.size():
		var side:float=-1. if j==0 else 1.
		halves[j].position=Vector3(side*.025*split,.001,side*.005*split)
		halves[j].rotation=Vector3(0.,side*.055*split,side*settle_angle)
	inlay.emission_energy_multiplier=lerpf(.72,.018,smoothstep(2.45,3.24,t))
