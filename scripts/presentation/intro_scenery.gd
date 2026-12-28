extends Node3D
## The forest approach to the ritual clearing. Geometry is borrowed from the
## same render factories as the playable districts, never their encounter nodes.
var rim: DirectionalLight3D
var _mats: Dictionary = {}
const BASALT := Palette.STONE
const SLATE := Palette.STONE_LIGHT
const BRASS := Color("957244")
const AMBER := Palette.CANDLE
const StoneShader := preload("res://shaders/film/ash_lithic.gdshader")
const Clearing := preload("res://scenes/world/ritual_clearing.tscn")
const Decor := preload("res://scripts/world/world_builder.gd")

func build() -> void:
	_clearing_light()
	_woodland()
	# The old handoff and ramp are physical marks, not scenery that can be
	# shifted casually: keep their playing surfaces and contact planes exact.
	var center := Vector3(.35,0,-.32)
	_cylinder(self,center+Vector3.UP*.08,.84,.93,.16,12,BASALT)
	_cylinder(self,center+Vector3.UP*.235,.78,.85,.17,12,SLATE)
	_cylinder(self,center+Vector3.UP*.338,.80,.77,.055,12,Palette.RITUAL_DEEP)
	_cylinder(self,center+Vector3.UP*.438,.79,.80,.15,12,SLATE)
	ring(self,center+Vector3.UP*.517,.72,.012,Palette.RITUAL_RUNE,.28)
	_block(self,Vector3(-2.27,.276,-.69),Vector3(.57,.553,.47),BASALT)
	_block(self,Vector3(-2.27,.568,-.69),Vector3(.66,.05,.51),SLATE)
	var low := Vector3(1.70,.038,-1.72)
	var high := Vector3(.59,.515,-.60)
	var rise := (high-low).normalized()
	var across := Vector3.UP.cross(rise).normalized()
	var normal := rise.cross(across).normalized()
	var ramp := _block(self,(low+high)*.5-normal*.047,Vector3(.58,.094,low.distance_to(high)),SLATE)
	ramp.basis = Basis(across,normal,rise)
	# The playable pit's broken rim and flat amber rune marks, open where
	# the two living cats arrive. No particles or scoring trigger in this world.
	for i in 14:
		var a := TAU*i/14.0+.17
		var off := Vector3(cos(a),0,sin(a))
		if off.x<-.55 or (off.x>.18 and off.z<-.16): continue
		var stone := Stylized.box(Vector3(.26,.17+.03*sin(i),.21),Palette.STONE)
		Stylized.place(self,stone,center+off*1.12+Vector3.UP*.11,Vector3.ONE,Vector3(.04,a,0))
	for i in 12:
		var a := TAU*i/12.0+.16
		var mark := Stylized.box(Vector3(.052,.011,.26),Palette.RITUAL_RUNE)
		mark.material_override = Stylized.emissive(Palette.RITUAL_RUNE,.23)
		Stylized.place(self,mark,center+Vector3(cos(a)*1.46,.050,sin(a)*1.46),Vector3.ONE,Vector3(0,-a,0))
	for place: Vector2 in [Vector2(-9.4,-1.6),Vector2(-3.75,-1.18),Vector2(.86,.95)]:
		var lamp := OmniLight3D.new()
		lamp.light_color = Palette.CANDLE
		lamp.light_energy = .95
		lamp.omni_range = 2.8
		lamp.position = Vector3(place.x,.63,place.y)
		add_child(lamp)

func _clearing_light() -> void:
	# Read ONLY the original authored lighting nodes' saved properties.
	# No live arena, gameplay script, RNG or singleton is started for a film.
	var state := Clearing.get_state()
	for i in state.get_node_count():
		var path := String(state.get_node_path(i))
		var part: Node
		match path:
			"./WorldEnvironment", "WorldEnvironment": part = WorldEnvironment.new()
			"./Lighting/Moonlight", "Lighting/Moonlight": part = DirectionalLight3D.new()
			"./Lighting/Fill", "Lighting/Fill":
				rim = DirectionalLight3D.new()
				part = rim
			_: continue
		part.name = state.get_node_name(i)
		for j in state.get_node_property_count(i):
			var key := state.get_node_property_name(i,j)
			var value: Variant = state.get_node_property_value(i,j)
			if key == &"environment": # gameplay adjusts its own resource during the run
				value = (value as Environment).duplicate()
			part.set(key,value)
		if part is DirectionalLight3D and part.shadow_enabled:
			part.shadow_enabled = Accessibility.graphics_enabled(&"graphics_shadows")
			part.directional_shadow_max_distance = 22
		add_child(part)

