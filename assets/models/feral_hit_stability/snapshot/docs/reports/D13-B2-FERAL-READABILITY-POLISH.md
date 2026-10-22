# D13-B2 — Feral animation and gameplay readability polish

Status: isolated review prototype; visual approval pending. No production integration, commit or push. Date: 2026-10-19.

## Review result

Ash gives the clearest upper-body separation at 800×600 in the captured arena. Slate is a smaller change and still loses more of the torso against the floor. Current remains the darkest. Ash is the suggested material for visual review, not an approved replacement. Legs and underside remain deliberately dark; motion helps reveal direction, but does not make every foot readable at gameplay scale.

Open the [motion review](../../assets/models/feral_readability/review/index.html). It defaults to native 800×600 and switches Current / Slate / Ash at the same animation time. Both resolutions include the eight-creature approach and surround, a reduced-detail comparison, continuous locomotion/attack/recovery and hit/recovery sequences, all six clips, and death interrupted from all five active states. There are 24 Godot motion captures, rather than only posed stills.

## Material comparison

The full-detail mesh geometry, silhouette, scale, rig and proportions are unchanged from D13-B / approved D13-A4. This pass adds vertex pigmentation, not anatomical modeling or high-resolution textures. The unchanged arena scene supplies its actual WorldEnvironment, Lighting, World, Arena and RitualPit branches. The real camera rig supplies FOV 46°, height 11.6 m, distance 13.2 m and focus height 1.05 m. No arena lighting, props, floor, player or cat assets were edited.

A read-only [geometry and rig audit](../../assets/models/feral_readability/review/geometry_preservation.json) confirms identical vertex-coordinate / polygon-index hashes for every full-detail mesh and identical bone rest matrices and parents between the approved D13-B source and B2 full-detail source.

| Variant | Change | Readability observation |
|---|---|---|
| Current | Original D13-B colours and role materials | Torso and floor merge most often; thin limbs largely disappear at 800×600. |
| Slate | Narrow upper-surface cool grey mask; maximum pigment mix 57% toward sRGB (0.48, 0.52, 0.56) | Shoulder/back separation improves modestly while remaining close to Current. |
| Ash | Broader upper-surface desaturated grey mask; maximum mix 78% toward sRGB (0.62, 0.65, 0.67) | Head/back/shoulder mass is easier to track at 800×600 without a body outline. |

The masks use rest height, anatomy region and upward normals, and do not darken existing pale bone accents. Hide vertices below 0.43 m retain their original colour exactly. Slate/Ash hide materials disable both emission and rim effects. The cool appearance comes from diffuse pigment under the existing arena illumination. Teeth, claws and wet eyes retain their approved role materials. The studio uses a separate neutral environment to expose deformation and is not the material approval lighting.

Native comparisons at the same 4-second capture time:

| Resolution | Before | Restrained variant 1 | Restrained variant 2 |
|---|---|---|---|
| 800×600 | [Current](../../assets/models/feral_readability/review/comparison_current_800x600.png) | [Slate](../../assets/models/feral_readability/review/comparison_slate_800x600.png) | [Ash](../../assets/models/feral_readability/review/comparison_ash_800x600.png) |
| 1280×720 | [Current](../../assets/models/feral_readability/review/comparison_current_1280x720.png) | [Slate](../../assets/models/feral_readability/review/comparison_slate_1280x720.png) | [Ash](../../assets/models/feral_readability/review/comparison_ash_1280x720.png) |

## Animation review and changes

All six clips were checked using sampled motion sequences and the final captured studio reel. Idle, walk, run, hit and death retain the approved D13-B source motions. No global squash/stretch or extra body bouncing was introduced.

| Clip | Finding / treatment |
|---|---|
| Idle, 4.0 s | Small breathing and head/twitch movement retained. Uneven stance stays quiet rather than bobbing. |
| Walk, 1.6 s | Asymmetric four-beat timing and scapular movement retained. Presentation travel is matched to the stance cycle; foot contacts are held through speed changes. |
| Run, 0.7 s | Hind-leg extension drives the cycle; pelvis, chest and shoulder movement accompany body compression/extension. Phase matching and support placement reduce the slide exposed by changing travel speed. |
| Attack, 1.5 s | Retimed to separate 0–0.38 s anticipation from the fast 0.38–0.50 s strike; recovery ends at 1.50 s. Two short forefoot placement steps at 0.86–1.12 s and 1.08–1.34 s replace the old grounded backward recovery sweep. |
| Hit, 0.6 s | Short physical flinch retained. Feet keep support while the body responds; locomotion resumes with a blend. |
| Death, 2.2 s | Loss of height and lateral balance retained, then a settled terminal pose. On interruption, existing travel decelerates through the blend and supports release after 0.10 s. |

The isolated presentation actor uses a manual AnimationPlayer with 0.22 s crossfades, phase-matched walk/run changes, a smooth travel-speed ramp and four planted-foot locks with analytical two-bone leg adjustment. Bone poses reset before each source animation advance so unkeyed local poses cannot accumulate prior IK corrections. Bone IDs and limb lengths are cached. This is presentation code only; no gameplay state depends on clip progress.

