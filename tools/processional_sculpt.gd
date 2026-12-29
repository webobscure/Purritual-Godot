extends RefCounted
## Original small-screen silhouettes. Each contoured part is built once, then
## baked offline in a shared MeshLibrary for that species. No textures, imported assets, RNG,
## per-frame geometry, additional lights or dynamic shadow casters.

const RoleDelta=preload("res://tools/mesh_role_delta.gd")
static var _ash_data:Dictionary={}

static var parts: Dictionary = {}
static var ink: StandardMaterial3D
var verts := PackedVector3Array()
var norms := PackedVector3Array()
var tones := PackedColorArray()
var tris := PackedInt32Array()

static func material() -> StandardMaterial3D:
	if ink == null:
		ink = StandardMaterial3D.new()
		ink.vertex_color_use_as_albedo = true
		ink.vertex_color_is_srgb = true
		ink.roughness = .83
		ink.metallic_specular = .24
		ink.rim_enabled = true
		ink.rim = .25
		ink.rim_tint = .28
	return ink

## Swept elliptical sections define the muscle, drapery fold or horn. Analytic
## normals use adjacent rings, rather than spherical normals on a tapered form.
func tube(path: Array, widths: Array, shade: Color, sides := 12, flutes := 0.0) -> void:
	var start := verts.size()
	for j in path.size():
		var p:Vector3=path[j]
		var tangent:Vector3=(path[mini(path.size()-1,j+1)]-path[maxi(0,j-1)]).normalized()
		var guide:=Vector3.RIGHT if absf(tangent.x)<.80 else Vector3.BACK
		var u:Vector3=(guide-tangent*tangent.dot(guide)).normalized()
		var v:Vector3=tangent.cross(u)
		var r:Vector2=widths[j]
		for k in sides:
			var a:=TAU*k/sides
			var corr:=1.0+flutes*(.65*cos(5.0*a+.37*j)+.35*cos(3.0*a-.18*j))
			var point:=p+(u*cos(a)*r.x+v*sin(a)*r.y)*corr
			verts.append(point)
			norms.append(Vector3.ZERO)
			var value:=clampf(.96+.06*cos(3.0*a+.4*j)+.035*sin(j*1.7+a*2.0),.83,1.08)
			tones.append(Color(shade.r*value,shade.g*value,shade.b*value))
	for j in path.size():
		for k in sides:
			var i:=start+j*sides+k
			var left:=start+j*sides+posmod(k-1,sides)
			var right:=start+j*sides+(k+1)%sides
			var prev:=start+maxi(0,j-1)*sides+k
			var next:=start+mini(path.size()-1,j+1)*sides+k
			var n:Vector3=(verts[right]-verts[left]).cross(verts[next]-verts[prev]).normalized()
			if n.dot(verts[i]-Vector3(path[j]))<0:n=-n
			norms[i]=n
			if j+1==path.size():continue
			# Godot's front face is clockwise.
			tris.append_array(PackedInt32Array([i,i+sides,right,right,i+sides,right+sides]))
	# Close the two end caps (the endpoint rings are small for tapered pieces).
	for j:int in [0,path.size()-1]:
		var first:=start+j*sides
		for k in range(1,sides-1):
			if j==0:tris.append_array(PackedInt32Array([first,first+k,first+k+1]))
			else:tris.append_array(PackedInt32Array([first,first+k+1,first+k]))

func v(x:float,y:float,z:float)->Vector3:return Vector3(x,y,z)
func r(x:float,y:float)->Vector2:return Vector2(x,y)
func strand(points:Array, radii:Array, color:Color, n:=8)->void:
	var rings:Array=[]
	for rad:float in radii:rings.append(Vector2.ONE*rad)
	tube(points,rings,color,n)
func spindle(a:Vector3,b:Vector3,wide:float,deep:float,c:Color)->void:
	tube([a,a.lerp(b,.17),a.lerp(b,.45),a.lerp(b,.72),a.lerp(b,.93),b],
		[r(.008,.008),r(wide*.83,deep*.78),r(wide,deep),r(wide*.84,deep*.85),r(wide*.43,deep*.48),r(.006,.006)],c)
