extends Node
## Scene-owned writer. Receives only LevelFlow's frozen real terminal result.
## Merely browsing/pausing/restarting or replaying a signal cannot add a row.
const Profile := preload("res://scripts/history/run_history_profile.gd")
const Snapshot := preload("res://scripts/level/run_recap_snapshot.gd")
var profile := Profile.new()
var _flow: Node
var _run := -1
var _loaded := false
var _captured := false
var _test_session := false
var saved := 0 # successful scene-local commits, not a gameplay counter

func _ready() -> void:
	_run=RunState.run_number
	_flow=get_parent().get_node_or_null("LevelFlow")
	if _flow!=null:_flow.run_finished.connect(_finished)

## Only a disposable driver can use a separate headless test sidecar.
func use_test_profile(path: String) -> bool:
	if DisplayServer.get_name()!="headless" or _loaded or _captured or path!="user://"+path.get_file() \
			or not path.get_file().begins_with("run_history_test_") or not path.ends_with(".json"):
		return false
	_test_session=true;profile=Profile.new(path);return true

func _genuine() -> bool:
	return (_test_session or DisplayServer.get_name()!="headless") and RunState.is_ordinary_clearing() \
		and get_tree().current_scene==get_parent() and _run==RunState.run_number and is_instance_valid(_flow) \
		and not _flow.boss_roster_trial and not get_parent().is_queued_for_deletion()

func available() -> bool:return _genuine()

func prepare() -> bool:
	if not _genuine():return false
	if not _loaded:profile.load_local();_loaded=true
	return true

func _finished(result: Snapshot) -> void:
	if _captured or result==null or not _genuine() or _flow.terminal_snapshot()!=result \
			or _flow.state_name()!=String(result.outcome) or result.outcome not in [&"VICTORY",&"DEFEAT"] \
			or result.run_mode!=RunState.Mode.RUN or result.run_seed!=RunState.run_seed:return
	# Take the value copy in the same terminal transaction, before the next
	# frame/victory choreography or a possible R input reloads the scene.
	_captured=true
	if not prepare() or not profile.append_snapshot(result):return
	var error:=profile.flush()
	if error==OK:saved+=1
	else:push_warning("The run history could not be saved: %s."%error_string(error))

func _exit_tree() -> void:
	# Retry only our already accepted pending result, never recapture or
	# reload through an old run. Normally the terminal flush already won.
	if _captured and _loaded and not profile.read_only and profile.last_error!=OK:profile.flush()
