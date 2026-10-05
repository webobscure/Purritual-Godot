# THE GREAT ONE — model, rig and clips

The boss is now a rigged model, built by `tools/build_great_one.py` and drawn in the game by
`GreatOneModel` behind the existing `BossModel` seam. The state machine, hitbox, telegraph
and every timing number are unchanged; `scenes/entities/great_one.tscn` swapped one node.
`great_one_placeholder.gd` is kept as the reference the clips were timed against.

## Reference

A real cat: the project owner's cream and apricot longhair Scottish Fold. In priority order:

1. sitting silhouette — a pear, wide fluffy base narrowing to the chest
2. the ruff — bulging forward under the chin and flaring at the cheeks, so the face sits in
   a frame of fur
3. a round, wide head with a short, flat face
4. ears folded forward and down, lost in the fur — bumps, never triangles
5. big round amber eyes under a heavy upper lid; unimpressed, not angry
6. an enormous plume of a tail lying on the ground, curling round the body
7. pale cream, near white on chest, ruff, muzzle and paws; apricot on back, crown and
   outer haunches

## Build

```bash
blender --background --python tools/build_great_one.py
blender --background --python tools/render_great_one.py
blender --background --python tools/pose_test_great_one.py
```

4.59 m tall (`Scale.size_table` says 4.6), 5.5 m wide — inside the 3 m-radius gameplay
cylinder — 6.4 m long with the tail. 7 548 triangles across 10 meshes: the body, and for
each eye an eye, pupil, catchlight and upper lid, plus the nose.

The pipeline is the common cat's, shared through `tools/meshkit.py` (see below): one lofted
mesh with every limb extruded out of it, extrusion loops turned along each limb and laid on
a circle, limb membership recorded per vertex, bone-heat weights corrected from that
membership, gates that fail the build, a shape freeze.

### What the first versions got wrong

* **A collar all the way round.** Widening whole rings for the mane read as a snowman's
  step running round the back. Sections can now bulge only their front half, so the ruff
  pushes forward under the chin and the back of the neck dips.
* **A dome, not a head.** The crown tapered early and the boss read as a seal. The crown is
  now a true circle about the eye line.
* **Square table legs, a box muzzle, a flat-plank tail.** Nearest-face patches are blocks,
  and a block extrudes as a square tube. `extrude_chain(round_loops=True)` lays every new
  loop on a circle.
* **Hovering.** The plume ran at body-base height and dipped 0.3 m into the ground;
  grounding the model then lifted everything by that much, and the boss sat on its own
  tail with its body 0.28 m in the air. The leg drops also summed to 0.9 of the distance,
  so the paws stood off the ground too. Both now measured and fixed.

## Colours

Read from `scripts/core/palette.gd` — `GREAT_ONE_BODY`, `_ACCENT`, `_MUZZLE`, `_NOSE`,
`_EYES` — by the build, and used from there by `GreatOneModel` for the eye tint. That is
the only copy: the same five colours used to exist three times, in `Balance`, in
`Palette` and typed into the build script. They are sRGB and converted to linear on the
way into Blender; `tests/boss_model_test.gd` checks the imported materials match the
palette to within 0.01.

## Rig — 25 bones

```
Root                                  ground, non-deforming
└ Hips
  ├ Spine_01 → Spine_02 → Neck → Head
  │                              ├ Jaw            muzzle; the nose rides it
  │                              ├ Ear_L  Ear_R
  │                              ├ Eye_L  Eye_R   eye, pupil, catchlight (lids ride Head)
  │                              └ Cheek_L Cheek_R the ruff's flare
  │            Spine_02 ├ Leg_FrontL_Upper → _Lower → _Paw
  │                     └ Leg_FrontR_Upper → _Lower → _Paw → PawTip_R  non-deforming
  └ Tail_01 → … → Tail_05
```

L/R follow the common cat's convention (L is Blender −X). The **striking paw is FrontR**,
which after the model is turned to face −Z lands on the same side as the placeholder's.
`PawTip_R` is where `paw_tip_position()` reads from: a child of the paw, so it follows
every clip.

### Weighting

Bone heat, then, in order:

1. **Trunk by height.** Heat decides how much of each body vertex follows the trunk rather
   than a limb; that share is then split among Hips, Spine_01, Spine_02, Neck and Head by
   height. On a sitting body this deep, heat alone gave Spine_02 nothing: it runs 1.4 m
   behind the chest surface while the legs' upper bones start *on* it. Twisting it in the
   windup would have sheared the body.
