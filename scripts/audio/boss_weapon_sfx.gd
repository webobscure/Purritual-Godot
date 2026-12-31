extends RefCounted
## Original mono foley, rendered once. A swing can finish without a wound.
## The leading edge of each release is the controller's actual release tick.
const LEAD := {
	"hammer_swing": .225, "staff_swing": .31, "lance_swing": .32,
	"katana_swing": .245, "bow_draw": .72,
}
const LENGTHS := {
	"hammer_swing": .28, "hammer_slam": .79, "hammer_hit": .32,
	"staff_swing": .38, "staff_plant": .67, "staff_pull": .65, "staff_hit": .36,
	"lance_swing": .39, "lance_rush": .46, "lance_hit": .30,
	"katana_swing": .31, "katana_cut": .49, "katana_hit": .27,
	"bow_draw": .76, "bow_loose": .52, "arrow_hit": .28,
}
const CONTACTS := {
	&"great_one": {&"paw": "hammer_hit"},
	&"veiled_oracle": {&"ring": "staff_hit", &"disc": "staff_hit"},
	&"briar_regent": {&"trample": "lance_hit"},
	&"bengal_huntress": {&"pounce": "katana_hit", &"counter_pounce": "katana_hit"},
	&"lunar_guardian": {&"lunar_arc": "arrow_hit"},
}

static func build(rate: int) -> Dictionary:
	var bank := {}
	for key: String in LENGTHS:
		bank[key] = _render(key, rate)
	return bank

static func _burst(s: float, center: float, width: float) -> float:
	var x := (s-center)/width
	return exp(-x*x)

# A fast fall in pitch under load followed by a much slower body decay.
static func _thump(s: float, hz: float, decay: float) -> float:
	var phase := TAU*hz*(s+.022*(1.-exp(-85.*s)))
	return (sin(phase)+.42*sin(phase*2.08)+.19*sin(phase*3.23))*exp(-decay*s)

