extends Node
## Placeholder audio.
##
## No external files are downloaded — every sound is generated at load time into an
## AudioStreamWAV. They are crude on purpose: the architecture is the deliverable, the
## tones only prove the events fire at the right moments.
##
## Replacing them later means swapping the stream on one line per event and deleting the
## generator; no call site changes.

const SAMPLE_RATE := 22050

var _players: Array[AudioStreamPlayer] = []
var _next: int = 0
var _bank: Dictionary = {}
var _enabled: bool = true

func _ready() -> void:
	# A small pool, reused round-robin. Cheaper than creating a player per sound and it
	# caps how much can overlap.
	for i in range(8):
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)
	_build_bank()
	_connect_events()

func _connect_events() -> void:
	Events.cat_captured.connect(func(_c: Node3D) -> void: play("cat_meow"))
	Events.cat_thrown.connect(func(_c: Node3D) -> void: play("cat_throw"))
	Events.cat_sacrificed.connect(func(_c: Node3D, _e: int) -> void: play("ritual_accept"))
	Events.ritual_stage_reached.connect(func(_s: int) -> void: play("ritual_pulse"))
	Events.boss_summon_started.connect(func() -> void: play("boss_summon"))
	Events.boss_defeated.connect(func() -> void: play("boss_defeat"))

func play(event_name: String) -> void:
	if not _enabled or not _bank.has(event_name):
		return
	var p := _players[_next]
	_next = (_next + 1) % _players.size()
	p.stream = _bank[event_name]
	p.volume_db = -12.0
	p.play()

func set_enabled(on: bool) -> void:
	_enabled = on

## Every sound stopped at once (a test's exit: see tests/test_exit.gd).
func stop_all() -> void:
	for p in _players:
		p.stop()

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