Continuous videos are available at both resolutions:

- Idle → walk → run → attack → recovery → walk: attack begins at 5 s, recovery returns to idle at 6.8 s.
- Walk → hit → walk, then run → hit → run: hit entries at 2 s and 6 s.
- Idle/walk/run/attack → death at 0.75 s; active hit → death at 0.28 s.
- Six-clip reel: idle 0–4 s; walk 4–7.2 s; run 7.2–10 s; attack 10–12 s; hit 12–13.2 s; death 13.2–16.2 s.

The close view shows planted support and readable compression before extension. The strike remains harder to distinguish from recovery at 800×600 than in the studio; material contrast alone does not solve that scale limit. Final animation quality remains a visual approval decision.

## Isolated gameplay preview

Run `godot --path . --scene res://scenes/dev/feral_readability_preview.tscn` after importing. This development scene creates eight presentation actors on scripted approach paths, facing the cultist and stopping in a surrounding ring. It includes staggered attack, hit and death examples. WASD moves the cultist visual and actual gameplay camera during an interactive preview; the recorded comparison keeps them fixed for repeatability. The default demo exits after 18 seconds; pass `-- --seconds=0` to keep it open.

The cultist uses the existing PlayerView for scale, not a production player controller. The preview extracts only arena presentation branches before the gameplay root enters the tree. It never instantiates an Enemy, production AI, combat controller, player hitboxes or wave spawner. Production main scene, enemy registration, gameplay behavior, damage, balance, cats and boss remain unchanged. Existing foreground trees can occlude actors during the approach; this is visible in the real-camera footage and was not hidden for the comparison.

## Geometry and measured performance

| Mesh | Triangles / actor | Skeleton / actor | Materials / actor | 30 actors, geometry only | 60 actors, geometry only |
|---|---:|---:|---:|---:|---:|
| Current / Slate / Ash | 13,910 | 27 bones | 4 | 417,300 triangles | 834,600 triangles |
| Crowd candidate | 7,040 | 27 bones | 4 | 211,200 triangles | 422,400 triangles |

The crowd candidate is a separate decimated copy with normalized maximum-four-influence weights and the same six clips. Hide 6,200, teeth 400, talons 360, eyes 80 triangles. It reduces geometry by 49.4%; it does not reduce material submissions or skeleton/contact work. It is a practical next crowd detail level for review, not an authored production LOD chain. No large optimization effort was started.

Live measurements used Apple M4 CPU/GPU, Godot 4.7.2, Forward+, Metal, at native resolutions. Benchmarks ran separately from movie recording and the regression suite. Each case warmed up for two seconds and sampled five seconds, giving 302 samples. Cases: arena-only, 8/30/60 full-detail actors frozen and animated, and 30/60 animated crowd candidates. All benchmark actors run in place with phase offsets; full LOD0 is forced to prevent automatic import LOD from obscuring the comparison.

| Resolution | Animated actors / mesh | Pose + foot placement median / p95 | Render CPU median / p95 | Frame interval median / p95 |
|---|---|---:|---:|---:|
| 1280×720 | 8 full | 0.860 / 1.104 ms | 0.847 / 1.166 ms | 16.683 / 17.529 ms |
| 800×600 | 8 full | 0.900 / 1.052 ms | 0.792 / 1.110 ms | 16.651 / 17.305 ms |
| 1280×720 | 30 full | 2.454 / 2.604 ms | 0.867 / 1.003 ms | 16.671 / 16.982 ms |
| 800×600 | 30 full | 2.494 / 2.584 ms | 0.851 / 0.975 ms | 16.675 / 16.912 ms |
| 1280×720 | 60 full | 3.511 / 3.663 ms | 0.881 / 1.000 ms | 16.706 / 17.180 ms |
| 800×600 | 60 full | 3.532 / 3.666 ms | 0.865 / 0.997 ms | 16.661 / 16.921 ms |
| 1280×720 | 60 crowd | 3.462 / 3.542 ms | 0.920 / 1.124 ms | 16.675 / 16.916 ms |
| 800×600 | 60 crowd | 3.492 / 3.592 ms | 0.889 / 1.016 ms | 16.674 / 17.009 ms |

Pose/contact is direct CPU wall time around the advance loop: animation evaluation, bone updates and contact IK. Render CPU combines frame setup and viewport CPU counters; separate counters are retained in raw samples. Neither measurement isolates GPU skinning. Thirty actors contain 810 bones and sixty contain 1,620 bones; these are counts, not measured GPU work.

Frame intervals stayed near 16.7 ms despite requesting disabled VSync and no engine FPS limit, consistent with a display/compositor cap. GPU render timestamps returned zero on this driver and are unavailable, not zero cost. Baseline/frozen render CPU was sometimes higher than animated runs, so subtracting those counters would give misleading marginal graphics cost. The measurements establish actual preview behavior on this machine, not uncapped capacity, other-device results or production performance. There is no measured production AI/physics/combat cost here. One initial 30-actor launch timed out at 45 seconds without an engine error; the cause is unproven. Subsequent isolated cases completed; this is not a soak test.

