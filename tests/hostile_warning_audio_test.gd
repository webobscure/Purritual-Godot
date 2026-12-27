extends Node
## Deterministic PCM and actual pooled admission. No real audio device claim,
## no gameplay RNG consumption, no preference files changed.
const A := preload("res://scripts/core/audio_manager.gd")
const Sfx := preload("res://scripts/audio/hostile_warning_sfx.gd")
var checks:=0
var failures:=0
var notices:Array[Dictionary]=[]

func check(label:String,ok:bool,detail:Variant="") -> void:
	checks+=1
	if not ok:failures+=1
	print("[PASS] " if ok else "[FAIL] ",label," ",detail)

func _reset(ms:=10000,hold:=4000) -> void:
	AudioManager.stop_all();AudioManager.reset_stats();AudioManager.clock_override_ms=ms;AudioManager.voice_ms_override=hold
	notices.clear()

func _stats(wav:AudioStreamWAV) -> Dictionary:
	var sum:=0.;var energy:=0.;var diff:=0.;var peak:=0.;var previous:=0.;var n:=wav.data.size()/2
	for i in n:
		var x:=float(wav.data.decode_s16(i*2))/32767.
		sum+=x;energy+=x*x;diff+=pow(x-previous,2.);peak=maxf(peak,absf(x));previous=x
	var rms:=sqrt(energy/n)
	return {"rms":rms,"peak":peak,"dc":sum/n,"texture":sqrt(diff/n)/maxf(rms,.00001)}

