extends "res://scripts/presentation/boss_preview.gd"
## Pure view of the committed crescent footprint. The controller supplies the
## same angular gap and swept radial interval it tests for contact. No hitboxes.
const Relic := preload("res://scripts/presentation/monsters/relic.gd")
enum Mode { HIDDEN, WINDUP, ACTIVE }
const STEPS := 96
const LIFT := .075
const EDGE := .13
const MOON := Color(.80,.94,1.0)
var mode := Mode.HIDDEN
var progress := 0.0
var inner_radius := 0.0
var outer_radius := 0.0
var gap_heading := 0.0
var gap_half := 0.0
var _start := 0.0
var _limit := 0.0
var launch_width := 0.0
var variant: StringName = &""
var _aura := MOON
var _mesh := ImmediateMesh.new()
var _draw: MeshInstance3D
var _ink := StandardMaterial3D.new()

func _ready() -> void:
	top_level = true
	_ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ink.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ink.cull_mode = BaseMaterial3D.CULL_DISABLED
	_ink.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_ink.vertex_color_use_as_albedo = true
	_draw = MeshInstance3D.new()
	_draw.name = "CrescentFootprint"
	_draw.mesh = _mesh
	_draw.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_draw)
	hide_tell()
	bind_preview()

func begin(origin: Vector3, heading: float, half: float, start: float, limit: float, aura: Color,
		thickness: float = .85, kind: StringName = &"wide") -> void:
	global_position = Vector3(origin.x,LIFT,origin.z)
	gap_heading = heading
	gap_half = half
	_start = start
	_limit = limit
	launch_width = thickness
	variant = kind
	_aura = aura
	progress = 0.0
	mode = Mode.WINDUP
	set_released_spell(false)
	inner_radius = start
	outer_radius = limit
	show()
	_redraw()

func set_progress(value: float) -> void:
	if mode != Mode.WINDUP:return
	progress = clampf(value,0.,1.)
	_redraw()

func set_aura(value: Color) -> void:
	_aura = value
	if mode != Mode.HIDDEN:_redraw()

func mark_active(inner: float, outer: float) -> void:
	if mode == Mode.HIDDEN:return
	mode = Mode.ACTIVE
	set_released_spell(true)
	progress = 1.0
	inner_radius = inner
	outer_radius = outer
	_redraw()

func hide_tell() -> void:
	mode = Mode.HIDDEN
	set_released_spell(false)
	progress = 0.0
	inner_radius = 0.0
	outer_radius = 0.0
	launch_width = 0.0
	variant = &""
	_mesh.clear_surfaces()
	hide()

func _vertex(r: float, a: float, y: float, colour: Color) -> void:
	_mesh.surface_set_color(colour)
	_mesh.surface_add_vertex(Vector3(cos(a)*r,y,sin(a)*r))

func _strip(lo: float, hi: float, a: float, b: float, steps: int, colour: Color, lift: float) -> void:
	if hi<=lo or b<=a:return
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES,_ink)
	for i in steps:
		var p := lerpf(a,b,float(i)/steps)
		var q := lerpf(a,b,float(i+1)/steps)
		_vertex(hi,p,lift,colour)
		_vertex(hi,q,lift,colour)
		_vertex(lo,q,lift,colour)
		_vertex(hi,p,lift,colour)
		_vertex(lo,q,lift,colour)
		_vertex(lo,p,lift,colour)
	# Arrowheads travel with the actual damaging strip. Keep the unmarked
	# corridor open and do not widen even the last clipped sliver.
	if mode == Mode.ACTIVE and lift == 0. and hi - lo > EDGE:
		var count := 26 if variant == &"narrow" else 19
		var half := minf(.062, .20 / hi)
		for j in count:
			var angle := lerpf(a, b, (j + .5) / count)
			var ink := Color(.72, .97, 1., .94)
			for side in [-1., 1.]:
				_vertex(hi, angle, .018, ink)
				_vertex(lo, angle + half * side, .018, ink)
				_vertex(lerpf(lo, hi, .34), angle, .018, ink)
	_mesh.surface_end()

func _redraw() -> void:
	_mesh.clear_surfaces()
	if mode == Mode.HIDDEN or outer_radius<=inner_radius:return
	var a := gap_heading+gap_half
	var b := gap_heading+TAU-gap_half
	var active := mode == Mode.ACTIVE
	# Reduced mode changes emphasis, not danger dimensions, endpoints or gap.
	var reduced: bool = Accessibility.reduced
	var edge := MOON.lerp(Relic.BOW_RUNE if active else _aura,.52 if active else .25)
	var fill := Relic.BOW_RUNE.lerp(_aura,.24) if active else _aura.lerp(MOON,.40)
	var alpha := .56 if active else (.22 if reduced else lerpf(.14,.28,progress))
	_strip(inner_radius,outer_radius,a,b,STEPS,Color(fill,alpha),0.)
	var band := minf(EDGE,(outer_radius-inner_radius)*.5)
	_strip(inner_radius,inner_radius+band,a,b,STEPS,Color(edge,1.),.010)
	_strip(outer_radius-band,outer_radius,a,b,STEPS,Color(edge,1.),.010)
	# Both bright straight radial lips lie *inside* the dangerous sector.
	# The unpainted safe corridor between them remains open even at reduced FX.
	var lip := minf(.055,EDGE/maxf(outer_radius,.1))
	_strip(inner_radius,outer_radius,a,a+lip,2,Color(edge,1.),.020)
	_strip(inner_radius,outer_radius,b-lip,b,2,Color(edge,1.),.020)
	if not active:
		# Not a decorative moving precursor: this brighter, stationary strip
		# is the EXACT committed starting band. Wide and narrow therefore can
		# be read by real thickness and angular lips before release, even at
		# reduced FX. The launch's outer boundary is also an actual edge.
		var launch := minf(outer_radius,inner_radius+launch_width)
		_strip(inner_radius,launch,a,b,STEPS,Color(fill,.54 if reduced else lerpf(.39,.66,progress)),.025)
		var launch_edge:=minf(EDGE,(launch-inner_radius)*.5)
		_strip(launch-launch_edge,launch,a,b,STEPS,Color(edge,1.),.030)
