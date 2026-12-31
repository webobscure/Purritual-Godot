extends MeshInstance3D
## Cosmetic geometry only. One reusable batch in a fixed world frame so
## old blade samples, ground fractures and debris never follow the wrist.
const Roster := preload("res://scripts/bosses/boss_roster.gd")
const Relic := preload("relic.gd")
const INK := preload("relic_ink.gdshader")
const CRACK := 0.
const EDGE := 1.
const GLOW := 2.
const FACET := 3.
const FLOOR := Vector3.UP*.058
const TRAIL_LIFE := .29
const MAX_SAMPLES := 48

var _batch := ImmediateMesh.new()
var _ink := ShaderMaterial.new()
var _open := false
var _active := false
var _age := 0.
var _landing_age := -1.
var _paths := [[],[]]
var _cuts := [Vector3.ZERO,Vector3.ZERO]
var _wave: Dictionary = {}
var _quiet := false
var _base := Vector3.ZERO
var _direction := Vector3.FORWARD

func setup(tint: Color) -> void:
	name = "RelicEffects"
	top_level = true
	mesh = _batch
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ink.shader = INK
	_ink.set_shader_parameter("rune",tint)
	material_override = _ink
	hide()

func clear() -> void:
	if not _active: return
	_active = false
	hide()
	_batch.clear_surfaces()
	for path in _paths: path.clear()
	_wave.clear()

func update_pose(boss: Node3D, weapons: Array[MeshInstance3D], forward: Vector3, t: float, delta: float) -> void:
	var id: StringName = boss.boss_id()
	if t < 1. or (id == Roster.LUNAR and t >= 2.):
		clear()
		return
	if not _active:
		if t >= 2.: return
		_active = true
		_age = 0.
		_landing_age = -1.
		_base = boss.global_position * Vector3(1,0,1)
		global_transform = Transform3D(Basis.IDENTITY,_base)
		if id == Roster.GREAT_ONE:
			_direction = Vector3.FORWARD.rotated(Vector3.UP,boss.attack_yaw)
		elif id == Roster.REGENT:
			_direction = forward
		elif id == Roster.LUNAR:
			_wave = boss.committed_wave()
	else:
		_age += delta
	if t >= 2.:
		_landing_age = 0. if _landing_age < 0. else _landing_age+delta
	_quiet = Accessibility.reduced
	_ink.set_shader_parameter("gain",Accessibility.flash_gain())
	_batch.clear_surfaces()
	_open = false
	match id:
		Roster.GREAT_ONE: _hammer()
		Roster.ORACLE: _seal(boss.last_pulse_kind == &"outer")
		Roster.REGENT: _lance(weapons[0],(boss.global_position-_base).dot(_direction))
		Roster.BENGAL: _blades(weapons,t)
		Roster.LUNAR: _arrows(boss.active_band())
	if _open: _batch.surface_end()
	visible = _open

func _vertex(p: Vector3, u: float, profile: float, alpha: float, heat: float) -> void:
	if not _open:
		_batch.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
		_open = true
	_batch.surface_set_color(Color(heat,0.,0.,alpha))
	_batch.surface_set_uv(Vector2(u,profile))
	_batch.surface_add_vertex(p)

func _strip(a: Vector3, b: Vector3, c: Vector3, d: Vector3, start: float, end: float,
		profile := GLOW, heat := 1.) -> void:
	_vertex(a,0.,profile,start,heat)
	_vertex(b,1.,profile,start,heat)
	_vertex(c,0.,profile,end,heat)
	_vertex(c,0.,profile,end,heat)
	_vertex(b,1.,profile,start,heat)
	_vertex(d,1.,profile,end,heat)

# A split crystal with a dark back and a hot edge.
func _shard(at: Vector3, axis: Vector3, width: Vector3, alpha: float, heat: float) -> void:
	var side := axis.cross(width).normalized()*width.length()*.7
	var tip := at+axis
	var tail := at-axis*.61
	for s in [-1.,1.]:
		var edge: Vector3 = at+width*s
		_vertex(tip,.5,FACET,alpha,heat)
		_vertex(edge,0.,FACET,alpha,heat*.22)
		_vertex(at+side,1.,FACET,alpha,heat*.81)
		_vertex(tail,.5,FACET,alpha,.04)
		_vertex(edge,0.,FACET,alpha,heat*.22)
		_vertex(at+side,1.,FACET,alpha,heat*.81)