All 18 cases, including frozen controls and arena-only timing, draw calls and submitted primitives, are in [benchmark results](../../assets/models/feral_readability/review/benchmark_results.md) and [individual-sample summary](../../assets/models/feral_readability/review/benchmark_summary.json). Rendering counts include arena and shadow passes, not just the creature mesh. The expected geometry cost of 30–60 creatures is tabulated above; further frame-time extrapolation is intentionally not claimed.

## Verification

The focused Godot suite passes **97 checks**. It samples complete transition paths at 60 Hz, checks additional death interruptions during gait/attack/hit phases, finite bone transforms, support drift, connected leg chains, floor support, terminal death, all four mesh budgets, all six clips, material differences, exact gameplay camera and absence of production integration.

Across those studio sequences, maximum held-support drift was 0.000134 mm, maximum leg-chain gap 0.397 mm, and minimum measured paw sole height +2.0 mm. These are bone/contact metrics on a flat floor, not proof of every surface vertex or terrain situation. Maximum head-height change was 28.6 mm per 60 Hz sample, including collapse. Visual captures complement these limits.

Both Blender sources pass deformation audits over **324 keyed frames each**. All vertices have normalized weights with at most four influences; no nonfinite positions; minimum blended-joint singular value about 0.700; no source leg-chain gaps above 0.001 mm. Worst source floor penetration is 0.54 mm full / 0.56 mm crowd. Short local skin edges still stretch up to 3.11× full / 2.71× crowd near moving joints; these checks detect gross collapse, not final topology quality. Walk/run source stance drift is below 0.001 mm per sampled step.

The complete regression passes **48 suites, 1,668 checks, zero failures**. The production main-scene smoke check runs 4,000 frames with zero errors or warnings. Final media/preservation checks are recorded in [test results](../../assets/models/feral_readability/review/test_results.md), with logs beside the review. Reproduction tools:

```sh
blender --background --python-exit-code 1 --python tools/build_feral_readability.py
blender --background --python-exit-code 1 --python tools/validate_feral_readability.py
blender --background --python-exit-code 1 --python tools/validate_feral_readability.py -- --crowd
blender --background --python-exit-code 1 --python tools/check_feral_readability_preservation.py
godot --headless --path . --import
./run_tests.sh res://tests/feral_readability_test.tscn
./run_all_tests.sh
python3 tools/review_feral_readability.py benchmark
python3 tools/review_feral_readability.py capture
python3 tools/package_feral_readability.py
```

Run benchmarks alone, without a recording or regression process. Captures use native viewport configurations in a temporary project, not a rescaled 720p image; 30 fps MovieWriter output is encoded as H.264. The build reads the original D13-B source without saving it and archives existing B2 `.blend` and `.blend1` files before saving subsequent copies. The starting 728-file hash inventory is checked by the packager; only the existing test runner is permitted to differ, to register this suite.

## Known limitations and review boundary

- Material choice and animation feel await human visual approval. Thin legs, side-facing heads, overlap and foreground trees still limit identification at 800×600. No usability study or reaction-time claim is made.
- The source remains prototype topology; local elbow/shoulder stretching is visible in close inspection. Numeric skin checks do not exhaustively detect all self-intersections. The reduced mesh needs artist review before a production LOD decision.
- Contact support samples the real arena's cylinder floor patches. It is not general terrain IK, obstacle collision, slope adaptation or prop avoidance. Scripted paths and interactive movement can intersect props; no production collision behavior was added.
- Death is a fixed authored collapse, not a terrain-adaptive ragdoll. The final pose and flattening should be reviewed in the interruption videos.
- Blends are tested for the listed paths and additional phase samples, not every possible arbitrary state change. Held-support drift excludes swing/release intervals. Studio floor metrics do not claim exhaustive arena contact accuracy.
- Load timings sample the run cycle only; contact count and pose cost can differ in idle or other clips. The results are not an upper bound for every state.
- Four-foot placement and pose evaluation remain per actor. The 7,040-triangle mesh changes geometry cost, with similar measured animation CPU and the same four materials. No lower-bone rig, material atlas or production crowd system was added.
- GPU timing, uncapped capacity, longer thermal behavior and other hardware are unmeasured. These are short isolated load samples, not production certification.
- The browser automation tool rejects `file://` URLs, so the review page's interactive controls could not receive browser UI verification here. Its JavaScript syntax, local file links and all video decodes are checked offline; the captures themselves were visually inspected through sampled frames. Open the local page or individual MP4s for the final continuous-motion review.

API references consulted: [Godot RenderingServer](https://docs.godotengine.org/en/stable/classes/class_renderingserver.html), [AnimationMixer](https://docs.godotengine.org/en/stable/classes/class_animationmixer.html), [Skeleton3D](https://docs.godotengine.org/en/stable/classes/class_skeleton3d.html), [Blender glTF export operator](https://docs.blender.org/api/main/bpy.ops.export_scene.html). No production changes should follow until the motion and material comparison receive visual approval.
