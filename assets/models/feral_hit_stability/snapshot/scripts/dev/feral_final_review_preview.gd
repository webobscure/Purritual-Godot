extends "res://scripts/dev/feral_run_recovery_preview.gd"
## Supplemental observation lane only. Frozen candidate, actual camera and arena unchanged.
func _reset_episode(index: int) -> void:
	super._reset_episode(index)
	if angle == "arena":
		# Clear the existing foreground tree and cultist silhouette without moving either.
		hit_actor.position.z -= 4.6
		hit_actor.position.y = floor_at(hit_actor.position) + .006
		print("FINAL_REVIEW_LANE z_offset=-2.8; camera/arena/light/actor controller unchanged")
