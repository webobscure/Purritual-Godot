extends Node
## Debug view toggles, for comparing presentation options while tuning the look.
##
## Purely a display switch: nothing here changes gameplay, and every system that responds
## reads the flags through signals rather than being poked directly.
##
##   F5  normal / simplified presentation
##   F6  lighting on / off
##   F7  environment props on / off
##   F8  particles on / off
##   F9  cats: rigged model / procedural view
##
## The keys answer only in developer mode (DevMode, Stage D7-A); the setters below stay
## available to code and tests.

signal simplified_changed(on: bool)
signal lighting_changed(on: bool)
signal props_changed(on: bool)
signal particles_changed(on: bool)
signal cat_presentation_changed(rigged: bool)

var simplified: bool = false
var lighting: bool = true
var props: bool = true
var particles: bool = true
## Which view every cat shows. Switching is live: existing cats change too. Rigged by
## default since one rigged cat passed the full gameplay cycle (tests/cat_cycle_test.gd).
var rigged_cats: bool = true

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS

func _input(_event: InputEvent) -> void:
	if not DevMode.enabled() or get_tree().get_first_node_in_group("open_key_bindings") != null or (get_tree().paused and (get_tree().get_first_node_in_group("open_field_bestiary") != null or get_tree().get_first_node_in_group("open_run_history") != null or get_tree().get_first_node_in_group("open_profile_transfer") != null)):
		return
	if Input.is_action_just_pressed("view_simplified"):
		simplified = not simplified
		simplified_changed.emit(simplified)
	if Input.is_action_just_pressed("view_lighting"):
		lighting = not lighting
		lighting_changed.emit(lighting)
	if Input.is_action_just_pressed("view_props"):
		props = not props
		props_changed.emit(props)
	if Input.is_action_just_pressed("view_particles"):
		particles = not particles
		particles_changed.emit(particles)
	if Input.is_action_just_pressed("view_cat_rig"):
		set_rigged_cats(not rigged_cats)

## The F9 switch, also callable from tests and the review scene.
func set_rigged_cats(on: bool) -> void:
	if on == rigged_cats:
		return
	rigged_cats = on
	cat_presentation_changed.emit(on)

func summary() -> String:
	return "view: %s | light %s | props %s | fx %s | cats %s" % [
		"SIMPLE" if simplified else "normal",
		"off" if not lighting else "on",
		"off" if not props else "on",
		"off" if not particles else "on",
		"RIGGED" if rigged_cats else "procedural"]
