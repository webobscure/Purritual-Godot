extends Node
## Placeholder audio.
##
## No external files are downloaded — every sound is generated at load time into an
## AudioStreamWAV. They are crude on purpose: the architecture is the deliverable, the
## tones only prove the events fire at the right moments.
##
## Replacing them later means swapping the stream on one line per event and deleting the
## generator; no call site changes.
##
## Voices (Stage D5-A). The pool is small and fixed, so what plays is decided by priority:
## a sound takes an idle voice; with none idle it may take the voice of a sound of lower
## priority — or of the same priority, the oldest — and otherwise it is dropped. A
## CRITICAL sound is therefore never cut by anything but another CRITICAL one. Repetitive
## sounds also have a per-sound cap and a minimum spacing, so a hundred enemies or a
## held key cannot fill the pool with one tone. Dropping is silent and costs nothing.

const SAMPLE_RATE := 22050
const WarningSfx := preload("res://scripts/audio/hostile_warning_sfx.gd")

# Only routing and bus gains are settings. Never silence the event dispatcher
# or change voice admission in response to a mute: warnings also have visuals.
const BUS_NAMES := {&"master": &"Master", &"environment": &"Ritual Environment", &"effects": &"Ritual Effects", &"music": &"Ritual Music"}
signal volume_changed
# Non-event district beds never occupy these eight voices. These two tiny
# presentation hooks do not alter any one-shot admission or bus settings.
signal voice_admitted(priority: int)
## Music only yields to an admitted high-priority cue on an audible SFX bus.
signal score_duck_requested(priority: int)
signal audio_enabled_changed(enabled: bool)
signal all_sounds_stopped
const DistrictBank := preload("res://scripts/presentation/district_ambience_bank.gd")
var _district_bank: Dictionary = {}
## Presentation-only diagnostic: exactly one request at actual visible commit.
signal hostile_warning_committed(event: String, source: Node3D, accepted: bool)
var _volume := {}
var last_volume_save_error := OK

func volume(id: StringName) -> int:
	return int(_volume.get(id, 100))

func choose_volume(id: StringName, percentage: int) -> Error:
	if not BUS_NAMES.has(id) or percentage < 0 or percentage > 100: return ERR_INVALID_PARAMETER
	if volume(id) == percentage: return last_volume_save_error
	_volume[id] = percentage
	_apply_volume(id)
	last_volume_save_error = Accessibility.store_volume(id, percentage)
	volume_changed.emit()
	return last_volume_save_error

func _init_mix() -> void:
	for id: StringName in BUS_NAMES:
		var bus: StringName = BUS_NAMES[id]
		var i := AudioServer.get_bus_index(bus)
		if i < 0:
			AudioServer.add_bus()
			i = AudioServer.bus_count - 1
			AudioServer.set_bus_name(i, bus)
		if id != &"master": AudioServer.set_bus_send(i, &"Master")
		_volume[id] = Accessibility.stored_volume(id)
		_apply_volume(id)

func _apply_volume(id: StringName) -> void:
	var i := AudioServer.get_bus_index(BUS_NAMES[id])
	var value := volume(id)
	# Exact silence, no -INF conversion and no replay when the player unmutes.
	if value == 0:
		AudioServer.set_bus_mute(i, true)
	else:
		AudioServer.set_bus_volume_db(i, linear_to_db(value / 100.0))
		AudioServer.set_bus_mute(i, false)

enum Priority { LOW, MEDIUM, HIGH, CRITICAL }

## How many sounds may play at once (the pool's size).
const MAX_VOICES := 8

