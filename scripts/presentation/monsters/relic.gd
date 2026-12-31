extends "res://scripts/presentation/monsters/carving.gd"
## Local +Y along the haft, grip at the origin. Both blade faces carry
## the same marks so they remain readable through the whole swing.
const Roster := preload("res://scripts/bosses/boss_roster.gd")

# Share the metal inlays' source colours with live spell surfaces.
const STAFF_RUNE := Color("#cc61ff")
const BOW_RUNE := Color("#42ddff")
const SPEAR_TIP := Vector3.UP*3.48
const KATANA_TIP := Vector3(-.32,2.8,0)

func forge(id: StringName) -> ArrayMesh:
	match id:
		Roster.GREAT_ONE: _hammer()
		Roster.ORACLE: _staff()
		Roster.REGENT: _lance()
		Roster.BENGAL: _katana()
		Roster.LUNAR: _bow()
	return finish()

func _rod(a: Vector3, b: Vector3, r: float, tint: Color) -> void:
	_carve([a,b],[r,r],tint)

func _haft(bottom: float, top: float) -> void:
	_carve([Vector3.UP*bottom, Vector3.ZERO, Vector3.UP*top],[.089,.117,.086],DARK)
	for y in [bottom, -.34, .34, top]:
		_rod(Vector3.UP*(y-.055),Vector3.UP*(y+.055),.144,BAND)
	_carve([Vector3.UP*bottom,Vector3.UP*(bottom-.14),Vector3.UP*(bottom-.32)],
		[.119,.158,.016],HORN)

func _line(points: Array, r: float, tint: Color) -> void:
	for i in range(1,points.size()):
		_rod(points[i-1],points[i],r,tint)

func _sigil(p: Vector3, w: float, h: float, thickness: float) -> void:
	var x := Vector3.RIGHT*w
	var y := Vector3.UP*h
	_line([p-y,p+x,p+y,p-x,p-y],thickness,FIRE)
	_rod(p-y*1.35,p+y*1.35,thickness*.83,FIRE)

func _hammer() -> void:
	_haft(-.57,1.67)
	var c := Vector3.UP*1.89
	# Chamfered basalt head, bound by two iron collars. Runes are
	# cut into the broad faces, clear of the actual striking ends.
	_block(c,.79,.53,.414,DARK)
	for s: float in [-1.,1.]:
		var x := Vector3.RIGHT*s
		_block(c+x*.655,.107,.63,.49,BAND)
		_block(c+x*.924,.169,.575,.44,SLATE)
		_block(c+x*1.097,.088,.605,.47,DARK)
		var face := c+Vector3.BACK*s*.428
		_sigil(face,.243,.317,.036)
		for k: float in [-1.,1.]:
			_line([face+Vector3(.32*k,.24,0),face+Vector3(.454*k,0,0),face+Vector3(.32*k,-.24,0)],.029,BAND)
			var corner := c+x*.66+Vector3.UP*.56*k
			_carve([corner,corner+x*.13+Vector3.UP*.32*k],[.16,.007],SLATE)
	_carve([c+Vector3.UP*.51,c+Vector3.UP*.68,c+Vector3.UP*.99],[.245,.19,.01],BAND)

func _block(c: Vector3, x: float, y: float, z: float, tint: Color) -> void:
	var cut := minf(y,z)*.32
	var cross_section := [Vector2(y-cut,z),Vector2(-y+cut,z),Vector2(-y,z-cut),
		Vector2(-y,-z+cut),Vector2(-y+cut,-z),Vector2(y-cut,-z),Vector2(y,-z+cut),Vector2(y,z-cut)]
	_surface.set_color(tint)
	for i in 8:
		var a: Vector2 = cross_section[i]
		var b: Vector2 = cross_section[(i+1)%8]
		var da := Vector3(0,a.x,a.y)
		var db := Vector3(0,b.x,b.y)
		var n := (db-da).cross(Vector3.RIGHT).normalized()
		for s: float in [-1.,1.]:
			var end := c+Vector3.RIGHT*x*s
			_vertex(end,Vector3.RIGHT*s,Vector2(.5,.5))
			for v: Vector3 in ([db,da] if s>0 else [da,db]):
				_vertex(end+v,Vector3.RIGHT*s,Vector2(v.y/y,v.z/z)*.5+Vector2.ONE*.5)
		var dx := Vector3.RIGHT*x
		var u := float(i)/8.
		for uv: Vector2 in [Vector2.ZERO,Vector2.RIGHT,Vector2.DOWN,Vector2.DOWN,Vector2.RIGHT,Vector2.ONE]:
			_vertex(c+da.lerp(db,uv.x)+dx*(1.-uv.y*2.),n,Vector2(u+uv.x*.125,uv.y))

