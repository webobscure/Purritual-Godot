# Naturalistic secondary boss models

The Maine Coon Briar Regent, Bengal Huntress and Russian Blue Lunar Guardian use one project-authored native Godot MeshLibrary:
`res://assets/models/great_one/export/boss_feline_anatomy.res`.
It replaces the rendered local-coordinate geometry on the original articulated nodes, not their gameplay scripts, animation pivots, casts, hitboxes, timing or collision. The original, unchanged reference shapes still supply terminal ground offsets and victory-clearance envelopes. Actual new visible surfaces and floor contact are tested independently.

* **Regent:** square whisker pads, adult cheek/neck mass, parted long-haired bib, visible toes and a tapered smoke-tabby plume. Integrated ear cartilage, eye sockets/lids, throat and chest replace the previous armored look. The crown is a small dark-bronze detail, not horns.
* **Huntress:** athletic scapulae and thighs, adducted proximal limbs, reduced spotted clusters spreading onto the legs, flat supported paw pads, physically fitted eye/muzzle details. The original small ritual collar and gameplay muzzle/strike pivots remain.
* **Guardian:** lean blue-silver torso with the shoulder's natural support width, slender legs and distinct toes; shorter cupped ears, muted eyes and forehead crescent fitted directly to the new skull.

Source is original procedural geometry/pigment; no photographs, external model downloads, AI concept images or third-party bitmaps are included. The 48 unique parts are used on 51 actual mesh instances; the four Huntress feet reuse one mesh. The 3 independent shared coat atlases live as native embedded WebP resources, not new external texture dependencies. The Bengal torso continues to use the original project-authored `bengal_coat.png`, regenerated at the same path and 768×512 dimensions.

## Rebuild

Prerequisites: Python 3, NumPy/SciPy, Pillow, VTK; desktop Godot 4.7.2. The JSON files in `tools/art` are rest coordinate frames and the original source-model pose envelope geometry, not game-state snapshots, player data or new gameplay rules.

```sh
mkdir -p /tmp/purritual-breed-art
python3 tools/make_bengal_coat.py
OPENBLAS_NUM_THREADS=1 OMP_NUM_THREADS=1 python3 tools/sculpt_natural_boss_breeds.py /tmp/purritual-breed-art/working.json
BREED_ANATOMY_JSON=/tmp/purritual-breed-art/working.json godot --headless --path . -s res://tools/art/bake_boss_breed_library.gd
# Then apply the incremental dye from docs/DARK_BOSS_PIGMENT.md.
bash tools/ci/test-natural-boss-breeds.sh
```

The Python source sculpts fused implicit anatomical surfaces, socket relief and digitally fitted eyelids/philtrum, joint-space lofts and SDF paws; limits render geometry to the existing model's clearance envelope; blends contacting geometric normals in the original pose; and bakes spatial pigment in UV space. The native baker creates a compressed MeshLibrary; render meshes are shared resources and the game adds no new per-frame deformation loop. The library is not a new fully skinned quadruped rig: limbs still follow the earlier animation pivots. On extreme poses their division can be visible, especially on the Bengal. Performance on target hardware is not claimed.

The sparse desktop source manifest and packed-content provenance allowlist include exactly the new native resource. The historical #092 audit intentionally excludes this post-092 asset.
