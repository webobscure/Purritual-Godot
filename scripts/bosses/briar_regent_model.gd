extends "res://scripts/great_one/boss_model.gd"
## The Briar Regent: all vertices are authored here in metres. -Z is forward.
## Static facets are baked together by joint, not instantiated hair by hair.
## No attack logic, hit area, motion authority, or external assets in this model.
const SHADOW := preload("res://scripts/presentation/blob_shadow.gd")
const FUR_LAYER := 1 << 11
const Anatomy := preload("res://scripts/bosses/feline_surface.gd")
const CHAR := Color("#36343a")
const SMOKE := Color("#56535b")
const SLATE := Color("#73717b")
const SILVER := Color("#b0a9a0")
const ASH := Color("#c9bfb0")
const UMBER := Color("#58463f")
const BRASS := Color("#aa7845")
const GOLD := Color("#d9ab70")
const DARK := Color("#201f29")
const EAR := Color("#926d63")
const EYE := Color("#d6a559")


class Carve:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	# Exact old generated reference triangles retained only for unchanged
	# clearance. Visible surface uses original continuous anatomy normals.
	var visible := Anatomy.new()
	var _legacy_only := false

	func tri(a: Vector3, b: Vector3, d: Vector3, inside: Vector3, ink: Color) -> void:
		var normal := (b - a).cross(d - a)
		if normal.length_squared() < 0.000000000001:
			return
		normal = normal.normalized()
		if normal.dot((a + b + d) / 3.0 - inside) < 0.0:
			var swap := b
			b = d
			d = swap
			normal = -normal
		# Godot's front face is clockwise; the explicit normal remains outward.
		v.append(a); v.append(d); v.append(b)
		if not _legacy_only:visible.facet(a,b,d,inside,ink)
		var linear := ink.srgb_to_linear()
		for _i in 3:
			n.append(normal); c.append(linear)

	func quad(a: Vector3, b: Vector3, d: Vector3, e: Vector3, inside: Vector3, ink: Color) -> void:
		tri(a, b, d, inside, ink); tri(a, d, e, inside, ink)

	## A series of elliptical sections normal to the spine, with two closed caps.
	func sweep(points: Array, widths: Array, depths: Array, inks: Array,
			segs: int = 8, side: Vector3 = Vector3.RIGHT) -> void:
		_legacy_only=true
		var rings: Array = []
		for i in points.size():
			var centre: Vector3 = points[i]
			var axis: Vector3 = (Vector3(points[mini(points.size()-1, i+1)]) - Vector3(points[maxi(0, i-1)])).normalized()
			var across := (side - axis * axis.dot(side)).normalized()
			if across.length_squared() < 0.5:
				across = (Vector3.UP - axis * axis.y).normalized()
			var other := axis.cross(across)
			var ring := PackedVector3Array()
			for j in segs:
				var ang := TAU * float(j) / segs
				ring.append(centre + cos(ang)*float(widths[i])*across + sin(ang)*float(depths[i])*other)
			rings.append(ring)
		for i in points.size()-1:
			var inside: Vector3 = (Vector3(points[i]) + Vector3(points[i+1])) * 0.5
			for j in segs:
				var k := (j+1) % segs
				quad(rings[i][j], rings[i][k], rings[i+1][k], rings[i+1][j], inside, inks[mini(i, inks.size()-1)])
		var last := points.size()-1
		for j in segs:
			var k := (j+1) % segs
			tri(points[0], rings[0][j], rings[0][k], points[1], inks[0])
			tri(points[last], rings[last][k], rings[last][j], points[last-1], inks[-1])
		_legacy_only=false
		# Preserve actual section envelope; original anatomy sweeps have
		# smooth normal transitions and restrained pigment variation. Keep
		# old cross-section sample count to preserve exact floor/clearance.
		visible.sweep(points,widths,depths,inks,segs,side,.60)

	## A closed, folded, pointed lock. Broad root, light-catching ridge, dark back.
	func lock(a: Vector3, b: Vector3, tip: Vector3, ridge: Vector3, ink: Color, fur:=false) -> void:
		_legacy_only=fur
		var back := (a+b+tip)/3.0 - (ridge - (a+b)*0.5)*0.11
		var inside := (a+b+tip+ridge+back)*0.2
		tri(a,b,ridge,inside,ink.lightened(0.06)); tri(a,ridge,tip,inside,ink)
		tri(ridge,b,tip,inside,ink.darkened(0.09)); tri(b,a,back,inside,ink)
		tri(a,tip,back,inside,ink.darkened(0.14)); tri(tip,b,back,inside,ink.darkened(0.12))
		_legacy_only=false
		if fur:
			# Folded original lock volumes are round, shallow overlapping tuft
			# shapes instead of angular plates. Keep longhair and coat contrast.
			var root:Vector3=(a+b)*.5
			var mid:=root.lerp(tip,.36).lerp(ridge,.18)
			var tail:=root.lerp(tip,.74 if root.distance_to(tip)>.82 else .60)
			var width:=a.distance_to(b)*.5
			var d:=maxf(.032,(ridge-root).length()*.23)
			visible.sweep([root,mid,tail],[width*.68,width*.60,width*.14],[d*.64,d*.88,d*.22],[ink.darkened(.04),ink,ink.lightened(.025)],6,(b-a).normalized(),.40)

	func bake() -> ArrayMesh:
		return visible.mesh()



