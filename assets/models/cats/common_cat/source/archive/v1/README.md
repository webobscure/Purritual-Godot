# COMMON CAT — archive (mislabelled until 2026-10-05; read this first)

The folder is called `v1`, and the files in it are named `common_cat_v1.*`, but **the
`.blend`, `.blend1` and `.glb` here are NOT v1**. They are an intermediate v2 draft:
3 472 triangles, 0.398 m tall — v2's shape, not v1's 2 768 triangles and 0.421 m.

How that happened: while v2's shape was being iterated, the build script still wrote to
the old `common_cat_v1.*` file names. When the version was taken out of the file names,
these files were moved here as "v1" without checking what they contained. The previous
README said they were v1 frozen; that was wrong.

What survives of the real v1:

* `SHAPE_FREEZE.json` — v1's exact record (2 768 triangles, 1 400 vertices, bounds to
  0.1 mm), restored from the build log. It is v1's; the files beside it are not.
* the build script's history, from which v1 could be rebuilt and checked against that
  record if it is ever needed.

v1 was never needed again: v2 replaced it with its leg, tail and joint fixes, and it is the
model the game uses. Nothing here is read by the game or the build; the folder sits under
`source/.gdignore`, so Godot does not import it either.
