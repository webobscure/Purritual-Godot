class_name CatPose
extends RefCounted
## The pose vocabulary shared by the cat's state machine and whatever draws the cat.
##
## These strings are three things at once: what `set_pose()` takes, the clip names inside
## common_cat.glb, and the input names on the rigged view's blend tree. Keeping one copy
## of them is what stops a renamed clip from silently becoming a cat that never moves.

const IDLE := "idle"
const WALK := "walk"
const RUN := "run"
const FLEE := "flee"
const ALERT := "alert"
const TIRED := "tired"
const CARRIED := "carried"
const THROWN := "thrown"

## Every pose cat.gd can ask for. Each view must answer to all of them.
const ALL: Array[String] = [IDLE, WALK, RUN, FLEE, ALERT, TIRED, CARRIED, THROWN]

## Not a pose: the startle a view plays ONCE on the way into CARRIED. cat.gd never asks
## for it — its CAPTURED state lasts zero frames, because the player captures and
## attaches in the same call — so the views fire it themselves on that transition.
const CAPTURED := "captured"

## Poses whose playback rate follows the cat's real speed. The speed comes from cat.gd;
## the animation never feeds anything back.
const LOCOMOTION: Array[String] = [WALK, RUN, FLEE]
