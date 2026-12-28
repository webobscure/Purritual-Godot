# Processional enemy silhouettes

Three ordinary hunt actors formerly drawn from a sphere/capsule or cone now use original, offline-baked meshes. The Fast Shadow is a forward-hunched ash runner, the Skeleton Cultist has a deep hood, exposed bone and a crooked crozier in its hand, and the Tiny Demon has a short, low stance, hooked horns and a counterbalancing tail. The other enemies, Feral paw support, gameplay collision, target weights, combat clocks, loot and the enemy registry are not changed by this patch.

All artwork is procedural project source in `tools/processional_sculpt.gd`; no third-party meshes, textures or audio. Bake with Godot 4.7.2:

```sh
godot --headless --path . --script res://tools/bake_processional_meshes.gd
```

The versioned compressed `assets/models/processional/export/actors.res` is a MeshLibrary (28 parts; 17,920 unique triangles across the library, **not** per enemy). Parts use one shared opaque vertex-pigmented material; instances never generate per-frame geometry. A first prototype's cold construction cost 22–31 ms per role on the QA host, so synthesis is now offline. Extra leg posing is not free: in a headless fixed 20 Fast Shadows / 6 Cultists / 3 Demons presentation-only fixture, two candidate medians were 0.54–0.65 ms per **whole batch**, versus 0.10–0.17 ms for the old primitives. Not a complete frame/GPU benchmark.

A distance-driven phase gives each planted foot a support interval, opposite the returning foot; two analytic links pose hip/knee/ankle. The floor is the actor's current supporting plane, **not** per-foot terrain raycasting. Walk forward/back/sideways and check for skating, then watch a natural lunge, cast and theft. The same gameplay warning objects remain authoritative. The crozier and charging orb follow the casting hand. Reduced-effects preference tempers accents, flinch and tilt.

Focused checks: `tests/processional_actor_test.tscn` covers shared geometry, finite normals, natural step/plant, link lengths, pose independence and flinch recovery. `tools/ci/probe-processional-packed.gd` runs from an empty directory against an actual exported PCK and isolated, guide-seen profile using the official 4.7.2 host and `-- --run-seed=42`; it verifies all three natural committed attacks. With a graphical host and `PROCESSION_FRAME=/absolute/output.png`, it additionally captures the actual warning from the live arena camera. Synthetic placements and controlled gait checks do not replace a human playtest.

Legacy test harness follow-up (test-only): identical baseline and presentation
candidate runs showed the old fixed half-second timer could click before real
hit-stop-scaled cooldown expired, and the 4800-tick guard observed only 39 of
40 requested real spawns. The fixtures now wait for actual attack admission
and require three accepted hits, and allow 7200 simulation ticks to reach the
unchanged forty-spawn replay check. Both exact baseline and candidate passed
26/26 and 31/31 after these test-only corrections; no gameplay or expected
spawn-count/damage threshold changed.
