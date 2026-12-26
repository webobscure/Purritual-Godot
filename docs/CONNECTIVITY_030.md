# Route connectivity gate (030)

This is a test-only gate, not a new routing or navigation system. It verifies
that the game's declared roads are still physical journeys after they have
been composed with the actual scenery, special crossings and latched return postern.

## Reproducible gates

Use the project's normal pinned Godot 4.7.2 import, then run:

```sh
ONLY='connectivity_test|connectivity_journey' GODOT=/path/to/godot ./run_all_tests.sh
```

- **64 distinct seeds**: 42, 83, 3, 6, plus (i×1543) for i=0…59.
  The scene test constructs the real WorldBuilder placement plan for each,
  registers every physical obstacle circle by the same API as the game, and
  separately mounts the real ruins gate's fixed and moving circles. The
  test-only graph samples the actual declared walkway centerlines (≤0.9 m),
  a safe ring and radial approaches to the unchanged ritual clearing, and
  connects nearby vertices only if World.is_free / segment_clear accept the
  continuous segment. BFS must reach every free sample, every declared
  endpoint, both chapters' omen destinations and every actual map waymark.
  Feature metadata/feeder routes must match real declarations; a preflight
  that declines a conflicting optional feature must not leave a ghost road.
- Both the actual player collision radius and conservative held-cat visual
  envelope are read from the shipped player/cat capsule shapes and CarryAnchor
  (0.40 m and 0.77 m at present). They are not parallel fabricated constants.
  Closed postern: its own cut is deliberately blocked, but both sides and
  the far switch remain connected via the long road. Remove only its moving
  circles with World.remove_obstacle and search again: the real cut is
  traversable and shorter. Every generated solid is outside the final ritual
  arena, and its radial floor remains clear. Actual optional quiet routes
  are included when generated, not assumed in every seed. The 41 m legacy
  profiles remain unchanged.
- **Four fresh configured F5s**, independent disposable profiles, seed42
  forest, seed83 swamp, seed3 live-watch bypass and quiet loop, seed6 ruins
  postern and quiet loop. Actual player input from the altar, real E pickup
  of an already spawned cat (only its initial position is a declared capture
  fixture), actual outward and homeward travel with the same held cat, and
  an actual ballistic manual receipt for that cat exactly once. No player
  teleport, score injection, fabricated route-state change or stat override.
  The sentry is recruited by ordinary wave budget and remains alive; the
  bypass requires no combat. Other incidental waves are isolated for
  connectivity measurements. The closed ruins door physically stops the
  player; local stillness opens it while carrying, and actual short return
  is shorter than the always-open long road. All path capsules and final
  arena radial approaches are queried against the live F5 physics world as
  well as the shared terrain registry. Known roads on the atlas remain the
  eight base roads; hidden waymarks only become discovered through footsteps.

The F5 runner checks English and Russian, actual HUNT/carry/population limits
and clean engine logs. These are headless input/geometry checks, not a macOS
Metal or GPU frame-rate test, a real controller test, or a human playtest.

## Measured integrated run

The 64-seed search passed all 73 assertions. Graph size 1,321–1,399 free
vertices; forest/swamp/watch/postern were genuinely generated in all 64
sampled seeds and quiet detours in 10 of 64. The minimum graph path saving
with the postern open was 6.1 m. All arena-floor and declared feeder/cut
checks passed.

| Seed | Actual expedition | Active input distance | Active input time | Physics probes | Assertions |
|---|---|---:|---:|---:|---:|
| 42 | Forest windfall, both paths | 199.69 m | 43.63 s | 4,387 | 24/24 |
| 83 | Swamp ford and dry bank | 108.11 m | 27.05 s | 4,381 | 25/25 |
| 3 | Quiet loop and living watch bypass | 288.27 m | 63.92 s | 4,388 | 38/38 |
| 6 | Quiet loop and opened ruins postern | 250.26 m | 54.82 s | 4,588 | 46/46 |
| **Total** | **Four original cats delivered once each** | **846.33 m** | **189.42 s** | **17,744** | **133/133** |

All four journeys started with the actual E capture at the hub before
walking outward, kept that same held cat through the entire expedition and
returned it via one genuine manual offering. The four headless runs had no
engine warnings or errors.
