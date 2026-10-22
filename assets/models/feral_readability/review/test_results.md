# D13-B2 verification and limitations

Status: all automated gates pass. Visual approval remains pending.

| Gate | Result | Evidence |
|---|---|---|
| Focused Godot transition/isolation suite | PASS — 97 checks, 0 failures | [log](focused_final.log), [60 Hz measurements](transition_measurements.json) |
| Full-detail source deformation | PASS — 324 keyed frames | [audit](deformation_audit.json), [log](validate_final.log) |
| Crowd source deformation | PASS — 324 keyed frames | [audit](crowd_deformation_audit.json), [log](validate_crowd_final.log) |
| Final asset import | PASS — no errors or warnings | [log](import_final.log) |
| Native motion capture | PASS — 24 clips, 12 at each resolution, 30 fps | [capture manifest](capture_capture.json), [log](capture_final.log) |
| Complete H.264 decode | PASS — all 24 files | [media validation](media_validation.json) |
| Live isolated benchmark | PASS — 18 completed cases, 302 samples each | [results](benchmark_results.md), [summary](benchmark_summary.json) |
| Earlier-file preservation | PASS — 728 files checked; only test runner differs | [audit](preservation_audit.json), [starting hashes](safety_baseline.json) |
| Full-detail geometry and skeleton | PASS — rest vertices, polygons, bone matrices and parents identical to D13-B | [audit](geometry_preservation.json) |
| HTML package | [Syntax and local links pass offline](review_validation.json); browser UI verification unavailable | Browser automation rejects local `file://` URLs. |
| Complete regression + main-scene smoke | PASS — 48 suites, 1,668 checks, 0 failed; main scene 4,000 frames, 0 errors/warnings | [log](full_regression.log) |

## Motion coverage

The 60 Hz Godot test covers idle → walk → run → attack → recovery; walk/run → hit → resumed locomotion; death from idle/walk/run/attack/hit and eight additional phase interruptions. It checks finite poses, step continuity, held-support drift, leg-chain connection, sole height, terminal death, all variants/clips, exact gameplay camera and no production references. Runtime maximum leg gap is 0.397 mm and held-support drift is below 0.001 mm in these flat-floor sequences. This does not certify swing intervals, all mesh contacts or all terrain.

All six clips, run support/compression, attack recovery and death interruptions were inspected using frame sequences from the actual captures. Continuous videos are supplied for human motion approval. Source skin audits find no gross joint collapse or disconnected leg chains; short local skin edges still stretch up to 3.11× in the full mesh near moving joints. Source floor penetration stays below 0.6 mm.

## Material and gameplay review

At native 800×600, Ash improves upper-body separation most clearly in the reviewed arena frames; Slate is a subtler change. Thin legs remain dark. Existing tree occlusion and creature overlap remain visible. No emission, outline, arena-lighting or production-camera changes compensate for this.

The eight actors use scripted paths around a PlayerView cultist visual. WASD moves that visual for scale/context; this is not a production player or combat simulation. Ground support follows the arena's cylinder floor patches, without general terrain/obstacle collision. Death remains a fixed collapse. These restrictions are intentional prototype limits.

## Performance boundaries

Reported frame intervals are measured but display-limited near 16.7 ms. GPU timestamps are unavailable. CPU pose/contact measurements are scoped to the preview actor loop, and render CPU counters are not GPU skinning measurements. Frozen/baseline counters vary, so they must not be subtracted to claim negative or negligible marginal graphics cost. Load samples use the run cycle; per-state costs can differ and these values are not an upper bound. No production performance or other-hardware claim is made.

An [initial 30-actor benchmark attempt](initial_benchmark_timeout.log) timed out at 45 seconds without an engine error. Later isolated runs completed. The cause is unknown; these short measurements are not soak certification.

See the [technical report](../../../../docs/reports/D13-B2-FERAL-READABILITY-POLISH.md) for implementation, reproduction commands and full limitations. Source files and Blender backups are preserved. No production integration, commit or push was performed.