## Per event: priority, how many may overlap (0 = no limit beyond the pool) and the
## shortest gap between two starts in ms (0 = none). An event missing here is MEDIUM.
const RULES := {
	# CRITICAL — the boss, the end of a run, the ritual moving on.
	"boss_summon": [Priority.CRITICAL, 1, 0],
	"boss_defeat": [Priority.CRITICAL, 1, 0],
	"victory": [Priority.CRITICAL, 1, 0],
	"ritual_pulse": [Priority.CRITICAL, 2, 120],     # ritual stage, Decoy raised, announcements
	"leash_unlock": [Priority.CRITICAL, 1, 0],
	"blessing_cue": [Priority.CRITICAL, 1, 0],       # a Blessing taken (Stage D5-B)
	# Hostile tells are committed warning transients, not additional damage.
	# A dangerous ground/line/boss mechanic cannot lose its voice to a swing.
	"warn_swipe": [Priority.HIGH, 2, 100],
	"warn_lunge": [Priority.CRITICAL, 1, 100],
	"warn_bolt": [Priority.HIGH, 2, 110],
	"warn_cat": [Priority.HIGH, 1, 160],
	"warn_root": [Priority.CRITICAL, 1, 100],
	"warn_marsh": [Priority.CRITICAL, 1, 120],
	"warn_bell": [Priority.HIGH, 1, 180],
	"warn_paw": [Priority.CRITICAL, 1, 0],
	"warn_charge": [Priority.CRITICAL, 1, 0],
	"warn_leap": [Priority.CRITICAL, 1, 0],
	"warn_counter": [Priority.CRITICAL, 1, 0],
	"warn_disc": [Priority.CRITICAL, 1, 0],
	"warn_ring": [Priority.CRITICAL, 1, 0],
	"warn_arc_wide": [Priority.CRITICAL, 1, 0],
	"warn_arc_narrow": [Priority.CRITICAL, 1, 0],
	# HIGH — the loop's payoffs: a catch, an offering, a throw, a Leash binding.
	"cat_meow": [Priority.HIGH, 3, 60],              # caught, sacrificed, the victory kitten
	"ritual_accept": [Priority.HIGH, 2, 60],
	"cat_throw": [Priority.HIGH, 2, 0],
	"leash_bind": [Priority.HIGH, 2, 0],
	"harmony_ready": [Priority.HIGH, 1, 0],          # Ritual Harmony charged (Stage D5-B)
	# MEDIUM — combat and abilities.
	"player_hit": [Priority.MEDIUM, 2, 80],
	"boss_hit": [Priority.MEDIUM, 2, 60],
	"boss_swipe": [Priority.MEDIUM, 1, 0],
	"ritual_cast": [Priority.MEDIUM, 1, 120], # one sound on the committed manual release
	"leash_windup": [Priority.MEDIUM, 1, 0],
	"catch_reach": [Priority.MEDIUM, 1, 60],
	"decoy_fade": [Priority.MEDIUM, 1, 0],
	# LOW — the constant and the repeated.
	"player_attack": [Priority.LOW, 2, 90],          # the auto attack, several times a second
	"leash_refuse": [Priority.LOW, 1, 250],
	"catch_miss": [Priority.LOW, 1, 300],
	# Stage D5-C combat: a sweep through a crowd sounds once, never once per enemy.
	"enemy_hit": [Priority.LOW, 2, 70],
	"enemy_hit_strong": [Priority.MEDIUM, 1, 90],
	"enemy_death": [Priority.LOW, 2, 80],              # LOW: a mass kill never cuts the player's hit
	"bolt_cast": [Priority.LOW, 1, 150],
	# New armaments: quiet committed release; a separate accepted-hit transient.
	"lunar_sickle_release": [Priority.LOW, 1, 150],
	"lunar_sickle_hit": [Priority.MEDIUM, 1, 100],
	"pilgrim_censer_release": [Priority.LOW, 1, 200],
	"pilgrim_censer_hit": [Priority.MEDIUM, 1, 140],
	"bell_of_the_vow_release": [Priority.LOW, 1, 150],
	"bell_of_the_vow_hit": [Priority.MEDIUM, 1, 130],
}

var _players: Array[AudioStreamPlayer] = []
## Per voice: the event it plays, its priority, when it started and when it ends (ms).
var _voices: Array[Dictionary] = []
var _last_start: Dictionary = {}
var _bank: Dictionary = {}
var _enabled: bool = true
## Tests set these to drive time and to hold every voice for a fixed time; negative means
## the real clock and each sound's own length.
var clock_override_ms: int = -1:
	set(v):
		# A new time base: the paused-time offset belongs to the old one.
		clock_override_ms = v
		_paused_at = -1
		_paused_total = 0
var voice_ms_override: int = -1

## Counters since the last reset_stats(), for tests and measurements.
var admitted: int = 0
var dropped: int = 0
var stolen: int = 0

