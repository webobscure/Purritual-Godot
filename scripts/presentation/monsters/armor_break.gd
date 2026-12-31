extends RefCounted
## Sample once from the kneeling pose. All motion is relative to that pose,
## including when the director advances several beats in a single frame.
const Roster := preload("res://scripts/bosses/boss_roster.gd")

enum Part { BOOT, ARM, SHOULDER, CROWN, MASK, CHEST, WEAPON }

class Plate:
	var node: MeshInstance3D
	var rest: Transform3D
	var ink: ShaderMaterial
	var kind: Part
	var side: float
	var delay: float
	var radius: float
	var phase: float

var _id: StringName
var _plates: Array[Plate] = []
var _traces := ImmediateMesh.new()
var _glints := MeshInstance3D.new()

func build(shell: Node3D, id: StringName, sides: Array, weapons: Array[MeshInstance3D], tint: Color) -> void:
	_id = id
	# Split the actual embossed meshes on a complementary, jagged seam.
	# Each piece gets an independent material only after combat ends.
	for label in ["Skull","Jaw","Torso"]:
		var left: MeshInstance3D = shell.get_node(label)
		var right := MeshInstance3D.new()
		right.mesh = left.mesh
		right.material_override = left.material_override
		right.layers = left.layers
		right.transform = left.transform
		right.name = label+"Shard"
		shell.add_child(right)
		var kind := Part.CHEST if label=="Torso" else Part.MASK
		_add(left,kind,-1.)
		_add(right,kind,1.)
	for i in 2:
		var s := -1. if i==0 else 1.
		var side = sides[i]
		_add(side.horn,Part.CROWN,s)
		_add(side.pauldron,Part.SHOULDER,s)
		for piece in [side.thigh,side.shin,side.foot]: _add(piece,Part.BOOT,s)
		for piece in [side.arm,side.forearm,side.hand]: _add(piece,Part.ARM,s)
		if i<weapons.size():
			# The weapon slips free of the hand. Its own string stays attached.
			weapons[i].reparent(shell,true)
			_add(weapons[i],Part.WEAPON,s)
	_glints.name = "RuneFragments"
	_glints.mesh = _traces
	_glints.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var ink := ShaderMaterial.new()
	ink.shader = preload("relic_ink.gdshader")
	ink.set_shader_parameter("rune",tint)
	_glints.material_override = ink
	shell.add_child(_glints)

func _add(node: MeshInstance3D, kind: Part, side: float) -> void:
	var p := Plate.new()
	p.node = node
	p.rest = node.transform
	p.kind = kind
	p.side = side
	p.phase = fmod(_plates.size()*.618034,1.)
	p.radius = [.47,.33,.62,.48,.42,.55,.24][kind]
	p.ink = node.material_override.duplicate()
	node.material_override = p.ink
	for child in node.get_children():
		if child is MeshInstance3D and child.material_override is ShaderMaterial and child.material_override.shader==p.ink.shader:
			child.material_override = p.ink
	if kind in [Part.MASK,Part.CHEST]:
		var tilt := 0.
		if _id==Roster.BENGAL: tilt = .72 if kind==Part.MASK else -.72
		p.ink.set_shader_parameter("cut",Vector3(1.,tilt,-tilt if kind==Part.CHEST else 0.)*side)
	match _id:
		Roster.GREAT_ONE: p.delay = .18 if kind in [Part.MASK,Part.CROWN] else .02
		Roster.ORACLE: p.delay = .13 if kind==Part.BOOT else .02
		Roster.REGENT: p.delay = .21 if kind in [Part.MASK,Part.CHEST] else .0
		Roster.BENGAL: p.delay = .02 if side<0. else .22
		Roster.LUNAR: p.delay = .04+.16*clampf(p.rest.origin.y/2.,0.,1.)
	if kind==Part.WEAPON and _id!=Roster.BENGAL: p.delay = 0.
	if kind not in [Part.MASK,Part.CHEST]: p.delay += .065*p.phase
	_plates.append(p)

