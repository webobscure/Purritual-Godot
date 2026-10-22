# D13-B — The Feral: animation prototype

2026-10-19 · **Awaiting animation review. Isolated prototype; no production integration.**

Open `assets/models/feral_animation/review/index.html` for playable captures. The resolution selector loads native 1280×720 or 800×600 footage. Each resolution has six separate studio clips, a side-view reel, an arena reel next to the cultist, and a comparison from the actual gameplay camera. These are Godot-rendered motion recordings, not still-image slideshows.

## Decision and scope

D13-A4 remains the appearance reference. Its sculpt, source, exports, materials and backups were not edited. D13-B uses a separate reduced copy with the same proportions and vertex pigment. Nothing references it from the production enemy scene, registry or view.

The work tests whether that appearance survives skeletal movement. It does not approve the animation on the user's behalf. No new glow, outline, exposure compensation, arena light or texture polish was added. The preview reuses the approved `EnemyConceptView` materials, including the existing dim eye and hide rim settings.

## Topology inspected before rigging

`review/topology_audit.json` records the original A4 mesh:

- Hide: 69,962 vertices / 140,000 triangles; one connected, closed manifold component; zero authored quads, weights or armature modifiers.
- Teeth: 2,646 triangles; claws: 2,528; eyes: 448. Total: **145,622 triangles**.
- The unified hide includes the tendons and shoulder attachment. These do not become separately floating mesh parts in D13-B.

The dense, automatically triangulated sculpt is unsuitable as a practical crowd deformation asset. D13-B reduces its hide to 12,000 triangles, retains the vertex pigment, reduces the rigid extras and assigns continuous anatomical weights. Surface relaxation smooths the shoulder and hip attachment weights; feet remain rigid during stance. Teeth bind rigidly by connected component, so a long canine cannot bend between jaw and skull weights.

This is **prototype topology**, not final hand-authored retopology. It has been checked over the supplied clips. It is not certified for arbitrary extreme poses.

A bidirectional nearest-surface comparison samples all reduced hide vertices and every fourth original hide vertex: 23,453 samples, **0.73 mm at the 95th percentile, 1.61 mm maximum**. Rest bounds change by less than 0.5 mm on any axis. This supports preservation of the sculpt's overall shape; it is not a pixel-perfect silhouette metric. See `review/surface_comparison.json`.

## Rig and clips

**27 bones:** root, pelvis, spine, chest, neck, head, jaw, two tail bones; two scapula bones; four bones per limb. Each limb has upper/lower, pastern or hock, and paw articulation. No digit, facial-expression or tendon-control hierarchy was added.

| Clip | Length | Motion study |
|---|---:|---|
| Idle | 4.0 s, loop | Ribcage breathing, uneven load, small head search, one brief twitch |
| Walk / stalk | 1.6 s, loop | Slow four-beat gait, 76% stance, slightly offset left/right timing, scapular glide and hip transfer |
| Run / chase | 0.7 s, loop | Offset gallop, 43% stance, hind push, body compression/extension and brief suspension |
| Attack | 1.3 s | About 0.29 s anticipation; fast lunge through 0.45 s; forefoot catch and recovery |
| Hit | 0.6 s | Short physical recoil through chest, neck and head |
| Death | 2.2 s | Knees buckle, support releases, ribcage rolls onto its side, body settles and holds |

The build solves foot targets and two-bone leg chains offline, then bakes ordinary local translation/quaternion/scale keys at 30 Hz. All six actions are saved in Blender and exported in one skinned GLB. Godot uses `AnimationPlayer`; this prototype does not require runtime IK, constraints, per-vertex scripts or a new gameplay controller.

Walk and run clips are in place. The preview translates the actor at the stance-compatible speed: **0.19737 m/s walk, 1.39535 m/s run**. World-space stance targets remain fixed during each planted interval. Swing feet clear the floor and return to the next placement. Attack contains a bounded 0.22 m body lunge and recovery around the preview origin; it is not gameplay root motion. No damage event or attack window is connected to the clip.

The death clip releases IK support into a folded FK pose rather than keeping feet nailed to the ground while the torso rolls. Its floor placement is evaluated against the actual deformed mesh during baking. The final pose holds; replay is an explicit preview action or a cut in the review reel.

The preview exposes 120 ms blends into idle, with an attack/recovery demonstration on **T**. Loop seams and recoverable clip blends are tested. Reel segment changes are deliberate review cuts and reset position; they are not a production state machine.

## Visual review and readability

Studio footage uses floor marks and a following camera to expose travel relative to planted feet. The side reel is included because foreshortened views alone hide contact errors. The arena preview borrows the real scene's `World`, `Arena`, `Lighting`, `WorldEnvironment` and `RitualPit` branches. Its gameplay root, spawners, actors, AI and HUD never enter the preview.

The comparison is on dark ground outside the ritual pit, centred near (-3, 0, 7). It uses the actual camera rig's defaults and `view_from()`: 11.6 m height, 13.2 m distance, 46° FOV, 1.05 m focus height, and the normal below-centre tilt. It does not zoom in for readability. Static A4 is on the left; animated D13-B is on the right; the production cultist presentation stands nearby for scale.

**Observed:** leg separation, shoulder movement and the travelling silhouette make run and attack easier to notice. The pale spine intermittently defines the back. Idle remains easy to lose on the dark floor. At 800×600, fine leg and jaw motion merges into a small silhouette, and the benefit is mostly whole-body motion. Animation helps identification but does not solve dark-on-dark contrast. The cultist remains much easier to identify.

