extends RefCounted
## Original, nonmusical one-shots. The hit and the release of the spell arrive
## in one physics tick. Give the fracture a little space *inside its PCM*.
const LENGTHS := {
	"player_attack": 0.145, "enemy_hit": 0.126, "enemy_hit_strong": 0.163,
	"boss_hit": 0.191, "player_hit": 0.265, "boss_swipe": 0.24,
	"ritual_cast": 0.245, "ritual_hit": 0.365,
}

static func build(rate: int) -> Dictionary:
	var bank := {}
	for key: String in LENGTHS:
		bank[key] = _render(key, rate)
	return bank

static func _render(key: String, rate: int) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("combat/" + key)
	var count := roundi(rate * float(LENGTHS[key]))
	var offset := roundi(rate * 0.068) if key == "ritual_hit" else 0
	var samples := PackedFloat32Array()
	samples.resize(count)
	var body := 0.0
	var bass := 0.0
	var phase := 0.0
	var peak := 0.0
	var energy := 0.0
	for i in range(offset, count):
		var s := float(i - offset) / rate
		var t := float(i - offset) / (count - offset - 1)
		var noise := rng.randf_range(-1, 1)
		body = lerpf(body, noise, 0.38)
		bass = lerpf(bass, body, 0.09)
		var grit := body - bass
		var air := noise - body
		var v := 0.0
		match key:
			"player_attack", "boss_swipe":
				# Light cloth and steel passing the ear, heavier downstroke for a paw.
				var paw := key == "boss_swipe"
				var sweep := exp(-pow((t - 0.39) / 0.24, 2.0))
				phase += TAU * lerpf(690.0, 170.0, t) / rate
				v = (grit + air * (0.32 if not paw else 0.07) + bass * (3.5 if paw else 0.7)) * sweep
				v += 0.09 * sin(phase + grit) * sweep
			"enemy_hit", "enemy_hit_strong", "boss_hit":
				# Hard edge, short wooden body, a lower hollow knock against a god.
				var root := 164.0 if key == "enemy_hit" else (87.0 if key == "boss_hit" else 118.0)
				phase += TAU * root * (1.0 + 1.65 * exp(-95.0 * s)) / rate
				v = (0.52 * sin(phase) + 0.17 * sin(2.69 * phase) + grit * 0.66) * exp(-3.9 * t)
				v += (0.55 * air + sin(16070.0 * s) * 0.21) * exp(-145.0 * s)
			"player_hit":
				# Two low, uneven pulses and a coarse fabric tear.
				phase += TAU * (74.0 + 164.0 * exp(-31.0 * s)) / rate
				v = (sin(phase) + 0.45 * sin(phase * 2.07) + 1.9 * bass) * (exp(-5.4 * t) + 0.44 * exp(-pow((t - 0.43) / 0.12, 2.0)))
				v += grit * 1.4 * exp(-29.0 * s)
			"ritual_cast":
				phase += TAU * lerpf(460.0, 1860.0, sqrt(t)) / rate
				v = (0.23 * sin(phase + 2.3 * bass) + 0.35 * air + grit) * exp(-3.0 * t)
			"ritual_hit":
				# Brittle shards over a descending pressure wave.
				phase += TAU * (119.0 + 370.0 * exp(-50.0 * s)) / rate
				v = (sin(phase) + 1.5 * grit) * exp(-7.0 * t)
				v += (0.30 * sin(8117.0 * s) + 0.18 * sin(14024.0 * s + bass)) * exp(-3.9 * t)
		v *= smoothstep(0.0, 0.003, s) * smoothstep(0.0, 0.18, 1.0 - t)
		samples[i] = v
		peak = maxf(peak, absf(v))
		energy += v * v
	var target := 0.085 if key == "player_attack" else 0.155
	var gain := minf(0.70 / peak, target / sqrt(energy / (count - offset)))
	var data := PackedByteArray()
	data.resize(count * 2)
	for i in count:
		data.encode_s16(i * 2, roundi(samples[i] * gain * 32767))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.data = data
	return wav
