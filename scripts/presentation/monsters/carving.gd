extends RefCounted
## One draw per moving part. Vertex R selects steel value, G inner fire,
## B ivory. Alpha encodes the engraving strip, never transparency.
const DARK := Color(.16, 0, 0, 0)
const SLATE := Color(.58, 0, 0, .25)
const RIDGE := Color(.88, 0, 0, .25)
const PLATE := Color(.76, 0, 0, .5)
const HORN := Color(.64, 0, 0, .75)
const BAND := Color(.86, 0, 0, 1)
const BONE := Color(.8, 0, 1, 0)
const FIRE := Color(.3, 1, 0, 0)
const HIDE := Color(.22, 0, 0, .08)
const IRIS := Color(.12, 1, 0, .04)
const SEAM := Color(.36, .34, 0, 0)
const SIDES := 10

var _surface := SurfaceTool.new()

func _init() -> void:
	_surface.begin(Mesh.PRIMITIVE_TRIANGLES)

func finish() -> ArrayMesh:
	_surface.index()
	return _surface.commit()

func _vertex(pos: Vector3, normal: Vector3, uv: Vector2) -> void:
	_surface.set_normal(normal)
	_surface.set_uv(uv)
	_surface.add_vertex(pos)

## Around the circumference U wraps once, with duplicate seam vertices.
## V measures distance along the spine so long and short sections match.
## Parallel transport keeps markings aligned around bends in a horn.
func _carve(path: Array, widths: Array, pigment: Color, depth := 1., axis := Vector3.RIGHT) -> void:
	var distances := PackedFloat32Array([0.])
	for i in range(1, path.size()):
		distances.append(distances[i-1] + path[i].distance_to(path[i-1]))
	var previous := PackedVector3Array()
	var normals := PackedVector3Array()
	var v0 := 0.
	_surface.set_color(pigment)
	for i in path.size():
		var p: Vector3 = path[i]
		var lo := maxi(i-1, 0)
		var hi := mini(i+1, path.size()-1)
		var tangent: Vector3 = (path[hi] - path[lo]).normalized()
		if absf(axis.dot(tangent)) > .995:
			axis = Vector3.UP if absf(tangent.y) < .9 else Vector3.FORWARD
		axis = axis.slide(tangent).normalized()
		var lateral := tangent.cross(axis)
		var slope: float = (widths[hi]-widths[lo])/(distances[hi]-distances[lo])
		var ring := PackedVector3Array()
		var radial := PackedVector3Array()
		var v1 := distances[i] / distances[-1]
		for j in SIDES:
			var angle := TAU * j / SIDES
			var x := axis * cos(angle)
			var y := lateral * sin(angle)
			ring.append(p + (x + y * depth) * widths[i])
			radial.append((x + y / depth - tangent * slope).normalized())
		for j in SIDES:
			var k := (j+1) % SIDES
			var u := float(j) / SIDES
			var next := float(j+1) / SIDES
			if i > 0:
				_vertex(previous[j], normals[j], Vector2(u, v0))
				_vertex(ring[j], radial[j], Vector2(u, v1))
				_vertex(previous[k], normals[k], Vector2(next, v0))
				_vertex(previous[k], normals[k], Vector2(next, v0))
				_vertex(ring[j], radial[j], Vector2(u, v1))
				_vertex(ring[k], radial[k], Vector2(next, v1))
			if i == 0 or i == path.size()-1:
				var n := -tangent if i == 0 else tangent
				_vertex(p, n, Vector2((u+next)*.5, .012 if i==0 else .988))
				_vertex(ring[j if i==0 else k], n, Vector2(u, v1))
				_vertex(ring[k if i==0 else j], n, Vector2(next, v1))
		v0 = v1
		previous = ring
		normals = radial

func _eye(center: Vector3, span: Vector3, width: float) -> void:
	_carve([center-span, center-span*.28, center+span*.32, center+span],
		[.008, width, width*.83, .006], FIRE, .68, Vector3.UP)

