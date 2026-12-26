extends Node3D
## A small, disposable court, not a live hunt with a few systems turned off.
const CAT := preload("res://scenes/entities/cat.tscn")
const SPAWN := Vector3(0.9, 0, 7.5)
const RADIUS := 13.0
const SIDES := 40
const CHALK := Color("a6c1ba")

var cat: Node3D
var misses := 0
var landings := 0
var _airborne := false

func _enter_tree() -> void:
	RunState.begin_run(RunState.Mode.PRACTICE, WorldLayout.DEFAULT_SEED)
	var yard := WorldLayout.new(WorldLayout.DEFAULT_SEED)
	yard.world_radius = RADIUS
	yard.clearing_radius = RADIUS
	World.use_layout(yard)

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

func _build_court() -> void:
	var court: StaticBody3D = $Court
	Stylized.place(court, Stylized.cylinder(RADIUS + 0.5, RADIUS + 0.8, 0.28, Color("343441"), SIDES), Vector3.DOWN * 0.15)
	# The visible low stone edging is the actual physics wall. Keep its narrow
	# segments tangent to the disc, with overlapping ends so dash cannot slip through.
	var width := 2.0 * RADIUS * tan(PI / SIDES) + 0.11
	var shape := BoxShape3D.new()
	shape.size = Vector3(width, 2.0, 0.36)
	for i in SIDES:
		var a := TAU * i / SIDES
		var p := Vector3(sin(a), 0, cos(a)) * RADIUS
		Stylized.place(court, Stylized.box(Vector3(width - 0.10, 0.26, 0.36), Color("555264")), p + Vector3.UP * 0.12, Vector3.ONE, Vector3(0, a, 0))
		var block := CollisionShape3D.new()
		block.shape = shape
		Stylized.place(court, block, p + Vector3.UP * 0.5, Vector3.ONE, Vector3(0, a, 0))
		if i % 5 == 0:
			Stylized.place(court, Stylized.cylinder(0.16, 0.26, 0.82, Color("46414e"), 8), p + Vector3.UP * 0.4)
			var lamp := Stylized.sphere(0.16, CHALK, 5, 8)
			lamp.material_override = Stylized.emissive(CHALK, 1.2)
			Stylized.place(court, lamp, p + Vector3.UP * 0.88)
	# A hand-drawn looking launch line and three ticks lead from cat to pit.
	Stylized.place(court, Stylized.box(Vector3(2.6, 0.018, 0.075), CHALK), Vector3(0, 0.025, SPAWN.z - 0.5))
	for i in 3:
		Stylized.place(court, Stylized.box(Vector3(0.08, 0.018, 0.26), CHALK), Vector3(0, 0.025, 5.9 - i * 0.65))
