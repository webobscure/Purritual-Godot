class_name GreatOneState
extends Node
## Base class for THE GREAT ONE's states.
##
## The controller owns shared data (health, phase, target, model, hitbox). States own
## behaviour and nothing else. Transitions are explicit: a state asks for the next one by
## name, it never reaches into a sibling.

signal transition_requested(next_state: String)

var boss: Node3D  ## the GreatOne controller

func setup(controller: Node3D) -> void:
	boss = controller

func enter(_previous: String) -> void:
	pass

func exit() -> void:
	pass

func physics_update(_delta: float) -> void:
	pass

## Called when the boss takes damage while this state is active. Returning true means the
## state handled it and no interruption should happen.
func on_damaged(_amount: int) -> bool:
	return false

func go(next_state: String) -> void:
	transition_requested.emit(next_state)
