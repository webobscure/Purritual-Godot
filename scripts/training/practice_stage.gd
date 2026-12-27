extends Node3D
## Disposable practice stage. The archive is a reader only; it is never flushed
## or stamped here. Re-check the saved fact, not a menu caption or an array index.
const Profile := preload("res://scripts/bestiary/profile.gd")
const Roster := preload("res://scripts/bosses/boss_roster.gd")
const REHEARSAL := "res://scenes/training/rehearsal_arena.tscn"
const YARD := "res://scenes/training/training_clearing.tscn"
# Future folios must first provide a tested end-of-opening-move observer.
const REHEARSABLE := [Roster.GREAT_ONE, Roster.ORACLE, Roster.REGENT]
var archive := Profile.new()
var selection: StringName = &""

func is_rehearsal() -> bool:
	return false

func seen_encounters() -> Array[Dictionary]:
	archive.load_local()
	var seen: Array[Dictionary] = []
	for row in Roster.eligible(false):
		if row.id in REHEARSABLE and archive.bits("boss/" + String(row.id)) & Profile.Catalog.SEEN:
			seen.append(row)
	return seen

func seen_definition(id: StringName) -> Dictionary:
	for row in seen_encounters():
		if row.id == id: return row
	return {}

## A fresh scene resets positions, cooldowns and practice HP; no autoload carries
## a selected boss into the next run. Only the read-only reader is passed on.
func change_practice(path: String, id: StringName = &"") -> bool:
	if not is_inside_tree() or get_tree().current_scene != self or RunState.mode != RunState.Mode.PRACTICE:
		return false
	if Pause.reasons().size() != 1 or not Pause.holds(&"practice_menu"):
		return false
	if path != YARD and (path != REHEARSAL or seen_definition(id).is_empty()):
		return false
	var stage: Node = (load(path) as PackedScene).instantiate()
	stage.archive = archive
	stage.selection = id if path == REHEARSAL else &""
	if get_tree().change_scene_to_node(stage) == OK:
		return true
	stage.free()
	return false

const SPAWN := Vector3(0.9, 0, 7.5)
const RADIUS := 13.0
const SIDES := 40
const CHALK := Color("a6c1ba")

func _enter_tree() -> void:
	RunState.begin_run(RunState.Mode.PRACTICE, WorldLayout.DEFAULT_SEED)
	var yard := WorldLayout.new(WorldLayout.DEFAULT_SEED)
	yard.world_radius = RADIUS
	yard.clearing_radius = RADIUS
	World.use_layout(yard)

func _build_court(launch_line: bool = true) -> void:
	Accessibility.graphics_changed.connect(_sync_graphics_shadow)
	_sync_graphics_shadow()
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
	if not launch_line: return
	# A hand-drawn looking launch line and three ticks lead from cat to pit.
	Stylized.place(court, Stylized.box(Vector3(2.6, 0.018, 0.075), CHALK), Vector3(0, 0.025, SPAWN.z - 0.5))
	for i in 3:
		Stylized.place(court, Stylized.box(Vector3(0.08, 0.018, 0.26), CHALK), Vector3(0, 0.025, 5.9 - i * 0.65))

## The training court inherits the stored shadow setting; walls and chalk are unchanged.
func _sync_graphics_shadow()->void:
	($Moon as DirectionalLight3D).shadow_enabled=Accessibility.graphics_enabled(&"graphics_shadows")
