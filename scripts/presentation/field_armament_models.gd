extends RefCounted
## Original rigid, faceted ritual instruments. The local origin of the sickle
## and censer is the hand's grip; the bell's origin is its actual belt hook.
## Shared lit surfaces, no collisions, shaders, lights or imported assets.
const BOUND := Color("#49313b")
const LEATHER := Color("#705049")
const BRASS := Color("#bf9858")
const GOLD_EDGE := Color("#e1ba76")
const DARK_METAL := Color("#756b69")
const STEEL := Color("#889aa9")
const EDGE := Color("#d2dfdf")
const MINT := Color("#9bdec1")
static var _meshes: Dictionary = {}
static var _metal: StandardMaterial3D
static var _coal: StandardMaterial3D

static func get_mesh(id: StringName) -> ArrayMesh:
	if _meshes.has(id): return _meshes[id]
	if _metal == null:
		_metal = StandardMaterial3D.new()
		_metal.vertex_color_use_as_albedo = true
		_metal.roughness = 0.72
		_metal.metallic = 0.22
		_coal = StandardMaterial3D.new()
		_coal.albedo_color = MINT
		_coal.roughness = 0.70
		_coal.emission_enabled = true
		_coal.emission = MINT
		_coal.emission_energy_multiplier = 0.26 # low, constant coal, never an attack cue
	var mesh := ArrayMesh.new()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_material(_metal)
	match id:
		&"lunar_sickle": _sickle(st)
		&"pilgrim_censer": _censer(st)
		&"bell_of_the_vow": _bell(st)
		_: return null
	st.commit(mesh)
	if id == &"pilgrim_censer":
		st.clear(); st.begin(Mesh.PRIMITIVE_TRIANGLES); st.set_material(_coal)
		_lathe(st,Vector3.ZERO,[Vector2(0.0,-0.251),Vector2(.065,-0.234),Vector2(.067,-0.192),Vector2(.043,-0.158),Vector2(0.0,-0.146)],MINT,7)
		st.commit(mesh)
	_meshes[id] = mesh
	return mesh

# Explicit flat normals and clockwise Godot front faces, not a double-sided
# shader hiding bad winding. Reject collapsed tips before adding a triangle.
static func _tri(st: SurfaceTool,a:Vector3,b:Vector3,c:Vector3,outside:Vector3,col:Color) -> void:
	var n := (b-a).cross(c-a)
	if n.length_squared() < 0.00000000001: return
	n = n.normalized()
	if n.dot(outside) < 0.0:
		var swap := b; b=c; c=swap; n=-n
	for pt in [a,c,b]:
		st.set_color(col.srgb_to_linear()); st.set_normal(n); st.add_vertex(pt)

static func _quad(st:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,d:Vector3,outside:Vector3,col:Color) -> void:
	_tri(st,a,b,c,outside,col); _tri(st,a,c,d,outside,col)

## Profiles list (radius, y), including zero-radius caps if desired. Separate
## inner profiles use the opposite radial normal for the bell's visible cavity.
static func _lathe(st:SurfaceTool,centre:Vector3,profile:Array,col:Color,sides:int=10,inner:=false) -> void:
	for i in profile.size()-1:
		var p:Vector2=profile[i]; var q:Vector2=profile[i+1]
		for k in sides:
			var a := TAU*float(k)/sides; var b := TAU*float(k+1)/sides
			var r := Vector3(cos(a),0,sin(a)); var s := Vector3(cos(b),0,sin(b))
			var normal := (r+s).normalized()*(-1.0 if inner else 1.0)
			if is_equal_approx(p.y,q.y): normal=Vector3.UP*(1.0 if q.x<p.x else -1.0)*(-1.0 if inner else 1.0)
			_quad(st,centre+r*p.x+Vector3.UP*p.y,centre+s*p.x+Vector3.UP*p.y,
				centre+s*q.x+Vector3.UP*q.y,centre+r*q.x+Vector3.UP*q.y,normal,col)