func _ready() -> void:
	_init_mix()
	# A small pool, reused. Cheaper than creating a player per sound and it caps how much
	# can overlap.
	for i in range(MAX_VOICES):
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)
		_voices.append({})
	_build_bank()
	_district_bank=DistrictBank.load_baked()
	_connect_events()
	_limit_master()
	Pause.changed.connect(_on_pause)

func _connect_events() -> void:
	Events.cat_captured.connect(func(_c: Node3D) -> void: play("cat_meow"))
	Events.cat_thrown.connect(func(_c: Node3D) -> void: play("cat_throw"))
	Events.cat_sacrificed.connect(func(_c: Node3D, _e: int) -> void: play("ritual_accept"))
	Events.ritual_stage_reached.connect(func(_s: int) -> void: play_environment("ritual_pulse"))
	Events.boss_summon_started.connect(func() -> void: play_environment("boss_summon"))
	Events.boss_defeated.connect(func() -> void: play("boss_defeat"))
	RunState.run_started.connect(_clear_warning_voices)
	Events.level_state_changed.connect(_warning_phase_changed)

## Eight voices at -12 dB each can still sum past full scale; a limiter on the master
## keeps a crowded moment from clipping. Added once, at runtime: no bus layout file.
func _limit_master() -> void:
	for i in AudioServer.get_bus_effect_count(0):
		if AudioServer.get_bus_effect(0, i) is AudioEffectHardLimiter:
			return
	var limiter := AudioEffectHardLimiter.new()
	limiter.ceiling_db = -0.5
	AudioServer.add_bus_effect(0, limiter)

## The pool's players stop with the tree when the game is paused and go on when it
## resumes, so the bookkeeping clock stops with them: time spent paused is not counted,
## and a sound held by a pause stays busy through it and after (Stage D7-A).
var _paused_at: int = -1
var _paused_total: int = 0

func _on_pause(paused: bool) -> void:
	if paused and _paused_at < 0:
		_paused_at = _raw_now()
	elif not paused and _paused_at >= 0:
		_paused_total += _raw_now() - _paused_at
		_paused_at = -1

## Plays an event if the rules admit it. Returns whether it plays.
func play(event_name: String) -> bool:
	return _play_on(event_name, &"effects")

## Ambient cues already in the game: the altar, summoning and the clearing's
## sounds. The same meow or pulse used by a catch or attack stays on Effects.
func play_environment(event_name: String) -> bool:
	return _play_on(event_name, &"environment")

## Called only after a real attack commits its visible warning. The capped
## one-shot pool stays the one authority for admission/mute/pausing.
## A refused request is not delayed, queued, or replayed when a voice frees.
func play_warning(event_name: String, source: Node3D) -> bool:
	if not event_name in WarningSfx.NAMES or not is_instance_valid(source) \
			or not source.is_inside_tree() or source.is_queued_for_deletion() or get_tree().paused:
		return false
	var accepted := play(event_name)
	hostile_warning_committed.emit(event_name, source, accepted)
	return accepted

func _warning_phase_changed(state: String) -> void:
	if state not in ["HUNT", "BOSS_FIGHT"]: _clear_warning_voices()

func _clear_warning_voices() -> void:
	# New scene / closed fight cannot carry old warning sound into new danger.
	# Other payoff/release voices and 081 ambience stay untouched.
	for i in _voices.size():
		if String(_voices[i].get("event","")) not in WarningSfx.NAMES: continue
		_players[i].stop()
		_voices[i] = {}
	for name in WarningSfx.NAMES: _last_start.erase(name)

func _play_on(event_name: String, group: StringName) -> bool:
	if not _enabled or not _bank.has(event_name):
		return false
	var rule: Array = RULES.get(event_name, [Priority.MEDIUM, 0, 0])
	var priority: int = rule[0]
	var now := _now()
	if int(rule[2]) > 0 and _last_start.has(event_name) and now - int(_last_start[event_name]) < int(rule[2]):
		dropped += 1
		return false
	if int(rule[1]) > 0 and instances(event_name) >= int(rule[1]):
		dropped += 1
		return false
	var slot := _admit(priority, now)
	if slot < 0:
		dropped += 1
		return false
	var p := _players[slot]
	if _busy(slot, now):
		stolen += 1
		p.stop()
	var stream: AudioStreamWAV = _bank[event_name]
	p.bus = BUS_NAMES[group]
	p.stream = stream
	p.volume_db = -10.0 if event_name in WarningSfx.NAMES else -12.0
	p.play()
	_voices[slot] = {"event": event_name, "priority": priority, "start": now,
		"end": now + (voice_ms_override if voice_ms_override >= 0 else int(stream.get_length() * 1000.0))}
	_last_start[event_name] = now
	admitted += 1
	voice_admitted.emit(priority)
	if priority >= Priority.HIGH and volume(group) > 0:
		score_duck_requested.emit(priority)
	return true

