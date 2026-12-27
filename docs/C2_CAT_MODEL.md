# C2 cat model

Since D5-M3B every cat in the game is drawn with the **C2 Expressive Hybrid**: a stylized
cat derived from Blend Swap #86110 (CC BY 3.0, see the licence notes below). It replaces
the Common Cat as the rigged view. Gameplay was not touched: the cat's state machine,
collision capsule, speeds, catch, carry, throw, Spectral Leash, Ritual Harmony and pit
bookkeeping are exactly what they were, and the Common Cat is still shipped as the
rollback.

## The switch

`scripts/presentation/cat_visual_model.gd`:

```gdscript
const CAT_VISUAL_MODEL := C2        # or COMMON
```

That constant is the only thing to change to roll back. `CatModelView` reads it when it
builds; both models answer to the same API (`set_pose`, `sync_pose`, `set_active`,
`set_solidity`, `apply_look`), play the same nine clips under the same names, and sit under
the same `ModelRoot`. F9 still swaps the rigged view for the procedural one, whichever
model is chosen.

`CatModelView.model` may be set before the view enters the tree to override the switch for
one view. The tests and the Common Cat review scene do that; the game does not.

## Files

| Path | What |
|---|---|
| `assets/models/cats/c2_cat/export/c2_cat.glb` | the model: Rig A, 47 deform bones, ~6 900 triangles, 9 clips, `fat` morph, `Zones` vertex colours |
| `assets/models/cats/c2_cat/export/c2_cat.glb.import` | `animation/fps=24`, auto-LOD, immutable tracks removed |
| `assets/models/cats/c2_cat/export/c2_coat_mask.png` | coat zone mask (R ginger, G dark patch), 500×500 |
| `assets/models/cats/c2_cat/LICENSE_NOTES.md` | source, licence, modification history, open attribution |
| `shaders/cat/cat_coat.gdshader`, `cat_coat_alpha.gdshader`, `cat_coat.gdshaderinc`, `cat_eye.gdshader` | coat (opaque, Ghost see-through) and eye shaders |
| `scripts/presentation/cat_visual_model.gd` | the switch and the per-model table (GLB, metres per unit, ground) |
| `scripts/presentation/cat_c2_look.gd` | species palettes and material builders |
| `scripts/presentation/cat_model_view.gd` | the rigged view, both models |
| `tests/c2_cat_test.gd` | the C2 import and species contract |

The Blender source and the D5-M3A / D5-M3A.1 work files are not in this repository; they
stay in the art-review workspace with their reports.

## Size and facing

0.0554 m per Blender unit (approved in D5-M3A.1): overall length with the tail 0.4913 m,
the Common Cat's; height 0.467 m, width 0.205 m. The rest-pose feet sit 2.8837 units below
the model origin; the view's `Lift` node scales by 0.0554 and lifts by that much. Like the
Common Cat, the model faces +Z and the view's `Facing` node turns it to the game's -Z.

Species scale (`look.scale`, e.g. Fat 1.32 × 0.94 × 1.2) is still applied by
`CatPresentation`, on top of the model, as before.

## Species

One coat shader and one eye shader; a species is a palette (`CatC2Look.PALETTE`). Normal,
Fat, Black, Ghost and Golden use the palettes approved in D5-M3A / D5-M3A.1. A species
without one gets a palette derived from its registry `look`.

- **Fat**: the `fat` morph at 1.0, plus the species scale and its 0.78 animation rate.
- **Black**: graphite coat, lighter muzzle / socks / chest zones, rim and a small glow.
- **Ghost**: its own see-through coat per cat (fresnel alpha), no shadow; `set_solidity`
  fades it while ethereal; hovers 3.6–6 cm on the `Lift` node only, each cat on its own
  phase. Its eyes stay on the shared eye material and keep glowing while the coat fades
  (the Common Ghost fades its eyes too).
- **Golden**: metallic gold coat; trail and sparkle motes from `CatPresentation` as before.

Materials are built once per palette and shared; only the Ghost's coat is per cat.

## Clips

`idle 4.0 s, walk 1.125, run 0.625, flee 0.625, alert 2.5, tired 1.792, carried 1.5,
thrown 1.0, captured 0.333` at 24 fps. All loop except `captured`, the one-shot startle on
the way into `carried`. Every track is a bone track: no root motion, no node animation.
The graph, blend times and playback rates are `CatModelView`'s, unchanged.

## Rolling back

1. Set `CAT_VISUAL_MODEL := COMMON` in `scripts/presentation/cat_visual_model.gd`.
2. Nothing else. `./run_all_tests.sh` passes in both settings (checked in D5-M3B):
   `rig_test` holds the Common Cat's contract and `c2_cat_test` builds its C2 views
   explicitly, so both stay meaningful whichever model the game shows.

## Cost (D5-M3B, Apple M4, Godot 4.7.2)

Ritual clearing, 100 shadow creatures, Spirit Bolt + Orbiting Sigil, one live Leash
flight, an active Decoy, cats of the five species. Headless `--fixed-fps 60` (one physics
step per frame, no vsync), median of 3 runs, ms:

| cats | frame p50 Common / C2 | animation CPU Common / C2 |
|---|---|---|
| 8 | 1.30 / 1.34 | 0.024 / 0.061 |
| 11 | 1.33 / 1.38 | 0.031 / 0.078 |
| 30 | 1.58 / 1.71 | 0.080 / 0.202 |

Windowed 1280×720 at 30 cats: draw calls 1471 → 1098, primitives 1.13 M → 1.11 M, render
CPU 1.40 → 1.21 ms, static memory −0.8 MB, video memory +2.8 MB. Windowed frame time is
held at 16.7 ms by the macOS compositor and is not a measure. The harnesses live with the
D5-M3B report, outside this repository.

## Known limitations (accepted in D5-M3A.1)

- a small elbow fold in run / flee;
- Black is ~9 % less contrasty than the Common Black in a dark corner;
- the front-left paw dips ~5 mm into the ground in run / flee;
- animation CPU is higher than the Common Cat's (47 bones against 27).

## Licence

Source: "Rigged and animated Cat", Blend Swap #86110, CC BY 3.0. The historical
`assets/models/cats/c2_cat/LICENSE_NOTES.md` records the October 2026 uncertainty.
Step 099 now strongly corroborates Jonas Dichelle (JonasDichelle) using the exact current
listing #18519, matching film identifier and historical published record, and places
explicit offline asset credit and modification/no-endorsement notice in Settings.
The original `86110 - LICENSE.html` is not present in the inspected cloud source/package;
its retention and commercial-release provenance review remain outstanding. See the
[current credits and distribution audit](CREDITS_LICENSE_AUDIT.md).