static func _rod(st:SurfaceTool,a:Vector3,b:Vector3,ra:float,rb:float,col:Color,sides:=7) -> void:
	var axis := a.direction_to(b)
	var u := (Vector3.RIGHT if absf(axis.dot(Vector3.RIGHT))<.8 else Vector3.FORWARD).slide(axis).normalized()
	var v := axis.cross(u)
	for k in sides:
		var t:=TAU*float(k)/sides; var q:=TAU*float(k+1)/sides
		var r:=u*cos(t)+v*sin(t);var s:=u*cos(q)+v*sin(q)
		_quad(st,a+r*ra,a+s*ra,b+s*rb,b+r*rb,r+s,col)
		_tri(st,a,a+r*ra,a+s*ra,-axis,col);_tri(st,b,b+s*rb,b+r*rb,axis,col)

## A ring in the plane of u/v, not two overlapping dark solids. The holes in
## the chain and the bell eye survive the pulled-back top-down camera.
static func _ring(st:SurfaceTool,at:Vector3,u:Vector3,v:Vector3,r:float,tube:float,col:Color) -> void:
	var n:=u.cross(v).normalized()
	for i in 12:
		var a:=TAU*float(i)/12.0;var b:=TAU*float(i+1)/12.0
		var ra:=u*cos(a)+v*sin(a);var rb:=u*cos(b)+v*sin(b)
		for j in 6:
			var c:=TAU*float(j)/6.0;var d:=TAU*float(j+1)/6.0
			var na:=ra*cos(c)+n*sin(c);var nb:=rb*cos(c)+n*sin(c)
			var nc:=rb*cos(d)+n*sin(d);var nd:=ra*cos(d)+n*sin(d)
			_quad(st,at+ra*r+na*tube,at+rb*r+nb*tube,at+rb*r+nc*tube,at+ra*r+nd*tube,na+nb+nc+nd,col)

static func _sickle(st:SurfaceTool) -> void:
	# Short binding sized to the existing wrapped left glove. The blade flares
	# away from the torso (-X) and retains a marked concave pale cutting edge.
	_lathe(st,Vector3.ZERO,[Vector2(0,-.136),Vector2(.023,-.136),Vector2(.034,-.110),Vector2(.028,-.08),Vector2(.028,.265),Vector2(.038,.305),Vector2(0,.305)],BOUND,8)
	for y in [-.068,.068,.258]:
		_lathe(st,Vector3.ZERO,[Vector2(.028,y-.014),Vector2(.040,y-.010),Vector2(.040,y+.010),Vector2(.028,y+.014)],BRASS,8)
	for y in [-.045,-.022,.0,.022,.045]:
		_lathe(st,Vector3.ZERO,[Vector2(.027,y-.009),Vector2(.030,y),Vector2(.027,y+.009)],LEATHER,8)
	var outer: Array[Vector2]=[Vector2(0,.285),Vector2(-.115,.300),Vector2(-.242,.365),Vector2(-.305,.469),Vector2(-.292,.578),Vector2(-.214,.665),Vector2(-.099,.708),Vector2(.035,.661)]
	var inner: Array[Vector2]=[Vector2(0,.285),Vector2(-.056,.341),Vector2(-.152,.399),Vector2(-.218,.480),Vector2(-.207,.557),Vector2(-.144,.608),Vector2(-.054,.640),Vector2(.035,.661)]
	for side in [-1.0,1.0]:
		for i in outer.size()-1:
			var a:=Vector3(outer[i].x,outer[i].y,0);var b:=Vector3(outer[i+1].x,outer[i+1].y,0)
			var c:=Vector3(inner[i].x,inner[i].y,0);var d:=Vector3(inner[i+1].x,inner[i+1].y,0)
			var ma:Vector3=a.lerp(c,.47)+Vector3.BACK*(.018*side if i>0 else 0.0)
			var mb:Vector3=b.lerp(d,.47)+Vector3.BACK*(.018*side if i+1<outer.size()-1 else 0.0)
			_quad(st,a,b,mb,ma,Vector3.BACK*side,STEEL)
			_quad(st,ma,mb,d,c,Vector3.BACK*side,EDGE)
	_rod(st,Vector3(0,.274,0),Vector3(-.074,.322,0),.038,.016,BRASS)

