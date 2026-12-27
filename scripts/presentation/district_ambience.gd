extends Node
## Scene-local district bedding. Only the player's actual ground position
## and real encounter state choose a texture. It adds no UI or gameplay.
## Two slots are enough even for rapid edge reversals: if a third district
## is requested during a fade, finish making one slot quiet before replacing
## it. Linear-sum gains never exceed a single bed, and the original eight
## event voices are independent of these two reusable players.
const ZONES := [&"forest", &"swamp", &"graveyard", &"ruins"]
const DWELL_S := .22
const FADE_S := 1.35
const BED_DB := -22.0
const MIN_DB := -80.0
const REDUCED_GAIN := .45
const DUCK_HOLD_S := .18
const QUIET_RECOVER_S := .50
const CLEAR := &""

var _player: Node3D
var _flow: Node
var _run := -1
var _slots: Array[AudioStreamPlayer] = []
var _ids: Array[StringName] = [CLEAR,CLEAR]
var _weights := PackedFloat32Array([0.,0.])
var _desired := CLEAR
var _candidate := CLEAR
var _dwell := 0.
var _duck := 1.
var _duck_hold := 0.
var _reduced_gain := 1.
var _stopped := false

func _ready() -> void:
	# Inherit the actual run's pause lifecycle; explicit audio pause covers
	# both the sound position and the interpolation through the menu.
	process_mode=Node.PROCESS_MODE_PAUSABLE
	for i in 2:
		var p:=AudioStreamPlayer.new()
		p.name="DistrictBed%d"%i
		p.bus=AudioManager.BUS_NAMES[&"environment"]
		p.volume_db=MIN_DB
		add_child(p)
		_slots.append(p)
	Pause.changed.connect(_on_pause)
	Events.level_state_changed.connect(_on_flow)
	AudioManager.voice_admitted.connect(_on_voice)
	AudioManager.all_sounds_stopped.connect(_stop_now)

func bind(player:Node3D,flow:Node)->void:
	_player=player
	_flow=flow
	_run=RunState.run_number
	_reduced_gain=REDUCED_GAIN if Accessibility.reduced else 1.
	_on_pause(Pause.is_paused())

func _valid_run()->bool:
	return _run==RunState.run_number and is_instance_valid(_player) and is_instance_valid(_flow) and not _stopped

func _actual_zone()->StringName:
	if not _valid_run() or _flow.state_name()!="HUNT" or World.layout==null:return CLEAR
	var zone:=World.zone_at(_player.global_position)
	return zone if zone in ZONES else CLEAR

func _physics_process(delta:float)->void:
	if not _valid_run():
		_stop_now()
		return
	if not AudioManager.ambience_allowed():
		_stop_now()
		return
	var raw:=_actual_zone()
	if raw!=_candidate:
		_candidate=raw
		_dwell=0.
	else:
		_dwell+=delta
	if _dwell>=DWELL_S:_desired=_candidate
	# Summon/complete silence is immediate in target selection, with a fade.
	if _flow.state_name()!="HUNT":_desired=CLEAR
	_duck_hold=maxf(0.,_duck_hold-delta)
	var current:=AudioManager.ambience_duck_gain()
	if current<_duck:_duck=current
	elif _duck_hold<=0.:_duck=move_toward(_duck,current,delta/QUIET_RECOVER_S)
	_reduced_gain=move_toward(_reduced_gain,REDUCED_GAIN if Accessibility.reduced else 1.,delta/.35)
	_mix(delta)

func _mix(delta:float)->void:
	var target:=-1
	if _desired!=CLEAR:
		target=_ids.find(_desired)
		if target==-1:
			var free:=_ids.find(CLEAR)
			if free!=-1 and _start(free,_desired):target=free
			elif free==-1:
				# Stable third request: keep the stronger bed while making
				# the lesser one silent, then admit the pending texture.
				target=0 if _weights[0]>=_weights[1] else 1
	for i in _slots.size():
		_weights[i]=move_toward(_weights[i],1. if i==target else 0.,delta/FADE_S)
		if _ids[i]!=CLEAR and _weights[i]<=0.:
			_clear_slot(i)
	_apply_gains()

func _start(slot:int,zone:StringName)->bool:
	var stream:AudioStreamWAV=AudioManager.district_ambience_stream(zone)
	if stream==null:return false
	var p:=_slots[slot]
	p.volume_db=MIN_DB
	p.stream=stream
	_ids[slot]=zone
	_weights[slot]=0.
	p.play()
	p.stream_paused=Pause.is_paused()
	return true

func _clear_slot(slot:int)->void:
	var p:=_slots[slot]
	p.stop()
	p.stream_paused=false
	p.stream=null
	p.volume_db=MIN_DB
	_ids[slot]=CLEAR
	_weights[slot]=0.

func _apply_gains()->void:
	for i in _slots.size():
		# An admitted strike/tell can duck us before the next simulation
		# tick without changing its own level, admission, bus or timing.
		var gain:=db_to_linear(BED_DB)*_weights[i]*_duck*_reduced_gain
		_slots[i].volume_db=maxf(MIN_DB,linear_to_db(maxf(gain,.0001)))

func _on_voice(priority:int)->void:
	if not _valid_run():return
	_duck=minf(_duck,AudioManager.ambience_priority_gain(priority))
	_duck_hold=DUCK_HOLD_S
	_apply_gains()

func _on_pause(paused_now:bool)->void:
	for i in _slots.size():
		if _ids[i]!=CLEAR:_slots[i].stream_paused=paused_now

func _on_flow(state:String)->void:
	if _run!=RunState.run_number:return
	if state in ["DEFEAT","VICTORY"]:
		_stop_now()
		_stopped=true
	elif state!="HUNT":
		_desired=CLEAR
		_candidate=CLEAR
		_dwell=0.

## Global test/shutdown audio stop also releases loop playbacks, but ordinary
## mute is a bus setting and deliberately leaves their position/fade intact.
func _stop_now()->void:
	for i in _slots.size():_clear_slot(i)
	_desired=CLEAR
	_candidate=CLEAR
	_dwell=0.
	_duck=1.
	_duck_hold=0.

func _exit_tree()->void:
	_stop_now()