## An idle voice if there is one; else the voice of the lowest-priority sound not above
## `priority`, the oldest of those; else -1.
func _admit(priority: int, now: int) -> int:
	var best := -1
	for i in _players.size():
		if not _busy(i, now):
			return i
		var v: Dictionary = _voices[i]
		if int(v["priority"]) > priority:
			continue
		if best < 0 or int(v["priority"]) < int(_voices[best]["priority"]) \
				or (int(v["priority"]) == int(_voices[best]["priority"]) and int(v["start"]) < int(_voices[best]["start"])):
			best = i
	return best

func _busy(slot: int, now: int) -> bool:
	var v: Dictionary = _voices[slot]
	return not v.is_empty() and now < int(v["end"])

func _now() -> int:
	return (_paused_at if _paused_at >= 0 else _raw_now()) - _paused_total

func _raw_now() -> int:
	return clock_override_ms if clock_override_ms >= 0 else Time.get_ticks_msec()

## How many voices are playing `event_name` now.
func instances(event_name: String) -> int:
	var now := _now()
	var n := 0
	for i in _players.size():
		if _busy(i, now) and _voices[i]["event"] == event_name:
			n += 1
	return n

## How many voices are playing anything now.
func active_voices() -> int:
	var now := _now()
	var n := 0
	for i in _players.size():
		if _busy(i, now):
			n += 1
	return n

## The events playing now, for tests.
func playing_events() -> Array[String]:
	var now := _now()
	var out: Array[String] = []
	for i in _players.size():
		if _busy(i, now):
			out.append(_voices[i]["event"])
	return out

## Stable read-only routing for the scene-local non-event district beds.
func district_ambience_stream(id: StringName) -> AudioStreamWAV:
	return _district_bank.get(id) as AudioStreamWAV

func ambience_allowed() -> bool:
	return _enabled

func ambience_priority_gain(priority: int) -> float:
	# Even a short LOW melee strike has precedence over room tone; the
	# medium/high/critical warnings leave progressively more headroom.
	return [.52,.34,.23,.13][clampi(priority,Priority.LOW,Priority.CRITICAL)]

func ambience_duck_gain() -> float:
	var gain:=1.0
	var now:=_now()
	for i in _voices.size():
		if _busy(i,now):gain=minf(gain,ambience_priority_gain(int(_voices[i]["priority"])))
	return gain

func reset_stats() -> void:
	admitted = 0
	dropped = 0
	stolen = 0

func set_enabled(on: bool) -> void:
	if on == _enabled: return
	_enabled = on
	audio_enabled_changed.emit(on)

## Every sound stopped at once (a test's exit: see tests/test_exit.gd).
func stop_all() -> void:
	for i in _players.size():
		_players[i].stop()
		_voices[i] = {}
	_last_start.clear()
	all_sounds_stopped.emit()

## The tree's own shutdown — a direct quit, --quit-after, or quitting while paused — still
## calls this before the process actually exits. Stopping every voice and releasing each
## player's stream here lets the AudioServer drop its AudioStreamPlaybackWAV immediately
## rather than depending on a caller to wait first; the short real-time delay gives the
## audio thread room to finish mixing past the stop before the server is torn down
## (TECH_DEBT entry 4).
func _exit_tree() -> void:
	_enabled = false
	stop_all()
	for p in _players:
		p.stream = null
	_district_bank.clear()
	OS.delay_msec(100)

# --- procedural placeholder tones ------------------------------------------------------

