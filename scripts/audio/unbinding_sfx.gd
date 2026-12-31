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
# Six lossless, original offline-baked one-shots. Explicit dependencies are
# available in a sparse desktop export; no per-frame DSP or runtime I/O.
const BAKED_B2 := {
	"armor_blades": preload("res://assets/audio/unbinding_b2/armor_blades.res"),
	"armor_briar": preload("res://assets/audio/unbinding_b2/armor_briar.res"),
	"armor_crystal": preload("res://assets/audio/unbinding_b2/armor_crystal.res"),
	"armor_iron": preload("res://assets/audio/unbinding_b2/armor_iron.res"),
	"armor_moon": preload("res://assets/audio/unbinding_b2/armor_moon.res"),
	"kitten_call": preload("res://assets/audio/unbinding_b2/kitten_call.res"),
}

var _rate: int
var _pcm := PackedFloat32Array()
var _rng := RandomNumberGenerator.new()

static func build(rate: int) -> Dictionary:
	var bank := BAKED_B2.duplicate()
	var take := new()
	take._rate = rate
	for key in ["boss_defeat","victory"]:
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