static func _ray(a: float) -> Vector3:
	return Vector3(cos(a),0,sin(a))

func _hammer() -> void:
	if _age >= .76: return
	var origin := FLOOR + _direction*Balance.boss_preferred_range()
	var fade := 1.-smoothstep(.38,.76,_age)
	var heat := 1.-smoothstep(.1,.57,_age)
	for i in 9:
		var ray := _ray(i*TAU/9.+.17*sin(7.7*i))
		var tangent := ray.cross(Vector3.UP)
		var length := 2.29+.48*cos(i*4.9)
		var start := origin
		var width := .219
		for j in 6:
			var u := (j+1)/6.
			var reach := clampf(.13+_age*8.-j/6.,0.,1./6.)*6.
			if reach <= 0.: break
			var point := origin + ray*length*u + tangent*(.18*sin(16.7*i+8.6*j))
			var end := start.lerp(point,reach)
			var next := .036+.185*(1.-u)
			_strip(start-tangent*width,start+tangent*width,end-tangent*next,end+tangent*next,fade,fade,CRACK,heat)
			if j == 2 or j == 4:
				var fork := end+(ray*.43+tangent*.55*sin(i*3.1+j))*reach
				_strip(end-ray*next,end+ray*next,fork,fork,fade,fade*.56,CRACK,heat)
			start = end
			width = next
	if not _quiet: _scatter(origin,28,1.14,_age)

# Analytic flight under gravity. Deterministic directions without gameplay RNG.
func _scatter(origin: Vector3, count: int, mass: float, age: float) -> void:
	for i in count:
		var ray := _ray(2.4*i)
		var speed := 3.17+1.47*sin(9.1*i)
		var h := age*(speed-8.6*age)
		if h < 0.: continue
		var at := origin+ray*(.46+age*(4.42+1.72*cos(i*5.)))+Vector3.UP*h
		var size := mass*(.1+.05*sin(i*18.))
		var axis := (ray*cos(age*13.+i)+Vector3.UP*sin(age*13.+i))*size
		_shard(at,axis,ray.cross(Vector3.UP)*size*.62,1.-smoothstep(.2,.52,age),.97 if i%3 else .29)

func _blades(weapons: Array[MeshInstance3D], t: float) -> void:
	if t < 1.47: return
	var life := .11 if _quiet else TRAIL_LIFE
	for i in 2:
		var path: Array = _paths[i]
		while not path.is_empty() and _age-path[0].time > life: path.pop_front()
		if t <= 2.07:
			var blade := weapons[i].global_transform
			var tip := blade*Relic.KATANA_TIP-_base
			if path.is_empty() or tip.distance_squared_to(path[-1].tip) > .0004:
				if path.size() >= MAX_SAMPLES: path.pop_front()
				path.append({time=_age,root=blade*Vector3(0,.61,0)-_base,tip=tip})
		for j in range(1,path.size()):
			var a: Dictionary = path[j-1]
			var b: Dictionary = path[j]
			var x := 1.-smoothstep(.01,life,_age-a.time)
			var y := 1.-smoothstep(.01,life,_age-b.time)
			# Resample the outer edge between actual poses at low frame rates.
			var start: Vector3 = a.tip.lerp(a.root,x)
			var end: Vector3 = b.tip.lerp(b.root,y)
			var mid: Vector3 = a.tip.cubic_interpolate(b.tip,path[maxi(0,j-2)].tip,
				path[mini(j+1,path.size()-1)].tip,.5)
			var inner := start.lerp(end,.5)
			_strip(start,a.tip,inner,mid,x,(x+y)*.5,EDGE)
			_strip(inner,mid,end,b.tip,(x+y)*.5,y,EDGE)
	if _landing_age >= 0. and _landing_age < .49:
		for i in 2:
			if _landing_age == 0.:
				var tip := weapons[i].global_transform*Relic.KATANA_TIP
				_cuts[i] = (tip-_base)*Vector3(1,0,1)+FLOOR
			if not _quiet: _scatter(_cuts[i],9,.35,_landing_age)

