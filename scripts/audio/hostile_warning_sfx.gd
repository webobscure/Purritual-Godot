extends RefCounted
## Short original, nonmusical warning effects. Nothing sampled or downloaded:
## seeded filtered air/wood/metal transients generated once at startup. The
## different temporal envelopes and spectra identify the danger family, not a
## melody or a new timer. The caller still owns the visual and real wind-up.
const NAMES := ["warn_swipe","warn_lunge","warn_bolt","warn_cat","warn_root","warn_marsh","warn_bell",
	"warn_paw","warn_charge","warn_leap","warn_counter","warn_disc","warn_ring","warn_arc_wide","warn_arc_narrow"]
const SECONDS := [.17,.23,.20,.21,.27,.30,.25,.25,.29,.31,.22,.24,.28,.32,.20]

static func build(rate: int) -> Dictionary:
	var bank := {}
	for style in NAMES.size():
		bank[NAMES[style]] = _one_shot(style, rate)
	return bank

## A smooth localized transient without a hard click. x is normalized time.
static func _burst(x: float, center: float, width: float) -> float:
	return exp(-pow((x-center)/width,2.0))

static func _one_shot(style: int, rate: int) -> AudioStreamWAV:
	var count := int(roundf(rate * float(SECONDS[style])))
	var samples := PackedFloat32Array()
	samples.resize(count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 827431 + style*1931
	var low := 0.0
	var soft := 0.0
	var phase := 0.0
	var peak := 0.0
	var energy := 0.0
	var mean_sum := 0.0
	var fade_sum := 0.0
	for i in count:
		var t := float(i)/float(maxi(1,count-1))
		var s := float(i)/float(rate)
		var white := rng.randf_range(-1.,1.)
		low = lerpf(low,white,.16)
		soft = lerpf(soft,low,.075)
		var air := white-low
		var wood := low-soft
		var value := 0.0
		match style:
			0: # two uneven, dry claw rasps; fast melee sector
				var e := .65*_burst(t,.17,.12)+.90*_burst(t,.58,.21)
				value=(.58*wood+.31*air+.11*soft)*e
			1: # rising rush with a short dry lip; directional lunge
				var e:=pow(t,.72)*pow(1.-t,.55)*1.8
				value=(lerpf(.72*wood,.57*air,t)+.12*soft)*e+.15*air*_burst(t,.80,.08)
			2: # narrow bright electric hiss with dissonant rasp, projectile aim
				phase+=TAU*lerpf(2100.,1250.,t*t)/rate
				value=(.51*air+.10*sin(phase+2.6*wood))*(.55*_burst(t,.28,.22)+.72*_burst(t,.68,.17))
			3: # three irregular wooden catches; cat theft, not direct wound
				var e:=_burst(t,.12,.05)+.72*_burst(t,.38,.07)+.50*_burst(t,.75,.095)
				value=(.66*wood+.16*air+.28*soft)*e
			4: # deep crackling root tension, with two broad splits
				var e:=.4*_burst(t,.23,.24)+.7*_burst(t,.61,.16)+.4*_burst(t,.84,.07)
				value=(.65*wood+.20*soft+.18*air)*e
			5: # damp low bubbling/sputter; intermittent wet islands
				var e:=.75*_burst(t,.21,.16)+.55*_burst(t,.53,.10)+.9*_burst(t,.80,.15)
				phase+=TAU*lerpf(128.,390.,pow(t,.85))/rate
				value=(.80*soft+.18*wood+.10*sin(phase+4.0*wood))*e
			6: # hollow inharmonic ossuary knock, not a player's bronze strike
				var e:=_burst(t,.13,.08)+.4*_burst(t,.57,.13)
				var knock:=sin(TAU*287.*s)*.10+sin(TAU*654.3*s)*.07+sin(TAU*1168.6*s)*.045
				value=(.45*wood+.25*soft+.16*air)*e+knock*exp(-s*18.)
			7: # hammer lifted, two loose iron collars
				var e:=.65*_burst(t,.16,.13)+.80*_burst(t,.64,.22)
				var collar := .18*sin(1849.*s)+.12*sin(3962.*s)+.069*sin(9262.*s)
				value=(.68*wood+1.37*soft+.067*air+collar)*e
			8: # briar lane: gritty deep acceleration ending in a rasp
				var e:=pow(t,.5)*pow(1.-t,.38)*1.5
				var haft := (.21*sin(1376.*s)+.13*sin(2865.*s))*_burst(t,.27,.12)
				value=(.68*wood+.94*soft+lerpf(.04,.19,t)*air)*e+haft
			9: # leap: open airy intake with one thick sharp terminal crest
				var e:=.38*_burst(t,.29,.23)+.80*_burst(t,.75,.15)
				var steel := .10*sin(7574.*s)+.068*sin(12361.*s)
				value=(.21*air+.60*wood+.61*soft+steel)*e
			10: # counter pounce: two fast snaps, different rhythm than first jump
				var e:=.86*_burst(t,.16,.07)+.9*_burst(t,.63,.115)
				value=(.27*air+.6*wood+.51*soft+.137*sin(5951.*s))*e
			11: # inner disc: close abrupt sand hiss, falling into low breath
				var e:=pow(1.-t,1.3)*minf(1.,t/.10)
				value=(lerpf(.19*air,1.52*soft,t)+.43*wood+.13*sin(1722.*s)+.061*sin(3914.*s))*e
			12: # outer ring: spreading / hollow broad hiss, no pitched motif
				var e:=.74*_burst(t,.47,.30)+.48*_burst(t,.83,.09)
				value=(.19*air+.42*wood+1.3*soft+.12*sin(1722.*s)+.05*sin(7193.*s))*e
			13: # wide lunar crescent: low soft swell, wider slower duration
				var e:=pow(maxf(0.,sin(PI*t)),.8)
				var nock := _burst(t,.16,.054)*(.31*sin(2871.*s)+.16*sin(5720.*s)+.42*air)
				value=(1.34*soft+.42*wood+.041*air)*e+nock
			14: # narrow lunar crescent: short bright tearing rush
				var e:=.7*_burst(t,.22,.12)+.86*_burst(t,.68,.13)
				value=(.39*air+.48*wood+.38*soft+.14*sin(5720.*s))*e
		# Every waveform begins/ends at exact zero and has a smooth attack and
		# release. No DC offset / clipped transient enters the game mix.
		var fade := smoothstep(0.,.025,t)*smoothstep(0.,.075,1.-t)
		value*=fade
		samples[i]=value
		mean_sum+=value
		fade_sum+=fade
	# Balance any tiny finite-noise DC offset without breaking zero endpoints.
	var offset:=mean_sum/maxf(fade_sum,.00001)
	for i in count:
		var t:=float(i)/float(maxi(1,count-1))
		var fade:=smoothstep(0.,.025,t)*smoothstep(0.,.075,1.-t)
		samples[i]-=offset*fade
		energy+=samples[i]*samples[i]
		peak=maxf(peak,absf(samples[i]))
	# Modest perceptual leveling so a low-pitched warning does not disappear
	# behind the dagger; leave generous headroom to the existing master limiter.
	var rms:=sqrt(energy/maxi(1,count))
	var gain:=minf(.73/maxf(peak,.00001),.19/maxf(rms,.00001))
	var data:=PackedByteArray()
	data.resize(count*2)
	for i in count:
		data.encode_s16(i*2,int(clampf(samples[i]*gain,-1.,1.)*32767.))
	var wav:=AudioStreamWAV.new()
	wav.format=AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate=rate
	wav.stereo=false
	wav.data=data
	return wav