var _rig: Node3D
var _head: Node3D
const STRIDE_M := 1.48
var _legs: Array[Node3D] = []
var _hip_heights: Array[float] = []
var _tail: Array[Node3D] = []
var _paw: Node3D
var _fur: StandardMaterial3D
var _bronze: StandardMaterial3D
var _eyes: StandardMaterial3D
var _spheres: Array = []
var _supports: Array = []
var _state := STATE_IDLE
var _age := 0.0
var _duration := 1.0
var _flash := 0.0
var _fall_floor := 0.0
var _phase := Color("#ffc368")


func _ready() -> void:
	_fur = _mat(0.9)
	_bronze = _mat(0.52); _bronze.metallic = 0.25
	_eyes = _mat(0.36); _eyes.emission_enabled = true
	_rig = _joint(self, "RegentRig", Vector3.ZERO)
	_head = _joint(_rig, "HeadJoint", Vector3(0,2.95,-1.30))
	_make_coat(); _make_face(); _make_legs(); _make_tail()
	_prepare_sternal_articulation()
	_paw = _joint(_legs[1], "PawTip", Vector3(0,-1.72,-0.44))
	var shadow := SHADOW.create(2.48,0.64)
	add_child(shadow); shadow.position = Vector3(0,0.09,0.11)
	var key := OmniLight3D.new()
	key.name = "RuffKey"; key.position = Vector3(-2.2,5.1,-3.3)
	key.omni_range = 10.0; key.light_energy = 4.25; key.light_color = Color("#f0e2d7")
	key.light_cull_mask = FUR_LAYER; key.shadow_enabled = false; add_child(key)
	set_phase_aura(_phase)


