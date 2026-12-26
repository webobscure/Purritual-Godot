extends "res://scripts/training/practice_stage.gd"
## A small, disposable court, not a live hunt with a few systems turned off.
const CAT := preload("res://scenes/entities/cat.tscn")

var cat: Node3D
var misses := 0
var landings := 0
var _airborne := false

func _ready() -> void:
	_build_court()
	$Player.auto_attack = false
	$CameraRig.bind_pit($RitualPit)
	$CameraRig.set_target($Player)
	$RitualPit.practice_landed.connect(_on_landed)
	Events.cat_thrown.connect(_on_throw)
	Events.cat_throw_missed.connect(_on_miss)
	Events.player_carry_changed.connect(_on_carry)
	Events.level_state_changed.emit("HUNT") # The real hand, cast and trajectory are available.
	_place_cat()

func _place_cat() -> void:
	cat = CAT.instantiate()
	cat.position = SPAWN
	add_child(cat)
	# A patient partner. Only loose locomotion is removed: real catch windup, grip,
	# carry, launch and ground landing still run on the production cat and player.
	cat.wander_speed = 0.0
	cat.flee_speed = 0.0

func _on_carry(held: bool) -> void:
	if held: $TrainingHUD.show_stage(&"carry")

func _on_throw(who: Node3D) -> void:
	if who != cat: return
	_airborne = true
	$TrainingHUD.show_stage(&"flight")

func _on_miss(number: int) -> void:
	if number != RunState.run_number or not _airborne or not is_instance_valid(cat) or not cat.is_available(): return
	_airborne = false
	# Ballistic cats fly over solid edging. When the honest miss lands at the
	# stones, settle this same cat just inside, always reachable for another E.
	cat.global_position = World.contain(cat.global_position, 1.25)
	misses += 1
	$TrainingHUD.show_stage(&"miss")

func _on_landed(who: Node3D) -> void:
	if who != cat or not _airborne: return
	_airborne = false
	landings += 1
	$TrainingHUD.show_stage(&"landed")
	_place_cat.call_deferred()
