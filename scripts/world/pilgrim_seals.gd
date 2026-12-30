extends RefCounted
## Low carved district waystones. Real world positions, road/hold shapes, labels
## and collider plans remain with WorldBuilder / RuinsGate. Reused static meshes.
const LAND := preload("res://scripts/world/pilgrim_landforms.gd")
const BED := .026
const TOP := .065
const ETCH := .077
const INLAY := .087
const TONES := {
	&"crossroad_forest":[Color("55574b"),Color("c4d2ae")],
	&"crossroad_swamp":[Color("465553"),Color("add2c6")],
	&"crossroad_grave":[Color("51525b"),Color("ded9cc")],
	&"crossroad_ruins":[Color("605548"),Color("e1c49a")],
}
static var cache := {}

static func tone(kind:StringName)->Color:
	return TONES[kind][1]

static func quad(d:LAND.Draft,a:Vector2,b:Vector2,c:Vector2,e:Vector2,h:float,ink:Color)->void:
	var v:=Vector3(a.x,h,a.y);var q:=Vector3(b.x,h,b.y)
	var r:=Vector3(c.x,h,c.y);var s:=Vector3(e.x,h,e.y)
	d.tri(v,q,r,ink,Vector3.UP);d.tri(v,r,s,ink,Vector3.UP)

static func disc(d:LAND.Draft,radius:float,h:float,ink:Color,n:int=32)->void:
	for k in n:
		var a:=TAU*k/n;var b:=TAU*(k+1)/n
		var p:=Vector2.from_angle(a)*radius*(1.+.014*sin(3.*a+.4)+.007*cos(11.*a))
		var q:=Vector2.from_angle(b)*radius*(1.+.014*sin(3.*b+.4)+.007*cos(11.*b))
		var v:=Vector3(p.x,h,p.y);var w:=Vector3(q.x,h,q.y)
		d.tri(Vector3.UP*h,v,w,ink.darkened(.012+.021*sin(a*7.)),Vector3.UP)
		var normal:=Vector3(p.x+q.x,0,p.y+q.y)
		d.tri(v,w,Vector3(q.x,-.012,q.y),ink.darkened(.23),normal)
		d.tri(Vector3(q.x,-.012,q.y),Vector3(p.x,-.012,p.y),v,ink.darkened(.23),normal)

## One joined strip with common miter vertices. No overlap at joints; engraving
## and its narrower inlay occupy distinct heights.
static func stroke(d:LAND.Draft,path:PackedVector2Array,width:float,h:float,ink:Color)->void:
	var left:=PackedVector2Array();var right:=PackedVector2Array()
	for i in path.size():
		var a:=path[i-1].direction_to(path[i]) if i>0 else path[0].direction_to(path[1])
		var b:=path[i].direction_to(path[i+1]) if i<path.size()-1 else a
		var m:Vector2=(a.orthogonal()+b.orthogonal()).normalized()
		var dx:=m*(width*.5/maxf(.55,m.dot(a.orthogonal())))
		left.append(path[i]+dx);right.append(path[i]-dx)
	for i in path.size()-1:
		quad(d,left[i],right[i],right[i+1],left[i+1],h,ink)

static func groove(d:LAND.Draft,path:PackedVector2Array,w:float,ink:Color,glint:bool)->void:
	stroke(d,path,w if glint else w+.06,INLAY if glint else ETCH,ink if glint else Color("262a2b"))

static func masonry_ring(d:LAND.Draft,ri:float,ro:float,stone:Color,n:int)->void:
	for k in n:
		var a:=TAU*k/n+.013;var b:=TAU*(k+1)/n-.013
		var r:=ro*(1.+.013*cos(k*2.7));var s:=ri*(1.+.009*sin(k*1.9))
		var clr:=stone.lightened(.075+.065*sin(k*2.03))
		quad(d,Vector2.from_angle(a)*s,Vector2.from_angle(a)*r,Vector2.from_angle(b)*r,Vector2.from_angle(b)*s,TOP+.002*sin(k*3.),clr)
		# Sparse dark tool marks, not another bright feature.
		stroke(d,PackedVector2Array([Vector2.from_angle(a+.016)*(r+s)*.5+.25*(r-s)*Vector2.from_angle(a+.016),Vector2.from_angle(b-.016)*(r+s)*.5+.25*(r-s)*Vector2.from_angle(b-.016)]),.021,ETCH,stone.darkened(.04))

