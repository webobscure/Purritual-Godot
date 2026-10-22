# D13-B2 — Focused Hit polish

Status: development-only visual review candidate. Ash and the approved Feral design are preserved. No production integration, commit or push. 2026-10-19.

## Result and review entry

Open the [focused motion review](../../assets/models/feral_hit/review/index.html). Start with clean normal-speed footage: no HIT state label or event flash identifies the reaction. Compare walk and run from side, three-quarter and actual arena gameplay cameras at native 800×600 and 1280×720. The same moments also have marked and half-speed versions. Human approval of recognizability and weight remains pending.

The proposed entry is **0.08 s**, with a separate **0.24 s recovery**. The head, neck and shoulders give a fast coordinated recoil, then a smaller opposite settle. The incoming gait remains beneath the upper-body layer. Support paws keep world contacts; airborne or overextended paws use visible lift-and-placement paths. Recovery chooses a nearby support-compatible gait phase rather than always restarting at zero.

## Diagnosis: clip weakness and blend suppression

A fixed actor was sampled at 120 Hz to compare raw and blended source actions. The metric is displacement of a head-local probe 0.19 m along the head bone, relative to the pre-event pose. It includes rotation; it is not whole-body translation, a measured skin vertex, or a perceptual threshold.

| Motion at 100 ms | No entry blend | 0.22 s entry |
|---|---:|---:|
| Preserved old raw Hit | 10.83 mm | 4.47 mm |
| Revised raw Hit | 138.60 mm | 60.22 mm |
| Revised upper-body layer | 138.34 mm | 59.24 mm |

The old 0.22 s entry retains about **41%** of the old source motion at 100 ms. The raw clip itself is also weak at that time. Shortening the blend alone therefore does not address the entire observed pause. The revised layer retains its full 100 ms displacement with 0.05, 0.08 and 0.10 s entries; 0.08 s is the middle candidate, not an approved production value. [Per-sample data](../../assets/models/feral_hit/review/blend_diagnostic.json) and seven raw/blended diagnostic videos are supplied, plus in-motion 50/80/100/220 ms controls using the same support controller.

## Motion implementation

- The copied source contains a focused 0.6 s Hit action keyed at 60 Hz. Its impulse rises over 75 ms, peaks around 75–100 ms and eases out by 240 ms. A smaller opposite lobe has 24% of the primary curve amplitude and settles by 500 ms.
- Torso/shoulder translation is restrained, with a small supported downward component. Neck and head rotations amplify the silhouette response. There is no authored root knockback or full-body squash/stretch curve. Existing forward motion decelerates over 160 ms instead of instantly freezing.
- `FeralHitView` inherits the preserved B2 actor. It loads the unchanged Ash mesh and other clips, and applies revised local upper-body track deltas over the incoming gait. The raw clip's neutral-support legs are not used as a locomotion interruption pose.
- Planted paw locks survive the entry. Swinging forepaws catch over approximately 140/185 ms, with later hind placement where needed. Placement arcs add 35 mm of lift. Before a support target exceeds practical limb reach, the paw visibly lifts and relocates; its grounded target is not dragged.
- After 0.6 s, a 96-sample phase search scores paw proximity, support timing and phase continuity. Candidates stay within ±0.18 of the coasting gait phase. A 240 ms body/speed blend and short paw support bridges preserve contact into the chosen walk/run phase. Different incoming phases produce different recovery phases.
- The focused layer is implemented for the reviewed walk/run interruptions. Death during Hit remains terminal. This pass does not certify arbitrary attack-to-Hit combinations, repeated rapid interrupts or general production state-machine behavior.

The mesh remains **13,910 triangles, 27 bones and four materials**. A read-only source audit confirms identical rest geometry, skin weights, Ash colour data and rest skeleton relative to B2. Previous B2 `.blend`, `.blend1`, GLBs, tools, reports and review videos are retained byte-for-byte; the only permitted earlier-file change is the test-runner registration.

## Review coverage and timing

There are **42 clean captures**, each with a marked normal-speed and marked half-speed counterpart: **126 final video files**.

| Set | Coverage |
|---|---|
| Before / after | Walk and run; side, three-quarter and arena; both resolutions. Event at 2.0 s. |
| Phase reel | Six walk and six run phases per camera/resolution; nominal phases 0.02, 0.18, 0.36, 0.54, 0.72, 0.90. Twelve 3 s episodes, with deliberate cuts; event at episode +0.8 s. |
| Raw / blend diagnostics | Old raw, old 220 ms, revised raw, revised 50/80/100/220 ms; native 1280×720. Event at 0.6 s. |
| In-motion entry experiment | 50/80/100/220 ms entries under the same support controller; side, native 1280×720. Event at 2.0 s. |
| Fixed-camera travel | Run across the studio grid at both resolutions; event at 1.0 s. The creature continues out of the shot after recovery. |

