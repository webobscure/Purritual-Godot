extends Node
## Scene-owned, read-only observation of one actual ordinary run. Preferences
## may be switched while playing, but participation is locked before HUNT.
## No stat, damage, RNG, seed, energy, reward or Steam authority.
const Profile := preload("res://scripts/challenges/optional_challenge_profile.gd")
const MAIN := "res://scenes/world/ritual_clearing.tscn"
signal changed
var profile:=Profile.new()
var _run: int = -1
var _seed: int = -1
var _flow: Node
var _player: Node3D
var _pit: Node3D
var _bound:=false
var _loaded:=false
var _test_session:=false
var _sealed:=false
var _active: Dictionary={}
var _results: Dictionary={}
var _manual_ids: Dictionary={}
var _dash_sequence:=0
var _dashes:=0
var _wounds:=0
var _hand_deliveries:=0
var _outcome: String=""

func _ready() -> void:
	_run=RunState.run_number;_seed=RunState.run_seed
	_bind.call_deferred()

func _bind() -> void:
	if _bound:return
	var stage:=get_parent()
	if stage.scene_file_path!=MAIN:return
	_flow=stage.get_node_or_null("LevelFlow")
	_player=stage.get("player")
	_pit=stage.get_node_or_null("RitualPit")
	if not is_instance_valid(_flow) or not is_instance_valid(_player) or not is_instance_valid(_pit):return
	_bound=true
	_player.dash_committed.connect(_dash)
	_player.health.wound_accepted.connect(_wound)
	Events.offering_made.connect(_offering)
	_flow.run_finished.connect(_finished)
	prepare()

## Headless integration must use disposable, explicitly named sidecars, never
## the ordinary player's file. A driver opts in before the intro ends.
func use_test_profile(path:String) -> bool:
	var sandbox:=OS.get_environment("PURRITUAL_JOURNEY_USER").simplify_path()
	if DisplayServer.get_name()!="headless" or _loaded or _sealed or sandbox=="." or sandbox.is_empty() \
			or OS.get_user_data_dir().simplify_path()!=sandbox or not FileAccess.file_exists("user://.disposable-journey") \
			or path!="user://"+path.get_file() or not path.get_file().begins_with("personal_trials_test_") or not path.ends_with(".json"):
		return false
	_test_session=true;profile=Profile.new(path)
	return true

func _genuine() -> bool:
	return (_test_session or DisplayServer.get_name()!="headless") and _bound and RunState.is_ordinary_clearing() \
		and get_tree().current_scene==get_parent() and _run==RunState.run_number and _seed==RunState.run_seed \
		and is_instance_valid(_flow) and not _flow.boss_roster_trial and not get_parent().is_queued_for_deletion()

func available() -> bool:return _genuine()

func prepare() -> bool:
	if not _genuine():return false
	if not _loaded:
		profile.load_local();_loaded=true
		# Missed intro (e.g. a headless driver requested opt-in too late): still
		# permit next-run preferences, but never retroactively enter this run.
		var chosen:=profile.selected()
		for id in Profile.IDS:
			if _flow.state_name()=="INTRO" and chosen[id]:
				_active[id]=true;_results[id]="active"
		_dash_sequence=_player.accepted_dash_sequence()
		changed.emit()
	return true

func choose_next(id:String,on:bool) -> bool:
	if not prepare():return false
	var ok:=profile.choose(id,on)
	changed.emit()
	return ok

func _live() -> bool:
	return _loaded and not _sealed and _genuine() and _flow.state_name() in ["INTRO","HUNT","RITUAL_COMPLETE","BOSS_SUMMON","BOSS_FIGHT"]

func _dash(run:int,sequence:int) -> void:
	if not _live() or _flow.state_name() not in ["HUNT","BOSS_FIGHT"] or run!=_run or sequence<=_dash_sequence or sequence!=_player.accepted_dash_sequence() or _player._dash_left<=0.0:return
	_dash_sequence=sequence
	if _active.has(Profile.NO_DASH):
		_dashes+=1;_results[Profile.NO_DASH]="failed";changed.emit()

func _wound(_attacker:StringName,_kind:StringName,_attack_run:int) -> void:
	# Only the attached actual player's Health acceptance signal; generic hits
	# with no described source are still real wounds. Heal/rejected hits emit none.
	if not _live() or not _active.has(Profile.NO_WOUNDS):return
	_wounds+=1;_results[Profile.NO_WOUNDS]="failed";changed.emit()

func _offering(offering:Dictionary) -> void:
	if not _live() or _flow.state_name()!="HUNT" or not _active.has(Profile.THREE_HANDS) \
			or not _pit.is_scoring_offering() or offering.get("run")!=_run or offering.get("source")!=&"manual_throw" \
			or offering.get("manual")!=true or not offering.get("id") is int:return
	var id:int=offering.id
	if _manual_ids.has(id) or not RunState.ledger.has_offering(id):return
	# Recent receipts are actual immutable scalar ledger copies created before
	# public events; match the freshly published transaction, not a forged or
	# replayed signal, and refuse a spectral arrival or zero credited energy.
	var recent:=RunState.ledger.recent_offerings()
	if recent.is_empty():return
	var receipt:Dictionary=recent[0]
	if receipt.id!=id or receipt.run!=_run or receipt.source!=&"manual_throw" or receipt.species!=offering.get("species") \
			or receipt.before!=offering.get("before") or receipt.after!=offering.get("after") or receipt.credit<=0:return
	_manual_ids[id]=true;_hand_deliveries+=1
	if _hand_deliveries>=Profile.HAND_TARGET:_results[Profile.THREE_HANDS]="completed"
	changed.emit()

func _finished(result:RefCounted) -> void:
	if _sealed or not _loaded or not _genuine() or result==null or _flow.terminal_snapshot()!=result \
			or result.run_mode!=RunState.Mode.RUN or result.run_seed!=_seed or String(result.outcome)!=_flow.state_name() \
			or result.outcome not in [&"VICTORY",&"DEFEAT"]:return
	_sealed=true;_outcome=String(result.outcome)
	for id in _active:
		match id:
			Profile.NO_DASH:_results[id]="completed" if _outcome=="VICTORY" and _dashes==0 else "failed"
			Profile.NO_WOUNDS:_results[id]="completed" if _outcome=="VICTORY" and _wounds==0 else "failed"
			Profile.THREE_HANDS:_results[id]="completed" if _hand_deliveries>=Profile.HAND_TARGET else "failed"
	# No all-off record, no write on a quit/practice/restart, no reward here.
	if not _active.is_empty():profile.record_terminal(_outcome,_results)
	changed.emit()

## Copy-only value readout. 076 can consume the frozen terminal status; this
## step never claims achievements or modifies resources/progression.
func snapshot() -> Dictionary:
	return {"run":_run,"seed":_seed,"active":_active.duplicate(true),"results":_results.duplicate(true),"outcome":_outcome,
		"dashes":_dashes,"wounds":_wounds,"hand_deliveries":_hand_deliveries,"next":profile.selected(),"last":profile.last_result(),
		"read_only":profile.read_only,"error":profile.last_error}