func _woodland() -> void:
	# The factory stays OUT of the tree: _ready() would generate a live run,
	# register colliders and seed World. Here we request only its native ground
	# mesh and merged decor resources from an isolated, deterministic layout.
	var factory := Decor.new()
	factory.layout = WorldLayout.new(WorldLayout.DEFAULT_SEED)
	factory._build_ground()
	var ground: MeshInstance3D = factory.get_node("Ground")
	factory.remove_child(ground)
	ground.name = "ForestFloor"
	add_child(ground)
	ground.rotation.y = PI*.5
	ground.scale = Vector3(.62,1,.62)
	ground.position = Vector3(2.6,.053,-.22)
	var layout := {}
	# A loosely scalloped treeline bends away into the clearing; there are no
	# tall foreground props between the camera and either Feral or the cradle.
	for p: Vector3 in [Vector3(-17,-2.5,1.05),Vector3(-13.1,-3.6,.81),Vector3(-10.2,-4.7,1.12),Vector3(-8.1,-5.7,.86),Vector3(-4.3,-7.4,1.03),Vector3(3.9,-8.2,.98),Vector3(6.7,-5.8,1.14),Vector3(8.7,-3.1,.86),Vector3(-17.7,3.8,1.05)]:
		_prop(layout,&"pine",p.x,p.y,p.z,p.x*.23)
	var rng := RandomNumberGenerator.new()
	rng.seed = 152036
	for i in 22:
		_prop(layout,&"edge_pine",-24+i*1.9+rng.randf_range(-.74,.74),rng.randf_range(-18,-11),rng.randf_range(1.0,1.62),rng.randf()*TAU)
	_prop(layout,&"dead_tree",-11.65,-2.49,.77,-.35)
	_prop(layout,&"log",-7.9,-2.42,.82,.22)
	_prop(layout,&"broken_pillar",-3.13,-3.34,.73,1.03)
	_prop(layout,&"arch",2.68,-10.9,.94,.33)
	_prop(layout,&"dead_tree",-4.9,-5.5,.87,1.65)
	_prop(layout,&"rock",-10.95,1.50,.65,-.53)
	_prop(layout,&"rock",-4.45,-1.82,.77,.46)
	_prop(layout,&"rock",2.75,.72,.73,.60)
	_prop(layout,&"candles",-9.4,-1.6,.91,.35)
	_prop(layout,&"candles",-3.75,-1.18,.88,-.2)
	_prop(layout,&"candles",.86,.95,.94,1.52)
	_prop(layout,&"mushroom",-10.23,1.64,.74,2.1)
	_prop(layout,&"mushroom",-6.86,-1.31,.84,.55)
	_prop(layout,&"mushroom",-3.33,1.47,.65,-.63)
	_prop(layout,&"mushroom",2.33,-2.11,.75,.22)
	for i in 10:
		var x := -14.2+i*1.22+rng.randf_range(-.14,.14)
		# Worn path markers at the margins, never floating under moving boots.
		_prop(layout,&"path_stone",x,.92+sin(i*1.58)*.28 if i%2 else -1.02+cos(i*.87)*.19,rng.randf_range(.66,.92),rng.randf()*TAU)
	for i in 84:
		var x := rng.randf_range(-16.1,5.6)
		var z := rng.randf_range(-4.9,-1.72) if i%3 else rng.randf_range(1.52,3.76)
		_prop(layout,&"grass",x,z,rng.randf_range(.55,1.12),rng.randf()*TAU)
	var district := Node3D.new()
	district.name = "ForestApproach"
	add_child(district)
	for kind: StringName in layout:
		var kit := factory._make_kind(kind)
		var frames: Array = layout[kind]
		for glow: bool in [false,true]:
			var mesh: Mesh = kit.emissive_mesh if glow else kit.mesh
			if mesh == null: continue
			var batch := MultiMesh.new()
			batch.transform_format = MultiMesh.TRANSFORM_3D
			batch.mesh = mesh
			batch.instance_count = frames.size()
			for i in frames.size(): batch.set_instance_transform(i,frames[i])
			var view := MultiMeshInstance3D.new()
			view.name = String(kind)+( "_glow" if glow else "")
			view.multimesh = batch
			view.material_override = kit.emissive_material if glow else kit.material
			# Never write player_position, shared by every viewport. Tall cover
			# lives behind the actors by design; no camera-dither tunnel needed.
			(view.material_override as ShaderMaterial).set_shader_parameter("see_through_radius",.001)
			if not kit.shadow or glow: view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			district.add_child(view)
	factory.free()

func _prop(batch: Dictionary, kind: StringName, x: float, z: float, size: float, yaw: float) -> void:
	if not batch.has(kind): batch[kind] = []
	batch[kind].append(Transform3D(Basis(Vector3.UP,yaw).scaled(Vector3.ONE*size),Vector3(x,.038,z)))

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
