extends Node
## A non-positional score owned once per process, never by a movie, an SFX
## voice or a district. Two decks only so a state change can fade across.
## Playback is a presentation listener: nothing here writes to run state.
const BANK := {
	&"threshold": "res://assets/audio/score/threshold.ogg",
	&"ashen_crown": "res://assets/audio/score/ashen_crown.ogg",
	&"first_breath": "res://assets/audio/score/first_breath.ogg",
}
const TITLE := "res://scenes/ui/title_menu.tscn"
const HUNT := "res://scenes/world/ritual_clearing.tscn"
const YARD := "res://scenes/training/training_clearing.tscn"
const REHEARSAL := "res://scenes/training/rehearsal_arena.tscn"
const BUS := &"Ritual Music"
var decks: Array[AudioStreamPlayer] = []
var requested: StringName = &""
var _target := -1
var _level := [0.0, 0.0]
var _duck := 1.0
var _duck_hold := 0.0
var _last_us := 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_last_us = Time.get_ticks_usec()
	for i in 2:
		var deck := AudioStreamPlayer.new()
		deck.name = "Deck%d" % i
		deck.bus = BUS
		add_child(deck)
		decks.append(deck)
	get_tree().scene_changed.connect(_scene_changed)
	Events.level_state_changed.connect(_phase_changed)
	AudioManager.score_duck_requested.connect(_voice)
	AudioManager.all_sounds_stopped.connect(_stop_all)
	AudioManager.audio_enabled_changed.connect(_audio_enabled)
	_scene_changed.call_deferred()

func _scene_changed() -> void:
	var scene := get_tree().current_scene
	if not is_instance_valid(scene): return
	match scene.scene_file_path:
		TITLE, YARD: _select(&"threshold")
		REHEARSAL: _select(&"ashen_crown")
		HUNT:
			var flow := scene.get_node_or_null("LevelFlow")
			if flow != null: _phase_changed(flow.call("state_name"))
		_: _select(&"")

func _phase_changed(phase: String) -> void:
	var scene := get_tree().current_scene
	if not is_instance_valid(scene) or scene.scene_file_path != HUNT: return
	match phase:
		"INTRO", "HUNT", "RITUAL_COMPLETE": _select(&"threshold")
		"BOSS_SUMMON", "BOSS_FIGHT": _select(&"ashen_crown")
		"VICTORY": _select(&"first_breath")
		"DEFEAT": _select(&"")

func _select(cue: StringName) -> void:
	if not AudioManager.ambience_allowed() or cue == requested: return
	requested = cue
	_target = -1
	if cue.is_empty(): return
	var path: String = BANK[cue]
	if not ResourceLoader.exists(path): return
	var stream := load(path) as AudioStreamOggVorbis
	if stream == null: return
	for i in decks.size():
		if decks[i].playing and decks[i].stream == stream:
			_target = i
			return # Reversing an unfinished fade must not retrigger the cue.
	# In a three-way interruption recycle the quieter tail, not the foreground.
	_target = 0 if _level[0] <= _level[1] else 1
	var deck := decks[_target]
	deck.stop()
	deck.stream = stream
	deck.volume_db = -80
	_level[_target] = 0.0
	deck.play()

func _voice(priority: int) -> void:
	# Leave silent or player-muted FX alone. Duck by intent (only a signal
	# actually admitted to the SFX pool). Avoid pumping with each autoattack.
	_duck_hold = maxf(_duck_hold, .64 if priority == AudioManager.Priority.CRITICAL else .39)

func _audio_enabled(enabled: bool) -> void:
	if enabled: _scene_changed()
	else: _stop_all()

func _process(_game_delta: float) -> void:
	# Audio plays on real time. Hit-stop and slow game frames cannot strand a fade.
	var now := Time.get_ticks_usec()
	var delta := float(now-_last_us)/1000000.0
	_last_us = now
	var hold := _duck_hold > 0.0
	_duck_hold = maxf(0.0, _duck_hold-delta)
	_duck = move_toward(_duck, .55 if hold else 1.0, delta*(8.0 if hold else .7))
	var trim := .70 if get_tree().paused else 1.0
	for i in decks.size():
		var deck := decks[i]
		if not deck.playing:
			_level[i] = 0.0
			continue
		_level[i] = move_toward(_level[i], 1.0 if i == _target else 0.0, delta/1.35)
		if _level[i] == 0.0 and i != _target:
			deck.stop()
			deck.stream = null
		else:
			var gain := sin(.5*PI*float(_level[i]))*_duck*trim
			deck.volume_db = linear_to_db(maxf(.0001,gain))

func _stop_all() -> void:
	requested = &""
	_target = -1
	_duck = 1.0
	_duck_hold = 0.0
	for i in decks.size():
		decks[i].stop()
		decks[i].stream = null
		_level[i] = 0.0

func _exit_tree() -> void:
	_stop_all()
