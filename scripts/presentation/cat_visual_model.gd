class_name CatVisualModel
extends RefCounted
## Which rigged model every cat shows — the one rollback switch.
##
## Both models answer to the same CatModelView API, play the same nine clips under the
## same names and sit under the same ModelRoot, so switching changes the picture and
## nothing else: no collision shape, speed, catch distance or throw reads anything here.
##
##   CAT_VISUAL_MODEL = C2       the C2 Expressive Hybrid (Rig A, D5-M3B)
##   CAT_VISUAL_MODEL = COMMON   the Common Cat, exactly as before D5-M3B
##
## F9 (ViewModes) still swaps whichever model is chosen here for the procedural view.

const COMMON := &"common"
const C2 := &"c2"

## THE switch. Change this one value to roll back.
const CAT_VISUAL_MODEL := C2

## Per model: the GLB, its size in metres per model unit, where its feet are in model
## units (lifted to y = 0 by the view), and the bones the throw test reads to check that
## no clip turns the whole body, with the most each may turn from rest. The Common Cat has
## a static Root; C2 has none — its parentless Hip and Spine are the pelvis and chest,
## held to the Common Cat's Hips limit, and tests/c2_cat_test.gd checks that no track
## animates the skeleton node itself.
##
## C2: 0.0554 m per Blender unit, approved in D5-M3A.1 — the Common Cat's overall length
## with the tail (0.4913 m). Its rest-pose feet are 2.8837 units below the origin.
const MODELS := {
	COMMON: {
		"glb": "res://assets/models/cats/common_cat/export/common_cat.glb",
		"metres_per_unit": 1.0,
		"ground_units": 0.0,
		"body_bones": {"Root": 0.01, "Hips": 0.35},
	},
	C2: {
		"glb": "res://assets/models/cats/c2_cat/export/c2_cat.glb",
		"metres_per_unit": 0.0554,
		"ground_units": -2.8837,
		"body_bones": {"Hip": 0.35, "Spine": 0.35},
	},
}

static func info(model: StringName) -> Dictionary:
	return MODELS[model]
