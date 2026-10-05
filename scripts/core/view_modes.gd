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

signal simplified_changed(on: bool)
signal lighting_changed(on: bool)
signal props_changed(on: bool)
signal particles_changed(on: bool)

var simplified: bool = false
var lighting: bool = true
var props: bool = true
var particles: bool = true

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS

func _input(_event: InputEvent) -> void:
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

func summary() -> String:
	return "view: %s | light %s | props %s | fx %s" % [
		"SIMPLE" if simplified else "normal",
		"off" if not lighting else "on",
		"off" if not props else "on",
		"off" if not particles else "on"]