These are visual observations from the captured views, not a user study or an objective visibility score. The static comparison also differs in mesh density, so it does not isolate motion as the sole variable.

## Technical cost

| Item | One prototype | 30 instances | 60 instances |
|---|---:|---:|---:|
| LOD0 triangles | **13,910** | 417,300 | 834,600 |
| Animated bones | **27** | 810 | 1,620 |
| Mesh surfaces / nominal main-pass submissions | **4** | 120 | 240 |
| Maximum vertex influences | **4** | 4 per vertex | 4 per vertex |
| Skeletal animation tracks | **81** | 2,430 | 4,860 |

Per-role triangles: hide 12,000; teeth 900; claws 850; eyes 160. Four shared material roles: Hide, Tooth, Talon, EyeWet. No final UV textures, normal/AO bake, final LOD chain or crowd batching was authored. The existing procedural grain material is reused.

The crowd columns are **arithmetic estimates**, before culling or LOD reduction. Shadow/depth passes add work; 120/240 submissions are not a measured renderer draw-call total. Meshes, material resources and animation data can be shared, while each creature needs its own pose and animation playback. Skinning and animation evaluation will cost more than the current static concept. Four surfaces per actor will also matter in a crowd.

**No 30–60 Feral crowd load test was run. No production frame rate or hardware budget is claimed.** Movie Maker timings are offline recording timings and are not a performance benchmark. The repository's existing enemy-load regression exercises the existing production enemies, not this prototype.

## Verification

Final results and logs are recorded in `assets/models/feral_animation/review/test_results.md`.

- Blender deformation gate evaluates every keyed frame of all six saved actions, checks normalized weights, at most four influences, finite positions, ground penetration, loop endpoints and planted paw drift. An edge above 2 mm may not stretch over 4× its rest length. The gaps between each limb bone and its child are checked against a 2 mm limit (measured maximum below 0.001 mm). Weighted deformation matrices are also checked for joint crushing: their smallest singular value must stay above 0.4; the measured minimum is 0.70011. These are regression bounds, not claims of physically accurate tissue.
- Godot's paired `feral_animation_test.gd/.tscn` checks the imported skin, budget, materials, six articulated clips, cyclic seams, terminal death, world-space contacts at interpolated times, recovery blends, real preview assembly, camera defaults and isolation. It is registered in `run_all_tests.sh`.
- Native recording dimensions and frame counts are checked with ffprobe. Capture logs must contain no Godot errors or warnings.
- `review/safety_baseline.json` hashes 603 pre-existing tracked/reference files, including the approved concept assets and existing model backups. The final comparison permits only the test-runner registration change.

Reproduce from the project root:

```sh
blender --background --python-exit-code 1 --python tools/audit_feral_topology.py
blender --background --python-exit-code 1 --python tools/build_feral_animation.py
blender --background --python-exit-code 1 --python tools/validate_feral_animation.py
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --import
ONLY='feral_animation' ./run_all_tests.sh
./run_all_tests.sh
python3 tools/capture_feral_animation.py
```

Run `scenes/dev/feral_animation_preview.tscn` in Godot. Keys: **1–6** clips; **S** studio; **A** arena; **G** gameplay comparison; **V** side/three-quarter; **Space** pause; **R** replay; **T** attack/recovery blend. The capture tool creates a temporary project file to set viewport dimensions before MovieWriter starts; it does not edit `project.godot`. It records 30 FPS AVI temporarily, then writes H.264 MP4s with no audio. Offline IK is fully baked into the exported skin.

The builder saves only its own D13-B source/export. Before a rebuild it archives existing D13-B `.blend` and `.blend1` files under `source/history/`, then lets Blender create its normal backup. Original A4 sources and backups are read only. `.gdignore` keeps source files and review media out of Godot's asset importer.

API references consulted: [Blender glTF export options](https://docs.blender.org/api/main/bpy.ops.export_scene.html), [Godot AnimationPlayer](https://docs.godotengine.org/en/stable/classes/class_animationplayer.html), [Godot 4.7 Movie Maker](https://docs.godotengine.org/en/4.7/tutorials/animation/creating_movies.html).

## Known limitations and review boundary

1. The reduced sculpt has triangulated prototype topology. Shoulder and hip skin still softens under flexion, and tiny anatomical details are reduced. It needs authored retopology before production approval.
2. Contact solving assumes a flat surface and exact translation speed. Slopes, stairs, turns, variable chase speed, crowd collision and interrupted attacks require further work. A few millimetres of contact variation remain between baked keys after export interpolation.
3. Arena terrain patches and props are not runtime foot targets. The preview uses a small floor offset; it does not certify obstacle interaction or hide props to improve the view.
4. Death is a deterministic authored collapse with baked ground placement, not a ragdoll. It has no environmental collision response. Flesh and limb contact are judged visually in the supplied views; no exhaustive self-intersection solver is included.
5. Arbitrary production transitions, combat timing, blending under hit spam and attack interruption are outside this prototype. The six clips and limited recovery blends are the review scope.
6. Readability at 800×600 remains weak during idle. No lighting or glow change was used to compensate.
7. The 13.9k-triangle copy is deliberately a deformation prototype, above the earlier 6–8k production target. No crowd performance claim is made.

Enemy AI, behavior, hitboxes, damage, balance, player, cats, arena and boss source remain unchanged. The only tracked edit is registering the new standalone regression suite. No model replacement, commit or push was performed. **Stop here for animation review.**
