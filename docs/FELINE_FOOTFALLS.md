# Feline footfalls (Godot 4.7.2)

Presentation only, based on main `051a0dff177dc675e72c234b6fcc405d81c1f3ee`.
Normal, fat, black, golden, mushroom, orange and ghost keep their silhouettes,
palettes, original body and bone/attachment names. The ghost still hovers.
There are no new menus, keys, dependencies in the game or text to translate.

## Catchable cats

`ground_footfalls.res` is an additional four-clip AnimationLibrary, derived
from the same C2 authored rig and takes; it is **not** a new gameplay skeleton.
The original nine-take GLB, original five nonground clips, imported source
provenance and credits remain intact. Only the original two links and ankle
rotations on four leg chains change. Stance and swing were identified using
the travel of the actual skinned sole vertices (594 sole-region vertices,
including the selected ritual morph). The walk and tired arcs clear the ground
more, while the genuine unsupported part of the gallop remains. A guarded
shared library selects the new takes only for the seven live C2 looks;
rollback Common Cat and the unreleased catalogue retain their old animations.

Animation speed now uses measured horizontal motion **after** collision
resolution, with bounded cycle rates; it no longer assumes the desired speed
was achieved. The rate node for each individual clip lives upstream of the
transition, so a stopped animal does not freeze a pose blend, catch one-shot or
throw. Extremely fast small cats still prioritize a readable gait over perfect
one-to-one foot locking.

## Bosses

The shared model-side stride meter tracks ground-plane travel while chasing,
not time or wanted velocity. It ignores teleports, long gaps and vertical
movement. If blocked it eases down to rest; collision and movement are still
owned by each original controller.

- Bengal Huntress and Lunar Guardian resolve the target under each leg through
  their articulated chains. Fore/hind on each side land in sequence.
- Briar Regent and Veiled Oracle use the same touchdown order but apply the
  offsets through their own hinge / skinned leg rigs.
- The Great One (Fold) keeps its authored shuffle; measured travel changes
  **chase playback rate only**, not the windup, attack or fall.
- Independent turntables without a gameplay body still use the authored poses.
  This is not ragdoll simulation, slope-aware foot IK or a new combat system.

## Reproduce the art

Use a **disposable copy** of this project and Godot **4.7.2**. Do not write the
temporary GLB into the real project. Reusing the exact engine/import settings
is important. `tools/art/refine_feline_footfalls.py` requires NumPy and SciPy
only when rebaking.

1. In the disposable copy, preserve `assets/models/cats/c2_cat/export/c2_cat.glb`
   as `/tmp/c2-source.glb` (SHA-256
   `5f31e63f09572a98a834aa4bf5b2beddd2ce7dcee568060def7b3b6d7a72bb4b`).
2. Run `python3 tools/art/refine_feline_footfalls.py /tmp/c2-source.glb assets/models/cats/c2_cat/export/c2_cat.glb`.
   The intermediate SHA-256 must be
   `6af36a9f3acfd5ef9b4c033bc5139f76df1bbbf5f572bbf9dee0540bd41132ff`.
3. Reimport using `godot --headless --path . --editor --import`, then
   `godot --headless --path . --script res://tools/art/export_feline_footfalls.gd`.
   The exporter refuses the wrong intermediate. Copy **only** the resulting
   `assets/models/cats/c2_cat/export/ground_footfalls.res` to the real project.
   The original C2 terms and attribution apply to this derived library; see the
   repository's third-party notices and packed-asset register.

## Verification

Run `godot --headless --path . --fixed-fps 60 res://tests/feline_ground_stride_test.tscn`
after import. The 36 checks include stance continuity, frame-rate independence,
blocking, teleports, seven real looks, the five real boss models and unmodified
catch/throw/attack paths. `tools/ci/test-feline-art.sh` separately exercises the
first-run and catch routes using disposable profiles.

For the supplied visual comparison an external probe enters the configured
title, starts real seeded Play, stages a free orange cat and lets its actual
CharacterBody run, advances real ritual energy, then lets the summoned Bengal
chase the player. It samples the existing gameplay camera; no animation frame
or mesh is replaced to obtain the pictures. This is measured in native Linux
Godot 4.7.2 (compatibility renderer), not a claim about a Mac or Windows GPU.

At 120 Hz in the authored base scale, mean swing clearance on the walk
increased from **5.91 to 30.09 mm**; the tired step went from **6.39 to
18.66 mm**. The preserved fast gallop is not an IK lock on every interpolated
frame. In the sampled Bengal chase, with the body moving 4.08 cm per tick,
median planar displacement of a pad near ground level was **2.59 → 0.72 cm
per tick** (84 and 115 eligible samples respectively). This is one staged
straight approach, not a balance or performance benchmark.