static func _mat(rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.roughness = rough; m.vertex_color_use_as_albedo = true; m.vertex_color_is_srgb = false
	return m


static func _joint(parent: Node3D, label: String, at: Vector3) -> Node3D:
	var j := Node3D.new()
	j.name = label; j.position = at; parent.add_child(j)
	return j


## Determine conservative clearance volumes from the mesh itself. Split long parts
## by their principal extent so the victory kitten isn't excluded by one giant sphere.
const NaturalBreedSkin = preload("res://scripts/bosses/natural_breed_skin.gd")

func _retain(parent: Node3D, label: String, art: Carve, mat: StandardMaterial3D, divisions: int = 1) -> void:
	var m := MeshInstance3D.new()
	m.name = label; m.mesh = art.bake(); m.material_override = mat; m.layers = FUR_LAYER
	parent.add_child(m)
	var reference_mesh := m.mesh
	m.mesh = NaturalBreedSkin.mesh_for("regent", parent.name, label, m.mesh)
	if mat == _fur: NaturalBreedSkin.apply_coat(mat, m.mesh)
	var seen := {}
	for p in art.v:
		seen[p] = true
	var points := PackedVector3Array(seen.keys())
	# Victory exclusion retains exact old envelope and partitions regardless
	# of visual refinement. Keep the original reference contact for gameplay;
	# production mesh tests independently measure the new visible contact.
	var reference_points:PackedVector3Array=reference_mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var actual:Dictionary={}
	for p in reference_points:actual[p]=true
	_supports.append([m,PackedVector3Array(actual.keys())])
	var box:=AABB(points[0],Vector3.ZERO)
	for p in points:box=box.expand(p)
	var axis := box.size.max_axis_index()
	var buckets: Array = []
	for i in divisions:
		buckets.append(PackedVector3Array())
	for p in points:
		var bucket := clampi(int((p[axis] - box.position[axis]) / maxf(box.size[axis], 0.001) * divisions), 0, divisions-1)
		buckets[bucket].append(p)
	for vs: PackedVector3Array in buckets:
		if vs.is_empty(): continue
		var bounds := AABB(vs[0], Vector3.ZERO)
		for p in vs: bounds = bounds.expand(p)
		var mid := bounds.get_center(); var r := 0.0
		for p in vs: r = maxf(r, mid.distance_to(p))
		_spheres.append([m, mid, r+0.006])


func _make_coat() -> void:
	var trunk := Carve.new()
	trunk.sweep([Vector3(0,2.12,-1.37),Vector3(0,2.16,-1.04),Vector3(0,2.12,-0.62),
			Vector3(0,2.04,-0.10),Vector3(0,1.98,0.46),Vector3(0,1.98,0.98),
			Vector3(0,1.98,1.43),Vector3(0,1.96,1.75)],
			[0.43,0.82,1.01,0.97,0.78,0.91,0.75,0.33],[0.59,0.88,0.99,0.87,0.70,0.80,0.63,0.38],
			[SMOKE,SLATE,SLATE,SMOKE,SMOKE,SLATE,CHAR],10)
	for side: float in [-1.0,1.0]:
		for i in 7:
			var z := -0.65 + 0.29*i
			var x := 0.87 if i < 4 else 0.79
			var top := Vector3(side*x,2.42+0.06*cos(i),z)
			trunk.lock(top,top+Vector3(side*0.06,0.15,0.38),
					Vector3(side*(x+0.14),1.63+0.09*sin(2.0*i),z+0.53),
					top+Vector3(side*0.18,-0.10,0.20),[SMOKE,SLATE,SMOKE][i%3],true)
	_retain(_rig,"SmoketabbyBody",trunk,_fur,3)
	var ruff := Carve.new()
	ruff.sweep([Vector3(0,2.02,-0.97),Vector3(0,2.40,-1.10),Vector3(0,2.77,-1.21),
			Vector3(0,3.04,-1.24)],[0.64,1.01,0.89,0.59],[0.60,0.76,0.67,0.52],[CHAR,SLATE,SILVER],10)
	# Curved lower ruff: dark outer mantle and shorter, lighter inset bib.
	for row in 2:
		var count := 13 if row == 0 else 11
		for i in count:
			var a := lerpf(-2.32,2.32,float(i)/float(count-1))
			var out := Vector3(sin(a),0,-cos(a))
			var tanv := Vector3(cos(a),0,sin(a)); var frontal := maxf(cos(a),0.0)
			var radius := 0.70+0.09*row
			var root := Vector3(0,2.83+0.12*row,-1.11) + out*radius
			var width := 0.26 if row == 0 else 0.20
			var length := (1.01+0.41*frontal) if row == 0 else (0.61+0.41*frontal)
			var tip := root + out*(0.43+0.07*row) + Vector3(0,-length+0.09*cos(i*2.7),0.14)
			var base: Color = [SLATE,SMOKE,SILVER,SLATE][i%4] if row == 0 else [SILVER,ASH,SLATE][i%3]
			ruff.lock(root-tanv*width, root+tanv*width,tip,root+out*0.25+Vector3.DOWN*0.28,base,true)
	_retain(_rig,"TwoTierWinterRuff",ruff,_fur,2)


func _make_face() -> void:
	var skull := Carve.new()
	# Short, broad cheek-to-cheek skull, steep bridge, flat-bottomed square muzzle.
	skull.sweep([Vector3(0,0.12,0.37),Vector3(0,0.12,0.11),Vector3(0,0.10,-0.27),
			Vector3(0,0.10,-0.54),Vector3(0,0.04,-0.72)],
			[0.49,0.71,0.74,0.60,0.33],[0.44,0.62,0.58,0.45,0.28],[SMOKE,SLATE,SLATE,SMOKE],10)
	skull.sweep([Vector3(0,-0.11,-0.48),Vector3(0,-0.22,-0.68),Vector3(0,-0.23,-0.88)],
			[0.46,0.43,0.30],[0.21,0.20,0.11],[SMOKE,SILVER],8)
	var mask := Carve.new()
	var eyes := Carve.new()
	var crest := Carve.new()
	for side: float in [-1.0,1.0]:
		var root := Vector3(side*0.49,0.06,-0.22)
		for j in 3:
			var at := root + Vector3(0,0.12*j,-0.08*j)
			skull.lock(at+Vector3(0,0.18,0.03), at+Vector3(0,-0.12,-0.12),
					at+Vector3(side*(0.43-0.04*j),-0.48+0.07*j,0.28),
					at+Vector3(side*0.22,-0.08,0),[SILVER,SLATE,ASH][j],true)
		# Ear shell, warm inset well forward of shell, black lynx-tip extending
		# from the outside edge rather than a pair of solid symmetrical horns.
		var inner := Vector3(side*0.23,0.48,-0.25)
		var outer := Vector3(side*0.78,0.38,0.04)
		var peak := Vector3(side*0.82,1.10,0.02)
		skull.lock(inner, outer, peak, Vector3(side*0.58,0.62,-0.30), CHAR)
		skull.lock(inner+Vector3(side*0.08,0.06,-0.09), Vector3(side*0.72,0.51,-0.19),
				Vector3(side*0.78,0.96,-0.075),Vector3(side*0.55,0.60,-0.36),EAR)
		for j in 3:
			var e := peak+Vector3(side*(0.014*j),-0.15,0.045*j)
			skull.lock(e-Vector3(side*0.06,0.04,0.02),e+Vector3(side*0.03,0.03,0.08),
					Vector3(side*(0.85+0.052*j),1.49-j*0.09,0.07+0.12*j),
					e+Vector3(side*0.01,0.08,-0.016),[DARK,CHAR,SMOKE][j])
		# Each eye is a convex lens in front of the skull, framed in dark fur.
		# Face normal is forward, slightly upward and toward its cheek.
		var eye := Vector3(side*0.36,0.18,-0.757)
		var axis := Vector3(side*0.92,0.17,0.33).normalized()
		var up := Vector3(0,1,0)
		var front := Vector3(side*0.30,0.10,-0.95).normalized()
		_lens(skull,eye,axis,up,front,0.298,0.132,DARK)
		_lens(eyes,eye+front*0.044,axis,up,front,0.235,0.079,EYE)
		_lens(mask,eye+front*0.092,axis,up,front,0.025,0.062,DARK,0.012)
		_lens(mask,eye+front*0.110+axis*0.038+up*0.024,axis,up,front,0.017,0.014,ASH,0.008)
		var brow := eye+up*0.14
		skull.lock(brow-axis*0.22,brow+axis*0.26+up*0.06,
				brow+axis*0.45+up*0.13+Vector3.BACK*0.16,
				brow+front*0.025+up*0.08,SLATE,true)
		skull.sweep([Vector3(side*0.20,-0.06,-0.67),Vector3(side*0.24,-0.09,-0.84),
				Vector3(side*0.21,-0.08,-0.98)],[0.20,0.23,0.15],[0.16,0.15,0.09],[SILVER,ASH],8)
		for j in 3:
			var a := Vector3(side*(0.21+0.045*j),-0.11+0.035*j,-0.976+0.01*j)
			mask.lock(a,a+Vector3(side*0.04,0.03,0),a+Vector3(side*0.025,-0.015,-0.006),
					a+Vector3(side*0.016,0.004,-0.012),UMBER)
			# Short graphite whiskers read as a fan, not long antlers.
			var w := Vector3(side*0.36,-0.08-0.045*j,-0.84)
			mask.sweep([w,w+Vector3(side*0.21,0.010-0.024*j,-0.02),
					w+Vector3(side*(0.49-0.06*j),0.07-0.060*j,0.03+0.07*j)],
					[0.016,0.012,0.004],[0.014,0.010,0.004],[SMOKE,SILVER],4,Vector3.UP)
		# A broken silhouette of crooked bronze branches; eye and ear remain distinct.
		var base := Vector3(side*0.50,0.62,0.01)
		crest.sweep([base,Vector3(side*0.58,0.84,0.08),Vector3(side*0.53,1.04,0.13),
				Vector3(side*0.62,1.14,0.18)],[0.065,0.054,0.028,0.009],[0.068,0.047,0.024,0.008],[UMBER,BRASS,GOLD],5)
		crest.sweep([Vector3(side*0.56,0.85,0.085),Vector3(side*0.72,0.91,0.13),
				Vector3(side*0.76,1.03,0.16)],[0.036,0.026,0.009],[0.033,0.024,0.007],[BRASS,BRASS],5)
		crest.sweep([Vector3(side*0.23,0.65,-0.25),Vector3(side*0.27,0.83,-0.23),
				Vector3(side*0.20,0.96,-0.22)],[0.048,0.032,0.008],[0.045,0.027,0.008],[UMBER,GOLD],5)
	# Feline black triangular nose; split mouth and pale chin below.
	mask.lock(Vector3(-0.15,-0.008,-0.998),Vector3(0.15,-0.008,-0.998),
			Vector3(0,-0.13,-1.03),Vector3(0,0.025,-1.044),DARK)
	mask.sweep([Vector3(0,-0.12,-1.022),Vector3(0,-0.20,-0.987),Vector3(0,-0.22,-0.956)],
			[0.017,0.014,0.005],[0.018,0.012,0.004],[DARK,CHAR],5)
	var band: Array = []; var w: Array = []; var palette: Array = []
	for k in 13:
		var a := TAU*k/12.0
		band.append(Vector3(0.54*cos(a),0.615+0.035*cos(2*a),-0.025+0.30*sin(a)))
		w.append(0.057); palette.append(BRASS if k%4==0 else UMBER)
	crest.sweep(band,w,w,palette,6,Vector3.UP)
	_retain(_head,"LynxEarsAndMask",skull,_fur,2)
	_retain(_head,"SmokeWhiskersAndPupils",mask,_fur)
	_retain(_head,"AmberEyes",eyes,_eyes)
	_retain(_head,"BriarCoronet",crest,_bronze)


static func _lens(carve: Carve, centre: Vector3, axis: Vector3, up: Vector3, front: Vector3,
		w: float, h: float, ink: Color, depth: float = 0.035) -> void:
	var rim := [centre-axis*w,centre-axis*w*0.31+up*h,centre+axis*w*0.42+up*h*0.91,
			centre+axis*w,centre+axis*w*0.32-up*h*0.86,centre-axis*w*0.29-up*h*0.80]
	for i in rim.size():
		carve.tri(rim[i],rim[(i+1)%rim.size()],centre+front*depth,centre-front*0.01,ink)


func _make_legs() -> void:
	for i in 4:
		var front := i < 2; var side := -1.0 if i%2 == 0 else 1.0
		var joint := _joint(_rig,["FrontLeft","FrontRight","BackLeft","BackRight"][i],
				Vector3(side*(0.61 if front else 0.65),1.97,-0.86 if front else 0.98))
		_legs.append(joint)
		_hip_heights.append(joint.position.y)
		var leg := Carve.new()
		if front:
			leg.sweep([Vector3(0,0.41,0.12),Vector3(0,0.0,0),Vector3(side*0.06,-0.50,0.13),
					Vector3(side*0.07,-1.00,0.09),Vector3(side*0.09,-1.54,-0.045)],
					[0.26,0.38,0.30,0.19,0.18],[0.32,0.40,0.36,0.21,0.19],[SLATE,SMOKE,SLATE,CHAR],8)
		else:
			leg.sweep([Vector3(0,0.39,-0.02),Vector3(0,0.01,0.01),Vector3(side*0.08,-0.52,-0.32),
					Vector3(side*0.09,-1.07,0.20),Vector3(side*0.09,-1.56,0.10)],
					[0.30,0.42,0.31,0.19,0.16],[0.42,0.48,0.29,0.23,0.19],[SLATE,SMOKE,SLATE,CHAR],8)
		var tz := -0.07 if front else 0.065
		var px := side*0.09
		leg.sweep([Vector3(px,-1.42,tz+0.08),Vector3(px,-1.62,tz),
				Vector3(px,-1.77,tz-0.06),Vector3(px,-1.87,tz-0.18)],
				[0.16,0.25,0.31,0.30],[0.17,0.23,0.27,0.16],[SMOKE,SLATE,SILVER],8)
		for j in 3:
			var offset := 0.19*(j-1)
			var toe := Vector3(px+offset,-1.79,tz-0.22-0.035*(j%2))
			leg.sweep([toe+Vector3(0,0,0.09),toe, toe+Vector3(0,-0.023,-0.17)],
					[0.115,0.126,0.084],[0.12,0.137,0.075],[SILVER,ASH],6)
			var claw := toe+Vector3(0,-0.02,-0.18)
			leg.lock(claw+Vector3(-0.032,0.015,0),claw+Vector3(0.032,0.015,0),
					claw+Vector3(0,-0.08,-0.09),claw+Vector3(0,0.03,-0.022),CHAR)
		for j in 3:
			var at := Vector3(side*(0.23-0.02*j),-0.04-0.15*j,0.07)
			leg.lock(at+Vector3(0,0.06,-0.16),at+Vector3(0,0.10,0.17),
					at+Vector3(side*0.085,-0.39,0.19),at+Vector3(side*0.09,-0.11,0), [SMOKE,SLATE,CHAR][j],true)
		_retain(joint,"Snowshoe",leg,_fur,2)


func _make_tail() -> void:
	# A broad brush with dark bands. The curve returns inward; it is not a whip.
	var knot := [Vector3(0,2.01,1.30), Vector3(0.20,2.08,1.93),Vector3(0.55,2.34,2.42),
			Vector3(0.84,2.73,2.69), Vector3(0.97,3.10,2.67),Vector3(0.97,3.36,2.41),
			Vector3(0.77,3.50,2.12)]
	var widths := [0.20,0.31,0.42,0.48,0.39,0.26,0.055]
	var depths := [0.22,0.31,0.36,0.43,0.33,0.23,0.045]
	var last: Node3D = _rig
	for s in 3:
		var i := s*2
		var start: Vector3 = knot[i]
		var at: Vector3 = start if s == 0 else start-Vector3(knot[i-2])
		var pivot := _joint(last,"Brush%d"%s,at)
		_tail.append(pivot); last = pivot
		var brush := Carve.new()
		var mid: Vector3 = Vector3(knot[i+1])-start
		var end: Vector3 = Vector3(knot[i+2])-start
		brush.sweep([Vector3.ZERO,mid*0.52,mid,mid.lerp(end,0.62),end],
				[widths[i],lerpf(widths[i],widths[i+1],0.5),widths[i+1],lerpf(widths[i+1],widths[i+2],0.58),widths[i+2]],
				[depths[i],lerpf(depths[i],depths[i+1],0.5),depths[i+1],lerpf(depths[i+1],depths[i+2],0.58),depths[i+2]],
				[CHAR,SMOKE,SLATE,CHAR if s < 2 else ASH],8)
		var axis := end.normalized(); var u := (Vector3.RIGHT-axis*axis.x).normalized(); var v := axis.cross(u)
		for j in 8:
			var a := TAU*j/8.0
			var out := u*cos(a)+v*sin(a); var tang := u*(-sin(a))+v*cos(a)
			var root := mid*0.73+out*float(widths[i+1])*0.81
			var tip := root + axis*(0.62 if s != 2 else 0.41)+out*(0.16 if s != 2 else 0.06)
			brush.lock(root-tang*0.12,root+tang*0.12,tip,root+axis*0.17+out*0.13,[SLATE,SMOKE,SILVER,CHAR][(s+j)%4],true)
		_retain(pivot,"Plume",brush,_fur)


func play_state(state: String, duration_ms: float = 0.0) -> void:
	if _state == STATE_DEFEAT: return
	if state not in [STATE_IDLE,STATE_CHASE,STATE_WINDUP,STATE_RELEASE,STATE_RECOVERY,STATE_HIT,STATE_DEFEAT]: return
	if (state == STATE_IDLE or state == STATE_CHASE) and _state == state: return
	_state = state; _age = 0.0; _duration = maxf(duration_ms * 0.001,0.001) if duration_ms > 0 else 0.75
	if state == STATE_HIT: flash_hit()


## Only the director's friendly presentation wrapper may thaw the same
## defeated instance. The combat-facing play_state guard remains terminal.
func begin_freed_visual()->void:
	if _state!=STATE_DEFEAT or get_parent()==null or not get_parent().has_meta("freed_guardian"):return
	_state=STATE_IDLE;_age=0.;_duration=.75;_flash=0.;_fall_floor=0.
	_sternal_entered=false
	_checked_walking_body=false;_walking_body=null
	_rig.transform=Transform3D.IDENTITY
	_head.position=Vector3(0,2.95,-1.30);_head.rotation=Vector3.ZERO
	for i in 4:
		_legs[i].position.y=_hip_heights[i];_legs[i].rotation=Vector3.ZERO
		var sk:Skeleton3D=_rest_legs[i].sk
		for bone:int in _rest_legs[i].ids:sk.reset_bone_pose(bone)
	for tail in _tail:tail.rotation=Vector3.ZERO
	_fur.emission_enabled=false;_fur.emission_energy_multiplier=0.

func current_state() -> String:
	return _state


func set_facing(yaw: float, delta: float) -> void:
	if _state != STATE_DEFEAT:
		rotation.y = lerp_angle(rotation.y,yaw,1.0-exp(-9.0*maxf(0.0,delta)))


func set_phase_aura(colour: Color) -> void:
	_phase = colour
	if _eyes != null:
		_eyes.emission = EYE.lerp(colour,0.20)
		_eyes.emission_energy_multiplier = 0.085


func flash_hit() -> void:
	if _state != STATE_DEFEAT:
		_flash = maxf(0.04, Balance.BOSS_HIT_REACTION_MS*0.001)


func paw_tip_position() -> Vector3:
	return _paw.global_position if is_instance_valid(_paw) else global_position


func body_points() -> Array[Vector4]:
	var results: Array[Vector4] = []
	for entry in _spheres:
		var node: Node3D = entry[0]
		var pos: Vector3 = node.to_global(entry[1])
		var scale_v := node.global_transform.basis.get_scale().abs()
		results.append(Vector4(pos.x,pos.y,pos.z,float(entry[2])*maxf(scale_v.x,maxf(scale_v.y,scale_v.z))))
	# The old rigid clearance spheres remain authoritative during the hunt.
	# Only the terminal presentation may add conservative witnesses for
	# relaxed fore pads extending beyond those original envelopes.
	if _state==STATE_DEFEAT and _sternal_entered:
		_append_relaxed_fore_clearance(results)
	return results


func _append_relaxed_fore_clearance(results:Array[Vector4])->void:
	for i in 2:
		var mesh:=_legs[i].get_node("Snowshoe") as MeshInstance3D
		var sk:Skeleton3D=_rest_legs[i].sk
		var matrices:Array[Transform3D]=[]
		for j in mesh.skin.get_bind_count():
			var bone:=mesh.skin.get_bind_bone(j)
			if bone<0:bone=sk.find_bone(mesh.skin.get_bind_name(j))
			matrices.append(sk.global_transform*sk.get_bone_global_pose(bone)*mesh.skin.get_bind_pose(j))
		var surface:Array=mesh.mesh.surface_get_arrays(0)
		var vertices:PackedVector3Array=surface[Mesh.ARRAY_VERTEX]
		var bones:PackedInt32Array=surface[Mesh.ARRAY_BONES]
		var weights:PackedFloat32Array=surface[Mesh.ARRAY_WEIGHTS]
		var stride:=int(bones.size()/vertices.size())
		var groups:Dictionary={}
		for j in vertices.size():
			var point:=Vector3.ZERO;var total:=0.;var dominant:=0;var largest:=0.
			for k in stride:
				var index:=j*stride+k;var weight:=weights[index]
				if weight<=0.:continue
				var bind:=bones[index]
				point+=(matrices[bind]*vertices[j])*weight;total+=weight
				if weight>largest:largest=weight;dominant=bind
			if total<=0.:continue
			point/=total
			var covered:=false
			for sphere in results:
				if point.distance_squared_to(Vector3(sphere.x,sphere.y,sphere.z))<=sphere.w*sphere.w:
					covered=true;break
			if covered:continue
			if not groups.has(dominant):groups[dominant]=[]
			groups[dominant].append(point)
		# Separate conservatively bounded groups need no whole-cat inflation.
		# This is evaluated only if legacy presentation clearance is queried;
		# never per frame, and never modifies a collision object or skin pose.
		for group in groups.values():
			var box:=AABB(group[0],Vector3.ZERO)
			for point:Vector3 in group:box=box.expand(point)
			var centre:=box.get_center();var radius:=0.
			for point:Vector3 in group:radius=maxf(radius,point.distance_to(centre))
			results.append(Vector4(centre.x,centre.y,centre.z,radius+.006*global_transform.basis.get_scale().abs().length()/sqrt(3.)))


const SternalLegs := preload("res://scripts/bosses/legacy_sternal_legs.gd")
var _rest_legs:Array[Dictionary]=[]
var _entry_rig:Transform3D
var _entry_head_at:Vector3
var _entry_head:Vector3
var _entry_tail:Array[Vector3]=[]
var _entry_limb:Array[Transform3D]=[]
var _rest_goals:Array[Vector3]=[]
var _entry_goals:Array[Vector3]=[]
var _brush_contact:Array=[]
var _sternal_entered:=false

func _prepare_sternal_articulation()->void:
	# Same visible mesh/skin objects from spawn, the lethal hit, all of the
	# shrinking shot, and the later friendly cat. Identity bones reproduce
	# unchanged rigid geometry during the hunt; no runtime mesh replacement.
	for segment in _tail.size():
		var t:=_tail[segment]
		for mesh:MeshInstance3D in t.get_children().filter(func(n):return n is MeshInstance3D):
			for i in mesh.mesh.get_surface_count():
				_brush_contact.append([mesh,mesh.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX],segment])
	for i in 4:
		var fore:=i<2;var side:float=-1. if i%2==0 else 1.
		var j:=_legs[i];var mesh:=j.get_node("Snowshoe") as MeshInstance3D
		var elbow:=Vector3(side*.07,-.81,.10 if fore else -.19)
		var ankle:=Vector3(side*.095,-1.69,-.10 if fore else .035)
		var sk:=Skeleton3D.new();sk.name="FoldArticulation";j.add_child(sk)
		sk.add_bone("Upper");sk.set_bone_rest(0,Transform3D.IDENTITY);sk.reset_bone_pose(0)
		var leg:=SternalLegs.chain(sk,0,elbow,ankle)
		SternalLegs.add_articulation(mesh,sk,[leg],true)
		_rest_legs.append(leg)