func _staff() -> void:
	_haft(-1.38,1.59)
	var c := Vector3.UP*2.15
	for s: float in [-1.,1.]:
		var arc := []
		var widths := []
		for i in 15:
			var a := PI*i/15.
			arc.append(c+Vector3(.58*s*sin(a),-.72*cos(a),0))
			widths.append(.145-.115*i/14.)
		_carve(arc,widths,BAND,1.,Vector3.BACK)
		_carve([arc[3],arc[6]+Vector3(.28*s,0,0),arc[11]+Vector3(.57*s,.21,0)],[.149,.113,.005],HORN)
		_line([arc[6],c+Vector3(0,s*.244,0),arc[9]*Vector3(-1,1,1)],.047,FIRE)
		_sigil(c+Vector3(0,0,.186*s),.153,.291,.032)
	_carve([c-Vector3.UP*.42,c,c+Vector3.UP*.42],[.008,.2,.008],PLATE)
	_rod(Vector3.UP*.57,Vector3.UP*1.27,.102,SEAM)

func _lance() -> void:
	_haft(-1.14,1.65)
	_carve([Vector3.UP*1.6,Vector3.UP*1.99,Vector3.UP*2.36,SPEAR_TIP],
		[.13,.37,.31,.008],HORN,.43)
	for s: float in [-1.,1.]:
		_carve([Vector3.UP*1.54,Vector3(s*.43,1.78,0),Vector3(s*.59,2.4,0)],
			[.16,.13,.004],BAND,.64)
		_sigil(Vector3(0,2.12,s*.15),.14,.28,.036)
		_rod(Vector3(0,2.47,s*.13),Vector3(0,3.37,s*.012),.029,FIRE)

func _katana() -> void:
	_haft(-.39,.42)
	_carve([Vector3.UP*.365,Vector3.UP*.46],[.36,.355],BAND,.64)
	var spine := []
	var edge := []
	var widths := []
	for i in 11:
		var t := i/10.
		var p := Vector3(KATANA_TIP.x*t*t,lerpf(.45,KATANA_TIP.y,t),0)
		spine.append(p)
		edge.append(p+Vector3(.158*(1.-t*.35) if i<10 else 0.,0,0))
		widths.append(.173-.055*t if i<10 else .005)
	_carve(spine,widths,SLATE,.39)
	_line(edge,.028,BAND)
	for s: float in [-1.,1.]:
		for i in [2,4,6]:
			_sigil(spine[i]+Vector3(0,0,s*.06),.078,.14,.023)
		_rod(spine[7]+Vector3(0,0,.055*s), spine[10],.024,FIRE)

const BOW_TIP := Vector3(0,1.96,.6)

func _bow() -> void:
	_haft(-.38,.38)
	for s: float in [-1.,1.]:
		var half := [Vector3(0,.29*s,0),Vector3(0,.73*s,-.14),Vector3(0,1.22*s,-.14),
			Vector3(0,1.65*s,.29),BOW_TIP*Vector3(1,s,1)]
		_carve(half,[.13,.222,.154,.096,.06],HORN,1.,Vector3.FORWARD)
		_carve([half[1],half[2]+Vector3.FORWARD*.32,half[3]+Vector3.FORWARD*.62],[.15,.095,.006],BAND)
		_line([half[0]+Vector3.FORWARD*.135, half[1]+Vector3.FORWARD*.22,
			half[2]+Vector3.FORWARD*.15,half[3]+Vector3.FORWARD*.09,half[4]],.032,FIRE)
		for k in [-1.,1.]:
			_sigil(half[1]+Vector3(0,0,k*.207),.14,.26,.033)

func string_mesh() -> ArrayMesh:
	_rod(Vector3.ZERO,Vector3.UP,.014,FIRE)
	return finish()

func arrow_mesh() -> ArrayMesh:
	_rod(Vector3.BACK*.13,Vector3.FORWARD*2.13,.038,FIRE)
	_carve([Vector3.FORWARD*1.98,Vector3.FORWARD*2.07,Vector3.FORWARD*2.61],[.06,.206,.006],BAND,.58)
	_carve([Vector3.BACK*.16,Vector3.ZERO,Vector3.FORWARD*.31],[.12,.13,.035],PLATE,.52)
	return finish()