func ell(at:Vector3,w:float,h:float,d:float,c:Color)->void:
	tube([at+v(0,-h,0),at+v(0,-h*.72,0),at,at+v(0,h*.72,0),at+v(0,h,0)],
		[r(w*.08,d*.08),r(w*.72,d*.72),r(w,d),r(w*.72,d*.72),r(w*.08,d*.08)],c)
func _mesh()->ArrayMesh:
	var a:=[];a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX]=verts; a[Mesh.ARRAY_NORMAL]=norms
	a[Mesh.ARRAY_COLOR]=tones; a[Mesh.ARRAY_INDEX]=tris
	var mesh:=ArrayMesh.new();mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a)
	mesh.surface_set_material(0,material())
	return mesh

static func part(shape:StringName,what:StringName,side:int=1)->Mesh:
	var key:="%s/%s/%d"%[shape,what,side]
	if shape==&"slim" and not parts.has(key):
		if _ash_data.is_empty():
			_ash_data=RoleDelta.read("res://tools/fast_shadow_v2/fast_meshes.json",&"slim")
		parts[key]=RoleDelta.mesh(_ash_data[key],load("res://assets/models/processional/fast/ash.tres"))
	if shape==&"skeleton" and not parts.has(key):
		# V3 original Blender-authored sculpt. Data is source, not a release PCK
		# dependency: the existing MeshLibrary is baked offline.
		parts[key]=_acolyte_part(key)
	if shape==&"imp" and not parts.has(key):
		# Original crouched thief sculpt with retained rig anchors. Baked only.
		parts[key]=_tiny_part(key)
	if not parts.has(key):
		var g=new()
		g.build(shape,what,float(side))
		parts[key]=g._mesh()
	return parts[key]

static var _acolyte_data: Dictionary = {}
static func _acolyte_part(key: String) -> ArrayMesh:
	if _acolyte_data.is_empty():
		_acolyte_data=JSON.parse_string(FileAccess.get_file_as_string("res://tools/acolyte_v3/acolyte_meshes.json"))
	assert(_acolyte_data.has(key))
	var row: Dictionary=_acolyte_data[key]
	var pos:=PackedVector3Array()
	var normal:=PackedVector3Array()
	var pigment:=PackedColorArray()
	for i in row.p.size():
		var p: Array=row.p[i]; var n: Array=row.n[i]; var c: Array=row.c[i]
		pos.append(Vector3(p[0],p[1],p[2]))
		normal.append(Vector3(n[0],n[1],n[2]).normalized())
		pigment.append(Color(c[0],c[1],c[2]))
	var arrays: Array=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=pos
	arrays[Mesh.ARRAY_NORMAL]=normal
	arrays[Mesh.ARRAY_COLOR]=pigment
	arrays[Mesh.ARRAY_INDEX]=PackedInt32Array(row.idx)
	var mesh:=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	mesh.surface_set_material(0,material())
	return mesh

static var _tiny_data: Dictionary = {}
static func _tiny_part(key: String) -> ArrayMesh:
	if _tiny_data.is_empty():
		_tiny_data=JSON.parse_string(FileAccess.get_file_as_string("res://tools/thief_v2/tiny_v2.json"))
	assert(_tiny_data.has(key))
	var row: Dictionary=_tiny_data[key]
	var pos:=PackedVector3Array()
	var normal:=PackedVector3Array()
	var pigment:=PackedColorArray()
	for i in row.p.size():
		var p: Array=row.p[i]; var n: Array=row.n[i]; var c: Array=row.c[i]
		pos.append(Vector3(p[0],p[1],p[2]))
		normal.append(Vector3(n[0],n[1],n[2]).normalized())
		pigment.append(Color(c[0],c[1],c[2]))
	var arrays: Array=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=pos
	arrays[Mesh.ARRAY_NORMAL]=normal
	arrays[Mesh.ARRAY_COLOR]=pigment
	arrays[Mesh.ARRAY_INDEX]=PackedInt32Array(row.idx)
	var mesh:=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	mesh.surface_set_material(0,preload("res://assets/models/processional/thief/hide.tres"))
	return mesh