func _begin_sternal() -> void:
	_sternal_entered=true
	_entry_rig=_rig.transform;_entry_head=_head.rotation;_entry_head_at=_head.position
	_entry_tail.clear();_entry_limb.clear();_entry_goals.clear();_rest_goals.clear()
	for t in _tail:_entry_tail.append(t.rotation)
	for i in 4:
		var j:=_legs[i];var mesh:=j.get_node("Snowshoe") as MeshInstance3D
		var bounds:=mesh.mesh.get_aabb()
		var leg:=_rest_legs[i]
		var ankle:Vector3=leg.p
		_entry_limb.append(j.transform)
		var current:=(_entry_rig*j.transform)*ankle
		_entry_goals.append(current)
		# Rest on the sternum with the fore pads just in front of the ruff.
		# Each stays near its own shoulder line; no wide active brace.
		var goal:Vector3=[Vector3(-.70,0,-1.20),Vector3(.68,0,-1.36),
			Vector3(-.57,0,.98),Vector3(.55,0,1.035)][i]
		goal.y=ankle.y-bounds.position.y+.003
		_rest_goals.append(goal)

func _brush_floor(segment:int=-1)->float:
	var floor_v:=INF
	var inv:=global_transform.affine_inverse()
	for item in _brush_contact:
		if segment>=0 and int(item[2])!=segment:continue
		var tr:Transform3D=inv*(item[0] as Node3D).global_transform
		var row:=Vector3(tr.basis.x.y,tr.basis.y.y,tr.basis.z.y)
		for p:Vector3 in item[1]:floor_v=minf(floor_v,row.dot(p)+tr.origin.y)
	return floor_v