# Recess the lens inside a black socket. UVs follow the face plane,
# so the pupil stays vertical even under the slant of the brow.
func _socket(s: float, oracle := false) -> void:
	var center := Vector3(.47*s,-.012,-.978)
	var span := Vector3(.327*s,.143,.163)
	var up := Vector3(0,.122,0)
	if oracle:
		center = Vector3(0,.45,-.934)
		span = Vector3(.108,0,0)
		up = Vector3(0,.25,.135)
	var normal := up.cross(span).normalized()*s
	var top := []
	var bottom := []
	var rim := []
	for j in 13:
		var x := j/6.-1.
		var width := 1.-x*x
		var point := center+span*x+normal*.037*width
		top.append(point+up*width*.85)
		bottom.append(point-up*width)
		rim.append(.016+.045*width)
	_carve(top,rim,DARK,1.42,Vector3.UP)
	_carve(bottom,rim.map(func(r): return r*.6),DARK,1.3,Vector3.UP)
	_surface.set_color(IRIS)
	for j in 12:
		for k in 6:
			for corner: Vector2 in [Vector2.ZERO,Vector2.RIGHT,Vector2.DOWN,Vector2.DOWN,Vector2.RIGHT,Vector2.ONE]:
				var x := (j+corner.x)/6.-1.
				var y := ((k+corner.y)/3.-1.)*s
				var width := 1.-x*x
				var at := span*x+up*y*width
				var dome := normal*.094*width*(1.-.6*y*y)
				var uv := Vector2(x,at.y/up.y)*.5+Vector2.ONE*.5
				_vertex(center+at+dome,(normal+at*1.8).normalized(),uv)

func skull(id: StringName) -> ArrayMesh:
	_carve([Vector3(0,-.55,-.32), Vector3(0,-.26,-.17), Vector3.ZERO,
		Vector3(0,.39,.09), Vector3(0,.68,.18), Vector3(0,.78,.26)],
		[.39,.76,.95,.89,.54,.12], DARK, .92)
	# Tapered nasal bridge and the split, ember-lit seal.
	_carve([Vector3(0,-.52,-1.23), Vector3(0,-.31,-1.18), Vector3(0,.1,-.84),
		Vector3(0,.51,-.61), Vector3(0,.97,.04)], [.09,.26,.18,.27,.02], SLATE, .74)
	for s: float in [-1.,1.]:
		_carve([Vector3(s*.05,.05,-1), Vector3(s*.46,.26,-.79), Vector3(s*.85,.5,-.51),
			Vector3(s*1.14,.91,.2)], [.07,.21,.18,.008], RIDGE, .87, Vector3.UP)
		_carve([Vector3(s*.21,-.37,-1.11),Vector3(s*.6,-.26,-.77),Vector3(s*.91,-.08,-.34),
			Vector3(s*1.25,.25,.5)], [.18,.24,.21,.006], SLATE, .81, Vector3.UP)
		_socket(s)
		_carve([Vector3(s*.37,-.42,-1.17),Vector3(s*.4,-.66,-1.21),
			Vector3(s*.33,-1.38 if id == &"bengal_huntress" else -.98,-1.02)],
			[.122,.086,.004], BONE)
		for j in 3:
			var tip := Vector3(s*(.055+j*.089),-.49,-1.28+.07*j)
			_carve([tip,tip+Vector3(0,-.13-.032*j,.027)], [.051,.003], BONE)
		_carve([Vector3(0,.14,-1.02), Vector3(s*.135,.43,-.86), Vector3(0,.78,-.45)],
			[.009,.033,.01], SEAM)
	if id == &"veiled_oracle":
		_socket(1.,true)
	return finish()

func mandible() -> ArrayMesh:
	_carve([Vector3(0,-.22,.19),Vector3(0,-.54,-.58),Vector3(0,-.68,-1.06),
		Vector3(0,-.68,-1.26)], [.51,.57,.37,.11], DARK, .51)
	for s: float in [-1.,1.]:
		_carve([Vector3(s*.18,-.71,-1.17),Vector3(s*.48,-.64,-.83),
			Vector3(s*.76,-.28,-.35),Vector3(s*1.03,-.05,.16)],
			[.095,.148,.12,.005], RIDGE)
		for j in 4:
			var base := Vector3(s*(.11+j*.133),-.62,-1.14+.112*j)
			_carve([base,base+Vector3(s*.03,.168+j*.033,-.035)], [.065,.005], BONE)
	return finish()