func sample(u: float) -> void:
	for p in _plates:
		var t := clampf((u-p.delay)/(1.-p.delay),0.,1.)
		var s := p.side
		var xf := p.rest
		var spin := Vector3.ZERO
		var d := Vector3.ZERO
		var high := p.kind in [Part.CROWN,Part.MASK,Part.SHOULDER]
		var core := p.kind in [Part.CHEST,Part.MASK]
		var speed := 1.+p.phase*.42
		match _id:
			Roster.GREAT_ONE:
				# Plates hit the stones in order, rebound once, then settle.
				var flight := minf(1.,t/.54)
				var bounce := clampf((t-.54)/.21,0.,1.)
				var height := 1.15 if high else .28
				if p.kind==Part.WEAPON: height = .04
				d.y = (p.radius-xf.origin.y)*flight*flight + height*4.*flight*(1.-flight)
				d.y += .14*height*4.*bounce*(1.-bounce)
				d.x = s*(1.55 if core else 1.)*speed*(1.-pow(1.-t,3.))
				d.z = (.38+p.phase)*flight
				spin = Vector3(.68*flight,0,-s*.94*flight)
			Roster.ORACLE:
				# The two halves are drawn into the same rising vortex.
				var angle := t*3.55
				var offset := xf.origin+Vector3(s*1.52,0,.68)*sin(PI*t)
				d = offset.rotated(Vector3.UP,angle)-xf.origin
				d.y = t*(3.25+speed)
				# Keep the closest arc above the kitten on the near side.
				d.y += maxf(0.,d.z)*smoothstep(.0,.36,t)
				if p.kind==Part.BOOT: d.y += 1.24*smoothstep(.0,.31,t)
				spin = Vector3(.45*t,angle,-s*t)
			Roster.REGENT:
				# Each row of thorns hinges out from the roots.
				var open := smoothstep(0.,.58,t)
				var reach := 2.12 if high else (1.34 if core else .8)
				d = Vector3(s*reach*open,reach*sin(PI*t)-1.5*t*t,(1.4*p.phase-.34)*open)
				spin = Vector3(-.34*open,s*.39*open,-s*open*1.75)
			Roster.BENGAL:
				# Opposing diagonal cuts arrive a fraction of a second apart.
				var slash := 1.-pow(1.-t,4.)
				d = Vector3(s*slash*speed*1.88,(1.18 if high else .42)*slash-1.42*t*t,s*slash*.88)
				spin = Vector3(s*t*1.54,s*slash*.84,-s*slash)
			Roster.LUNAR:
				# Lift along the limbs of a crescent, tips inward at the top.
				var arc := t*PI
				d = Vector3(s*1.76*sin(arc)*speed,3.5*(1.-cos(arc))*.5,t*(1.+p.phase))
				spin = Vector3(.7*t,s*t,s*arc)
		xf.origin += d
		xf.origin.y = maxf(minf(p.radius,p.rest.origin.y),xf.origin.y)
		xf.basis = Basis.from_euler(spin)*xf.basis
		p.node.transform = xf
		var power := 1.-smoothstep(.0,.45 if core else .35,t)
		var erosion := smoothstep(.19+.15*p.phase,.90+.1*p.phase,t)
		p.ink.set_shader_parameter("rune_power",power)
		p.ink.set_shader_parameter("erosion",erosion)
		p.node.visible = erosion<1.
	_draw_traces(u)

# One short-lived batch of embers, in local space so the shattered relic
# and the marks share a facing. No particles or timers survive a skip.
func _draw_traces(u: float) -> void:
	_traces.clear_surfaces()
	_glints.visible = u>0. and u<.76
	if not _glints.visible: return
	_traces.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 48:
		var s := -1. if i%2==0 else 1.
		var q := float(i>>1)/23.
		var t := clampf((u-.14*q)/.62,0.,1.)
		var at := Vector3.ZERO
		var axis := Vector3.UP
		var a := TAU*q+.053*sin(14.1*i)
		match _id:
			Roster.GREAT_ONE:
				axis = Vector3(cos(a),0,sin(a))
				at = axis*(.72+3.1*t)+Vector3(0,.1+3.6*t*(1.-t)*(.55+.4*s),-.69)
			Roster.ORACLE:
				axis = Vector3(cos(a),.35,-sin(a)).rotated(Vector3.UP,t*5.2)
				at = axis*(2.5-t)+Vector3.UP*(3.4*t+.45*s)
			Roster.REGENT:
				axis = Vector3(s*(.55+q),1.6-q,.27*cos(a*3.)).normalized()
				at = Vector3(1.05*s,.15,.45*sin(a))+axis*(.7+t*2.7)
			Roster.BENGAL:
				t = clampf((u-(.20 if s>0. else 0.))/.48,0.,1.)
				axis = Vector3(s,.68,0).normalized()
				at = Vector3(0,1.52,-2.36)+axis*(q-.5)*(3.6+3.*t)
			Roster.LUNAR:
				var angle := (q-.5)*2.65
				axis = Vector3(s*cos(angle),sin(angle),0)
				at = Vector3(s*(.68+1.67*cos(angle)),2.28+1.93*sin(angle),-1.84+t)
		var w := (.060+.026*sin(i*7.31))*sin(PI*t)
		var side := axis.cross(Vector3.BACK if absf(axis.z)<.92 else Vector3.UP).normalized()*w
		var tip := axis*w*(3.4+1.6*cos(i*4.))
		_traces.surface_set_color(Color(.94,0.,0.,.94*sin(PI*t)))
		for v in [at-tip,at-side,at+side,at+tip,at+side,at-side]:
			_traces.surface_set_uv(Vector2(.5,3.))
			_traces.surface_add_vertex(v)
	_traces.surface_end()
