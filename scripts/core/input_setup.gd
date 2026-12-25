extends Node
## Registers the prototype's input actions in code.
##
## Doing it here rather than in project.godot keeps the project file small and readable,
## and means the action set is reviewable as ordinary source. Actions are only added if
## missing, so a human editing them in the editor is never overridden.

const ACTIONS := {
	"move_left":  [KEY_A, KEY_LEFT],
	"move_right": [KEY_D, KEY_RIGHT],
	"move_up":    [KEY_W, KEY_UP],
	"move_down":  [KEY_S, KEY_DOWN],
	"attack":     [KEY_SPACE],
	"ritual_cast": [KEY_C],
	"dash":       [KEY_SHIFT],
	"interact":   [KEY_E],
	"spectral_leash": [KEY_Q],
	"spectral_decoy": [KEY_F],
	"toggle_debug": [KEY_F1],
	"restart":    [KEY_R],
	"pause":      [KEY_ESCAPE],
	"debug_energy": [KEY_F2],
	"debug_summon": [KEY_F3],
	"debug_damage_boss": [KEY_F4],
	"view_simplified": [KEY_F5],
	"view_lighting": [KEY_F6],
	"view_props": [KEY_F7],
	"view_particles": [KEY_F8],
	"view_cat_rig": [KEY_F9],
	"toggle_mode": [KEY_F10],
	# Enemies, debug only, and only while the debug overlay (F1) is open.
	"debug_enemy_spawn": [KEY_N],
	"debug_enemy_group": [KEY_J],
	"debug_enemy_clear": [KEY_K],
}

func _enter_tree() -> void:
	for action_name in ACTIONS:
		if not InputMap.has_action(action_name):
			InputMap.add_action(action_name)
		for keycode in ACTIONS[action_name]:
			if not _has_key(action_name, keycode):
				var event := InputEventKey.new()
				event.physical_keycode = keycode
				InputMap.action_add_event(action_name, event)
	# Left mouse also attacks, as the brief asks.
	if not _has_mouse("attack", MOUSE_BUTTON_LEFT):
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		InputMap.action_add_event("attack", click)
	# A distinct manual magic action: right mouse aims, C uses the facing.
	if not _has_mouse("ritual_cast", MOUSE_BUTTON_RIGHT):
		var cast_click := InputEventMouseButton.new()
		cast_click.button_index = MOUSE_BUTTON_RIGHT
		InputMap.action_add_event("ritual_cast", cast_click)

func _has_mouse(action_name: String, button: int) -> bool:
	for event in InputMap.action_get_events(action_name):
		if event is InputEventMouseButton and event.button_index == button:
			return true
	return false

func _has_key(action_name: String, keycode: int) -> bool:
	for event in InputMap.action_get_events(action_name):
		if event is InputEventKey and event.physical_keycode == keycode:
			return true
	return false
