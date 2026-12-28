extends Node3D
## Stage furniture for the opening film. A low causeway ends at a ringed altar;
## processional stelae and a broken pointed arch frame the adversary beyond it.
var rim: DirectionalLight3D
var _mats: Dictionary = {}
const BASALT := Color("363646")
const SLATE := Color("555364")
const BRASS := Color("b18a52")
const AMBER := Color("ffbf70")
const StoneShader := preload("res://shaders/film/ash_lithic.gdshader")
const SkyShader := preload("res://shaders/film/ash_sky.gdshader")

func build() -> void:
	var world := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("171722")
	# Flat painted cyc, not a reflected sky. Avoid cubemap generation at startup.
	var cyc := MeshInstance3D.new()
	var canvas := QuadMesh.new()
	canvas.size = Vector2(68,22)
	var skymat := ShaderMaterial.new()
	skymat.shader = SkyShader
	canvas.material = skymat
	cyc.mesh = canvas
	cyc.position = Vector3(0,9,-19)
	cyc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(cyc)
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("93a2c2")
	env.ambient_light_energy = .35
	env.fog_enabled = true
	env.fog_light_color = Color("393448")
	env.fog_density = .012
	env.fog_aerial_perspective = .12
	env.fog_sky_affect = .18
	world.environment = env
	add_child(world)
	var key := DirectionalLight3D.new()
	key.light_color = Color("e7ccb5")
	key.light_energy = 1.07
	key.rotation_degrees = Vector3(-49,-29,0)
	key.shadow_enabled = true
	key.directional_shadow_max_distance = 23
	add_child(key)
	rim = DirectionalLight3D.new()
	rim.light_color = Color("adccea")
	rim.rotation_degrees = Vector3(-27,159,0)
	add_child(rim)
	_block(self,Vector3(0,-.21,0),Vector3(53,.33,39),Color("2e303c"))
	# Flagstones have varied orthogonal seams, not a featureless flat plane.
	for row in 4:
		for col in 12:
			var stone_tint := SLATE.lerp(BASALT, fmod(col*.31 + row*.17,.89))
			var x := -13.6 + col*1.72 + (row%2)*.49
			_block(self,Vector3(x,-.027,-1.03+row*.88),Vector3(1.69,.13,.86),stone_tint)
	for z in [-1.62,2.1]:
		_block(self,Vector3(-3.9,.05,z),Vector3(19,.02,.025),BRASS)
	# Behind the road: cut stone ridges, cross braces and lantern slits.
	for i in 12:
		var x := -17.5+i*2.88
		if absf(x)<2.8: continue
		var h := 2.25 + .96*sin(i*1.37)
		var post := _pier(Vector3(x,0,-3.95),h,.37,SLATE)
		post.rotation.z = .025*sin(i*1.4)
		_block(post,Vector3(0,h*.68,.30),Vector3(.048,h*.37,.03),AMBER,.44)
	# Heavy broken headers and standing stones interrupt the horizon, not
	# identical pillars on a blank plane.
	for j in 9:
		var x := -19.0+j*3.7
		if absf(x)<3.0: continue
		var h := 2.0+.85*cos(j*1.53)
		var a := Vector3(x,0,-6.8)
		var wall := _block(self,a+Vector3.UP*h*.48,Vector3(2.55,h,.66),BASALT)
		wall.rotation.z = .04*sin(j*1.4)
		_link(self,a+Vector3(-1.25,h,0),a+Vector3(-.2,h+.72,0),.30,SLATE)
		_link(self,a+Vector3(.32,h+.60,0),a+Vector3(1.33,h,0),.25,SLATE)
		for sliver in [-.95,-.70,.69,.94]:
			_block(self,a+Vector3(sliver,h*.51,.343),Vector3(.032,h*.59,.022),BRASS)
	for i in 14:
		var x := -20.0+i*3.1
		var h := 3.2+1.6*cos(i*.81)
		var spire := _block(self,Vector3(x,h*.5,-12.4-fmod(i*2.57,3)),Vector3(.75,h,.49),Color("32313f"))
		spire.rotation.z = .16*cos(i*.92)
		spire.rotation.y = .84*sin(i*1.61)
	# Tall stone portal. Arch crowns stay outside the antagonist's face.
	for sign_i: int in [-1,1]:
		var side := float(sign_i)
		var base := Vector3(.66+side*2.67,0,-6.9)
		var col := _pier(base,3.8,.61,Color("494656"))
		_link(self,base+Vector3(0,3.55,0),base+Vector3(-side*.65,4.65,0),.48,SLATE)
		_link(self,base+Vector3(-side*.65,4.65,0),base+Vector3(-side*1.52,5.08,0),.34,SLATE)
		_block(col,Vector3(0,2.0,.49),Vector3(.06,2.85,.03),BRASS,.2)
	# Nested steps end in a broad undamaged top on which the cats can stand.
	var center := Vector3(.35,0,-.32)
	_cylinder(self,center+Vector3.UP*.08,.84,.93,.16,12,BASALT)
	_cylinder(self,center+Vector3.UP*.235,.78,.85,.17,12,SLATE)
	_cylinder(self,center+Vector3.UP*.338,.80,.77,.055,12,BRASS)
	_cylinder(self,center+Vector3.UP*.438,.79,.80,.15,12,Color("57525d"))
	ring(self,center+Vector3.UP*.517,.72,.012,BRASS,.10)
	# A broken vigil stone at hand height, and a continuous low stone ramp
	# with a real top plane beneath the second pilgrim's paws all the way up.
	_block(self,Vector3(-2.27,.276,-.69),Vector3(.57,.553,.47),BASALT)
	_block(self,Vector3(-2.27,.568,-.69),Vector3(.66,.05,.51),SLATE)
	var low := Vector3(1.70,.038,-1.72)
	var high := Vector3(.59,.515,-.60)
	var rise := (high-low).normalized()
	var across := Vector3.UP.cross(rise).normalized()
	var normal := rise.cross(across).normalized()
	var ramp := _block(self,(low+high)*.5-normal*.047,Vector3(.58,.094,low.distance_to(high)),SLATE)
	ramp.basis = Basis(across,normal,rise)
	for side: int in [-1,1]:
		var at := Vector3(side*1.47+.35,0,-1.52)
		_cylinder(self,at+Vector3.UP*.31,.11,.21,.64,8,BASALT)
		_cylinder(self,at+Vector3.UP*.67,.21,.12,.13,8,BRASS)
		jewel(self,at+Vector3.UP*.86,.16,AMBER)
		var lamp := OmniLight3D.new()
		lamp.position = at+Vector3.UP*.90
		lamp.light_color = AMBER
		lamp.light_energy = .32
		lamp.omni_range = 2.4
		add_child(lamp)

