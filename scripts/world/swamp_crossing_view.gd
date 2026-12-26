extends Node3D
## Essential route information is not cosmetic foliage: the actual wet surface
## and both approaches stay visible even when optional props are turned off.
## All parts are flat, non-solid meshes. The mathematics and collision planner
## share the same exact rectangle in SwampCrossing (never a trigger shape).
const LABEL_REACH := 8.0
const INK := Color("e8e1c4")
const WET := Color("203c39")
const EDGE := Color("9fb9a0")
const DRY := Color("4d3827")
var data: Dictionary
var labels: Array[Label3D]=[]
var _player: Node3D
var _hunting := false

func _ready() -> void:
	var half := Vector2(data.half_width,data.half_length)
	var water := SurfaceTool.new()
	water.begin(Mesh.PRIMITIVE_TRIANGLES)
	_quad(water,Vector2.ZERO,half*2.0,0.0,Color("294744"))
	# Broad matte water, a narrow rim and narrow ivory ripples; the rectangle
	# is exact and readable, including with hue removed.
	for side in [-1,1]:
		_quad(water,Vector2(side*(half.x-.10),0),Vector2(.20,half.y*2),0,EDGE,.002)
		_quad(water,Vector2(0,side*(half.y-.14)),Vector2(half.x*2,.28),0,INK,.002)
	for row in range(-2,3):
		var z := float(row)*half.y*.31
		for i in [-1,0,1]:
			var x := float(i)*half.x*.52
			_line(water,Vector2(x-.32,z-.06),Vector2(x+.10,z+.06),.07,EDGE,.004)
			_line(water,Vector2(x+.10,z+.06),Vector2(x+.37,z-.04),.07,EDGE,.004)
	var surface := _mesh(water, "MuckSurface", data.centre, data.forward, false)
	surface.position.y=.045
	var kind_index := 0
	for sign_data in data.signs:
		var wet: bool=sign_data.wet
		var name_prefix := "Wet" if wet else "Dry"
		var board := SurfaceTool.new()
		board.begin(Mesh.PRIMITIVE_TRIANGLES)
		if wet:
			# Three wave crests inside a wide octagonal warning tablet.
			_disc(board,.82,WET)
			for row in [-1,0,1]:
				var z := float(row)*.35
				var chain := PackedVector2Array([Vector2(-.61,z),Vector2(-.31,z+.10),Vector2(0,z-.10),Vector2(.31,z+.10),Vector2(.61,z)])
				for i in chain.size()-1:_line(board,chain[i],chain[i+1],.10,INK,.005)
		else:
			# Three square-ended planks, with a bright pointing-chevron.
			for i in [-1,0,1]: _quad(board,Vector2(0,i*.43),Vector2(1.43,.34),0,DRY)
			_line(board,Vector2(-.46,-.30),Vector2(0,.41),.15,INK,.005)
			_line(board,Vector2(0,.41),Vector2(.46,-.30),.15,INK,.005)
		_mesh(board,name_prefix+"Mark%d"%kind_index,sign_data.at,sign_data.direction,true)
		var label := Label3D.new()
		label.name = name_prefix+"Label%d"%kind_index
		label.text = tr("MUD · SLOW") if wet else tr("DRY BANK")
		label.font = RitualCard.serif()
		label.font_size = 23
		label.pixel_size = .0105
		label.outline_size = 7
		label.outline_modulate = Color("171b19")
		label.modulate = INK
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.no_depth_test = false
		var at: Vector2=sign_data.at
		label.position = Vector3(at.x,1.05,at.y)
		label.hide()
		add_child(label)
		labels.append(label)
		kind_index+=1
	Language.changed.connect(_language_changed)
	Events.level_state_changed.connect(_phase_changed)
	set_physics_process(false)

func _language_changed() -> void:
	for i in labels.size():
		labels[i].text=tr("MUD · SLOW") if data.signs[i].wet else tr("DRY BANK")

func _phase_changed(phase: String) -> void:
	_hunting=phase=="HUNT"
	set_physics_process(_hunting)
	if not _hunting:
		for label in labels:label.hide()

func _physics_process(_dt: float) -> void:
	if not is_instance_valid(_player): _player=get_tree().get_first_node_in_group("player") as Node3D
	if _player==null:return
	var at:=Vector2(_player.global_position.x,_player.global_position.z)
	for i in labels.size():
		labels[i].visible=_hunting and at.distance_to(data.signs[i].junction)<LABEL_REACH

func _mesh(st: SurfaceTool, node_name: String, at: Vector2, facing: Vector2, lit: bool) -> MeshInstance3D:
	var node:=MeshInstance3D.new()
	node.name=node_name
	node.mesh=st.commit()
	var material:=StandardMaterial3D.new()
	material.vertex_color_use_as_albedo=true
	material.vertex_color_is_srgb=true
	material.cull_mode=BaseMaterial3D.CULL_DISABLED
	# In the dark swamp the directional symbols are low, readable inlays.
	if lit:material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	material.roughness=.74
	node.material_override=material
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.position=Vector3(at.x,.065,at.y)
	node.rotation.y=atan2(facing.x,facing.y)
	add_child(node)
	return node

static func _v(st: SurfaceTool, p: Vector2, colour: Color, h: float) -> void:
	st.set_color(colour)
	st.set_normal(Vector3.UP)
	st.add_vertex(Vector3(p.x,h,p.y))

static func _quad(st: SurfaceTool, at: Vector2, size: Vector2, yaw: float, colour: Color, h:=0.0) -> void:
	var corners := [Vector2(-.5,-.5),Vector2(.5,-.5),Vector2(.5,.5),Vector2(-.5,.5)]
	for i in [0,2,1,0,3,2]:_v(st,at+(corners[i]*size).rotated(yaw),colour,h)

static func _line(st: SurfaceTool, a: Vector2,b: Vector2,width: float,colour: Color,h: float) -> void:
	_quad(st,(a+b)*.5,Vector2(a.distance_to(b),width),(b-a).angle(),colour,h)

static func _disc(st: SurfaceTool, radius: float, colour: Color) -> void:
	for i in 8:
		for v in [Vector2.ZERO,Vector2.from_angle((i+1)*TAU/8)*radius,Vector2.from_angle(i*TAU/8)*radius]:_v(st,v,colour,0.0)