Before footage re-renders the preserved B2 clip/controller on the same phase and camera setup, with its original 0.22 s entry and return at event +0.8 s. After returns at event +0.6 s with the separate recovery. These are continuous per-case recordings, not pose swaps. The earlier observed videos remain intact in the original review folder.

Clean captures use Godot MovieWriter at 60 fps and native viewport dimensions in a temporary project. Marked derivatives add only a brief pale pulse at the bottom of the frame, away from the creature. Half-speed derivatives use timestamp scaling and 30 fps output: 30 unique captured frames per playback second, without generated interpolation. Normal and slowed copies share the same animation simulation.

The arena preview reuses the existing environment, lights, geometry, PlayerView cultist for scale and actual gameplay-camera transform. It instantiates no production Enemy, AI, player controller or combat system. No arena lighting or material brightening was added. Studio lighting is separate and used to expose motion/contact.

## Verification

The focused suite passes **110 checks**, including six walk phases, six run phases, entry experiments, connected leg chains, held-contact drift, support-target error, phase-neighbourhood recovery, finite poses and terminal death. Bone/contact trajectories are sampled at 120 Hz. Actual skinned lower-leg/paw vertices are checked at 30 Hz on the flat studio floor, so floor results do not rely only on bone height.

Across these cases, maximum held-support drift is below 0.001 mm and maximum leg-chain gap is below 0.2 mm. The minimum sampled deformed foot skin is above the floor. Fast swing/placement motion is assessed separately from locked contact: positive support metrics do not establish that every frame will look natural.

The saved raw source passes all **37 keyed frames**, with no floor penetration or nonfinite positions. Minimum blended skin singular value is about 0.990; maximum local edge stretch is about 2.02×. These detect gross collapse, not every possible mesh intersection.

Full regression, final video decoding and earlier-file hashes are recorded in the [test results](../../assets/models/feral_hit/review/test_results.md). Logs and JSON measurements sit beside the review. The complete regression passes **49 suites, 1,778 checks, zero failures**. The production main-scene smoke check completes 4,000 frames with zero errors or warnings.

## Limitations and approval boundary

This is an animation/presentation experiment, not a physics response or combat integration. It has no damage, stun, balance or AI semantics. Support planning follows the existing simple floor probe; it is not general slope/prop collision or terrain-adaptive animation. The exact phase search is deliberately unoptimized and can create per-event CPU work; earlier B2 performance measurements do not certify this revised controller or large groups receiving Hit together.

At gameplay scale, especially 800×600, legs and overlapping masses remain harder to read than the studio view. Ash remains unchanged. Clean normal-speed footage is the acceptance material; the event marker and slowdown are inspection aids. No automatic metric certifies subjective impact recognition or the absence of every visible snap. Final visual approval remains required.

Browser automation blocks local file URLs, so the HTML controls receive offline syntax/target checks rather than in-browser interaction verification. Each final video is independently probed and decoded. Source preservation is checked after regression.

Reproduce from the repository root:

```sh
blender --background --python-exit-code 1 --python tools/build_feral_hit.py > assets/models/feral_hit/review/build.log 2>&1
blender --background --python-exit-code 1 --python tools/validate_feral_hit.py > assets/models/feral_hit/review/source_audit.log 2>&1
godot --headless --path . --import > assets/models/feral_hit/review/import.log 2>&1
./run_tests.sh res://tests/feral_hit_test.tscn > assets/models/feral_hit/review/focused.log 2>&1
./run_all_tests.sh > assets/models/feral_hit/review/full_regression.log 2>&1
python3 tools/capture_feral_hit.py
python3 tools/package_feral_hit.py --require-regression --log-dir assets/models/feral_hit/review
```

The preview scene is `res://scenes/dev/feral_hit_preview.tscn`. Its options include `--view=side|threequarter|arena`, `--gait=walk|run`, `--revision=before|after`, and `--sequence=single|phases|travel`. The new Blender/GLB source contains the focused Hit action; the review actor inherits the other motions from the preserved B2 GLB. Subsequent builds archive existing focused `.blend` and `.blend1` files before saving.

API references consulted: [AnimationPlayer blending and seeking](https://docs.godotengine.org/en/stable/classes/class_animationplayer.html), [Animation track interpolation](https://docs.godotengine.org/en/stable/classes/class_animation.html), [Skeleton3D poses](https://docs.godotengine.org/en/stable/classes/class_skeleton3d.html). Stop here for visual approval; no production replacement follows automatically.