func _pier(at: Vector3, height: float, width: float, tint: Color) -> Node3D:
	var pivot := Node3D.new()
	add_child(pivot)
	pivot.position = at
	_cylinder(pivot,Vector3.UP*.14,width*1.2,width*1.48,.28,4,BASALT)
	_cylinder(pivot,Vector3.UP*(.20+height*.48),width*.77,width,height*.96,4,tint)
	_cylinder(pivot,Vector3.UP*height,width*.85,width*.77,.10,4,SLATE)
	_cylinder(pivot,Vector3.UP*(height+.20),width*.4,width*.78,.31,4,tint)
	return pivot

func _mat(c: Color, glow := 0.0) -> StandardMaterial3D:
	var key := c.to_html()+":"+str(glow)
	if _mats.has(key): return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = .79
	if glow > 0:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = glow
	_mats[key] = m
	return m

func _stone(c: Color) -> Material:
	var key := "stone"+c.to_html()
	if _mats.has(key): return _mats[key]
	var m := ShaderMaterial.new()
	m.shader = StoneShader
	m.set_shader_parameter("pigment",c)
	_mats[key] = m
	return m

func _item(where: Node3D, at: Vector3, geo: PrimitiveMesh, tint: Color, glow := 0.0) -> MeshInstance3D:
	var v := MeshInstance3D.new()
	geo.material = _stone(tint) if glow <= 0 and tint != BRASS and (tint.r + tint.b < 1.0) else _mat(tint,glow)
	v.mesh = geo
	v.position = at
	where.add_child(v)
	return v