static func _render(key: String, rate: int) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("relic/"+key)
	var count := roundi(float(LENGTHS[key])*rate)
	# Keep the edge of the release and the hurt cue intelligible when a
	# contact arrives on the same tick. This is PCM, not a delayed callback.
	var offset := roundi(.052*rate) if key.ends_with("_hit") else 0
	var samples := PackedFloat32Array()
	samples.resize(count)
	var body := 0.
	var low := 0.
	var air := 0.
	var phase := 0.
	var clatter := 0.
	var string_period := roundi(rate/156.)
	var creak := 0.
	var flex := 0.
	# Short, unequal stone reflections give even a mono blow a sense of size.
	var early := roundi(.027*rate)
	var late := roundi(.047*rate)
	for i in range(offset,count):
		var s := float(i-offset)/rate
		var t := float(i)/(count-1)
		var noise := rng.randf_range(-1.,1.)
		air = lerpf(air,noise,.61)
		body = lerpf(body,air,.19)
		low = lerpf(low,body,.045)
		var grit := body-low
		var edge := air-body
		clatter *= .984
		if rng.randf() < .0019: clatter = rng.randf_range(.2,1.)
		var v := 0.
		match key:
			"hammer_swing":
				# The broad head pushes a mass of air ahead of a short iron scrape.
				phase += TAU*lerpf(290.,64.,smoothstep(.2,.79,t))/rate
				v = (5.*low+.7*grit+.29*sin(phase+2.*body))*_burst(s,.162,.065)
				v += (edge*.24+.42*grit)*_burst(s,.036,.023)
			"hammer_slam":
				# Stone fracture, iron collar, then settling debris below the crack.
				v = 1.32*_thump(s,57.,6.8) + 3.6*low*exp(-5.4*s)
				v += (2.1*grit+1.35*edge)*exp(-48.*s)
				v += (.27*sin(1911.*s)+.19*sin(4289.*s)+.13*sin(9134.*s))*exp(-15.*s)
				v += (grit+.78*edge)*clatter*exp(-4.2*s)
			"hammer_hit":
				v = (.68*edge+1.7*grit)*exp(-39.*s)+_thump(s,109.,16.)
				v += (grit+low*2.)*_burst(s,.086,.029)
			"staff_swing":
				phase += TAU*lerpf(142.,298.,t*t)/rate
				v = (2.7*low+.48*grit+.17*sin(phase+body*3.))*_burst(s,.239,.094)
				v += (.095*sin(5125.*s)+.084*sin(8149.*s))*_burst(s,.15,.092)
			"staff_plant", "staff_pull":
				# A hollow ferrule against stone. The outer seal pulls air inward.
				var pull := key == "staff_pull"
				v = _thump(s,79. if pull else 103.,9.) + (grit+edge*.72)*exp(-52.*s)
				v += (.37*sin(1722.*s)+.17*sin(3914.*s)+.10*sin(7193.*s))*exp(-7.3*s)
				phase += TAU*lerpf(470.,92.,sqrt(1.-t if pull else t))/rate
				v += (3.4*low+.65*grit+.38*sin(phase+low))*_burst(s,.254 if pull else .09,.141)
			"staff_hit":
				v = _thump(s,138.,18.) + (.56*edge+grit)*exp(-20.*s)
				v += (.3*sin(6341.*s)+.16*sin(10489.*s))*exp(-11.*s)
			"lance_swing":
				# Gripping and sliding a long, flexing wooden haft.
				v = (grit+.33*edge+.41*sin(1851.*s+grit))*(_burst(s,.047,.018)+.7*_burst(s,.104,.012))
				v += (2.2*low+.85*grit+.28*edge)*_burst(s,.239,.067)
			"lance_rush":
				phase += TAU*(155.+770.*exp(-14.*s))/rate
				v = .69*_thump(s,91.,18.) + (.9*grit+.82*edge)*exp(-28.*s)
				v += (3.7*low+.63*grit+.38*sin(phase+grit*1.65))*_burst(s,.125,.116)
			"lance_hit":
				v = 1.2*_thump(s,124.,22.) + (1.7*edge+1.2*grit)*exp(-66.*s)
				v += (.37*sin(2358.*s)+.21*sin(6921.*s)+grit)*exp(-13.*s)
			"katana_swing":
				# The second blade crosses the first slightly later and lower.
				phase += TAU*lerpf(1760.,306.,sqrt(t))/rate
				v = (edge*.72+grit+.18*sin(phase))*_burst(s,.111,.038)
				v += (grit*1.35+edge*.39+low*1.3+.24*sin(.71*phase))*_burst(s,.196,.041)
			"katana_cut":
				v = _thump(s,88.,16.) + (1.4*grit+edge*.86)*exp(-45.*s)
				v += (.13*sin(7567.*s)+.11*sin(12349.*s))*exp(-10.*s)
				var second := maxf(0.,s-.061)
				v += (1.4*edge+.63*grit)*_burst(s,.073,.014)
				v += (.15*sin(5948.*second)+.08*sin(14892.*second))*exp(-12.*second)
			"katana_hit":
				v = (edge+grit)*exp(-46.*s)+_thump(s,146.,28.)
				v += (1.15*grit+.68*edge)*_burst(s,.059,.019)
			"bow_draw":
				# Uneven short catches excite a damped wooden limb. The
				# fingers hold still briefly before the string is let go.
				var grain := noise if rng.randf() < .005+.005*t else 0.
				var tension := (385.+265.*t+48.*low)*TAU/rate
				var next := 1.943*cos(tension)*creak-.944*flex+grain*tension
				flex = creak
				creak = next
				var pull := .94*_burst(s,.084,.025)+_burst(s,.21,.048)+.75*_burst(s,.41,.035)+.56*_burst(s,.548,.02)
				v = (creak+1.2*grain+.51*grit+.35*edge*clatter)*pull
				v += (.6*low+.21*grit)*_burst(s,.32,.184)
			"bow_loose":
				# A plucked string loses its highest modes each round trip.
				if i < string_period:
					v = .92*edge+1.8*body
				else:
					var tap := i-string_period
					v = .789*lerpf(samples[tap],samples[tap+1],.5)
				v += .73*_thump(s,131.,24.) + (.8*edge+grit)*exp(-66.*s)
				v += (.39*grit+.52*low+.18*edge)*_burst(s,.116,.058)
			"arrow_hit":
				v = (1.8*edge+grit)*exp(-74.*s)+_thump(s,167.,26.)
				v += (.31*sin(2871.*s)+.23*sin(5720.*s)+.56*grit)*exp(-18.*s)
		if key != "bow_loose":
			if i >= early: v += .17*samples[i-early]
			if i >= late: v -= .12*samples[i-late]
		samples[i] = tanh(v*1.18)*smoothstep(0.,.0016,s)
	return _level(samples,rate)

static func _level(samples: PackedFloat32Array, rate: int) -> AudioStreamWAV:
	var mean := 0.
	var energy := 0.
	var peak := 0.
	for value in samples: mean += value
	mean /= samples.size()
	for i in samples.size():
		var fade := smoothstep(0.,.002*rate,i)*smoothstep(0.,.047*rate,samples.size()-1-i)
		var x := (samples[i]-mean)*fade
		samples[i] = x
		peak = maxf(peak,absf(x))
		energy += x*x
	var gain := minf(.75/peak,.183/sqrt(energy/samples.size()))
	var data := PackedByteArray()
	data.resize(2*samples.size())
	for i in samples.size():
		data.encode_s16(i*2,roundi(samples[i]*gain*32767.))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.data = data
	return wav