func _build_bank() -> void:
	_bank["leash_unlock"] = _tone(740.0, 0.3, 0.3, 240.0)
	_bank["leash_windup"] = _tone(260.0, 0.22, 0.22, 160.0)
	_bank["leash_bind"] = _tone(540.0, 0.28, 0.3, -200.0)
	_bank["leash_refuse"] = _tone(130.0, 0.07, 0.16, -30.0)
	_bank["player_attack"] = _tone(420.0, 0.07, 0.55, -900.0)
	_bank["player_hit"]    = _noise(0.16, 0.7, 260.0)
	_bank["cat_meow"]      = _tone(620.0, 0.22, 0.45, 340.0)
	_bank["cat_throw"]     = _tone(300.0, 0.14, 0.4, 500.0)
	_bank["ritual_accept"] = _tone(180.0, 0.45, 0.5, 240.0)
	_bank["ritual_pulse"]  = _tone(96.0, 0.6, 0.5, 40.0)
	_bank["boss_summon"]   = _tone(58.0, 1.8, 0.6, 26.0)
	_bank["boss_swipe"]    = _noise(0.22, 0.55, 900.0)
	_bank["boss_hit"]      = _tone(150.0, 0.10, 0.5, -400.0)
	_bank["boss_defeat"]   = _tone(200.0, 1.4, 0.55, -140.0)
	_bank["victory"]       = _tone(523.0, 0.9, 0.45, 180.0)
	# Stage D5-A: the catch's reach and miss, and the Decoy dissolving.
	_bank["catch_reach"]   = _tone(480.0, 0.06, 0.22, 260.0)
	_bank["catch_miss"]    = _tone(210.0, 0.09, 0.2, -90.0)
	_bank["decoy_fade"]    = _tone(330.0, 0.32, 0.22, -170.0)
	# Stage D5-B: a Blessing taken (a rising bell over a low swell), Harmony charged (two soft
	# bone-dry ticks).
	_bank["blessing_cue"]  = _mix(_tone(392.0, 0.9, 0.34, 196.0), _tone(98.0, 0.9, 0.3, 30.0))
	# Stage D5-C: a struck enemy (a dull knock; heavier for a strong hit), an enemy dying (a
	# soft falling pop), a bolt leaving the hand (a thin cold chirp).
	_bank["enemy_hit"]        = _noise(0.06, 0.35, 1400.0)
	_bank["enemy_hit_strong"] = _mix(_noise(0.09, 0.4, 900.0), _tone(170.0, 0.09, 0.25, -60.0))
	_bank["enemy_death"]      = _tone(300.0, 0.16, 0.3, -210.0)
	_bank["bolt_cast"]        = _tone(1180.0, 0.07, 0.12, 380.0)
	_bank["ritual_cast"]      = _ritual_cast_sound()
	_bank["harmony_ready"] = _mix(_tone(880.0, 0.12, 0.18, -60.0), _tone(660.0, 0.30, 0.16, -40.0))

	_bank["lunar_sickle_release"] = _armament_sfx(0, false)
	_bank["lunar_sickle_hit"] = _armament_sfx(0, true)
	_bank["pilgrim_censer_release"] = _armament_sfx(1, false)
	_bank["pilgrim_censer_hit"] = _armament_sfx(1, true)
	_bank["bell_of_the_vow_release"] = _armament_sfx(2, false)
	_bank["bell_of_the_vow_hit"] = _armament_sfx(2, true)
	_bank.merge(WarningSfx.build(SAMPLE_RATE))

## Six short one-shot sound effects (not music or a sequence of notes): airy
## blade scrape, incense crackle and bronze strike. An independent seeded
## noise generator keeps the game's random streams and old bank untouched.
func _armament_sfx(style: int, accepted: bool) -> AudioStreamWAV:
	var seconds: float = [0.105, 0.11, 0.13][style] if not accepted else [0.13, 0.11, 0.26][style]
	var count := int(SAMPLE_RATE * seconds)
	var data := PackedByteArray()
	data.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 45071 + style * 203 + int(accepted)
	var low := 0.0
	var phase := 0.0
	for i in count:
		var t := float(i) / float(count)
		var sec := float(i) / SAMPLE_RATE
		var onset := minf(1.0, sec / 0.004)
		var air := rng.randf_range(-1.0, 1.0)
		low = lerpf(low, air, 0.24 if style == 0 else 0.09)
		var envelope := pow(1.0-t, 2.1 if accepted else 2.8)
		var sample := 0.0
		match style:
			0: # metallic scrape; solid clink only on accepted contact
				phase += TAU * lerpf(1550.0 if accepted else 940.0, 610.0 if accepted else 260.0, t) / SAMPLE_RATE
				sample = (air-low) * (0.15 if accepted else 0.11) + sin(phase) * (0.19 if accepted else 0.075)
			1: # soft incense hiss; a lower dry pop when the mark is spent
				phase += TAU * lerpf(420.0 if accepted else 560.0, 115.0 if accepted else 330.0, t) / SAMPLE_RATE
				sample = low * (0.32 if accepted else 0.18) + sin(phase) * (0.19 if accepted else 0.025)
			2: # bronze tap; inharmonic struck metal partials, no musical tune
				var f := 312.0 if accepted else 470.0
				sample = sin(TAU*f*sec) * 0.19 + sin(TAU*f*2.39*sec)*0.12*exp(-sec*22.0) + sin(TAU*f*3.86*sec)*0.055*exp(-sec*38.0)
				if not accepted: sample *= 0.48
		_write_s16(data, i, sample * envelope * onset)
	return _wav(data)

