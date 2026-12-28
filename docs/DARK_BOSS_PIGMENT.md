# Dark ritual coats — playable art, not a resculpt

The Scottish Fold has a charcoal dorsal mantle, smoke-taupe bib and ember-hazel eyes. The Sphynx uses pewter/plum skin with sparse earthy brow and cheek seals painted into the skin surface. The Maine Coon is a smoke tabby with pale guard-hair tips and an aged-bronze circlet; the Bengal has a soot-black dorsal saddle and copper rosettes at the flanks; the Russian Blue keeps silver tips, slate underfur and a weathered crescent. None gains a new glow, horn, hair card, or outline.

The dyers work on the original project-authored anatomical output (tree `297acbeffa3fc99cb7efc9c6422f951feb6893e3`). No third-party data or concept assets. Rebuild the undyed source as described in [primary anatomy](NATURAL_PRIMARY_BOSSES.md) and [secondary anatomy](BOSS_BREED_ANATOMY.md), or check out that exact original tree. Apply the following offline:

```sh
python3 tools/art/darken_ritual_bosses.py /path/to/undyed/project .
# Start with the undyed MeshLibrary in this project, not the finished .res.
RITUAL_DYED_LIBRARY=/tmp/dyed-bosses.res godot --headless --path . -s res://tools/art/darken_native_boss_coats.gd
cp /tmp/dyed-bosses.res assets/models/great_one/export/boss_feline_anatomy.res
```

* Fold and Oracle: same file sizes, complete GLB JSON, all source geometry, weights, rigs, attachments, UVs and animations. Only RGB floats of existing 16/4 active COLOR_0 accessors differ; alpha untouched. 41,651 and 8,086 color entries.
* Regent, Huntress and Guardian: same 48 MeshLibrary items and 51 placed mesh instances, 49,272 RGB triples; alpha and the complete UV/vertex/index/surface buffers outside those color bytes compare equal after reloading the saved resource. The three original compressed embedded texture bitstreams and decoded pixels match exactly. The authored external periodic Bengal rosette map and original Fold micrograin image are byte-identical.
* Only the existing actor-only key/light settings in the five presentation scripts are eligible for adjustment. Culling remains restricted to the boss fur layer. No aura/warning/damage timing, tell geometry/motion/color, camera, environment, animation, geometry, encounter, weapon, rig or collision changes. No change to release asset paths or importer inventory.
