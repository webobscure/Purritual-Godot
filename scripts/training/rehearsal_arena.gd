extends "res://scripts/training/practice_stage.gd"
## Rehearse the *first actual move* of a known god. No copy of damage logic,
## artificial windup clock or synthetic dodge. Freshly instanced on each retry.
var boss: CharacterBody3D
var finished := false
var took_hit := false
var _committed := false
var _released := false

func is_rehearsal() -> bool:
	return true

func _ready() -> void:
	_build_court(false)
	var player: CharacterBody3D = $Player
	player.auto_attack = false
	$CameraRig.set_target(player)
	var row := seen_definition(selection)
	if row.is_empty():
		# Direct scene launch or a removed folio cannot expose a model or its name.
		$TrainingHUD.show_stage(&"sealed")
		return
	boss = (load(row.scene) as PackedScene).instantiate()
	boss.position = Vector3.ZERO
	add_child(boss)
	# The real approach gate is already satisfied. This distance also starts in
	# the actual first attack footprint, so simply standing still is informative.
	player.global_position = Vector3.BACK * boss.preferred_range()
	$CameraRig.set_target(player)
	player.health.wound_accepted.connect(_wound)
	boss.state_changed.connect(_observe)
	boss.defeated.connect(_interrupted)
	Events.boss_spawned.emit(boss)
	Events.level_state_changed.emit("BOSS_FIGHT")
	$TrainingHUD.show_stage(&"watch")
	boss.set_fight_active(true)

func _wound(attacker: StringName, _kind: StringName, attack_run: int) -> void:
	if not finished and attacker == selection and attack_run == RunState.run_number:
		took_hit = true

func _observe(state: String) -> void:
	if finished: return
	if state in ["paw_swipe", "pulse_windup", "charge_windup"]:
		_committed = true
	if _committed and state in ["pulse_active", "charge_active"]:
		_released = true
	# The Fold holds the entire swipe (windup/open/close/recovery) in one state.
	# Its next idle is the real end of this move, not an estimated timeout.
	if (selection == Roster.GREAT_ONE and _committed and state == "idle") or (_released and state == "recovery"):
		_finish(&"hit" if took_hit else &"clear")

func _interrupted() -> void:
	if not finished: _finish(&"interrupted")

func _finish(stage: StringName) -> void:
	finished = true
	$TrainingHUD.show_stage(stage)
	# A state_changed observer must not re-enter an FSM from its own transition.
	_end_fight.call_deferred()

func _end_fight() -> void:
	if is_instance_valid(boss) and boss.is_inside_tree():
		boss.set_fight_active(false)
		boss.velocity = Vector3.ZERO
