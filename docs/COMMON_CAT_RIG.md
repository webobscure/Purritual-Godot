# COMMON CAT — rig

The current shape is **v2**, and it is frozen. v1 was frozen first as a technically
correct placeholder so rigging, clips and the Godot integration could proceed; v2 then
fixed its three shape defects against the same bone contract: the bone list, the clips
and the `set_pose()` seam are unchanged, and the only game-side edit was the GLB's path
when the version came out of the file names. v1 is archived, not deleted, under
`source/archive/v1/` (`godot-prototype/` is not under version control).

The freeze is mechanical, not a promise in a document. `source/SHAPE_FREEZE.json` records
the version, the dimension constants, the vertex and triangle counts and the bounding box;
every build compares against it and **exits non-zero on a mismatch**. Deliberate shape
work runs the build with `ALLOW_SHAPE_CHANGE=1`, which rewrites the record.
`tests/rig_test.gd` reads its expected size from that same record, so it does not need
editing when the shape changes — it would only have gone stale.

File names carry no version (`common_cat.glb`, `common_cat.blend`); the version lives in
`MODEL_VERSION` in the build script and in the freeze record.

## Bone contract — 27 bones

Renaming, removing or reparenting any of these breaks animation authored against them, so
`tests/rig_test.gd` fails the build if the list changes.

```
Root                         on the ground at the origin, does NOT deform
└ Hips
  ├ Spine_01
  │ └ Spine_02
  │   ├ Neck
  │   │ └ Head
  │   │   ├ Jaw                 muzzle
  │   │   ├ Ear_L   Ear_R
  │   │   └ Eye_L   Eye_R       the eye/pupil/catchlight objects, rigid
  │   ├ Leg_FrontL_Upper → _Lower → _Paw
  │   └ Leg_FrontR_Upper → _Lower → _Paw
  ├ Leg_BackL_Upper → _Lower → _Paw
  ├ Leg_BackR_Upper → _Lower → _Paw
  └ Tail_01 → Tail_02 → Tail_03 → Tail_04
```

Deform-only: no control bones, no IK, no constraints. Godot drives this either from
imported clips or from code, and both want plain bones. `Root` is the handle the whole cat
is moved by and is deliberately weightless — weighting to it would smear the mesh.

Limb bones are placed on the **centres of the edge loops the extrusion actually made**,
recorded by `_extrude_chain()` as it builds each limb. v1 recomputed those joints from
the anchor point plus the step offsets — but a limb grows from the centre of the patch
that was selected, not from the anchor. Once v2's patches stopped being slabs the error
showed: the paw bones sat 16 mm under the ground and 20 mm behind the paws and owned
nothing. Recording the loops makes "the bone end is on the loop" true by construction.
The spine, head and eyes are still placed from the loft constants they were built from.

## Skinning

**Every vertex a limb's extrusion creates is tagged with which limb and which loop.**
The tags travel into the mesh as two integer point attributes (`limb`, `limb_ring`; not
exported to the GLB) and the passes below ask them "which leg is this?" instead of
guessing from geometry.

The guess was "nearest leg axis", and it was wrong in a way worth remembering. Front and
back legs stand 56 mm apart, so the back of a front paw is geometrically nearer the
*back* leg's axis. Those vertices were handed to the back paw; in the lunge a face
stretched 8.5x from one paw to the other. The bleed gate passed, because it used the same
guess. Both now use the tags.

Bone-heat weighting, then four correction passes, in this order:

1. **Leg rehoming.** Heat bleeds between front and back legs on the same side, which the
   side pass cannot see. Any leg-bone weight on a vertex that another leg grew is
   *moved* to the matching bone of its own leg — Upper to Upper, Paw to Paw — rather than
   dropped, because a dropped weight leaves the vertex on the spine alone and it would
   still pull away from its leg. 18 vertices.
2. **Side enforcement.** Heat diffuses across the narrow chest. Any side bone's weight on
   the wrong side of the centreline is dropped — 80 vertices. This runs *after* rehoming
   so it has the last word on the centreline. Which bones have a side is read off their
   own coordinates, not parsed out of their names.
3. **Paw assignment.** The paw bones are ~10 mm long and heat gives a bone that short
   nothing — in v2 all four came back empty. Each leg's paw loop and pad go to its paw at
   full weight and its ankle loop at 0.35, straight from the loop tags. 74 vertices.
4. **Repair.** Anything still unweighted is assigned by distance to the two nearest bone
   segments. An unweighted vertex collapses to the model origin the first time the rig
   moves, so this is a correctness pass, not a tidy-up. Currently it fixes 0 vertices.