## Short dry spectral whoosh: a descending impact and a filtered breath, not a second
## bolt chirp or a long ritual-completion sound. Built once, using a local RNG so no
## gameplay or global random stream changes.
func _ritual_cast_sound() -> AudioStreamWAV:
	var count := int(SAMPLE_RATE * 0.24)
	var data := PackedByteArray()
	data.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 152026
	var phase := 0.0
	var shimmer_phase := 0.0
	var low := 0.0
	for i in count:
		var t := float(i) / float(count)
		var onset := minf(1.0, float(i) / (SAMPLE_RATE * 0.006))
		var tail := pow(1.0 - t, 2.7)
		phase += TAU * lerpf(258.0, 98.0, t * t) / SAMPLE_RATE
		shimmer_phase += TAU * lerpf(920.0, 370.0, t) / SAMPLE_RATE
		var white := rng.randf_range(-1.0, 1.0)
		low = lerpf(low, white, 0.13)
		var air := (white - low) * 0.20 * pow(1.0 - t, 1.4)
		var thump := sin(phase) * 0.30 * tail
		var shimmer := sin(shimmer_phase + sin(phase) * 0.9) * 0.13 * tail
		_write_s16(data, i, (thump + shimmer + air) * onset)
	return _wav(data)

## A decaying sine that slides from `freq` by `slide` Hz over its life.
func _tone(freq: float, seconds: float, gain: float, slide: float) -> AudioStreamWAV:
	var count := int(SAMPLE_RATE * seconds)
	var data := PackedByteArray()
	data.resize(count * 2)
	var phase := 0.0
	for i in range(count):
		var t := float(i) / float(count)
		var f := freq + slide * t
		phase += TAU * f / float(SAMPLE_RATE)
		var envelope := pow(1.0 - t, 2.2)
		var sample := sin(phase) * envelope * gain
		_write_s16(data, i, sample)
	return _wav(data)

## Two tones played together (each already scaled; summed and clamped).
func _mix(a: AudioStreamWAV, b: AudioStreamWAV) -> AudioStreamWAV:
	var n := maxi(a.data.size(), b.data.size()) / 2
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in range(n):
		var va := a.data.decode_s16(i * 2) if i * 2 < a.data.size() else 0
		var vb := b.data.decode_s16(i * 2) if i * 2 < b.data.size() else 0
		_write_s16(data, i, float(va + vb) / 32767.0)
	return _wav(data)

## Filtered noise, for impacts.
func _noise(seconds: float, gain: float, brightness: float) -> AudioStreamWAV:
	var count := int(SAMPLE_RATE * seconds)
	var data := PackedByteArray()
	data.resize(count * 2)
	var last := 0.0
	var k: float = clampf(brightness / float(SAMPLE_RATE), 0.0, 1.0)
	for i in range(count):
		var t := float(i) / float(count)
		var white := randf() * 2.0 - 1.0
		last = lerpf(last, white, k)
		var envelope := pow(1.0 - t, 3.0)
		_write_s16(data, i, last * envelope * gain)
	return _wav(data)

func _write_s16(data: PackedByteArray, index: int, value: float) -> void:
	var v := int(clampf(value, -1.0, 1.0) * 32767.0)
	data.encode_s16(index * 2, v)

func _wav(data: PackedByteArray) -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = data
	return wav