## Right side only. The opposite side is mirrored on the instance.
func crown(id: StringName) -> ArrayMesh:
	match id:
		&"great_one":
			var coil := [Vector3(.51,.53,.06)]
			var widths := [.32]
			for j in 19:
				var u := float(j)/18.
				var a := u*5.45-.83
				var r := .99-.59*u
				coil.append(Vector3(1.09+r*sin(a),.31+r*cos(a),.24-u*.86))
				widths.append(.39*pow(1.-u,.74)+.007)
			_carve(coil,widths,HORN,1.,Vector3.FORWARD)
			for j in range(4,16,2):
				var d: Vector3 = (coil[j+1]-coil[j-1]).normalized()*.035
				_carve([coil[j]-d,coil[j]+d], [widths[j]+.032,widths[j]+.023], BAND,1.,Vector3.FORWARD)
		&"veiled_oracle":
			_carve([Vector3(.47,.19,0),Vector3(.88,.77,.1),Vector3(1.05,1.52,.38),
				Vector3(.73,2.13,.53),Vector3(.12,2.55,.56)], [.33,.32,.23,.118,.007], HORN,.59)
			for j in 3:
				var p := Vector3(.73,.38+.39*j,.26)
				_carve([p,p+Vector3(.61,.44,.25),p+Vector3(1.06-.18*j,1.16,.5)],
					[.21,.153,.006],HORN,.45)
			_eye(Vector3(.883,1.17,.055),Vector3(.054,.31,.095),.08)
		&"briar_regent":
			var fork := Vector3(1.39,1.23,.31)
			_carve([Vector3(.44,.24,0),Vector3(.79,.88,.04),fork,Vector3(1.59,1.86,.52),
				Vector3(1.48,2.46,.69)], [.34,.249,.174,.098,.006], HORN)
			_carve([fork,Vector3(2.,1.45,.04),Vector3(2.42,2.01,-.16)], [.16,.096,.006], HORN)
			_carve([Vector3(.79,.83,.04),Vector3(.66,1.53,-.18),Vector3(.26,1.95,-.35)], [.16,.096,.006], HORN)
			_carve([Vector3(1.57,1.78,.5),Vector3(1.91,2.21,.82)], [.115,.005], BONE)
			_carve([Vector3(1.96,1.46,.04),Vector3(2.46,1.34,.04)], [.09,.005], BONE)
		&"bengal_huntress":
			for j in 3:
				var p := Vector3(.57,.48-.36*j,-.32)
				_carve([p,p+Vector3(.43,.34,.72),p+Vector3(.65,.69,1.59),
					p+Vector3(.76,.89,2.93-.36*j)], [.21,.37,.208,.007], HORN,.53,Vector3.UP)
				_carve([p+Vector3(.15,.06,-.02),p+Vector3(.59,.38,.53),p+Vector3(.77,.74,1.5)],
					[.012,.055,.006], SEAM)
		&"lunar_guardian":
			var arc := []
			var widths := []
			for j in 17:
				var a := j*PI/19.
				arc.append(Vector3(1.44*sin(a),1.49-1.42*cos(a),.41+.28*sin(a)))
				widths.append(.016+.37*pow(1.-j/16.,.7))
			_carve(arc,widths,HORN,.61,Vector3.RIGHT)
			for j in 4:
				var p: Vector3 = arc[3+j*2]
				_carve([p,p+Vector3(.68,.21+j*.14,.38)], [.151,.007], HORN)
	return finish()

func torso(id: StringName) -> ArrayMesh:
	# A hollow rib cage tapering into an armoured waist. The central
	# vertical seal is the last thing visible when the breastplate opens.
	_carve([Vector3(0,-.27,0),Vector3.ZERO,Vector3(0,.51,0),Vector3(0,1.19,0),
		Vector3(0,1.53,0),Vector3(0,1.84,0),Vector3(0,2.1,-.18)],
		[.46,.65,.53,1.05,1.06,.49,.35], HIDE,.68)
	for s: float in [-1.,1.]:
		for i in 4:
			var y := 1.53-.26*i
			var w := 1.-i*.13
			var start := Vector3(.1*s,y-.24,-.68*w)
			var mid := Vector3(.56*w*s,y,-.55*w)
			var end := Vector3(.98*w*s,y+.04,.08)
			_carve([start,mid,end,Vector3(.32*s,y-.17,.59*w)],
				[.052,.17,.13,.06], RIDGE if i==0 else SLATE,1.,Vector3.UP)
			_carve([start+Vector3.DOWN*.06,mid+Vector3(0,-.13,-.07),end],
				[.01,.036,.006],SEAM)
		# Tattered hip guards.
		for j in 3:
			var p := Vector3(s*.47,.2,.39*(j-1))
			var drop := 1.48 if id in [&"veiled_oracle",&"lunar_guardian"] else .86
			_carve([p,p+Vector3(s*.22,-.43,.08),p+Vector3(s*.42,-drop-.14*j,.24)],
				[.21,.28,.012],PLATE,.53,Vector3.BACK)
	_eye(Vector3(0,1.14,-.738),Vector3(0,.37,-.048),.12)
	for j in 4:
		var p := Vector3(0,1.62-j*.37,.39)
		_carve([p,p+Vector3(0,.07,.29),p+Vector3(0,.36,.63)],
			[.22,.19,.008],RIDGE)
	return finish()

