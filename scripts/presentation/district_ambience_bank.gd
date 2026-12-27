extends RefCounted
## Original environmental noise, not music or a sequence of notes. All four
## mono beds are authored with their own private fixed seed, baked once by
## the dev tool, and loaded directly at runtime. No game/world
## random sequence, sample downloads, microphone recordings or dependencies.
const RATE := 22050
const SECONDS := 8.0
const WRAP_SECONDS := .32
const IDS := [&"forest", &"swamp", &"graveyard", &"ruins"]
const TARGET_RMS := .155
const MAX_PEAK := .57
# Three RC bands, a very slow DC blocker, and irregular stochastic envelopes.
const BAND_HZ := [Vector3(76., 295., 2400.), Vector3(62., 185., 1320.),
	Vector3(48., 235., 1050.), Vector3(34., 115., 740.)]
const GRAIN_COUNTS := [15, 20, 7, 4]
const GRAIN_DURATIONS := [Vector2(.16,.42), Vector2(.055,.20), Vector2(.19,.42), Vector2(.24,.48)]

# Explicit project resource dependencies also work in sparse/exported PCKs.
const BAKED := {
	&"forest": preload("res://assets/audio/districts/forest.res"),
	&"swamp": preload("res://assets/audio/districts/swamp.res"),
	&"graveyard": preload("res://assets/audio/districts/graveyard.res"),
	&"ruins": preload("res://assets/audio/districts/ruins.res"),
}

static func load_baked() -> Dictionary:
	return BAKED.duplicate()

# Dev-only authoring method: the game does not call the generator.
static func build() -> Dictionary:
	var bank := {}
	for i in IDS.size(): bank[IDS[i]] = _texture(i)
	return bank

static func _smooth(t: float) -> float:
	t = clampf(t,0.,1.)
	return t*t*(3.-2.*t)

static func _texture(style: int) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 812071 + 431*style
	var count := int(RATE*SECONDS)
	var wrap_count := int(RATE*WRAP_SECONDS)
	var total := count+wrap_count
	var time_end := float(total)/RATE
	# Uneven foliage gusts, water pockets, stone scrapes and distant hollow
	# air are noise envelopes, never pitched calls or repeated musical beats.
	var knots := PackedFloat32Array()
	var knot_s:float = [.54,.87,.91,1.18][style]
	for i in int(ceil(time_end/knot_s))+2: knots.append(rng.randf_range(.32,1.0))
	var grains: Array[Vector3] = []
	var span: Vector2 = GRAIN_DURATIONS[style]
	for i in GRAIN_COUNTS[style]:
		var duration := rng.randf_range(span.x,span.y)
		var at := rng.randf_range(.1,time_end-duration-.02)
		grains.append(Vector3(at,at+duration,rng.randf_range(.30,1.0)))
	grains.sort_custom(func(a:Vector3,b:Vector3)->bool:return a.x<b.x)
	var raw := PackedFloat32Array()
	raw.resize(total)
	var hz:Vector3 = BAND_HZ[style]
	var alpha := Vector3(1.-exp(-TAU*hz.x/RATE),1.-exp(-TAU*hz.y/RATE),1.-exp(-TAU*hz.z/RATE))
	var dc_a := 1.-exp(-TAU*9./RATE)
	var dc := 0.
	var state := Vector3.ZERO
	var first_grain := 0
	# Warm the filters to avoid a directed transient at the start of the loop.
	for i in 1024:
		var w := rng.randf_range(-1.,1.)
		state += alpha*(Vector3(w,w,w)-state)
		dc += dc_a*(w-dc)
	var echo1 := int(.093*RATE)
	var echo2 := int(.173*RATE)
	for i in total:
		var t := float(i)/RATE
		var knot_pos := t/knot_s
		var knot_i := int(knot_pos)
		var breeze := lerpf(knots[knot_i],knots[knot_i+1],_smooth(knot_pos-knot_i))
		while first_grain<grains.size() and t>grains[first_grain].y:
			first_grain += 1
		var grain := 0.
		for k in range(first_grain,grains.size()):
			var g:Vector3=grains[k]
			if t<g.x:break
			if t>g.y:continue
			var u := (t-g.x)/(g.y-g.x)
			# Squared, rounded grain envelope: irregular and click-free.
			var arc := 4.*u*(1.-u)
			grain += g.z*arc*arc
		grain=minf(grain,1.1)
		var w := rng.randf_range(-1.,1.)
		state += alpha*(Vector3(w,w,w)-state)
		dc += dc_a*(w-dc)
		var low := state.x-dc
		var middle := state.y-state.x
		var air := state.z-state.y
		var s := 0.
		match style:
			0: # wind through leaves, with little stochastic foliage rustles
				s=1.10*low*breeze+1.25*middle*(.40+.60*breeze)+air*(.34+.97*grain)*breeze
			1: # wet, close gurgle and rounded droplets rather than bright ticks
				s=1.62*low*(.52+.48*breeze)+middle*(.40+1.65*grain)+air*(.13+.73*grain)
			2: # cold dry wind between stones, very occasional rough edges
				s=.95*low*breeze+1.72*middle*breeze+air*(.11+.78*grain)
			3: # hollow low air through ruined vaults, damped diffuse reflections
				s=2.30*low*(.45+.55*breeze)+1.02*middle*breeze+air*(.10+.47*grain)
				if i>=echo1:s+=.16*raw[i-echo1]
				if i>=echo2:s+=.08*raw[i-echo2]
		raw[i]=s
	# Use the actual continuation of the filtered stream across the wrap,
	# blending back into the opening. The seam has no sample reset/tone,
	# and its small amplitude is measured in the PCM regression.
	var sum := 0.
	for i in count:
		if i<wrap_count:raw[i]=lerpf(raw[count+i],raw[i],_smooth(float(i)/(wrap_count-1)))
		sum+=raw[i]
	var avg:=sum/count
	var sq:=0.
	var peak:=0.
	for i in count:
		var value:=raw[i]-avg
		sq+=value*value
		peak=maxf(peak,absf(value))
	var gain:=minf(TARGET_RMS/maxf(.00001,sqrt(sq/count)),MAX_PEAK/maxf(.00001,peak))
	var data:=PackedByteArray()
	data.resize(count*2)
	for i in count:
		data.encode_s16(i*2,roundi(clampf((raw[i]-avg)*gain,-MAX_PEAK,MAX_PEAK)*32767.))
	var stream:=AudioStreamWAV.new()
	stream.format=AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate=RATE
	stream.stereo=false
	stream.loop_begin=0
	stream.loop_end=count
	stream.loop_mode=AudioStreamWAV.LOOP_FORWARD
	stream.data=data
	return stream
