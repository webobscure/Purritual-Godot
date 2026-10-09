# COMMON CAT — rig

The current shape is **v2**, and it is frozen. v1 was frozen first as a technically
correct placeholder so rigging, clips and the Godot integration could proceed; v2 then
fixed its three shape defects against the same bone contract: the bone list, the clips
and the `set_pose()` seam are unchanged, and the only game-side edit was the GLB's path
when the version came out of the file names. **v1's geometry no longer exists as a
file**: `source/archive/v1/` holds v1's exact freeze record, but the `.blend`/`.glb` beside
it are a v2 draft that was archived under v1's name by mistake — its README says so.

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

Nine. Eight are poses — the vocabulary in `CatPose.ALL`, one copy shared by `cat.gd`, both
views and the clip names in the GLB — and one is the capture startle.

| clip | length | loops | what it is |
|---|---|---|---|
| `idle` | 4.00 s | yes | slow breathing, lazy tail, an occasional ear flick |
| `walk` | 1.00 s | yes | diagonal pairs, so it trots rather than hops |
| `run` | 0.67 s | yes | longer reach, more bounce, spine flexing, tail streaming |
| `flee` | 0.67 s | yes | the run, panicking: 12 mm lower, head down, ears flat back, tail swinging wider |
| `alert` | 2.50 s | yes | held almost still: head up, ears forward, tail stiff |
| `tired` | 2.50 s | yes | heavy breathing, head low, ears back |
| `carried` | 1.50 s | yes | dangling, wriggling, tail whipping |
| `thrown` | 1.00 s | yes | splayed legs, tail streaming; the spin is gameplay's, not the clip's |
| `captured` | 0.21 s | **no** | one-shot startle: legs folded up, back arched, ears forward |

Every clip is in place: no channel on `Root`, no horizontal translation anywhere, only a
vertical bob on `Hips`. `walk`, `run` and `flee` play faster or slower with the speed
`cat.gd` reports (0.75x-1.45x); nothing flows the other way.

`flee` is not a second speed. `cat.gd` moves a fleeing cat exactly as fast as before; the
clip only looks more frightened. `Hips` LOCZ is bone-local and the bone lies forward, so
+Z there is DOWN in the world — the first flee used a negative value and measured 15 mm
*taller* than the run.

`captured` exists because `CAPTURED` lasts **zero frames**: `player.gd` calls `capture()`
and `attach_to()` in one go, so a clip tied to that state could never play. The startle is
fired by the view on the way into CARRIED instead, once, as a OneShot over the carried
loop, and ends on the carried loop's first pose so it fades out into it. Its first version
swung the front legs back 55° and the back legs forward 50°, and the four paws knotted
through each other under the belly; it now folds at elbow and knee, front paws staying
11 cm ahead of the back ones.

Each clip keys **every bone it touches anywhere at every one of its keyframes**; keying
only the bones a given frame mentions leaves the rest interpolating from whenever they
were last touched. glTF carries no loop flag, so `CatModelView` sets the loop mode on load:
every pose loops, `captured` plays once. Export runs with `export_force_sampling=False`.

## In the game

```
Cat (cat.gd)
└ ModelRoot          gameplay turns this to face the motion, and spins it in flight
  └ Presentation     CatPresentation — the one node cat.gd creates
    ├ RiggedCatView      CatModelView: the GLB, an AnimationTree, a contact shadow
    └ ProceduralCatView  CatView: the procedural cat, a full fallback
```

`cat.gd` calls `set_pose(name, speed01)` on the presentation and nothing else. The
presentation forwards it to whichever view is showing.

**F9** (`ViewModes.set_rigged_cats`) switches every cat at once, including cats mid-flee,
in the player's hands or in the air. The cat's state is never touched — it lives in
`cat.gd` — and the view switched in is handed the current pose through `sync_pose()`,
which does NOT fire the startle: a cat already being carried was not just caught. The view
switched out is hidden with its processing and AnimationTree off; neither is ever rebuilt,
so switching cannot grow the scene. Rigged is the default.

**The rigged view's graph**: eight pose clips into one `AnimationNodeTransition`, then a
`OneShot` carrying `captured`, then a `TimeScale`. The cross-fade is set per transition,
80-180 ms — short for reactions (the alert freeze, being grabbed, leaving the hands),
longer for changes of pace. The startle fires on the change into CARRIED, so the
`set_pose(CARRIED)` that `carried_animate()` makes every frame the cat is held never
re-fires it.

**`cat.gd` changes**, all of them: the presentation's type and constructor, a `FLEE`
branch in `_animate()`, and an `_animate()` call at the end of `_tick_thrown()`. That last
one was a bug older than the rig: `_animate()` was only ever called from the AI tick, so
the view was never told a cat had been thrown, and every cat — procedural ones too —
flew in its carried pose.

**Facing.** The model faces **+Z** in its own space while the game faces -Z;
`CatModelView` holds it under a child turned 180°, and `rig_test.gd` pins both facings.

**Sharing.** Every cat uses the one imported mesh and its materials; nothing per cat is
written into them. Each cat has its own skeleton, AnimationPlayer and AnimationTree.

**Tests.** `tests/cat_cycle_test.gd` takes one rigged cat through spawn, idle, wander,
alert, flee, tired, capture, carried, throw, landing and flee again, by the real gameplay
code with a stand-in player, and checks the pose every frame, the startle firing exactly
once, F9 in three states, the flee speed with both views, the throw spinning only at
gameplay's rate, and exactly one visible contact shadow. `tests/model_review_test.gd`
steps the review scene through all nine clips.

**Review.** `scenes/dev/common_cat_model_review.tscn`: **A** switches to RIGGED ANIMATION
REVIEW, **← →** step through the clips with both views side by side, **C** replays the
capture. `tools/render_cat_clips.py` renders one frame of every clip to
`review/clips_sheet.png`.

## Not done yet

No state machine or layering in the AnimationTree (none is needed for exclusive poses),
no root motion, no IK, no physics tail, no facial or eye-bone animation.