func _block(where: Node3D, at: Vector3, size: Vector3, tint: Color, glow := 0.0) -> MeshInstance3D:
	var box := BoxMesh.new()
	box.size = size
	return _item(where,at,box,tint,glow)

func _cylinder(where: Node3D, at: Vector3, top: float, bottom: float, height: float, sides: int, tint: Color) -> MeshInstance3D:
	var cyl := CylinderMesh.new()
	cyl.top_radius = top
	cyl.bottom_radius = bottom
	cyl.height = height
	cyl.radial_segments = sides
	cyl.rings = 0
	return _item(where,at,cyl,tint)

func _link(where: Node3D, a: Vector3, b: Vector3, width: float, c: Color) -> MeshInstance3D:
	var v := _block(where,(a+b)*.5,Vector3(width,a.distance_to(b),width*.86),c)
	v.quaternion = Quaternion(Vector3.UP,a.direction_to(b))
	return v

func jewel(where: Node3D, at: Vector3, size: float, tint: Color) -> MeshInstance3D:
	var sphere := SphereMesh.new()
	sphere.radius = size*.55
	sphere.height = size*1.9
	sphere.radial_segments = 5
	sphere.rings = 2
	return _item(where,at,sphere,tint,.8)

func ring(where: Node3D, at: Vector3, r: float, thickness: float, tint: Color, glow: float) -> MeshInstance3D:
	var m := TorusMesh.new()
	m.inner_radius = r-thickness
	m.outer_radius = r+thickness
	m.rings = 48
	m.ring_segments = 5
	return _item(where,at,m,tint,glow)

func sweep(where: Node3D) -> MeshInstance3D:
	# A curved, tapered stroke. Only visible for a quarter-second on contact.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var mat := _mat(Color("f0c181"),.35).duplicate() as StandardMaterial3D
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	st.set_material(mat)
	for i in 15:
		var a := i/15.0
		var b := (i+1)/15.0
		var va := Vector3(cos(a*2.85),0,sin(a*2.85))
		var vb := Vector3(cos(b*2.85),0,sin(b*2.85))
		var ia := va*(.48-.085*sin(PI*a))
		var ib := vb*(.48-.085*sin(PI*b))
		for p in [va*.48, ia, vb*.48, vb*.48, ia, ib]:
			st.set_normal(Vector3.UP)
			st.add_vertex(p)
	var m := MeshInstance3D.new()
	m.mesh = st.commit()
	where.add_child(m)
	return m

func prop_blade(root: Node3D) -> void:
	# Purely visual stand-in for an independently cherry-picked opening scene.
	# In a game with Ash Katana the shared armament geometry is used instead.
	_cylinder(root,Vector3(0,-.015,0),.027,.027,.22,8,Color("402e34"))
	_cylinder(root,Vector3(0,.098,0),.071,.071,.028,8,BRASS)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var m := _mat(Color("c9dce6"),.24).duplicate() as StandardMaterial3D
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	st.set_material(m)
	for i in 6:
		var a := i/6.0
		var b := (i+1)/6.0
		var ar := Vector3(.10*a*a,.11+.78*a,0)
		var br := Vector3(.10*b*b,.11+.78*b,0)
		var aw := .044*(1.0-a*.54)
		var bw := .044*(1.0-b*.54) if i<5 else 0.0
		for p in [ar,ar+Vector3.RIGHT*aw,br,br,ar+Vector3.RIGHT*aw,br+Vector3.RIGHT*bw]:
			st.set_normal(Vector3.BACK)
			st.add_vertex(p)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	root.add_child(mi)
