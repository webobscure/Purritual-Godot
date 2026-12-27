extends RefCounted
## Original anatomy surface utility. Connected shaped sections, anatomical
## continuous normals and subtle local pigment; small planar facial details
## stay deliberately flatter. Authored units are metres, -Z is forward.
var v:=PackedVector3Array()
var n:=PackedVector3Array()
var c:=PackedColorArray()

func _triangle(a:Vector3,b:Vector3,d:Vector3,na:Vector3,nb:Vector3,nd:Vector3,ca:Color,cb:Color,cd:Color,inside:Vector3)->void:
	var normal:Vector3=(b-a).cross(d-a)
	if normal.length_squared()<1e-10:return
	if normal.dot((a+b+d)/3.-inside)<0.:
		var swap:=b;b=d;d=swap
		var ns:=nb;nb=nd;nd=ns
		var cs:=cb;cb=cd;cd=cs
	v.append(a);v.append(d);v.append(b)
	n.append(na.normalized());n.append(nd.normalized());n.append(nb.normalized())
	c.append(ca.srgb_to_linear());c.append(cd.srgb_to_linear());c.append(cb.srgb_to_linear())

func facet(a:Vector3,b:Vector3,d:Vector3,inside:Vector3,ink:Color)->void:
	var normal:Vector3=(b-a).cross(d-a)
	if normal.length_squared()<1e-10:return
	normal=normal.normalized()
	if normal.dot((a+b+d)/3.-inside)<0.:normal=-normal
	_triangle(a,b,d,normal,normal,normal,ink,ink,ink,inside)

func _tone(ink:Color,normal:Vector3,at:Vector3,variation:float)->Color:
	# Gentle warm/cool pigment shifts and fine anatomical skin detail,
	# not large checkerboard triangles or an alternate phase glow.
	var shift:=.031*sin(at.z*9.1+sin(at.y*12.3)*.65)*sin(at.x*14.8+at.y*5.2)*variation
	var top:=maxf(0.,normal.y)*.055*variation;var bottom:=maxf(0.,-normal.y)*.08*variation
	return ink.lightened(top+maxf(0.,shift)).darkened(bottom+maxf(0.,-shift))

## Closed, smoothly shaded anatomical cross-sections; widths/depths are
## independent per station, and explicit normals follow the changing spine.
## Index order matches Godot's clockwise front face.
func sweep(points:Array,widths:Array,depths:Array,inks:Array,segs:int=16,side:Vector3=Vector3.RIGHT,variation:=1.)->void:
	var rings:Array[PackedVector3Array]=[];var normals:Array[PackedVector3Array]=[];var colors:Array[PackedColorArray]=[]
	for i in points.size():
		var at:Vector3=points[i]
		var axis:Vector3=(Vector3(points[mini(points.size()-1,i+1)])-Vector3(points[maxi(0,i-1)])).normalized()
		var across:Vector3=(side-axis*side.dot(axis)).normalized()
		if across.length_squared()<.5:across=(Vector3.UP-axis*axis.y).normalized()
		if across.length_squared()<.5:across=Vector3.FORWARD
		var rise:Vector3=axis.cross(across).normalized()
		var ring:=PackedVector3Array();var nr:=PackedVector3Array();var cr:=PackedColorArray()
		for j in segs:
			var ang:=TAU*float(j)/float(segs);var rx:=cos(ang);var ry:=sin(ang)
			var w:float=float(widths[i]);var h:float=float(depths[i])
			var p:=at+across*(rx*w)+rise*(ry*h)
			var normal:Vector3=(rx/maxf(.001,w)*across+ry/maxf(.001,h)*rise).normalized()
			ring.append(p);nr.append(normal);cr.append(_tone(inks[mini(i,inks.size()-1)],normal,p,variation))
		rings.append(ring);normals.append(nr);colors.append(cr)
	for i in points.size()-1:
		var inside:Vector3=(Vector3(points[i])+Vector3(points[i+1]))*.5
		for j in segs:
			var k:=(j+1)%segs
			_triangle(rings[i][j],rings[i][k],rings[i+1][k],normals[i][j],normals[i][k],normals[i+1][k],colors[i][j],colors[i][k],colors[i+1][k],inside)
			_triangle(rings[i][j],rings[i+1][k],rings[i+1][j],normals[i][j],normals[i+1][k],normals[i+1][j],colors[i][j],colors[i+1][k],colors[i+1][j],inside)
	var last:=points.size()-1
	for j in segs:
		var k:=(j+1)%segs
		facet(points[0],rings[0][j],rings[0][k],points[1],inks[0])
		facet(points[last],rings[last][k],rings[last][j],points[last-1],inks[-1])

## Almond lid/lens profile, with narrowed corners and convex outer surface.
func almond(centre:Vector3,normal:Vector3,horizontal:Vector3,width:float,height:float,ink:Color,bulge:float,segments:=16)->void:
	var axis:Vector3=horizontal.normalized();var rise:Vector3=normal.cross(axis).normalized()
	var ring:=PackedVector3Array()
	for j in segments:
		var ang:=TAU*float(j)/segments
		ring.append(centre+axis*(cos(ang)*width)+rise*(sin(ang)*height*(.58+.42*absf(sin(ang)))))
	for j in segments:
		var k:=(j+1)%segments
		facet(centre+normal*bulge,ring[j],ring[k],centre-normal*.02,ink)
		facet(centre-normal*.008,ring[k],ring[j],centre+normal*bulge,ink.darkened(.09))

func mesh()->ArrayMesh:
	var a:Array=[];a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX]=v;a[Mesh.ARRAY_NORMAL]=n;a[Mesh.ARRAY_COLOR]=c
	var m:=ArrayMesh.new();m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a);return m