func _ready() -> void:
	var source:=Node3D.new();source.name="WarningTestSource";add_child(source)
	AudioManager.hostile_warning_committed.connect(func(event:String,actor:Node3D,admitted:bool)->void:notices.append({"key":event,"source":actor,"admitted":admitted}))
	seed(24820);var before:=randi();var expected:=randi();seed(24820);randi()
	var bank:=Sfx.build(A.SAMPLE_RATE);var after:=randi()
	var again:=Sfx.build(A.SAMPLE_RATE)
	check("all 15 original danger transients build once without consuming gameplay/global RNG",bank.size()==15 and before>=0 and after==expected)
	var seen:Dictionary={};var stats:Dictionary={}
	for name:String in Sfx.NAMES:
		var wav:AudioStreamWAV=bank[name];var live:AudioStreamWAV=AudioManager._bank[name];var measured:=_stats(wav);stats[name]=measured
		var digest:=wav.data.hex_encode().sha256_text()
		check("%s: deterministic distinct bounded mono PCM16, zero ends/DC, usable level in %.3fs"%[name,wav.get_length()],wav.format==AudioStreamWAV.FORMAT_16_BITS and not wav.stereo and wav.mix_rate==A.SAMPLE_RATE and wav.get_length()>=.15 and wav.get_length()<=.321 and wav.data==again[name].data and wav.data==live.data and not seen.has(digest) and wav.data.decode_s16(0)==0 and wav.data.decode_s16(wav.data.size()-2)==0 and absf(measured.dc)<.001 and measured.peak>.38 and measured.peak<.75 and measured.rms>.065 and measured.rms<.20,"peak %.3f rms %.3f DC %.5f texture %.2f"%[measured.peak,measured.rms,measured.dc,measured.texture])
		seen[digest]=true
	check("Lunar narrow is shorter and brighter than wide; counter shorter than primary leap",bank.warn_arc_narrow.get_length()<bank.warn_arc_wide.get_length() and stats.warn_arc_narrow.texture>stats.warn_arc_wide.texture+.20 and bank.warn_counter.get_length()<bank.warn_leap.get_length())
	check("near claws versus projectile/ground versus marsh spectra distinguish source families",absf(stats.warn_bolt.texture-stats.warn_swipe.texture)>.04 and stats.warn_marsh.texture<stats.warn_root.texture and stats.warn_arc_wide.texture<stats.warn_arc_narrow.texture)
	for key:String in Sfx.NAMES:
		check("%s has real priority above player swing and exact one-shot admission rule"%key,A.RULES.has(key) and A.RULES[key][0]>A.RULES.player_attack[0] and A.RULES[key][1]>0)
	_reset()
	for event in ["player_attack","player_attack","leash_refuse","catch_miss","player_hit","boss_hit","catch_reach","decoy_fade"]:
		AudioManager.clock_override_ms+=200;AudioManager.play(event)
	check("actual fixed pool saturated with eight ordinary sounds",AudioManager.active_voices()==A.MAX_VOICES and AudioManager.instances("player_attack")==2)
	check("real critical root cue displaces oldest LOW swing and reports its accepted admission",AudioManager.play_warning("warn_root",source) and AudioManager.active_voices()==8 and AudioManager.stolen==1 and AudioManager.instances("warn_root")==1 and AudioManager.instances("player_attack")==1 and notices.size()==1 and notices[0].admitted and notices[0].source==source)
	# The actual warning voice stream/route/gain is observed, not a mock decision.
	var warning_slot:=-1
	for i in AudioManager._voices.size():
		if AudioManager._voices[i].get("event")=="warn_root":warning_slot=i
	check("admitted voice uses actual warning stream, effects bus, modest extra headroom",warning_slot>=0 and AudioManager._players[warning_slot].stream==AudioManager._bank.warn_root and AudioManager._players[warning_slot].bus==A.BUS_NAMES.effects and AudioManager._players[warning_slot].volume_db==-10.)
	for i in 12:
		AudioManager.clock_override_ms+=100
		AudioManager.play("player_attack");AudioManager.play("enemy_hit");AudioManager.play("player_hit")
	check("storm of simultaneous swings/ordinary hits cannot evict real critical warning",AudioManager.instances("warn_root")==1 and AudioManager.active_voices()<=8)
	check("same warning family is capped, refusal is not queued/replayed",not AudioManager.play_warning("warn_root",source) and AudioManager.instances("warn_root")==1 and notices.size()==2 and not notices[-1].admitted)
	# 081 integration uses real admitted priority, not a separate fake duck.
	check("critical warning feeds committed 081 ambient duck at highest admitted priority",AudioManager.has_method("ambience_duck_gain") and float(AudioManager.call("ambience_duck_gain"))<=.131)
	_reset()
	AudioManager.clock_override_ms=-1
	AudioManager.play_warning("warn_lunge",source)
	var old_count:=notices.size()
	Pause.request(&"warning_test_pause");var old_clock:=AudioManager._now();OS.delay_msec(28)
	check("pause holds warning voice/time; paused pseudo-commit refused",get_tree().paused and AudioManager._now()==old_clock and AudioManager.instances("warn_lunge")==1 and not AudioManager.play_warning("warn_bolt",source) and notices.size()==old_count)
	Pause.release(&"warning_test_pause")
	check("resume does not replay; same admitted warning remains exactly one",not get_tree().paused and AudioManager._now()-old_clock<70 and AudioManager.instances("warn_lunge")==1 and notices.size()==old_count)
	# Mute actual route, not a preference write (regular test may be on dev PC).
	_reset()
	var bus:=AudioServer.get_bus_index(A.BUS_NAMES.effects);var old_mute:=AudioServer.is_bus_mute(bus)
	AudioServer.set_bus_mute(bus,true)
	check("Effects mute is exact, cue still admitted and never changes gameplay timing",AudioServer.is_bus_mute(bus) and AudioManager.play_warning("warn_marsh",source) and AudioManager.instances("warn_marsh")==1)
	AudioServer.set_bus_mute(bus,old_mute)
	check("unmute does not make a second warning request",AudioManager.instances("warn_marsh")==1 and notices.size()==1)
	AudioManager.play("boss_hit");RunState.run_started.emit()
	check("new run clears only warning voices and their cooldowns, other old payoff untouched",AudioManager.instances("warn_marsh")==0 and AudioManager.instances("boss_hit")==1 and not AudioManager._last_start.has("warn_marsh"))
	AudioManager.play_warning("warn_arc_wide",source);Events.level_state_changed.emit("VICTORY")
	check("terminal closes warning voices; no delayed replay",AudioManager.instances("warn_arc_wide")==0 and AudioManager.instances("boss_hit")==1)
	check("unknown/non-warning key and invalid source refused before admission",not AudioManager.play_warning("player_attack",source) and not AudioManager.play_warning("warn_root",null))
	AudioManager.clock_override_ms=-1;AudioManager.voice_ms_override=-1
	AudioManager.stop_all()
	print("checks: %d    failures: %d\nRESULT: %s"%[checks,failures,"ALL PASS" if failures==0 else "FAILURES PRESENT"])
	TestExit.quit(get_tree(),0 if failures==0 else 1)
