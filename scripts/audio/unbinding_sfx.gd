extends RefCounted
## Original mono foley. Time offsets within each recording are seconds
## relative to the first fracture, independent of the combat clock.
const BREAKS := {
	&"great_one": "armor_iron",
	&"veiled_oracle": "armor_crystal",
	&"briar_regent": "armor_briar",
	&"bengal_huntress": "armor_blades",
	&"lunar_guardian": "armor_moon",
}
const PITCH := {
	&"great_one": .96, &"veiled_oracle": 1.06, &"briar_regent": .91,
	&"bengal_huntress": 1.11, &"lunar_guardian": 1.,
}
var _rate: int
var _pcm := PackedFloat32Array()
var _rng := RandomNumberGenerator.new()

static func build(rate: int) -> Dictionary:
	var bank := {}
	var take := new()
	take._rate = rate
	for key in ["boss_defeat","victory","kitten_call"] + BREAKS.values():
		take._rng.seed = hash("unbinding/"+key)
		bank[key] = take._render(key)
	return bank

func _render(key: String) -> AudioStreamWAV:
	_pcm.resize(roundi(1.34*_rate))
	_pcm.fill(0.)
	var level := .145
	match key:
		"boss_defeat":
			# Body giving way, a buckle breaking under tension.
			_knock(0.,61.,1.1)
			_rasp(.012,.006,.42,.71,.13)
			_ring(.068,149.,.27,.28)
			_ring(.092,359.,.16,.11)
			_knock(.29,86.,.35)
			level = .106
		"victory":
			# Air leaving the seal behind the body impact.
			_rasp(.06,.30,.8,.39,.09)
			_rasp(.34,.18,.72,.26,.24)
			level = .054
		"armor_iron":
			# Heavy iron halves wrench apart, then hit stone out of step.
			_rasp(0.,.04,.46,.91,.46)
			_ring(.035,287.,.14,.28)
			for strike in [Vector3(.09,54.,1.),Vector3(.34,73.,.8),Vector3(.76,65.,.26),Vector3(.91,91.,.13)]:
				_knock(strike.x,strike.y,strike.z*.77)
				_ring(strike.x,strike.y*5.4,.094,strike.z*.24)
				_ring(strike.x,strike.y*9.15,.095,strike.z*.18)
				_ring(strike.x,strike.y*10.8,.086,strike.z*.19)
				_rasp(strike.x,.001,.24,strike.z*1.25,.39)
			_chips(.10,.71,37,1010.,.28)
		"armor_crystal":
			# Glass crazes and splinters rise in the wake of a hollow gust.
			_knock(.02,152.,.43)
			_rasp(0.,.13,.53,.42,.39)
			_ring(.032,873.,.33,.16)
			_ring(.033,1401.,.24,.12)
			_chips(.034,.65,36,1490.,.21)
			_rasp(.26,.17,.48,.21,.65)
			level = .093
		"armor_briar":
			# Dry splitting fibres, then three hollow branch snaps.
			_rasp(0.,.04,.69,.66,.29)
			for i in 49:
				var at := .015+.71*pow(_rng.randf(),1.6)
				var strength := _rng.randf_range(.2,.8)*(1.-at)
				_rasp(at,.001,_rng.randf_range(.01,.055),strength,.86)
				_ring(at,_rng.randf_range(510.,2100.),.012,strength*.5)
			for at in [.067,.224,.426]:
				_knock(at,_rng.randf_range(152.,208.),.51)
				_rasp(at,.001,.065,1.3,.57)
		"armor_blades":
			# Left and right cuts follow the stagger in ArmorBreak.
			for i in 2:
				var at := .33*i
				_rasp(at,.047,.21,.93,.76)
				_rasp(at+.052,.002,.07,1.03,.86)
				_knock(at+.054,134.-34.*i,.56)
				_ring(at+.05,1217.-347.*i,.16,.29)
				_ring(at+.051,2773.-732.*i,.083,.15)
				_chips(at+.072,.19,7,1730.,.13)
			level = .114
		"armor_moon":
			# A broken bowstring, flexing metal, a dispersing silver tail.
			_rasp(.0,.012,.2,.62,.56)
			_knock(.048,112.,.5)
			_ring(.041,218.,.28,.21)
			_ring(.046,453.,.23,.19)
			_ring(.049,1054.,.14,.12)
			_rasp(.091,.24,.63,.61,.12)
			_chips(.21,.56,19,2120.,.112)
			level = .108
		"kitten_call":
			_pcm.resize(roundi(.61*_rate))
			_meow()
			level = .044
	return _finish(level)