func _settle_brush_contact()->void:
	if _brush_floor()>=.003:return
	var begin:=_tail[0].rotation.x
	var lo:=begin-.48;var hi:=begin
	_tail[0].rotation.x=lo
	if _brush_floor()>=.003:
		for k in 10:
			var mid:=.5*(lo+hi);_tail[0].rotation.x=mid
			if _brush_floor()>=.003:lo=mid
			else:hi=mid
	_tail[0].rotation.x=lo

# Rest directions use the actual three curved legacy segments, not a
# rigid upward plume. The base slopes off the haunch; the broad middle and
# tip follow a relaxed lateral sweep along the floor beside the cat.
func _brush_aim(segment:int,dir:Vector3,blend:float)->void:
	var joint:=_tail[segment]
	var parent:=joint.get_parent() as Node3D
	var par_basis:Basis=(global_transform.affine_inverse()*parent.global_transform).basis.orthonormalized()
	var rest_dir:Vector3=[Vector3(.55,.33,1.12),Vector3(.42,.76,.25),Vector3(-.20,.40,-.55)][segment]
	var wanted:=Quaternion(rest_dir.normalized(),(par_basis.inverse()*dir).normalized())
	var from:=Basis.from_euler(_entry_tail[segment]).get_rotation_quaternion()
	joint.quaternion=from.slerp(wanted,blend).normalized()

