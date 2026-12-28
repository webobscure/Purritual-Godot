extends SceneTree
## External probe exercises both source and compiled PCK. No test scene shipped.
## Writes only the dedicated profile created by test-ritual-score.sh.
var checks := 0
var failures := 0
var score: Node
var mixer: Node
var capture: AudioEffectCapture
const MUSIC := &"Ritual Music"

func _initialize() -> void:
	call_deferred("_probe")

func check(ok: bool, words: String) -> void:
	checks += 1
	print("[", "PASS" if ok else "FAIL", "] ", words)
	if not ok: failures += 1

func settle(sec: float) -> void:
	await create_timer(sec, true, false, true).timeout

func active() -> int:
	var n := 0
	for d: AudioStreamPlayer in score.decks:
		if d.playing: n += 1
	return n

func rms() -> float:
	capture.clear_buffer()
	await settle(.24)
	var samples := capture.get_buffer(capture.get_frames_available())
	var total := 0.0
	for frame in samples: total += frame.length_squared()*.5
	return sqrt(total / maxi(1,samples.size()))

func _probe() -> void:
	if not FileAccess.file_exists("user://.disposable-score"):
		push_error("refuse non-disposable profile"); quit(1); return
	score = root.get_node("RitualScore")
	mixer = root.get_node("AudioManager")
	change_scene_to_file("res://scenes/ui/title_menu.tscn")
	await scene_changed
	await settle(1.5)
	check(score.requested == &"threshold" and active()==1, "cold title owns one audible score")
	for data in [["threshold",64,true],["ashen_crown",48,true],["first_breath",26,false]]:
		var stream := load("res://assets/audio/score/%s.ogg" % data[0]) as AudioStreamOggVorbis
		check(stream!=null and absf(stream.get_length()-float(data[1]))<.01 and stream.loop==data[2], "imported stream "+String(data[0])+" has correct length and loop")
	check(score.decks.size()==2 and mixer.get_child_count()==8 and AudioServer.get_bus_send(AudioServer.get_bus_index(MUSIC))==&"Master", "two bounded music decks; unchanged eight SFX slots; independent route to Master")
	mixer.call("set_enabled",false)
	check(active()==0,"disabling mixer stops music immediately")
	mixer.call("set_enabled",true)
	await settle(.15)
	check(active()==1 and score.requested==&"threshold","reenabling inside unchanged scene restores exact applicable cue")
	var title := current_scene
	var deck:AudioStreamPlayer = score.decks[score._target]
	var before := deck.get_playback_position()
	title.call("_begin",true)
	await settle(.21)
	check(is_instance_valid(title.get("_cinematic")) and active()==1 and deck.get_playback_position() >= before, "prologue replay does not start a second score")
	title.get("_cinematic").call("skip")
	await settle(.11)
	check(active()==1 and is_same(current_scene,title),"skipping replay returns to same title and deck")
	capture=AudioEffectCapture.new()
	capture.buffer_length=.5
	AudioServer.add_bus_effect(0,capture)
	var heard := await rms()
	mixer.call("choose_volume",&"music",0)
	await settle(.22)
	var muted := await rms()
	print("MASTER_PCM title_rms=",heard," music_muted_rms=",muted," mixed_frames=",capture.get_pushed_frames())
	check(heard>.002 and muted<.00002 and active()==1 and AudioServer.is_bus_mute(AudioServer.get_bus_index(MUSIC)), "actual mixed PCM becomes silent without restarting when music muted")
	mixer.call("choose_volume",&"music",80)
	mixer.call("choose_volume",&"master",0)
	check(AudioServer.is_bus_mute(0) and mixer.call("volume",&"music")==80 and not AudioServer.is_bus_mute(AudioServer.get_bus_index(MUSIC)), "master hard mute preserves music choice")
	mixer.call("choose_volume",&"master",100)
	mixer.call("choose_volume",&"effects",0)
	mixer.call("choose_volume",&"environment",0)
	await settle(.18)
	check((await rms())>.001,"music remains audible with environment and effects both muted")
	var a:Node = root.get_node("Accessibility")
	a.call("choose_reduced",true)
	check(active()==1 and deck.playing,"reduced visual effects do not restart or suppress user's music")
	title.call("_begin",false)
	if is_instance_valid(title.get("_cinematic")): title.get("_cinematic").call("skip")
	await scene_changed
	await settle(.25)
	check(current_scene.scene_file_path.ends_with("ritual_clearing.tscn") and score.requested==&"threshold" and active()==1,"real transition to clearing keeps continuous hunt bed")
	var pause_node:=root.get_node("Pause")
	pause_node.call("clear_all")
	var flow := current_scene.get_node("LevelFlow")
	flow.call("_enter",1) # Commit HUNT, so the real intro timer cannot override a fixture.
	pause_node.call("request",&"score_fixture")
	mixer.call("choose_volume",&"environment",100)
	mixer.call("play_environment","boss_summon")
	await settle(.13)
	check(float(score._duck)<.9,"a real admitted critical event ducks music without consuming an SFX voice")
	# The actual LevelFlow owns state changes; fixtures bypass only combat prerequisites.
	flow.call("_enter",4)
	check(score.requested==&"ashen_crown" and active()==2,"boss transition crossfades")
	await settle(1.52)
	check(active()==1,"outgoing hunt deck retired after fade")
	var boss: AudioStreamPlayer = score.decks[score._target]
	boss.seek(boss.stream.get_length()-.18)
	await settle(.55)
	check(boss.playing and boss.get_playback_position()<2,"real Vorbis decoder wraps across loop boundary")
	flow.call("_enter",5)
	await settle(1.52)
	var outro: AudioStreamPlayer=score.decks[score._target]
	check(score.requested==&"first_breath" and active()==1 and not (outro.stream as AudioStreamOggVorbis).loop,"victory uses non-looping coda")
	outro.seek(outro.stream.get_length()-.22)
	await settle(.65)
	check(active()==0 and score.requested==&"first_breath","finished coda leaves silence and does not replay")
	reload_current_scene()
	await scene_changed
	await settle(.4)
	check(score.requested==&"threshold" and active()==1,"run restart selects a single fresh exploration cue")
	current_scene.get_node("LevelFlow").call("_enter",6)
	await settle(1.5)
	check(score.requested==&"" and active()==0,"defeat fades to silence")
	mixer.call("stop_all")
	check(active()==0,"explicit audio stop clears both decks")
	AudioServer.remove_bus_effect(0,AudioServer.get_bus_effect_count(0)-1)
	capture=null
	print("checks: ",checks,"    failures: ",failures)
	print("RESULT: ","ALL PASS" if failures==0 else "FAIL"," (score)")
	quit(0 if failures==0 else 1)
