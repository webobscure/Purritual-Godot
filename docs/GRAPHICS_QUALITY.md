# Graphics workload preferences (089)

Pause → Settings → Graphics has three independent switches. The original full-detail values are the defaults, including for any older V1 accessibility file without these optional booleans. Render choices are immediately applied while the gameplay tree remains paused; no restart is needed to change them. They are separate from shake/flash reduction, text size, cursor settings, audio and controls.

* **Background particles:** toggles only the four WorldBuilder zone ambience systems plus the clearing's drifting ground mist/motes. When off, they stop emitting and hide immediately. The altar/ritual, cat marks, damage/receipt effects, enemy intent and attack warnings are not touched.
* **Shadows:** disables the actual authored moon and pit shadow passes (and the training court moon). Light color, energy, visibility, ambient lighting, fog, cue geometry, silhouettes and collision remain untouched.
* **Dense scenery:** full by default. Low mode keeps roughly 40% of each eligible tiny `grass`, `dry_grass`, `rubble`, or `bones` batch with **no collider and no shadow**. A balanced stable prefix samples the existing transforms with no RNG; the original transforms/order are restored exactly. Tiny clearing grass, whole ornamental mushroom clusters and loose bones similarly retain a stable subset. All stones, trees, reeds, solid scenery, path marks, far tree silhouettes, route choices, gates/refuges and real hazard guides remain untouched. No planner, physics or navigation change.

The settings are the optional `graphics_background_particles`, `graphics_shadows`, `graphics_dense_decor` booleans on `accessibility_v1.json`. The existing validated atomic V1 owner preserves other/opaque fields and saves the complete graphics snapshot after an explicit change. The 079 local transfer uses its existing one-file ID with the new optional bool validation. Future protected files are never downgraded: graphics changes then work for the session and the page displays the storage notice.

`tools/ci/test-graphics-quality.sh` runs actual ordinary F5 in EN and RU with disposable profiles. It uses native pause/menu keyboard, mouse and controller inputs, tests window sizes at both text scales, exact real engine instance capacities and shadow/emission properties, paused RNG/serials/collisions/cat geometry, same-seed R restart, independent process reload and future profile protection. The boss warning witness fills only the ritual meter and quiets unrelated spawners for reproducibility; the ordinary roster still selects the real Lunar Guardian and its AI commits the warning naturally. It is not a full human run. All measurement is **headless authored/render submission capacities**, not measured rendered GPU triangles or frame rate. Real FPS improvement must be measured on a real renderer on target hardware. Headless may return dummy transforms on MultiMesh getters; prefix restoration is warranted by the stored authored transform arrays submitted through the real API, rather than a GPU geometry readback.

In the standalone seed-0 F5 witness, the actual workload properties were:

| Authored workload / engine property | Full | All three reduced |
|---|---:|---:|
| Active ambient particle systems | 6 | 0 |
| Active ambient authored particle budget | 336 | 0 |
| Visible lights | 12 | 12 |
| Shadow-enabled visible lights | 2 | 0 |
| World MultiMesh represented visible-instance capacity | 3462 | 2947 |
| Eligible tiny-instance capacity | 916 | 401 |
| Unchanged essential MultiMesh instance capacity | 2546 | 2546 |
| World MultiMesh authored submitted triangle capacity | 1100228 | 898772 |
| Clearing represented small-detail capacity | 113 | 40 |

The explicit seed-0 R restart reproduced all 722 resolved WorldBuilder collision shapes and the obstacle grid identically. These are authored/engine-side properties, not hardware GPU draw-call counters or frame-rate measurements. The inactive emitters and full MultiMesh buffers remain allocated for instant restoration; the active-visible budget, not GPU memory allocation, is reduced. The 087 batch seam partitions plain mesh versus micro-detail keep/drop flags and retains those flags on resulting MultiMesh nodes; 089 counts represented instances rather than flattering a reduced node count as removed objects.
