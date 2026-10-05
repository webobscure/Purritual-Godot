# COMMON CAT v1 — archived

The frozen v1 shape, kept for comparison rather than deleted: `godot-prototype/` is not
under version control, so removing these would have been irreversible.

v1 is a technically correct placeholder with three known shape defects — slab front
legs, four-vertex leg rings with no loop to bend across, and a flat tail. v2 fixes all
three; `docs/COMMON_CAT_RIG.md` describes what changed and why.

`SHAPE_FREEZE.json` is v1's record, restored from the build log: the live record was
rewritten when v2's shape work began.

Nothing here is read by the game or the build. The folder sits under `source/.gdignore`,
so Godot does not import it either.