2. **Limb rehoming** from the recorded membership — a vertex a leg or the tail grew keeps
   no weight from another limb's bones.
3. **Side enforcement**, **paw loops from tags**, **repair** — as on the common cat.

The build fails on any unweighted vertex, more than 4 influences, unnormalised sums,
cross-centreline bleed, cross-limb bleed, a broken `Root..Jaw` chain, or a deform bone that
owns nothing.

## Clips — one per BossModel state

| state | length | loops | |
|---|---|---|---|
| `idle` | 2.856 s | yes | breath at the 2D build's `breathRatePerMs`; tail drift; cheeks a beat behind the head |
| `paw_swipe_windup` | 0.95 s | no | phase 1 telegraph; gameplay stretches it to 780 / 560 ms |
| `paw_swipe_release` | 0.50 s | no | contact at 0.10 s, overshoot, follow-through |
| `paw_swipe_recovery` | 0.26 s | no | back to rest |
| `hit` | 0.14 s | no | squash and flinch, the 2D `hitReactionMs` |
| `defeat` | 1.80 s | no | slow topple onto its side, held |

Only idle loops. A windup that looped would drop the paw just before the strike. The
cocked, contact and follow-through poses are named once and shared, so the windup's last
key, the release's first and the recovery's first cannot drift apart.

**The strike was solved, not tuned.** X and Z rotations on the same bone interact, so
hand-picked angles kept putting the paw somewhere else: the first strike went from inside
to outside and ended *higher* than it started — 0.54 m of travel, a pat in the air. The
striking leg's angles are now the result of a grid search, run with the rest of each pose
applied, for target paw positions: raised high and out at the end of the windup, raked
across the front for contact. The paw tip travels **1.34 m in the first 0.10 s** of the
release; further across is out of reach for a leg that grows from the chest.

## In the game

`GreatOneModel` (`scripts/great_one/great_one_model.gd`):

* loads the GLB under a child turned 180° (the model faces +Z, the game −Z — the common
  cat's convention and correction)
* `play_state(state, duration_ms)` → `AnimationPlayer.play` with speed = clip length ÷
  duration, the placeholder's rule; short per-state cross-fades, 0.02 s into the release
  so contact still lands at 0.10 s
* `paw_tip_position()` → `PawTip_R`'s global pose
* `flash_hit()` and `set_phase_aura()` change **per-instance duplicates** of the fur and eye
  materials. Imported materials are shared by every instance of a GLB, so changing them in
  place would flash every boss and outlive this one.
* blob shadow and two aura lights, as the placeholder had

An `AnimationPlayer` rather than an `AnimationTree`: every state is exclusive, each call
carries its own duration, and gameplay decides every transition. A tree would restate that
logic without adding anything.

## Gates

* `tools/build_great_one.py` — the rig gates above and the shape freeze
  (`source/SHAPE_FREEZE.json`)
* `tools/pose_test_great_one.py` — rest exact; the cocked, contact, follow-through and
  defeat poses, taken straight from the clip tables, move the skin without throwing a
  vertex further than 0.92 of the model's span or stretching an edge past 4x
* `tests/boss_model_test.gd` — 29 checks: the asset (25 bones, chain, `PawTip_R` on the
  paw, all 10 meshes skinned, one clip per state at the `Balance` lengths, native facing,
  height from the freeze record, body inside the collider), then the seam driven as the
  state machine drives it: phase 3's telegraph plays at 1.696x and ends exactly at 560 ms,
  the paw is raised 1.5 m at the end of the windup, the strike moves it 1.34 m by contact,
  the flash and the phase tint change only their own boss, the defeat holds its last pose
* `tests/probe.tscn` and `tests/slice_tests.tscn` — the full fight through the real scene

## Not done

* no head tracking of the player — the placeholder turned its head toward you; the rigged
  model turns its whole body (`set_facing`) but not its head yet
* no fur cards or shell fur: the fluff is silhouette only
* only one striking paw, as in the placeholder and the 2D build

## meshkit

`tools/meshkit.py` was extracted from the common cat's build script so both models share
one implementation of lofting, extrusion, limb tags, weighting passes, gates, clip
authoring, the shape freeze and export. Extracting it was verified rather than assumed:
after the move the common cat rebuilt to its frozen v2 shape without `ALLOW_SHAPE_CHANGE`,
with identical clip curve counts, identical weight corrections and identical pose-test
numbers. New options (`round_loops`, a per-section front bulge, sRGB palette conversion)
default off, and the cat still matches its freeze with them in place.