func build(shape:StringName,what:StringName,s:float)->void:
	var caster:=shape==&"skeleton"
	var thief:=shape==&"imp"
	var skin:=Color("998e76") if caster else (Color("794539") if thief else Color("3c4047"))
	var light:=Color("c5b797") if caster else (Color("a9694c") if thief else Color("6c706c"))
	var deep:=Color("51423b") if caster else (Color("492f33") if thief else Color("2c2d3f"))
	var horn:=Color("65584d") if caster else (Color("634b42") if thief else Color("414553"))
	var cloth:=Color("57504b")
	var rim:=Color("9e8062")
	match what:
		&"body":
			if caster:
				# Weathered linen cassock, split into two weighed front panels.
				tube([v(0,.15,.035),v(0,.23,.033),v(0,.37,.025),v(0,.47,.02),v(0,.56,.0),v(0,.69,-.02),v(0,.73,-.025)],
					[r(.145,.097),r(.143,.099),r(.122,.091),r(.095,.064),r(.118,.076),r(.17,.101),r(.105,.078)],cloth,20,.14)
				for k in [-1,1]:
					var f:=float(k)
					spindle(v(f*.06,.51,-.059),v(f*.103,.13,-.038),.047,.023,Color("786b5d"))
					spindle(v(f*.125,.68,-.042),v(f*.066,.5,-.075),.037,.018,Color("665749"))
					for j in 3:
						var y:=.61+j*.032
						strand([v(f*.008,y,-.089),v(f*.061,y+.009,-.092),v(f*.106,y+.026,-.058)],[.006,.010,.006],light)
				ell(v(0,.49,.010),.106,.037,.080,Color("4e3b2d"))
				ell(v(0,.495,-.068),.027,.023,.009,rim)
				# Hood uses a frontal aperture, rather than a solid cone above a ball.
				tube([v(0,.70,.002),v(0,.75,.015),v(0,.85,.007),v(0,.94,.037),v(0,1.016,.103)],
					[r(.107,.081),r(.139,.102),r(.149,.125),r(.113,.102),r(.012,.012)],cloth,18,.065)
				ell(v(0,.831,-.085),.108,.115,.072,deep)
				ell(v(0,.848,-.116),.088,.083,.061,skin)
				for k in [-1,1]:
					var f:=float(k)
					ell(v(f*.045,.849,-.163),.037,.029,.013,Color("2a2630"))
					spindle(v(f*.013,.871,-.17),v(f*.082,.875,-.151),.014,.016,light)
					ell(v(f*.068,.815,-.144),.022,.025,.023,light)
					strand([v(f*.122,.745,-.047),v(f*.118,.84,-.09),v(f*.081,.915,-.074),v(0,.949,-.020)],
						[.018,.021,.018,.012],Color("80705e"))
				ell(v(0,.785,-.130),.059,.028,.038,skin)
				spindle(v(0,.837,-.178),v(0,.812,-.176),.013,.009,deep)
				ell(v(0,.804,-.157),.031,.012,.016,deep)
			else:
				var broad:=1.22 if thief else 1.0
				# One curved ribcage narrowing into the pelvis; raised shoulder blades
				# and a forward neck break the old upright capsule silhouette.
				tube([v(0,.394,.139),v(0,.435,.130),v(0,.493,.100),v(0,.567,.035),v(0,.628,-.009),v(0,.684,-.085),v(0,.733,-.143),v(0,.772,-.186)],
					[r(.058,.058),r(.13,.103),r(.113,.096),r(.134,.101),r(.178*broad,.122),r(.163*broad,.132),r(.111,.097),r(.086,.084)],skin,18)
				for k in [-1,1]:
					var f:=float(k)
					spindle(v(f*.086,.471,.152),v(f*.092,.652,.064),.049,.030,deep)
					spindle(v(f*.145*broad,.626,-.067),v(f*.085,.713,.003),.061,.043,light)
					for j in 3:
						var y:=.538+.04*j
						strand([v(f*.093,y+.017,-.057-j*.018),v(f*(.125+j*.009),y+.015,-.017-j*.012),v(f*.104,y+.045,.041-j*.008)],[.008,.013,.008],light)
				# The wedge-shaped face includes cheek planes, muzzle and lower jaw.
				tube([v(0,.765,-.129),v(0,.788,-.166),v(0,.79,-.218),v(0,.777,-.264),v(0,.741,-.304),v(0,.726,-.346)],
					[r(.063,.061),r(.116,.095),r(.126 if thief else .106,.093),r(.105,.076),r(.071,.052),r(.044,.032)],skin,16)
				ell(v(0,.717,-.346),.050,.032,.029,deep)
				spindle(v(0,.716,-.203),v(0,.691,-.333),.059,.028,light)
				for k in [-1,1]:
					var f:=float(k)
					spindle(v(f*.043,.818,-.281),v(f*.106,.831,-.23),.022,.024,light)
					spindle(v(f*.108,.759,-.233),v(f*.073,.724,-.299),.031,.022,deep)
					if thief:
						# Curving, worn ibex horn: tapered rather than a cone hat.
						strand([v(f*.098,.845,-.156),v(f*.166,.902,-.114),v(f*.217,.955,-.052),v(f*.23,.99,.028),v(f*.202,1.002,.067),v(f*.173,.991,.087)],
							[.055,.052,.043,.031,.016,.002],horn,12)
						strand([v(f*.05,.707,-.303),v(f*.054,.68,-.314)],[.011,.0015],light)
					else:
						tube([v(f*.095,.845,-.149),v(f*.117,.875,-.093),v(f*.145,.920,.008),v(f*.173,.956,.117)],
							[r(.047,.046),r(.042,.039),r(.026,.015),r(.002,.002)],deep)
				# Frontal bridge, brow furrow and swept cheek flaps distinguish the
				# two skulls from a smooth round head at the high game angle.
				spindle(v(0,.852,-.222),v(0,.751,-.341),.018,.012,light)
				for k in [-1,1]:
					var f:=float(k)
					strand([v(f*.087,.821,-.272),v(f*.102,.829,-.234),v(f*.105,.848,-.19)],
						[.009,.013,.008],deep)
					if not thief:
						tube([v(f*.089,.82,-.157),v(f*.117,.797,-.125),v(f*.147,.781,-.077),v(f*.164,.773,-.036)],
							[r(.021,.017),r(.030,.021),r(.017,.010),r(.001,.002)],light,8)
				# Ragged dorsal bristle line (dark plum on ash, burnt umber on imp).
				for j in 5:
					var z:=.10-j*.055
					var yy:=.535+j*.048
					tube([v(0,yy+.047,z),v(0,yy+.088,z+.022),v(0,yy+.145,z+.056)],
						[r(.035,.044),r(.024,.033),r(.002,.003)],deep,8)
		&"arm":
			if caster:
				strand([v(0,0,0),v(s*.035,-.086,.008),v(s*.049,-.177,-.018)],[.061,.065,.037],cloth,12)
				strand([v(s*.049,-.173,-.018),v(s*.076,-.240,-.060),v(s*.094,-.252,-.117)],[.026,.018,.014],skin,10)
				strand([v(s*.063,-.176,-.020),v(s*.090,-.233,-.071),v(s*.105,-.246,-.117)],[.014,.012,.011],light,8)
				ell(v(s*.100,-.251,-.128),.025,.024,.038,skin)
				for k in 3:
					strand([v(s*(.087+k*.010),-.25,-.149),v(s*(.077+k*.012),-.269,-.157),v(s*(.071+k*.009),-.275,-.145)],[.009,.008,.003],light)
			else:
				# Bent forearm and knuckles: jointed shape even at 25–45 px.
				tube([v(0,0,0),v(s*.025,-.029,.02),v(s*.059,-.111,.044),v(s*.067,-.168,.069),v(s*.081,-.214,.04),v(s*.101,-.304,-.057),v(s*.100,-.343,-.121)],
					[r(.038,.044),r(.063,.07),r(.051,.055),r(.039,.039),r(.043,.047),r(.028,.035),r(.023,.026)],skin)
				spindle(v(s*.032,-.062,.037),v(s*.073,-.164,.082),.036,.022,light)
				ell(v(s*.099,-.352,-.133),.039,.028,.049,deep)
				for j in 3:
					var x:=s*(.075+.024*j)
					strand([v(x,-.353,-.144),v(x+s*.006,-.367,-.168),v(x+s*.008,-.374,-.202+j*.008)],
						[.012,.009,.002],horn)
		&"staff":
			strand([v(0,-.441,.012),v(.01,-.32,.009),v(-.015,-.008,0),v(.007,.16,-.013),v(-.003,.39,-.011),v(.012,.529,-.026)],
				[.016,.012,.014,.018,.015,.022],Color("71523d"),10)
			for k in [-1,1]:
				var f:=float(k)
				strand([v(0,.48,-.025),v(f*.041,.527,-.029),v(f*.047,.572,-.030),v(f*.019,.61,-.028)],[.016,.014,.009,.005],rim)
			for j in 4:ell(v(0,-.025+j*.023,0),.020,.009,.019,Color("b49a74"))
		&"upper", &"lower":
			# The part is normalized to length 1; runtime poses only scale Y to
			# the fixed anatomical link length. Widths remain in character units.
			var upper:=what==&"upper"
			if caster:
				tube([v(0,0,0),v(0,-.12,0),v(0,-.40,0),v(0,-.72,0),v(0,-.91,0),v(0,-1,0)],
					[r(.027,.031),r(.029,.032),r(.018,.021),r(.014,.017),r(.024,.023),r(.026,.024)],skin)
				ell(v(0,-.01,0),.03,.045,.026,light)
			else:
				var sh:=1.0 if upper else .62
				tube([v(0,0,0),v(0,-.13,0),v(0,-.32,-.006),v(0,-.56,.004),v(0,-.80,.007),v(0,-1,0)],
					[r(.048*sh,.05*sh),r(.072*sh,.082*sh),r(.075*sh,.084*sh),r(.057*sh,.061*sh),r(.039*sh,.041*sh),r(.032*sh,.034*sh)],skin)
				spindle(v(s*.029*sh,-.08,.018),v(s*.028*sh,-.71,.017),.029*sh,.018*sh,light)
		&"foot":
			ell(v(0,.031,.001),.039 if caster else .044,.030,.055,deep)
			for j in 3:
				var x:=(j-1)*.025
				spindle(v(x,.035,-.01),v(x*1.1,.022,-.09+absf(x)*.25),.018,.019,skin)
				if not caster:strand([v(x*1.1,.023,-.071),v(x*1.14,.015,-.107+absf(x)*.24)],[.009,.001],horn)
		&"tail":
			if caster:
				# Loose back sash, a material weight instead of a generic floating wisp.
				tube([v(0,0,0),v(.011,-.072,.022),v(.024,-.158,.048),v(.031,-.223,.049),v(.034,-.253,.065)],
					[r(.035,.011),r(.036,.008),r(.026,.006),r(.024,.005),r(.007,.004)],cloth,8)
			else:
				tube([v(0,0,0),v(0,.015,.080),v(.026,.052,.179),v(.056,.097,.238),v(.07,.162,.287),v(.062,.211,.303),v(.045,.239,.324)],
					[r(.062,.059),r(.052,.048),r(.038,.034),r(.03,.026),r(.023,.02),r(.015,.012),r(.002,.002)],skin)