func _lance(weapon: MeshInstance3D, travel: float) -> void:
	if _landing_age > .25: return
	var fade := 1.-smoothstep(.0,.25,_landing_age)
	var side := _direction.cross(Vector3.UP)
	var tip := weapon.global_transform*Relic.SPEAR_TIP-_base
	var length := minf(5.2,1.3+_age*13.)
	for k in 3:
		var prev := tip
		for i in range(1,17):
			var u := i/16.
			var angle := k*TAU/3.+u*4.3-_age*6.
			var offset := side*cos(angle)+Vector3.UP*sin(angle)
			var at := tip-_direction*length*u+offset*sqrt(u)*.86
			var w := offset*(.086+.16*u)
			_strip(prev-w,prev+w,at-w,at+w,fade*(1.05-u),fade*(1.-u))
			if i%4 == 2 and not _quiet:
				_shard(at,_direction*.32+offset*.14,offset*.081,fade*(1.-u),.94)
			prev = at

	# Thorns grow only where the charging body has already passed.
	if _quiet: return
	for i in 12:
		var dist := .58*i
		var behind := travel-dist
		if behind <= 0. or behind >= 5.2: continue
		var u := behind/5.2
		var rise := sin(PI*u)*fade
		for flank in [-1.,1.]:
			var normal: Vector3 = side*flank
			var start := FLOOR+_direction*dist+normal*(1.46+.18*cos(8.*i))
			var spike := (normal*.68+Vector3.UP*(1.04+.38*sin(i*3.88))-_direction*.62)*rise
			var w := _direction*.23*rise
			_shard(start+spike*.38,spike*.62,w,fade,.94)
			_strip(start-w,start+w,start+spike-w*.2,start+spike+w*.2,rise,fade)

func _seal(outer: bool) -> void:
	if _age > .53: return
	var fade := 1.-smoothstep(.14,.53,_age)
	var u := 1.-pow(1.-minf(1.,_age/.39),3.)
	# Inset both ends by the ribbon half-width plus chord clearance.
	var start := Balance.ORACLE_OUTER_RADIUS-.16 if outer else .22
	var end := Balance.ORACLE_INNER_RADIUS + (.16 if outer else -.16)
	var radius := lerpf(start,end,u)
	var y := FLOOR+Vector3.UP*(.12+.32*sin(u*PI))
	for i in 72:
		var a := _ray(TAU*i/72.)
		var b := _ray(TAU*(i+1)/72.)
		_strip(y+a*(radius-.15),y+a*(radius+.15),y+b*(radius-.15),y+b*(radius+.15),fade,fade)
		if i%4 == 0 and not _quiet:
			var at := y+a*radius
			var axis := Vector3.UP*(.31+.18*cos(i*4.))
			var w := a.cross(Vector3.UP)*.094
			_shard(at+axis,axis,w,fade,.96)
			_strip(at-w,at+w,at+axis*3.-w,at+axis*3.+w,fade*.85,0.)

func _arrows(band: Vector2) -> void:
	if _wave.is_empty() or band.y-band.x < .08: return
	var count := 26 if _wave.kind == &"narrow" else 19
	var span: float = TAU-2.*_wave.gap_half
	for i in count:
		# Work entirely inside each occupied angular cell and radial band.
		var ray := _ray(_wave.heading+_wave.gap_half+span*(i+.5)/count)
		var side := ray.cross(Vector3.UP)
		var h := .48+.26*sin(i*2.7+_age*4.)
		var back := ray*band.x+Vector3.UP*(h+.58)
		var front := ray*(band.y-.006)+Vector3.UP*h
		var w := side*.142
		_strip(back-w,back+w,front-w,front+w,0.,.97)
		var point := (ray-Vector3.UP*.43)*minf(.25,(band.y-band.x)*.39)
		_shard(front-point,point,w,.96,1.)
		if not _quiet:
			var feather := back.lerp(front,.45)
			_strip(feather-w,feather+w,front,front,.65,1.)
