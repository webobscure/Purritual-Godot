extends Node3D
## Essential quiet-way sigils and local clock are authored geometry, not
## cosmetic props that could disappear. No lights, colliders, rewards, or
## independent timer: the ordinary WaveDirector owns the one-use window.
const PLAN := preload("res://scripts/world/quiet_branch.gd")
const READ_REACH := 8.0
const INK := Color("e8e8d0")
const CALM := Color("2b4146")
var data: Dictionary
var signs: Array[MeshInstance3D]=[]
var _marks: Array[MeshInstance3D]=[]
var labels: Array[Label3D]=[]
var status: Label3D
var _player: Node3D
var _waves: Node
var _lit: StandardMaterial3D
var _spent: StandardMaterial3D
var _hunting := false

func _ready() -> void:
	_lit=_material(Color.WHITE)
	_spent=_material(Color("928f83"))
	var line:PackedVector2Array=data.path
	var open_mesh:=_sigil(false)
	var core_mesh:=_sigil(true)
	for end in [0,-1]:
		var direction:Vector2=line[end].direction_to(line[1 if end==0 else -2])
		var point:Vector2=line[end]+direction*1.8
		var mark:=_place(open_mesh,point,direction,"QuietEntrance%d"%signs.size(),1.0)
		signs.append(mark)
		var label:=_label("QuietSign%d"%labels.size())
		label.position=Vector3(point.x,.95,point.y)
		labels.append(label)
	# Two quiet strokes along the sheltered core, spatially separate from the
	# old road. The crescent/closed-eye shape is unchanged by colour settings.
	for i in [1,2]:
		var a:Vector2=data.core[i]
		var direction:Vector2=data.core[i].direction_to(data.core[i+1])
		_place(core_mesh,a,direction,"QuietCore%d"%i,.68)
	status=_label("QuietClock")
	status.top_level=true
	status.hide()
	_refresh_text()
	Language.changed.connect(_refresh_text)
	Events.level_state_changed.connect(_phase_changed)
	set_physics_process(false)

func _label(node_name:String) -> Label3D:
	var n:=Label3D.new()
	n.name=node_name
	n.font=RitualCard.serif()
	n.font_size=24
	n.pixel_size=.011
	n.outline_size=7
	n.outline_modulate=Color("15191b")
	n.modulate=INK
	n.billboard=BaseMaterial3D.BILLBOARD_ENABLED
	n.no_depth_test=false
	n.hide()
	add_child(n)
	return n

func _phase_changed(phase:String) -> void:
	_hunting=phase=="HUNT"
	set_physics_process(_hunting)
	if not _hunting:
		for n in labels:n.hide()
		status.hide()

func _refresh_text() -> void:
	var ended:=is_instance_valid(_waves) and bool(_waves.quiet_used) and float(_waves.quiet_remaining)<=0.0
	var underway:=is_instance_valid(_waves) and float(_waves.quiet_remaining)>0.0
	var detail:=tr("RESPITE ENDED") if ended else (tr("RESPITE · %d S")%ceili(_waves.quiet_remaining) if underway else tr("FEWER NEW FOES · %d S")%roundi(PLAN.WINDOW_S))
	var content:=tr("QUIET WAY")+"\n"+detail
	for label in labels:
		if label.text!=content:label.text=content
	var ink:=_spent if ended else _lit
	for n in _marks:
		if n.material_override!=ink:n.material_override=ink
	if is_instance_valid(status):
		var new_text:=tr("RESPITE ENDED") if ended else (tr("RESPITE · %d S")%ceili(_waves.quiet_remaining) if underway else tr("FEWER NEW FOES · %d S")%roundi(PLAN.WINDOW_S))
		if status.text!=new_text:status.text=new_text

func _physics_process(_dt:float) -> void:
	if not is_instance_valid(_player):_player=get_tree().get_first_node_in_group("player") as Node3D
	if not is_instance_valid(_waves):_waves=get_tree().get_first_node_in_group("wave_director")
	if _player==null or _waves==null:return
	var p:=Vector2(_player.global_position.x,_player.global_position.z)
	var inside:=PLAN.contains(data,p)
	_refresh_text()
	for i in labels.size():
		labels[i].visible=_hunting and not inside and p.distance_to(data.junctions[i].at)<READ_REACH
	# Within the actual branch, one short world-space caption follows a
	# small offset from the cultist. Never a global HUD buff/health icon.
	status.visible=_hunting and inside
	var offset:Vector2=data.side*1.0
	status.global_position=_player.global_position+Vector3(offset.x,1.8,offset.y)

static func _material(tint:Color) -> StandardMaterial3D:
	var m:=StandardMaterial3D.new()
	m.vertex_color_use_as_albedo=true
	m.vertex_color_is_srgb=true
	m.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode=BaseMaterial3D.CULL_DISABLED
	m.albedo_color=tint
	return m

func _place(mesh:ArrayMesh,at:Vector2,dir:Vector2,node_name:String,s:float) -> MeshInstance3D:
	var node:=MeshInstance3D.new()
	node.name=node_name
	node.mesh=mesh
	node.material_override=_lit
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.position=Vector3(at.x,.062,at.y)
	node.rotation.y=atan2(dir.x,dir.y)
	node.scale=Vector3(s,1,s)
	add_child(node)
	_marks.append(node)
	return node

static func _point(st:SurfaceTool,p:Vector2,colour:Color,h:float) -> void:
	st.set_normal(Vector3.UP)
	st.set_color(colour)
	st.add_vertex(Vector3(p.x,h,p.y))

static func _stroke(st:SurfaceTool,a:Vector2,b:Vector2,w:float,colour:Color,h:=.004) -> void:
	var dx:Vector2=(b-a).normalized().orthogonal()*w*.5
	for p:Vector2 in [a-dx,b+dx,a+dx,a-dx,b-dx,b+dx]:_point(st,p,colour,h)

static func _sigil(core:bool) -> ArrayMesh:
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# A squat diamond tablet and a closed eye (one simple brow, no glowing
	# predator eyes). Non-colour shape contrasts with claw/wave/plank signs.
	for i in 4:
		var a:=Vector2.from_angle(PI*.25+i*TAU/4)*.95
		var b:=Vector2.from_angle(PI*.25+(i+1)*TAU/4)*.95
		for p:Vector2 in [Vector2.ZERO,b,a]:_point(st,p,CALM,0)
	var brow:=PackedVector2Array([Vector2(-.61,.12),Vector2(-.33,-.08),Vector2(0,-.17),Vector2(.33,-.08),Vector2(.61,.12)])
	for i in brow.size()-1:_stroke(st,brow[i],brow[i+1],.10,INK)
	for x:float in [-.33,0,.33]:
		_stroke(st,Vector2(x,.12),Vector2(x,.28),.08,INK)
	if not core:
		_stroke(st,Vector2(-.25,.42),Vector2(0,.61),.10,INK)
		_stroke(st,Vector2(0,.61),Vector2(.25,.42),.10,INK)
	return st.commit()