# A short, slightly descending resonance. Upper modes die first.
func _ring(at: float, hz: float, life: float, amp: float) -> void:
	var start := roundi(at*_rate)
	var step := TAU*hz/_rate
	var decay := exp(-1./(life*_rate))
	var bend := 1.
	var phase := 0.
	for i in range(start,mini(_pcm.size(),start+roundi(5.*life*_rate))):
		phase += step*(1.+.035*bend)
		_pcm[i] += amp*sin(phase)*minf(1.,(i-start)/12.)
		amp *= decay
		bend *= .998

func _knock(at: float, hz: float, amp: float) -> void:
	var start := roundi(at*_rate)
	for i in range(start,mini(_pcm.size(),start+int(.55*_rate))):
		var t := float(i-start)/_rate
		var phi := TAU*hz*(t+.016*(1.-exp(-115.*t)))
		_pcm[i] += amp*(sin(phi)+.44*sin(2.17*phi)+.21*sin(3.88*phi))*exp(-11.*t)

func _rasp(at: float, attack: float, tail: float, amp: float, texture: float) -> void:
	var start := roundi(at*_rate)
	var mid := 0.
	var low := 0.
	for i in range(start,mini(_pcm.size(),start+roundi((attack+tail)*_rate))):
		var t := float(i-start)/_rate
		var n := _rng.randf_range(-1.,1.)
		mid = lerpf(mid,n,.26)
		low = lerpf(low,mid,.044)
		var noise := lerpf(3.8*low+.75*mid,n*.66+mid-low,texture)
		var env := smoothstep(0.,attack,t)*pow(maxf(0.,1.-maxf(0.,t-attack)/tail),2.)
		_pcm[i] += amp*noise*env

func _chips(at: float, span: float, count: int, hz: float, amp: float) -> void:
	for i in count:
		var t := _rng.randf()
		var start := at+span*t
		var f := hz*_rng.randf_range(.77,1.74)
		var gain := amp*(1.-.86*t)*_rng.randf_range(.36,1.)
		var life := _rng.randf_range(.032,.119)
		_ring(start,f,life,gain)
		_ring(start,f*1.83,life*.46,gain*.46)
		_rasp(start,.001,.021,gain*2.7,.84)

# Nasal onset, an opening vowel and a soft, breathy falling tail.
# The resonances move separately from the irregular vocal fold pulse.
func _meow() -> void:
	var phase := 0.
	var breath := 0.
	var flutter := 0.
	for i in _pcm.size():
		var t := float(i)/_rate
		var mouth := smoothstep(.095,.22,t)*(1.-smoothstep(.285,.475,t))
		var tail := smoothstep(.194,.463,t)
		var n := _rng.randf_range(-1.,1.)
		breath = lerpf(breath,n,.37)
		flutter = lerpf(flutter,n,.009)
		var pitch := 526.+182.*smoothstep(.0,.072,t)+112.*smoothstep(.095,.152,t)-381.*tail
		pitch += 22.*sin(42.*t)+8.*sin(139.*t)+172.*flutter
		phase += TAU*pitch/_rate
		var value := .78*sin(phase)+.12*sin(phase*.5)*tail
		var onset := smoothstep(.062,.101,t)
		for h in range(2,10):
			var hz := pitch*h
			var a := (hz-(780.+747.*mouth))/365.
			var b := (hz-(3420.-1670.*tail))/510.
			var c := (hz-4770.)/590.
			var formant := .87/(1.+a*a)+.84/(1.+b*b)+.37/(1.+c*c)
			value += sin(h*phase+.3*h)*formant*(.11+.95*onset)*2.22/h
		var env := smoothstep(.004,.033,t)*(.35+.65*onset)*(1.-smoothstep(.24,.57,t))
		var pulse := .8+1.24*flutter+tail*.17*sin(phase*.5)
		_pcm[i] = env*(value*pulse+breath*(.094+.3*tail))

func _finish(level: float) -> AudioStreamWAV:
	var energy := 0.
	var peak := 0.
	var dc := 0.
	var near := roundi(.022*_rate)
	var far := roundi(.049*_rate)
	for i in _pcm.size():
		var x := _pcm[i]
		if i>=near: x += .16*_pcm[i-near]
		if i>=far: x -= .12*_pcm[i-far]
		dc = lerpf(dc,x,.005)
		var edge := smoothstep(0.,.003*_rate,i)*smoothstep(0.,.068*_rate,_pcm.size()-1-i)
		x = tanh(x-dc)*edge
		_pcm[i] = x
		energy += x*x
		peak = maxf(peak,absf(x))
	var gain := minf(.75/peak,level/sqrt(energy/_pcm.size()))
	var bytes := PackedByteArray()
	bytes.resize(_pcm.size()*2)
	for i in _pcm.size(): bytes.encode_s16(i*2,roundi(_pcm[i]*gain*32767.))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = _rate
	wav.data = bytes
	return wav
