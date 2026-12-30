extends Node3D
const Bank := preload("res://scripts/audio/combat_sfx.gd")
var checks := 0
var failures := 0

func check(label: String, ok: bool) -> void:
	checks += 1
	if not ok:
		failures += 1
	print("[PASS] " if ok else "[FAIL] ", label)

func _ready() -> void:
	seed(149)
	var expected := randi()
	seed(149)
	var bank := Bank.build(AudioManager.SAMPLE_RATE)
	check("building combat PCM leaves global RNG alone", randi() == expected)
	var seen := {}
	for key in bank:
		var data: PackedByteArray = bank[key].data
		var peak := 0
		var energy := 0.0
		for i in range(0, data.size(), 2):
			var sample := data.decode_s16(i)
			peak = maxi(peak, absi(sample))
			energy += float(sample * sample)
		var rms := sqrt(2.0 * energy / data.size()) / 32768
		check("%s distinct repeatable PCM, bounded level and silent ends (RMS %.3f)" % [key, rms],
			data == AudioManager._bank[key].data and not seen.has(hash(data))
			and peak <= 23000 and rms > 0.04 and rms < 0.16
			and data.decode_s16(0) == 0 and data.decode_s16(data.size() - 2) == 0)
		seen[hash(data)] = true
	AudioManager.stop_all()
	AudioManager.reset_stats()
	AudioManager.clock_override_ms = 1000
	AudioManager.voice_ms_override = 5000
	var area := AttackHitbox.new()
	add_child(area)
	area.open()
	var targets: Array[Node3D] = []
	for i in 3:
		var body := Node3D.new()
		var health := Health.new()
		health.name = "Health"
		body.add_child(health)
		add_child(body)
		health.default_impact.connect(AudioManager.play_enemy_impact)
		targets.append(body)
		if i == 0:
			health.grant_invulnerability(999)
		area._try_hit(body)
		check("window target %d HP and one shared admission" % i,
			health.hp == (10 if i == 0 else 9) and AudioManager.admitted == mini(1, i) and AudioManager.dropped == 0)
		AudioManager.clock_override_ms += 200
	area.close()
	area.open()
	area._try_hit(targets[2])
	check("next window gets its own impact", AudioManager.instances("enemy_hit") == 2)
	area.close()
	Events.ritual_contact_landed.emit(Vector3.ZERO, Vector3.FORWARD, RunState.run_number - 1)
	check("old cast ignored", AudioManager.instances("ritual_hit") == 0)
	AudioManager.stop_all()
	var starts := 0
	for i in 10:
		if AudioManager.play("player_attack"):
			starts += 1
		AudioManager.clock_override_ms += 15
	check("auto swing limited across 150 ms", starts == 1)
	print("checks: %d    failures: %d\nRESULT: %s" % [checks, failures, "ALL PASS" if failures == 0 else "FAILURES PRESENT"])
	TestExit.quit(get_tree(), int(failures > 0))