Then weights are limited to **4 influences** (Godot's default) and normalised.

Eyes, pupils, catchlights and the nose are **rigid single-bone parts** — an eye must not
stretch, so blending it across bones would be a defect.

## Gates

`tools/build_common_cat.py` fails the build on: a shape change, a bone missing from the
armature or an unexpected one present, a broken `Root..Jaw` chain, any unweighted vertex,
more than 4 influences, weight sums off 1.0, a side bone owning vertices across the
centreline, **a leg bone carrying any weight (> 1e-4) on a vertex another leg grew**, or
**a deform bone that owns no vertices** — a bone that ships and does nothing is cheap to
miss later.

`tools/pose_test_common_cat.py` poses the rig and measures the result: the rest pose must
reproduce the unposed mesh exactly, every pose must actually move vertices, no vertex may
travel more than 0.45 m (the signature of a collapse to the origin), and **no edge may
stretch past 4x its rest length** — the torn paw-to-paw face measured 8.5x, ordinary
deformation at the most extreme pose stays at 2.5x. It renders `review/rig_01..05_*.png`
so the deformation can also be judged by eye.

`tests/rig_test.gd` checks what Godot actually receives: 27 bones by name, the spine
chain, `Root` at the origin, all 8 meshes skinned to the skeleton, height, length and
width matching the freeze record (read from it, not copied), no scale correction needed,
the model's native facing, and that rotating `Neck` carries `Head` and resetting restores
the rest position.

> Godot caches GLB imports. After a rebuild the editor still presents the **previous**
> skeleton until the asset is re-imported, so `run_all_tests.sh` runs
> `Godot --headless --import` before the rig gate. Skipping that reports on a stale file.

## What v2 fixed, and why each was broken

All three of v1's defects turned out to have causes in the build script, not in the
numbers, and two of them were stacked on top of each other.

* **Slab legs** — `_faces_near()` used a radius with three progressively looser
  fallbacks. On the tilted chest the strict test found nothing and the loosest one swept
  up a broad patch of belly, so the front legs extruded as plates spanning x 0.013..0.090.
  Now `_faces_nearest()` takes a fixed number of nearest faces, which is the same size
  of patch wherever the surface tilts. Ring density went from 16 to 24 and the torso got
  midpoint sections, so four faces are a round footprint rather than a strip.
* **Hard-creasing joints** — four loops per leg, one per joint, nothing between. The thigh
  step is now split into two, so the knee has a loop on each side for the weights to
  blend across.
* **Flat tail**, two causes:
  1. The rump is closed by a fan of triangles around a hub, and "nearest few faces" of a
     fan is a pie slice — a wedge, which extrudes as a blade. The tail now takes the
     whole cap, insets it to leave a rim of rump, and extrudes the inner region.
  2. Extrusion only *translates* a loop. The tail leaves the rump going backwards and
     turns upward; on the vertical stretch the loop still lay in its starting plane, so
     the cross-section ran along the tail instead of across it. Every new loop is now
     turned to face the direction of travel, taking the bisector at a bend so the tube
     does not pinch. This also improves the ears and the back legs' slight bend.
* **Paws not touching the ground** — leg length was measured from the nominal underside
  height; the back patches sit higher, so the back paws hung 5 mm up. Each leg now drops
  from its own patch.

v2 is 3472 triangles (v1: 2768), 0.398 m tall, 0.491 m long, 0.242 m wide.

## Clips

Seven, one per pose `set_pose()` has always taken. The names are not a new contract: they
are the vocabulary `CatView` used since the placeholder was written, now served by a rig.
`CatPose` holds the single copy of them, shared by the state machine, both views and the
clip names inside the GLB.

| clip | length | what it is |
|---|---|---|
| `idle` | 4.00 s | slow breathing, lazy tail, an occasional ear flick |
| `walk` | 1.00 s | diagonal pairs, so it trots rather than hops |
| `run` | 0.67 s | longer reach, more bounce, spine flexing, tail streaming |
| `alert` | 2.50 s | held almost still: head up, ears forward, tail stiff |
| `tired` | 2.50 s | heavy breathing, head low, ears back |
| `carried` | 1.50 s | dangling, wriggling, tail whipping |
| `thrown` | 1.00 s | splayed legs, tail streaming; the spin comes from the motion code |

Every clip loops — the last keyframe is a copy of the first, appended by the build. Each
clip keys **every bone it touches anywhere at every one of its keyframes**; keying only
the bones a given frame mentions leaves the rest interpolating from whenever they were
last touched, which turns a four-pose walk into a slow drift.

glTF carries no loop flag, so clips import as play-once and `CatModelView` sets
`LOOP_LINEAR` on load. Export runs with `export_force_sampling=False`: sampling baked all
27 bones into all seven clips — 81 channels each where `idle` touches seven bones, and a
4x larger file.

## In the game

`cat.gd` now spawns `CatModelView`, which loads the GLB, sets the clips looping and drives
them through an `AnimationTree`: seven `AnimationNodeAnimation` inputs into one
`AnimationNodeTransition` (0.16 s cross-fade), then an `AnimationNodeTimeScale` that
`speed01` drives between 0.75x and 1.45x. A state machine would need a transition per
ordered pair to say the same thing.

The seam did not change: the cat's state machine still calls `set_pose(name, speed01)` and
nothing else, and nothing in the view reaches back into the cat.

**Facing.** The model faces **+Z** in its own space — the nose sits at z = +0.279 — while
this game faces -Z. `CatModelView` holds the model under a child rotated 180°, and
`rig_test.gd` pins *both* the model's native facing and the corrected facing, so a rebuild
that flips the model cannot quietly leave every cat running backwards.

`CatView`, the procedural placeholder, is no longer used by the game. It is kept as the
comparison half of `scenes/dev/common_cat_model_review.tscn`.

## Not done yet

No `AnimationTree` state machine or layering (none is needed for seven exclusive poses),
no root motion, no IK, no facial or eye-bone animation, and nothing is driven on THE GREAT
ONE — the boss still uses `BossModel`.
