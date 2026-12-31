extends Node
const Film := preload("res://scripts/presentation/unbinding/unbinding.gd")
const Sfx := preload("res://scripts/audio/unbinding_sfx.gd")
const Roster := preload("res://scripts/bosses/boss_roster.gd")
var checks := 0
var failures := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures += 1
	print("[PASS] " if ok else "[FAIL] ", label)

func _ready() -> void:
	_pcm()
	AudioManager.clock_override_ms = 100
	for entry in Roster.CATALOG:
		for quiet in [false,true]: _ending(entry.id,quiet)
	_interrupt()
	AudioManager.stop_all()
	AudioManager.clock_override_ms = -1
	print("checks: ",checks,"    failures: ",failures)
	print("RESULT: ALL PASS" if failures==0 else "RESULT: FAILURES PRESENT")
	TestExit.quit(get_tree(),int(failures>0))

func _pcm() -> void:
	seed(277)
	var expected := randi()
	seed(277)
	var bank := Sfx.build(AudioManager.SAMPLE_RATE)
	check(randi()==expected,"sound design leaves gameplay RNG alone")
	var seen := {}
	var levels := {}
	for key: String in bank:
		var data: PackedByteArray = bank[key].data
		var energy := 0.
		var peak := 0
		var sum := 0.
		for i in range(0,data.size(),2):
			var value := data.decode_s16(i)
			energy += float(value*value)
			sum += value
			peak = maxi(peak,absi(value))
		var rms := sqrt(2.*energy/data.size())/32768.
		levels[key] = rms
		check(not seen.has(hash(data)) and data==AudioManager._bank[key].data and
			data.decode_s16(0)==0 and data.decode_s16(data.size()-2)==0 and
			peak<=24576 and absf(2.*sum/data.size())<50. and rms>.025,
			"%s unique reproducible PCM with silent edges, rms %.4f, peak %.3f" % [key,rms,peak/32768.])
		seen[hash(data)] = true
	for key: String in Sfx.BREAKS.values():
		check(levels.kitten_call<levels[key]*.62,key+" leaves a quieter kitten")

func _ending(id: StringName, quiet: bool) -> void:
	var film := Film.new()
	film.boss_id = id
	film.reduced = quiet
	AudioManager.stop_all()
	AudioManager.reset_stats()
	var label := String(id)+(" reduced " if quiet else " ")
	var key: String = Sfx.BREAKS[id]
	var first := Film.SHRINK_BEGIN
	var call := Film.CAT_AT_TIME if quiet else Film.TAKEOFF
	film._sound_at(first-.001)
	check(AudioManager.active_voices()==0,label+"no early crash")
	film._sound_at(first)
	film._sound_at(first+.06)
	film._sound_at(call-.001)
	check(AudioManager.playing_events()==[key] and AudioManager._players[0].bus==AudioManager.BUS_NAMES.effects,
		label+"one matching fracture on Effects")
	AudioManager.clock_override_ms += roundi((call-first)*1000.)
	film._sound_at(call)
	film._sound_at(call+.04)
	film._sound_at(Film.TOTAL)
	check(AudioManager.instances("kitten_call")==1 and AudioManager.admitted==2 and AudioManager.dropped==0,
		label+"exactly one call as the cat emerges")
	var slot := AudioManager.playing_events().find("kitten_call")
	check(slot>=0 and AudioManager._players[slot].bus==AudioManager.BUS_NAMES.environment and
		is_equal_approx(AudioManager._players[slot].pitch_scale,Sfx.PITCH[id]),label+"cat voice on Environment")
	AudioManager.stop_unbinding()
	check(AudioManager.active_voices()==0,label+"skip retires both sounds")
	AudioManager.play("player_hit")
	check(AudioManager._players[0].pitch_scale==1.,label+"reused voice returns to normal pitch")
	film.free()

func _interrupt() -> void:
	AudioManager.stop_all()
	var film := Film.new()
	film.boss_id = Roster.ORACLE
	film._sound_at(Film.TAKEOFF+.04)
	check(AudioManager.playing_events()==["kitten_call"],"a hitch skips the missed crash")
	AudioManager.play("player_hit")
	AudioManager.stop_unbinding()
	check(AudioManager.playing_events()==["player_hit"],"unrelated effects survive ending cleanup")
	film.free()
	AudioManager.stop_all()
	film = Film.new()
	film.boss_id = Roster.BENGAL
	AudioManager.set_enabled(false)
	film._sound_at(Film.SHRINK_BEGIN)
	film._sound_at(Film.TAKEOFF)
	AudioManager.set_enabled(true)
	film._sound_at(Film.TAKEOFF+.08)
	check(AudioManager.active_voices()==0,"no backlog on re-enable")
	film.free()