func _relax_brush(t:float)->void:
	var aims:Array[Vector3]=[Vector3(.50,-.28,.96),Vector3(.86,.055,.32),Vector3(.32,-.62,-.62)]
	for i in _tail.size():
		var a:=SternalLegs.ease((t-.18-.035*i)/.73)
		var d:=aims[i]
		_brush_aim(i,d,a)
		if a>.001 and _brush_floor(i)<.003:
			# Raise only the lowest affected segment, not the entire cat
			# nor the earlier support chain. Preserve lateral curvature.
			var lo:=0.;var hi:=.85
			_brush_aim(i,d+Vector3.UP*hi,a)
			if _brush_floor(i)>=.003:
				for k in 10:
					var v:=.5*(lo+hi);_brush_aim(i,d+Vector3.UP*v,a)
					if _brush_floor(i)>=.003:hi=v
					else:lo=v
			_brush_aim(i,d+Vector3.UP*hi,a)
	# Remaining rare mid-curve brush penetration stays isolated to tail.
	_settle_brush_contact()

func _sternal(t:float)->void:
	if not _sternal_entered:_begin_sternal()
	var pelvis:=SternalLegs.ease((t-.065)/.60);var chest:=SternalLegs.ease((t-.22)/.63)
	var settle:=SternalLegs.ease((t-.43)/.55)
	var release:=SternalLegs.ease(t/.30)
	var pitch:=.25*(pelvis-chest)+.050*settle
	_rig.position=_entry_rig.origin.lerp(Vector3.ZERO,release)+Vector3.DOWN*(.65*pelvis+.545*chest)
	_rig.basis=Basis(Vector3.RIGHT,pitch).scaled(_entry_rig.basis.get_scale().lerp(Vector3.ONE,release))
	_head.position=_entry_head_at+Vector3(0,-.54*settle,-.09*settle)
	_head.rotation=_entry_head.lerp(Vector3(-.14*chest-.12*settle,.045*settle,0),release)
	_relax_brush(t)
	for i in 4:
		var j:=_legs[i];var leg:=_rest_legs[i]
		var initial:=_entry_limb[i]
		j.rotation=Vector3.ZERO
		j.position.y=lerpf(initial.origin.y,_hip_heights[i],release)
		var inv:=(_rig.transform*j.transform).affine_inverse()
		var start:float=[.15,.23,.015,.07][i]
		var place:=SternalLegs.ease((t-start)/(.41 if i<2 else .32))
		var goal:=_entry_goals[i].lerp(_rest_goals[i],place)
		goal.y+=(.11 if i<2 else .082)*sin(PI*place)
		SternalLegs.pose(leg,inv*goal,i<2,j.position.x,(inv*Vector3(0,0,goal.z)).y,pitch,release,initial.basis.get_rotation_quaternion())

