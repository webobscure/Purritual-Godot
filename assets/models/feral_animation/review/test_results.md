# D13-B — Test results

2026-10-19 · Godot 4.7.2 stable · Blender 5.2.2 LTS

**Final result: PASS.** Animation approval remains with the reviewer.

| Check | Result |
|---|---|
| Full repository regression, `./run_all_tests.sh` | **47 suites, 1,571 checks, 0 failed** |
| Final focused imported-rig suite | **40 checks, 0 failed, 0 errors** |
| Main scene, 4,000 frames | **0 errors / warnings**, original main scene retained |
| Saved Blender deformation gate | **318 keyed frames**, all six clips, PASS |
| Media | **18 MP4 files**, native 1280×720 and 800×600, 30 FPS; all decode; 0 capture errors / warnings |
| Safety baseline | **603 files checked**; no missing files; only the intentional test-runner registration differs |
| Whitespace validation | `git diff --check`: PASS |

The final full run and focused run both include the connected-leg export. Earlier exploratory rig builds and failed checks were corrected before this handoff. Logs here are from the final passing validation, not an intermediate build.

## Deformation measurements

All skin vertices have normalized weights and at most four influences. Teeth, eyes and claws are rigidly attached. Joint-continuity measurements compare each limb bone tail to its child's actual posed head.

| Clip | Keyed frames | Maximum edge stretch | Minimum joint matrix singular value | Maximum leg-joint gap, m |
|---|---:|---:|---:|---:|
| idle | 121 | 1.1049 | 0.99151 | 0.00000022 |
| walk | 49 | 1.9680 | 0.94777 | 0.00000026 |
| run | 22 | 2.9516 | 0.84157 | 0.00000018 |
| attack | 40 | 3.0102 | 0.79126 | 0.00000022 |
| hit | 19 | 1.2091 | 0.99285 | 0.00000019 |
| death | 67 | 3.1129 | 0.70011 | 0.00000016 |

Gates: no non-finite vertices; floor penetration under 2 mm; edge stretch under 4× for edges over 2 mm; minimum joint singular value over 0.4; limb joint gap under 2 mm. The lowest measured joint singular value is 0.70011. Local scale variation is a skinning diagnostic, not a biomechanical volume measurement or an exhaustive mesh-intersection test.

Loop matrix endpoints agree within 1e-5. Baked planted-paw drift is below 0.001 mm per sampled frame. In the final imported Godot clips, sampled world-space foot drift is **0.885 mm walk / 0.698 mm run**, including interpolation and matched actor travel. These measurements apply to the preview's flat surface and fixed speeds.

The runtime test also checks skin bindings, four approved materials, triangle/bone counts, all six clips, terminal death hold, recovery blending, preview assembly, exact camera defaults, and absence of production references.

## Performance boundary

The existing **production-enemy** load gate passed: 100 existing Shadow Creatures, 5.89 ms per headless physics tick against an 8 ms gate. This says nothing about the new skinned Feral's rendering cost. No Feral crowd load test was run; its 30–60 instance costs in the technical report are arithmetic estimates. Offline capture timings are not performance results.

## Evidence

- `full_regression.log`, `focused_test.log`, `deformation_test.log`, `import.log`.
- `topology_audit.json`, `surface_comparison.json`, `deformation_audit.json`.
- `captures.json`, `media_validation.json` (dimensions, frames and video hashes).
- `safety_baseline.json`, `safety_check.json`.
- `index.html` and 18 playable MP4 captures.

No production assets or gameplay scripts changed. Existing Blender backups remain present. New prototype source versions and `.blend1` backups are retained in `../source/` and `../source/history/`. No commit or push.