static func waystone(kind:StringName,glint:bool)->ArrayMesh:
	var id:="waystone_%s_%s"%[kind,glint]
	if cache.has(id):return cache[id]
	var d:=LAND.Draft.new();var stone:Color=TONES[kind][0];var ink:=tone(kind)
	if not glint:
		disc(d,1.43,BED,stone.darkened(.28))
		disc(d,.986,TOP,stone)
		masonry_ring(d,1.015,1.37,stone,24)
	# Original three branch spokes and junction orientation. Clear gap to
	# district emblems, and no colour-only distinctions.
	for a:float in [0.,2.12,-2.12]:
		var f:=Vector2(sin(a),cos(a))
		groove(d,PackedVector2Array([f*.63,f*1.18]),.103,ink,glint)
	match kind:
		&"crossroad_forest":
			for i in 3:
				var z:float=-.30+i*.24;var w:float=.36-i*.09
				groove(d,PackedVector2Array([Vector2(-w,z+.08),Vector2(0,z-.10),Vector2(w,z+.08)]),.085,ink,glint)
		&"crossroad_swamp":
			for i in 4:
				var q:=Vector2.from_angle(PI*.25+i*TAU/4.)*.35
				var r:=.105 if glint else .134
				quad(d,q+Vector2(-r,0),q+Vector2(0,-r),q+Vector2(r,0),q+Vector2(0,r),INLAY if glint else ETCH,ink if glint else Color("262a2b"))
		&"crossroad_grave":
			for hand:float in [-1.,1.]:
				var q:=Vector2(hand*.19,0)
				var r:=Vector2(.065,.255) if glint else Vector2(.093,.283)
				quad(d,q-r,q+Vector2(r.x,-r.y),q+r,q+Vector2(-r.x,r.y),INLAY if glint else ETCH,ink if glint else Color("262a2b"))
		&"crossroad_ruins":
			for i in 4:
				var a:=PI*.5*i;var q:=Vector2.from_angle(a)*.37
				groove(d,PackedVector2Array([q+Vector2(-.15,.15).rotated(a),q,q+Vector2(-.15,-.15).rotated(a)]),.075,ink,glint)
			var r:=.126 if glint else .154
			quad(d,Vector2(-r,0),Vector2(0,-r),Vector2(r,0),Vector2(0,r),INLAY if glint else ETCH,ink if glint else Color("262a2b"))
	cache[id]=d.finish();return cache[id]

## Decorative floor lozenge under the arch and loose rune stones. Not an
## interaction pad; small marks, a weathered bevel and a subdued cross.
static func threshold(big:bool,glint:bool)->ArrayMesh:
	var id:="threshold_%s_%s"%[big,glint]
	if cache.has(id):return cache[id]
	var d:=LAND.Draft.new();var r:=.83 if big else .64;var ink:=Color("ad9777")
	if not glint:
		disc(d,r,.036,Color("655b4c"),4)
		for i in 4:
			var a:=TAU*i/4.;var b:=TAU*(i+1)/4.
			var p:=Vector2.from_angle(a)*r*.83;var q:=Vector2.from_angle(b)*r*.83
			stroke(d,PackedVector2Array([p.lerp(q,.09),p.lerp(q,.91)]),.031,.041,Color("887960"))
	for i in 4:
		var f:=Vector2.from_angle(TAU*i/4.)
		stroke(d,PackedVector2Array([f*.11,f*r*.61]),.043 if glint else .075,.049 if glint else .044,ink if glint else Color("362f2b"))
	cache[id]=d.finish();return cache[id]

## Unique real postern switch. Retain the 0.8 s brass-to-jade state cue and its
## existing hold animation. Both meshes use the same fixed centre and radius.
static func pressure(glint:bool)->ArrayMesh:
	var id:="pressure_%s"%glint
	if cache.has(id):return cache[id]
	var d:=LAND.Draft.new();var stone:=Color("68594a");var ink:=Color("d4b989")
	if not glint:
		disc(d,1.10,BED,stone.darkened(.33))
		disc(d,.86,TOP,stone)
		masonry_ring(d,.89,1.055,stone,16)
	for i in 4:
		var a:=PI*.25+TAU*i/4.;var b:=a+TAU/4.
		var q:=Vector2.from_angle(a)*.60;var r:=Vector2.from_angle(b)*.60
		groove(d,PackedVector2Array([q.lerp(r,.11),q.lerp(r,.89)]),.093,ink,glint)
	var r:=.19 if glint else .23
	quad(d,Vector2(-r,0),Vector2(0,-r),Vector2(r,0),Vector2(0,r),INLAY if glint else ETCH,ink if glint else Color("262a2b"))
	cache[id]=d.finish();return cache[id]

static func join(a:ArrayMesh,b:ArrayMesh)->ArrayMesh:
	var d:=LAND.Draft.new()
	for m in [a,b]:
		var arrays:Array=m.surface_get_arrays(0)
		d.points.append_array(arrays[Mesh.ARRAY_VERTEX])
		d.normals.append_array(arrays[Mesh.ARRAY_NORMAL])
		d.colours.append_array(arrays[Mesh.ARRAY_COLOR])
	return d.finish()
