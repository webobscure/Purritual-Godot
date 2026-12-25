# The Great One — awakened dread sculpt

A presentation-only alternate sculpt of PURRITUAL's original owner-inspired Scottish Fold: shorter, flattened crown with the Fold ear signature, a compact haunch and angular collar, warm ash mantle / bone ruff, deep orbital mask, amber slit eyes, short claws and fangs, and one tarnished bronze ritual crest. The intent is an ancient awakened entity rather than a soft toy. No attack, damage, HP, AI, animation timing, collider or camera changes.

## Authored source and deterministic export

The rig and original authored mesh still live in `tools/build_great_one.py` and the existing `assets/models/great_one/source/great_one.blend`. `tools/sculpt_great_one.py` is the new procedural presentation stage, downstream of that source. This avoids round-tripping the authored rig/action data through different Blender versions. It reads a **separate original** GLB and writes the new runtime asset. Its original binary buffer remains byte-identical; only appended presentation positions/normals, vertex pigment, indices, materials and one skinned ornament mesh are selected by the final glTF scene. The original skeleton/inverse binds and animation accessors are not re-exported. The old shape freeze remains the recipe for the upstream original, not a claim that the downstream sculpt has the same vertices.

To reproduce the exact candidate from the audited input (Python 3 + NumPy is sufficient; Blender also includes Python/NumPy):

```bash
# Run from repository root. Recover only the original runtime GLB from known history.
git show 052a3f3c703412839e6607ae5e81ebbfc1352ae9:assets/models/great_one/export/great_one.glb > /tmp/great_one_original.glb
python3 tools/sculpt_great_one.py /tmp/great_one_original.glb assets/models/great_one/export/great_one.glb
python3 tools/check_dread_boss.py /tmp/great_one_original.glb assets/models/great_one/export/great_one.glb
```

Or invoke the sculpt through Blender if standalone Python lacks NumPy:

```bash
blender --background --python tools/sculpt_great_one.py -- /tmp/great_one_original.glb assets/models/great_one/export/great_one.glb
```

Original SHA256: `d722186381bdd5324f3c1405e7e7c750622fa11d137a38fe1fcd1489220e542c`.
Candidate SHA256: `55a8e0f15f3634c3a15cca48e56344497f132ae9609e163d2b2d882844883c06`.
The script refuses a different source hash unless `--allow-equivalent` is explicitly supplied for a fresh upstream procedural export after checking rig/mesh contracts. Do not feed an already sculpted GLB into this pass. The original `build_great_one.py` still exports its original design, so run this second stage whenever regenerating the dread design. No large `.blend` archive or render images need to be added to the runtime export.

## Verification

`tools/check_dread_boss.py` inspects both real GLBs. It verifies exact original binary prefix, identical 25-joint skin and inverse binds, all seven animation definitions and data, original JOINTS_0/WEIGHTS_0 arrays, normalized weights for all new geometry, and comparable height, contact and width. It samples the actual cubic-spline animation tracks at 60 Hz (469 samples), and tests maximum edge stretch (<4x) and ground support differences against the original. This is a geometry/pose audit, not a Godot gameplay test. Observed rest height = 4.588026m, ground = 0m, max absolute half-width = 2.755403m; old/new max front = 2.294855/2.294800m. Body triangle count is preserved; 320 detail triangles raise the complete model from 7,548 to 7,868 triangles. Existing phase tints and hit flashes continue; the new Ash/Shadow fur materials are included in the existing per-instance flash material list. Godot 4.7.2 imported all 2,630 COLOR_0 body colors but left the material albedo flag disabled. `GreatOneModel` explicitly enables linear vertex pigment only on each owned Cream body material with a real color array, leaving the shared imported material untouched. The permanent model test checks both the array and the actual per-instance flag. The original asset's existing nonzero ground penetration in moving poses is not altered by the sculpt. During the defeat only, the largest additional downward support delta is 0.046m (about 1% of model height); the authored defeat remains byte-identical.

### Model preview

`tools/render_dread_boss.py` renders each actual imported GLB in Blender 4.3.2/Cycles on a dark neutral review floor, with identical studio lighting and fixed camera for old/new. `front` and `side` are enlarged model inspection, not gameplay. `game` and `game1280` approximate the actual boss camera's 46° vertical FOV, 11.6/13.2 base offset, 7.4/8.6 pull-back, 1.05m focus height, 0.34 boss bias, 1.8° downward pitch nudge and a representative player-facing angle/dist. No Godot HUD, environment, lights, aura or live combat are claimed. For example:

```bash
blender -b -t 2 -P tools/render_dread_boss.py -- /tmp/great_one_original.glb /tmp/great-one-review old front side game game1280
blender -b -t 2 -P tools/render_dread_boss.py -- assets/models/great_one/export/great_one.glb /tmp/great-one-review dread front side game game1280
```

Run the existing Godot `boss_model_test`, `boss_presentation_test`, `boss_tell_test`, `boss_phase_hit_test`, real fight and scene smoke separately. The review renders are for artistic feedback; they do not prove GPU/render compatibility or gameplay.
