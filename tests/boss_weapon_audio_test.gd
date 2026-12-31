extends Node3D
const Roster := preload("res://scripts/bosses/boss_roster.gd")
const Sfx := preload("res://scripts/audio/boss_weapon_sfx.gd")
const CUES := {
	Roster.GREAT_ONE: ["warn_paw","hammer_swing","hammer_slam","hammer_hit"],
	Roster.ORACLE: ["warn_disc","staff_swing","staff_plant","staff_hit"],
	Roster.REGENT: ["warn_charge","lance_swing","lance_rush","lance_hit"],
	Roster.BENGAL: ["warn_leap","katana_swing","katana_cut","katana_hit"],
	Roster.LUNAR: ["warn_arc_wide","bow_draw","bow_loose","arrow_hit"],
}
var checks := 0
var failures := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures += 1
	print("[PASS] " if ok else "[FAIL] ", label)

func _ready() -> void:
	_check_bank()
	for entry in Roster.CATALOG:
		for dodge in [true,false]:
			await _attack(entry,dodge)
	_check_gates()
	AudioManager.clock_override_ms = -1
	AudioManager.voice_ms_override = -1
	print("checks: ",checks,"    failures: ",failures)
	print("RESULT: ALL PASS" if failures == 0 else "RESULT: FAILURES PRESENT")
	TestExit.quit(get_tree(),int(failures > 0))

func _check_bank() -> void:
	seed(168)
	var expected := randi()
	seed(168)
	var bank := Sfx.build(AudioManager.SAMPLE_RATE)
	check(expected == randi(),"no global RNG consumed")
	var seen := {}
	for key: String in bank:
		var data: PackedByteArray = bank[key].data
		var peak := 0
		var energy := 0.
		var sum := 0.
		for i in range(0,data.size(),2):
			var x := data.decode_s16(i)
			peak = maxi(peak,absi(x))
			energy += float(x*x)
			sum += x
		var rms := sqrt(2.*energy/data.size())/32768.
		check(data == AudioManager._bank[key].data and not seen.has(hash(data))
			and peak <= 24576 and rms > .065 and rms < .19 and absf(2.*sum/data.size()) < 50.
			and data.decode_s16(0)==0 and data.decode_s16(data.size()-2)==0,
			"%s unique repeatable PCM, silent endpoints, peak %.3f, RMS %.3f" % [key,peak/32768.,rms])
		seen[hash(data)] = true

func _attack(entry: Dictionary, dodge: bool) -> void:
	var player = preload("res://scenes/entities/player.tscn").instantiate()
	add_child(player)
	player.auto_attack = false
	player.set_physics_process(false)
	player.position.z = -4.8 if entry.id == Roster.GREAT_ONE else -3.72
	var boss = load(entry.scene).instantiate()
	add_child(boss)
	boss.set_fight_active(false)
	await get_tree().physics_frame
	boss._target = player
	boss.set_fight_active(true)
	var hp: int = player.health.hp
	if dodge: player.health.grant_invulnerability(9999.)
	AudioManager.stop_all()
	AudioManager.reset_stats()
	AudioManager.clock_override_ms = 1000
	AudioManager.voice_ms_override = 4000
	match entry.id:
		Roster.GREAT_ONE: boss._enter("paw_swipe")
		Roster.ORACLE: boss._begin_pulse()
		Roster.REGENT: boss._begin_charge()
		Roster.BENGAL: boss._begin_jump(player)
		Roster.LUNAR: boss._begin_wave()
	var cues: Array = CUES[entry.id]
	var label := "%s %s " % [entry.id,"dodge" if dodge else "hit"]
	var correct_phase := false
	for i in 127:
		await get_tree().physics_frame
		AudioManager.clock_override_ms += 17
		if AudioManager.instances(cues[1]) and not AudioManager.instances(cues[2]):
			correct_phase = boss.current_state_name()=="jump_air" if entry.id==Roster.BENGAL else boss.attack_progress()<1.
	var playing := AudioManager.playing_events()
	var wanted := cues.slice(0,3) if dodge else cues+["player_hit"]
	check(correct_phase and playing == wanted and AudioManager.dropped==0,label+"one ordered cue per phase "+str(playing))
	check(player.health.hp == hp-int(not dodge),label+"health unchanged by sound")
	for i in playing.size():
		check(AudioManager._players[i].bus==AudioManager.BUS_NAMES.effects,label+playing[i]+" routed to Effects")
	boss.free()
	player.free()

func _check_gates() -> void:
	AudioManager.stop_all()
	AudioManager.weapon_windup("hammer_swing",.6,.7)
	AudioManager.play_weapon_contact(&"great_one",&"paw",RunState.run_number-1)
	AudioManager.play_weapon_contact(&"great_one",&"unattributed",RunState.run_number)
	check(AudioManager.active_voices()==0,"no late swing, stale or wrong contact")
	AudioManager.play_weapon_contact(&"bengal_huntress",&"counter_pounce",RunState.run_number)
	AudioManager.play_weapon_contact(&"veiled_oracle",&"ring",RunState.run_number)
	check(AudioManager.playing_events()==["katana_hit","staff_hit"],"counter and outer pulse retain their weapons")
	AudioManager.weapon_windup("bow_draw",.73,.02)
	Events.level_state_changed.emit("VICTORY")
	check(AudioManager.instances("bow_draw")==0,"no draw carried into victory")
