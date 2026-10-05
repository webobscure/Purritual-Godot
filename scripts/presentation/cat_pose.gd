class_name CatPose
extends RefCounted
## The pose vocabulary shared by the cat's state machine and whatever draws the cat.
##
## These strings are three things at once: what `set_pose()` takes, the clip names inside
## common_cat.glb, and the input names on the view's blend tree. Keeping one copy of
## them is what stops a renamed clip from silently becoming a cat that never moves.

const IDLE := "idle"
const WALK := "walk"
const RUN := "run"
const ALERT := "alert"
const TIRED := "tired"
const CARRIED := "carried"
const THROWN := "thrown"

const ALL: Array[String] = [IDLE, WALK, RUN, ALERT, TIRED, CARRIED, THROWN]
