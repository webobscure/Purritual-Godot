class_name BossModel
extends Node3D
## The seam between gameplay and whatever is currently representing the boss.
##
## This is the hard architectural requirement from the brief: everything under ModelRoot is
## replaceable. The state machine, health, hitboxes, navigation and AI call ONLY these
## methods. They never look up a mesh, never touch a material, never read an animation's
## progress.
##
## Replacing the placeholder with a rigged Blender export therefore means:
##   1. drop the GLB under ModelRoot
##   2. attach a script extending BossModel that forwards play_state() to its animations
##   3. change nothing else
##
## That is what GreatOneModel did: great_one.tscn swapped one node and nothing else moved.
##
## The state names below are the contract. A production model must answer to all of them.

const STATE_IDLE := "idle"
## Closing the distance. Presentation only: GreatOne.drive() moves the boss; a model shows
## the shuffle and never sets the speed.
const STATE_CHASE := "chase"
const STATE_WINDUP := "paw_swipe_windup"
const STATE_RELEASE := "paw_swipe_release"
const STATE_RECOVERY := "paw_swipe_recovery"
const STATE_HIT := "hit"
const STATE_DEFEAT := "defeat"

## Play a state. `duration_ms` lets gameplay stretch a clip to a phase-scaled telegraph
## without the model needing to know what a phase is. 0 means "use the clip's own length".
func play_state(_state: String, _duration_ms: float = 0.0) -> void:
	pass

## Where the striking paw currently is, in world space. Used only for spawning effects,
## never for damage — damage is the hitbox's job.
func paw_tip_position() -> Vector3:
	return global_position

## Face the boss along this yaw. Separate from the body's own transform so a production
## model can blend a turn animation instead of snapping.
func set_facing(_yaw: float, _delta: float) -> void:
	pass

## Tint the boss's magic for the current phase. The 2D build keeps the cream fur untinted
## and carries escalation in the aura instead; the same rule applies here.
func set_phase_aura(_colour: Color) -> void:
	pass

## Brief visual reaction to taking a hit, independent of the Hit state.
func flash_hit() -> void:
	pass

## Where the body is right now, as world-space spheres: xyz the centre, w the radius.
## Presentation only — the victory uses it to keep the kitten clear of a fallen god. A
## model without a skeleton answers with one sphere round itself.
func body_points() -> Array[Vector4]:
	return [Vector4(global_position.x, global_position.y + 2.0, global_position.z, 2.5)]

# Shared visual data only. Standalone turntables have no moving body and
# keep their authored clock; production actors always use measured travel.
const GroundStride := preload("res://scripts/presentation/feline_ground_stride.gd")
var ground_stride := GroundStride.new()
var _walking_body: CharacterBody3D
var _checked_walking_body := false

func sample_ground_stride(chasing: bool, delta: float, length_m: float) -> bool:
	if not _checked_walking_body:
		_checked_walking_body = true
		var node := get_parent()
		while node != null:
			if node is CharacterBody3D:
				_walking_body = node as CharacterBody3D
				break
			node = node.get_parent()
	if not is_instance_valid(_walking_body): return false
	ground_stride.update(_walking_body.global_position, chasing, delta, length_m)
	return true