static func _censer(st:SurfaceTool) -> void:
	# The leatherbound short upright grip fits the left hand. Two linked
	# rings join a squat open cage hanging down, not a globe stuck to the palm.
	_lathe(st,Vector3.ZERO,[Vector2(0,-.065),Vector2(.033,-.065),Vector2(.027,-.045),Vector2(.027,.053),Vector2(.036,.073),Vector2(0,.073)],BOUND,8)
	for y in [-.043,.050]:
		_lathe(st,Vector3.ZERO,[Vector2(.027,y-.009),Vector2(.039,y-.006),Vector2(.039,y+.006),Vector2(.027,y+.009)],BRASS,8)
	_ring(st,Vector3(0,-.076,0),Vector3.UP,Vector3.RIGHT,.025,.007,BRASS)
	_ring(st,Vector3(0,-.108,0),Vector3.UP,Vector3.BACK,.023,.007,BRASS)
	_lathe(st,Vector3.ZERO,[Vector2(0,-.133),Vector2(.037,-.133),Vector2(.106,-.153),Vector2(.115,-.171),Vector2(.098,-.178),Vector2(0,-.178)],BRASS,9)
	_lathe(st,Vector3.ZERO,[Vector2(0,-.296),Vector2(.061,-.296),Vector2(.118,-.274),Vector2(.120,-.257),Vector2(.090,-.250),Vector2(0,-.250)],BRASS,9)
	for i in 6:
		var angle:=TAU*i/6.0
		var radial:=Vector3(cos(angle),0,sin(angle))
		_rod(st,radial*.103+Vector3.UP*-.164,radial*.125+Vector3.UP*-.213,.013,.012,GOLD_EDGE,6)
		_rod(st,radial*.125+Vector3.UP*-.213,radial*.109+Vector3.UP*-.266,.012,.013,BRASS,6)
	# The different shape and negative spaces distinguish this from the base
	# staff crown and the cultist's tiny original hip lantern.

static func _bell(st:SurfaceTool) -> void:
	# Hook rests on the original belt surface. A visible bronze hanger reaches
	# out from the cloth before it drops to the hollow bell; local +Z is out.
	_ring(st,Vector3(0,-.004,0),Vector3.UP,Vector3.BACK,.022,.007,BRASS)
	_rod(st,Vector3(0,.006,.012),Vector3(0,.006,.115),.012,.011,BRASS)
	_rod(st,Vector3(0,.006,.115),Vector3(0,-.035,.158),.011,.010,BRASS)
	_ring(st,Vector3(0,-.054,.158),Vector3.UP,Vector3.RIGHT,.025,.007,GOLD_EDGE)
	var at:=Vector3(0,0,.158)
	# Open bronze skirt: outer and inner walls plus a thick rolled lip and
	# closed crown, so the mouth has genuine depth from oblique cameras.
	_lathe(st,at,[Vector2(.093,-.238),Vector2(.091,-.216),Vector2(.067,-.178),Vector2(.049,-.103),Vector2(.040,-.083),Vector2(0,-.083)],BRASS,12)
	_lathe(st,at,[Vector2(.074,-.238),Vector2(.072,-.219),Vector2(.055,-.185),Vector2(.036,-.112),Vector2(0,-.112)],DARK_METAL,12,true)
	_lathe(st,at,[Vector2(.074,-.238),Vector2(.093,-.238),Vector2(.100,-.229),Vector2(.095,-.215),Vector2(.089,-.215)],GOLD_EDGE,12)
	for y in [-.126,-.192]:
		var r:=.055 if y>-.15 else .077
		_lathe(st,at,[Vector2(r-.006,y-.006),Vector2(r+.006,y-.003),Vector2(r+.006,y+.003),Vector2(r-.006,y+.006)],GOLD_EDGE,12)
	_rod(st,at+Vector3.UP*-.112,at+Vector3.UP*-.249,.007,.010,DARK_METAL)
	_lathe(st,at,[Vector2(0,-.276),Vector2(.021,-.268),Vector2(.026,-.252),Vector2(.018,-.242),Vector2(0,-.238)],BRASS,9)