func _process(delta: float) -> void:
	delta = maxf(0.0,delta)
	_age += delta
	var measured := sample_ground_stride(_state == STATE_CHASE, delta, STRIDE_M)
	var t := clampf(_age/_duration,0,1)
	var pulse := sin(_age*2.35)
	var lift := 0.0; var neck := 0.0; var step := 0.0; var reach := 0.0; var stretch := 1.0
	var tail_yaw := sin(_age*1.9)*0.064; var tail_pitch := 0.0
	match _state:
		STATE_IDLE:
			stretch += 0.008*pulse; neck = 0.024*pulse
		STATE_CHASE:
			step = sin(_age*8.6)*0.22; lift = absf(sin(_age*8.6))*0.038
			neck = -0.035; tail_yaw *= 2.2
			if measured:
				lift = 0.0
				tail_yaw = sin(ground_stride.phase*TAU) * .10 * ground_stride.weight
		STATE_WINDUP:
			var brace := smoothstep(0.0,0.86,t)
			stretch -= 0.10*brace; neck = -0.22*brace
			reach = 0.24*brace; tail_pitch = -0.16*brace
		STATE_RELEASE:
			var strike := sin(PI*clampf(0.25+t*0.86,0,1))
			neck = 0.18*strike; reach = 0.63*strike
			stretch += 0.032*strike; tail_pitch = 0.19*strike
		STATE_RECOVERY:
			neck = 0.13*(1-t); reach = 0.23*(1-t); tail_pitch = 0.15*(1-t)
		STATE_HIT:
			neck = -0.10*(1-t)
		STATE_DEFEAT:
			tail_yaw = 0.0
	var k := 1.0-exp(-18.0*delta)
	if _state == STATE_DEFEAT:
		_sternal(t)
	else:
		_rig.position.y = lerpf(_rig.position.y,lift,k)
		_rig.scale = _rig.scale.lerp(Vector3(1,stretch,1),k)
		_head.rotation.x = lerpf(_head.rotation.x,neck,k)
		for i in _legs.size():
			var sign_v := 1.0 if i in [0,3] else -1.0
			var angle := sign_v*step + (reach if i == 1 else -0.14*reach if i == 0 else 0.0)
			if measured and _state == STATE_CHASE:
				var foot := ground_stride.paw(i, STRIDE_M, .125)
				angle = -asin(clampf(foot.x/1.76, -.6, .6))
				_legs[i].rotation.x = angle
				_legs[i].position.y = _hip_heights[i] + foot.y - 1.76*(1.-cos(angle))
			else:
				_legs[i].rotation.x = lerpf(_legs[i].rotation.x,angle,k)
				_legs[i].position.y = lerpf(_legs[i].position.y, _hip_heights[i], k)
		for i in _tail.size():
			_tail[i].rotation.y = lerpf(_tail[i].rotation.y,tail_yaw*(1.0-0.12*i),k)
			_tail[i].rotation.x = lerpf(_tail[i].rotation.x,tail_pitch*(1.0-0.23*i),k)
	if _flash > 0.0:
		_flash = maxf(0.0,_flash-delta)
		_fur.emission_enabled = _flash > 0.0
		_fur.emission = Color("#d6cbb7")
		_fur.emission_energy_multiplier = 0.54*_flash / maxf(0.04,Balance.BOSS_HIT_REACTION_MS*0.001) * Accessibility.flash_gain()