func pauldron(id: StringName) -> ArrayMesh:
	_carve([Vector3(0,-.44,0),Vector3(.09,.02,0),Vector3(0,.36,0),Vector3(-.14,.55,0)],
		[.39,.68,.54,.22],PLATE)
	for j in 3:
		var root := Vector3(.13,.21,(j-1)*.39)
		var spike := Vector3(.83,.82,.22+j*.18)
		match id:
			&"great_one": spike = Vector3(.61,.96,.29+j*.28)
			&"veiled_oracle": spike = Vector3(.64,1.23,.47+j*.21)
			&"briar_regent": spike = Vector3(1.13,.63+j*.27,.21+j*.24)
			&"bengal_huntress": spike = Vector3(.62,.42,1.06+j*.19)
			&"lunar_guardian": spike = Vector3(.93,.75,.49+j*.21)
		_carve([root,root+spike*.53,root+spike], [.29,.2,.006], HORN,.66)
	_carve([Vector3(-.44,.03,-.39), Vector3(.09,-.19,-.62), Vector3(.61,.03,-.3)],
		[.012,.051,.007],SEAM)
	return finish()

## Limb coordinates run from the proximal joint down to the next joint
## at -1. Only the long axis is fitted to the solved endpoints.
func limb(radius: float, lower: bool) -> ArrayMesh:
	_carve([Vector3(0,.13,0),Vector3(0,-.19,0),Vector3(0,-.66,0),Vector3(0,-1.06,0)],
		[radius*.7,radius,radius*.81,radius*.59], HIDE)
	if lower:
		_carve([Vector3(0,.04,0),Vector3(0,-.22,-.02),Vector3(0,-.81,0),Vector3(0,-.94,0)],
			[radius,radius*1.27,radius*.83,radius*.88], PLATE)
		_carve([Vector3(0,-.19,-radius),Vector3(0,-.36,-radius*1.28),Vector3(0,-.91,-radius*.82)],
			[.077,.095,.011],RIDGE)
		for j in 2:
			var p := Vector3(radius*.69,-.19-j*.32,.04)
			_carve([p,p+Vector3(radius*.6,.08,.08),p+Vector3(radius*1.13,.47,.23)],
				[.17,.142,.006],HORN)
	return finish()

func talons(foot: bool) -> ArrayMesh:
	if foot:
		_carve([Vector3(0,-.08,.24),Vector3(0,0,0),Vector3(0,-.044,-.39),Vector3(0,-.1,-.54)],
			[.21,.32,.38,.28],SLATE,.65)
		for j in 3:
			var p := Vector3(.23*(j-1),-.09,-.4)
			_carve([p,p+Vector3(0,.01,-.21),p+Vector3(.056*(j-1),-.171,-.48)],
				[.13,.119,.006],BONE)
	else:
		_carve([Vector3(0,.11,0),Vector3(.024,-.21,-.062),Vector3(0,-.37,-.12)],
			[.24,.32,.24],SLATE,.76,Vector3.BACK)
		for j in 4:
			var p := Vector3(.05,-.27,-.46+.195*j)
			var tip := Vector3(-.21,-.59+.097*absf(j-1.5),-.13)
			_carve([p,p+Vector3(.034,-.24,-.09),p+tip], [.105,.079,.005],BONE)
		_carve([Vector3(0,-.12,-.14),Vector3(-.26,-.22,-.43),Vector3(-.31,-.42,-.49)],
			[.17,.1,.008],RIDGE)
	return finish()
